#!/usr/bin/env python3
"""Serve the unfplap report: growth history, perf-lab runs and the class map, one port.

The growth page recomputes from git on request (incrementally, from `dist/report/history.json`);
the map rescans the working tree on start; the perf page reads `dist/perf/runs/` read-only. The
tool is development tooling: nothing here ships in the pack.

Usage:
    scripts/report.sh                       # http://0.0.0.0:8000/
    scripts/report.sh --port 9000 --no-open
    scripts/report.sh --dump dist/report-site
    scripts/report.sh --self-test
"""

from __future__ import annotations

import argparse
import json
import os
import shutil
import sys
import tempfile
import time
import webbrowser
from pathlib import Path

HERE = Path(__file__).resolve().parent
SCRIPTS = HERE.parent
MOD = SCRIPTS.parent
for _entry in (str(SCRIPTS), str(HERE), str(HERE / "map")):
	if _entry not in sys.path:
		sys.path.insert(0, _entry)

import growth  # noqa: E402
import perf  # noqa: E402
import repo  # noqa: E402
import server  # noqa: E402
import shell  # noqa: E402


def run_git(*args: str, cwd: Path) -> None:
	import subprocess
	subprocess.run(["git", "-C", str(cwd), *args], check=True, capture_output=True)


def self_test(root: Path) -> int:
	"""Measurement, parser, shell, perf and HTTP smoke tests over the real checkout."""
	# 1. Growth measurement on a throwaway repo with a known shape.
	with tempfile.TemporaryDirectory(prefix="unfplap-report-") as tmp:
		scratch = Path(tmp)
		run_git("init", "-q", cwd=scratch)
		run_git("config", "user.email", "report@test", cwd=scratch)
		run_git("config", "user.name", "report", cwd=scratch)
		(scratch / "code.gd").write_text("# a comment\nextends Node\nvar count := 1\n", encoding="utf-8")
		(scratch / "README.md").write_text("# title\n\nbody\n", encoding="utf-8")
		run_git("add", ".", cwd=scratch)
		run_git("commit", "-qm", "first", cwd=scratch)
		(scratch / "code.gd").write_text(
			"# a comment\nextends Node\nvar count := 1\nfunc run() -> void:\n\tpass\n", encoding="utf-8")
		run_git("add", ".", cwd=scratch)
		run_git("commit", "-qm", "second", cwd=scratch)
		tracker = repo.Growth(scratch)
		assert tracker.refresh() == 2, "two commits measured"
		assert len(tracker.rows) == 2, "two rows"
		first, second = tracker.rows
		assert first[3] == 2, ("shipped code lines in commit one", first)
		assert second[3] == 4, ("shipped code lines in commit two", second)
		assert second[7] == 2, "two shipped lines added"
		assert first[15] == 1, ("comments", first)
		assert first[16] == 1, ("declarations", first)
		assert first[17] == 1, ("bodies", first)
		assert first[18] == 0, ("preloads", first)
		assert second[17] == 3, ("bodies after the second commit", second)
		again = repo.Growth(scratch)
		assert again.refresh() == 2, "a fresh tracker recomputes"
		cache = scratch / "history.json"
		cached = repo.Growth(scratch, cache)
		assert cached.refresh() == 2 and cache.is_file(), "the cache is written"
		resumed = repo.Growth(scratch, cache)
		assert resumed.refresh() == 0, "a warm cache only aligns the head"
		(scratch / "code.gd").write_text(
			"# a comment\nextends Node\nvar count := 1\nfunc run() -> void:\n\tpass\n"
			"func stop() -> void:\n\tpass\n", encoding="utf-8")
		run_git("add", "code.gd", cwd=scratch)
		run_git("commit", "-qm", "third", cwd=scratch)
		assert resumed.refresh() == 1, "one new commit is measured"
		assert len(resumed.rows) == 3, "the tail is appended"
		assert resumed.rows[-1][3] == 6, ("the third commit's shipped lines", resumed.rows[-1])
		assert repo.classify("docs/a.md") == "docs"
		assert repo.classify("tests/a.gd") == "tests"
		assert repo.classify("tools/a.py") == "tooling"

	# 2. The outline parser fixtures the class map depends on.
	import outline
	import scan
	source = '''extends "res://mods/unfplap/shared/service.gd"
## Counted field.
@export var count: int = 3
## A method.
func run(
    first: Node3D,
    second: Array[Mode] = [],
) -> bool:
    var local := 4
    return true
class Inner extends Node:
    var value: float = 1.0
    func go() -> void:
        pass
'''
	parsed = outline.parse_outline(source)
	assert parsed["base"] == "service", parsed
	assert [member["k"] for member in parsed["members"]] == ["var", "func", "class"], parsed
	assert parsed["members"][0]["doc"] == "Counted field.", parsed
	assert parsed["members"][1]["ret"] == "bool", parsed
	assert parsed["members"][2]["members"][0]["n"] == "value", parsed
	assert scan.external_mod_section("res://mods/changelings/api.gd") == (
		"external:changelings", "changelings")
	assert scan.external_mod_section("res://world/ai/pony_awareness.gd") == ("game", "game")
	assert scan.integration_mod_id('const MOD_ID := "kissing"\n') == "kissing"

	# 3. The shell and the perf page render from the same frame.
	report = server.Report(root, repo.Growth(root), root / "dist" / "perf")
	page = shell.render(view="perf", title="t", body="<div id='x'></div>", data={"a": 1},
	                    script="/web/perf.js")
	assert 'class="topbar"' in page and 'id="report-data"' in page, "shell frame"
	assert 'href="/map"' in page, "shell nav"
	perf_page = report.perf_page()
	assert "report-data" in perf_page or "No perf runs" in perf_page, "perf page"

	# 3b. The perf view: one fixed act total over the act scenarios, and the other threshold.
	def frame(seconds: float, wall: float, mod: float, roots: list) -> dict:
		return {"t": seconds, "wall": wall, "mod": mod, "process": wall, "root_ms": roots}
	scenarios = [
		{"id": "world_off", "label": "World · profiler off", "act": "world", "profiled": False,
		 "root_keys": ["a", "b"], "windows": [], "frames": [frame(0.0, 10.0, 0.0, [0.0, 0.0])]},
		{"id": "a_active", "label": "a · standing · active", "act": "a_standing", "profiled": True,
		 "root_keys": ["a", "b"],
		 "windows": [{"at": 0.05, "frames": 2,
		              "rows": [{"key": "a", "depth": 0, "total": 4.0},
		                       {"key": "b", "depth": 1, "total": 2.0}]}],
		 "frames": [frame(0.0, 10.0, 1.0, [1.0, 0.0]), frame(0.1, 20.0, 3.0, [2.0, 1.0])]},
		{"id": "a_finish", "label": "a · standing · finish", "act": "a_standing", "profiled": True,
		 "root_keys": ["a", "b"], "windows": [], "frames": [frame(0.0, 30.0, 2.0, [1.0, 1.0])]},
	]
	fixture = {"schema": 1, "run": {"when": "fixture"}, "scenarios": scenarios, "errors": []}
	view = perf.build_view(fixture, other_share=0.0)
	total = view["act_total"]
	assert total["stats"]["frames"] == 3, total
	assert abs(total["stats"]["mod_share"] - 10.0) < 1e-9, total
	assert all("other" not in item["root_keys"] for item in view["scenarios"]), "share 0"
	rollup = view["scenarios"][1]["root_rollup"]
	assert rollup["keys"] == ["a"] and rollup["of"] == [0, 0], rollup
	assert abs(rollup["mean"][0] - 2.0) < 1e-9, rollup

	# 3c. Run chips follow the run's timestamp, not the mtime a rebuilt report leaves behind.
	with tempfile.TemporaryDirectory(prefix="unfplap-runs-") as tmp:
		runs = Path(tmp) / "runs"
		for stem in ("live-2026-12-10T23-00-00", "live-2026-12-11T02-00-00"):
			(runs / stem).mkdir(parents=True)
			(runs / stem / "run.json").write_text("{}", encoding="utf-8")
		old_file = runs / "live-2026-12-10T23-00-00" / "run.json"
		os.utime(old_file, (time.time() + 60, time.time() + 60))
		entries = perf.run_entries(Path(tmp), "", "runs/")
		assert [entry["stem"] for entry in entries] == [
			"live-2026-12-11T02-00-00", "live-2026-12-10T23-00-00"], entries
		entries = perf.run_entries(Path(tmp), "live-2026-12-11T04-00-00", "runs/")
		assert entries[0]["stem"] == "live-2026-12-11T04-00-00" and entries[0]["active"], entries
	view = perf.build_view(fixture, other_share=0.5)
	assert any("other" in item["root_keys"] for item in view["scenarios"]), "the fold fires"
	with tempfile.TemporaryDirectory(prefix="unfplap-perf-") as tmp:
		log = Path(tmp) / "run.log"
		log.write_text("WARNING: The requested V-Sync mode Disabled is not available.\n",
		               encoding="utf-8")
		perf.apply_log_notes(fixture, log)
	assert fixture["run"]["vsync"] == "enabled (fallback)", fixture["run"]
	assert fixture["run"]["vsync_requested"] == "disabled", fixture["run"]

	# 4. HTTP smoke: the map, the run list and the assets, on a free loopback port.
	running = server.start(report, 0, host="127.0.0.1")
	import urllib.request
	base = "http://127.0.0.1:%d" % running.server_address[1]

	def get(path: str) -> tuple[int, bytes]:
		try:
			with urllib.request.urlopen(base + path, timeout=120) as response:
				return response.status, response.read()
		except urllib.error.HTTPError as error:
			return error.code, error.read()

	try:
		status, body = get("/api/runs")
		assert status == 200 and b'"runs"' in body, (status, body[:80])
		status, body = get("/perf")
		assert status == 200 and (b"report-data" in body or b"No perf runs" in body), status
		status, body = get("/")
		assert status == 200 and b'id="deck-nav"' in body, status
		assert (body.index(b'href="/map"') < body.index(b'href="/perf"')
		        < body.index(b'href="/growth"')), "the nav reads map, perf, growth"
		status, body = get("/map")
		assert status == 200 and b"DECK_NAV" not in body and b'id="deck-nav"' in body, status
		status, body = get("/map/style.css")
		assert status == 200 and b"--panel" in body, status
		status, body = get("/api/graph?scope=shipped")
		assert status == 200 and b'"files"' in body, (status, body[:120])
		assert b'"loc"' in body, "the map carries lines at HEAD"
		assert get("/nope")[0] == 404, "unknown route is a 404"
	finally:
		running.shutdown()
		running.server_close()

	print("REPORT_SELFTEST_PASS")
	return 0


def dump(root: Path, out: Path, report: server.Report) -> None:
	"""Write a self-contained static site: growth, the newest perf run and a map snapshot."""
	out = out.expanduser().resolve()
	out.mkdir(parents=True, exist_ok=True)
	(out / "web").mkdir(exist_ok=True)
	(out / "map").mkdir(exist_ok=True)
	shutil.copy2(HERE / "web" / "growth.js", out / "web" / "growth.js")
	shutil.copy2(HERE / "web" / "perf.js", out / "web" / "perf.js")
	hrefs = {"map": "map/index.html", "perf": "perf.html", "growth": "growth.html"}
	payload, body = growth.render(report.tracker, "", "map/index.html")
	(out / "growth.html").write_text(shell.render(
		view="growth", title="unfplap / growth", body=body, data=payload,
		script="web/growth.js", css=growth.CSS, prefix="", hrefs=hrefs,
		repo_line=shell.repo_line(root, report.repo_info())), encoding="utf-8")
	landing = ('<div class="card"><h2>unfplap report</h2><p class="hint">Three views of this '
	           'checkout: <a href="map/index.html">map</a> · <a href="perf.html">perf</a> · '
	           '<a href="growth.html">growth</a>.</p></div>')
	(out / "index.html").write_text(shell.render(
		view="", title="unfplap / report", body=landing, prefix="", hrefs=hrefs,
		repo_line=shell.repo_line(root, report.repo_info())), encoding="utf-8")
	(out / "perf.html").write_text(report.perf_page("", prefix="", hrefs=hrefs, show_runs=False),
	                               encoding="utf-8")
	for name in ("app.js", "style.css"):
		shutil.copy2(HERE / "map" / name, out / "map" / name)
	(out / "map" / "index.html").write_text(report.map_page("", hrefs=hrefs), encoding="utf-8")
	try:
		graph = report.graph("shipped", False)
	except Exception as error:  # noqa: BLE001 - the dump still carries the other views
		graph = {"error": str(error)}
	(out / "map" / "graph.json").write_text(json.dumps(graph), encoding="utf-8")
	print("REPORT_DUMP %s" % out, flush=True)


def main() -> int:
	parser = argparse.ArgumentParser(description=__doc__,
	                                 formatter_class=argparse.RawDescriptionHelpFormatter)
	parser.add_argument("--repo", type=Path, default=MOD, help="mod checkout (default: this repo)")
	parser.add_argument("--host", default="0.0.0.0",
	                    help="bind address (default 0.0.0.0; 127.0.0.1 restricts to local)")
	parser.add_argument("--port", type=int, default=8000, help="0 picks a free port")
	parser.add_argument("--no-open", action="store_true", help="do not launch a browser")
	parser.add_argument("--no-warm", action="store_true",
	                    help="compute the growth history on the first request")
	parser.add_argument("--dump", type=Path, metavar="DIR",
	                    help="write a static site once and exit")
	parser.add_argument("--other-share", type=float, default=perf.OTHER_SHARE,
	                    help="fraction of the root stack folded into `other`; 0 disables")
	parser.add_argument("--self-test", action="store_true")
	args = parser.parse_args()

	root = args.repo.expanduser().resolve()
	if not (root / "mod.json").is_file():
		parser.error("not a mod checkout: %s/mod.json is missing" % root)
	if not (root / "scripts" / "checks").is_dir():
		parser.error("not a mod checkout: %s/scripts/checks is missing" % root)
	if args.self_test:
		return self_test(root)

	cache = root / "dist" / "report" / "history.json"
	tracker = repo.Growth(root, cache)
	if not args.no_warm:
		start = time.time()
		print("reading %s ..." % root, flush=True)
		count = tracker.refresh()
		print("ready: %s commits in %.1fs" % (format(len(tracker.rows), ","), time.time() - start),
		      flush=True)
	report = server.Report(root, tracker, root / "dist" / "perf",
	                       other_share=max(0.0, min(1.0, args.other_share)))

	if args.dump:
		tracker.refresh()
		dump(root, args.dump, report)
		return 0

	running = server.start(report, args.port, host=args.host)
	url = server.url_for(running)
	print("REPORT_URL %s" % url, flush=True)
	if args.host in ("0.0.0.0", "::"):
		address = server.lan_ip()
		if address:
			print("REPORT_LAN_URL http://%s:%d/" % (address, running.server_address[1]),
			      flush=True)
	print("REPORT_ROOT %s" % root, flush=True)
	print("Press Ctrl+C to stop.", flush=True)
	if not args.no_open:
		webbrowser.open(url)
	try:
		while True:
			time.sleep(1)
	except KeyboardInterrupt:
		print("REPORT_STOP", flush=True)
	finally:
		running.shutdown()
		running.server_close()
	return 0


if __name__ == "__main__":
	sys.exit(main())

"""The report server: growth, perf and the class map behind one port and one shell.

Routes are deliberately small: one page per view, one JSON endpoint per page's data, and the map's
own `/api/graph` and `/api/doc`. The growth history refreshes on request (incrementally, from its
cache); the map rescans on `refresh=1`; perf reads `dist/perf/runs/` read-only.
"""

from __future__ import annotations

import gzip
import json
import mimetypes
import socket
import subprocess
import threading
import time
import urllib.parse
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

import growth
import perf
import repo
import shell

HERE = Path(__file__).resolve().parent
WEB = HERE / "web"
MAP = HERE / "map"
STATIC_ASSETS = {"growth.js", "perf.js"}
MAP_ASSETS = {"index.html", "app.js", "style.css"}


def lan_ip() -> str:
	"""The machine's first non-loopback IPv4, without sending a packet."""
	try:
		with socket.socket(socket.AF_INET, socket.SOCK_DGRAM) as probe:
			probe.connect(("192.0.2.1", 9))
			return probe.getsockname()[0]
	except OSError:
		return ""


def git_out(root: Path, *args: str) -> str:
	try:
		return subprocess.run(["git", "-C", str(root), *args], capture_output=True,
		                      text=True, check=True).stdout.strip()
	except (OSError, subprocess.CalledProcessError):
		return ""


class Report:
	"""Everything a request needs: the history, the map scanner and the perf runs."""

	def __init__(self, root: Path, tracker: repo.Growth, perf_dir: Path,
	             other_share: float = perf.OTHER_SHARE):
		self.root = Path(root)
		self.tracker = tracker
		self.perf_dir = Path(perf_dir)
		self.other_share = max(0.0, min(1.0, float(other_share)))
		self.lock = threading.Lock()
		self._scanner = None
		self._scanner_error = ""
		self._sizes_cache: tuple[str, dict[str, int]] | None = None
		self._info: tuple[float, dict] | None = None

	# -- shared ------------------------------------------------------------------------------
	def repo_info(self) -> dict:
		now = time.time()
		if self._info is not None and now - self._info[0] < 3.0:
			return self._info[1]
		head = self.tracker.head[:8] if self.tracker.head else git_out(self.root, "rev-parse",
		                                                               "--short", "HEAD")
		info = {
			"branch": git_out(self.root, "rev-parse", "--abbrev-ref", "HEAD"),
			"head": head,
			"asof": self.tracker.asof,
		}
		self._info = (now, info)
		return info

	def head_sizes(self) -> dict[str, int]:
		"""Path -> lines at HEAD, for the map's inspector: the tracker's map when it is warm."""
		with self.lock:
			if self.tracker.head:
				key = self.tracker.head
				if self._sizes_cache is None or self._sizes_cache[0] != key:
					self._sizes_cache = (key, self.tracker.head_files())
				return self._sizes_cache[1]
		return repo.head_sizes(self.root)

	# -- growth ------------------------------------------------------------------------------
	def growth_page(self, prefix: str = "/") -> str:
		self.tracker.refresh()
		payload, body = growth.render(self.tracker, prefix)
		return shell.render(view="growth", title="unfplap / growth", body=body, data=payload,
		                    script=prefix + "web/growth.js", css=growth.CSS, prefix=prefix,
		                    repo_line=shell.repo_line(self.root, self.repo_info()))

	# -- perf --------------------------------------------------------------------------------
	def run_files(self) -> list[Path]:
		runs = self.perf_dir / "runs"
		if not runs.is_dir():
			return []
		files = [path for path in runs.glob("*/run.json") if path.is_file()]
		files += [path for path in runs.glob("*.json") if path.is_file()]
		return sorted(files, key=lambda path: path.stat().st_mtime, reverse=True)

	@staticmethod
	def _run_label(path: Path) -> str:
		"""The run's wall-clock label, from the lab's `live-YYYY-MM-DDTHH-MM-SS` stem."""
		import re
		stem = perf.run_stem(path)
		match = re.search(r"(\d{4}-\d\d-\d\d)T(\d\d)-(\d\d)", stem)
		if match:
			return "%s %s:%s" % (match.group(1), match.group(2), match.group(3))
		return stem

	def run_list(self, active: str = "", prefix: str = "/") -> list[dict]:
		return [{
			"stem": perf.run_stem(path),
			"label": self._run_label(path),
			"href": prefix + "perf/" + urllib.parse.quote(perf.run_stem(path)),
			"active": perf.run_stem(path) == active,
		} for path in self.run_files()]

	def perf_page(self, stem: str = "", prefix: str = "/", hrefs: dict | None = None,
	              show_runs: bool = True) -> str:
		runs = self.run_files()
		if not runs:
			body = ('<div class="card"><h2>No perf runs yet</h2><p class="hint">'
			        'Run <span class="mono">./lab-perf.sh</span> in the live game to write a run '
			        'under <span class="mono">dist/perf/runs/</span>; this page reads it.</p></div>')
			return shell.render(view="perf", title="unfplap / perf", body=body,
			                    script=prefix + "web/perf.js", css=perf.CSS, prefix=prefix,
			                    hrefs=hrefs,
			                    repo_line=shell.repo_line(self.root, self.repo_info()))
		chosen = next((path for path in runs if not stem or perf.run_stem(path) == stem), None)
		if chosen is None:
			body = ('<div class="card"><h2>No such run</h2><p class="hint">%s</p>'
			        '<p class="hint"><a href="%sperf">newest run</a></p></div>'
			        % (shell.escape(stem), prefix))
			return shell.render(view="perf", title="unfplap / perf", body=body,
			                    script=prefix + "web/perf.js", css=perf.CSS, prefix=prefix,
			                    hrefs=hrefs,
			                    repo_line=shell.repo_line(self.root, self.repo_info()))
		try:
			run = perf.load(chosen)
		except (OSError, ValueError, KeyError) as error:
			body = ('<div class="card"><h2>Unreadable run</h2><p class="hint">%s</p></div>'
			        % shell.escape(str(error)))
			return shell.render(view="perf", title="unfplap / perf", body=body,
			                    script=prefix + "web/perf.js", css=perf.CSS, prefix=prefix,
			                    hrefs=hrefs,
			                    repo_line=shell.repo_line(self.root, self.repo_info()))
		chosen_stem = perf.run_stem(chosen)
		perf.apply_log_notes(run, chosen.parent / "run.log")
		baseline = perf.find_baseline(self.perf_dir, chosen_stem, "auto")
		view = perf.build_view(run, baseline_path=baseline, other_share=self.other_share,
		                       map_href=(prefix + "map") if show_runs else "map/index.html",
		                       runs=self.run_list(active=chosen_stem, prefix=prefix)
		                       if show_runs else [])
		view["run_dir"] = chosen_stem
		view["media"] = (prefix + "perf/run/%s/" % urllib.parse.quote(chosen_stem)
		                 if chosen.name == "run.json" else prefix + "perf/media/")
		return shell.render(view="perf", title="unfplap / perf",
		                    body=perf.BODY, data=view, script=prefix + "web/perf.js",
		                    css=perf.CSS, prefix=prefix, hrefs=hrefs,
		                    repo_line=shell.repo_line(self.root, self.repo_info()))

	# -- map ---------------------------------------------------------------------------------
	def scanner(self):
		with self.lock:
			if self._scanner is None and not self._scanner_error:
				try:
					import sys
					if str(HERE / "map") not in sys.path:
						sys.path.insert(0, str(HERE / "map"))
					import scan
					self._scanner = scan.Scanner()
				except Exception as error:  # noqa: BLE001 - the map is optional on a copied tool
					self._scanner_error = str(error)
			return self._scanner, self._scanner_error

	def graph(self, scope: str, refresh: bool) -> dict:
		scanner, error = self.scanner()
		if scanner is None:
			raise RuntimeError("class map unavailable: %s" % (error or "no scanner"))
		document = scanner.get(scope, refresh=refresh)
		try:
			sizes = self.head_sizes()
		except (OSError, subprocess.CalledProcessError):
			sizes = {}
		if sizes:
			for row in document.get("files", []):
				row["loc"] = sizes.get(str(row.get("id", "")))
		return document

	def map_page(self, prefix: str = "/", hrefs: dict | None = None) -> str:
		html = (MAP / "index.html").read_text(encoding="utf-8")
		nav = []
		for ident, _label in shell.VIEWS:
			href = (hrefs or {}).get(ident, prefix + ident)
			classes = ' class="on"' if ident == "map" else ""
			nav.append('<a href="%s"%s>%s</a>' % (shell.escape(href), classes, ident))
		html = html.replace("<!--DECK_NAV-->", "".join(nav))
		boot = '<script>window.__DIAGRAM_API__=%s;</script>\n' % json.dumps(
			(prefix + "api/graph") if prefix else "graph.json")
		return html.replace('<script type="module"', boot + '<script type="module"', 1)


class Handler(BaseHTTPRequestHandler):
	server: "Server"

	def log_message(self, _format: str, *_args) -> None:
		return

	def _send(self, status: int, body: bytes, content_type: str, compress: bool = False) -> None:
		encoding = ""
		if compress and len(body) > 2048 and "gzip" in self.headers.get("Accept-Encoding", ""):
			body = gzip.compress(body, 5)
			encoding = "gzip"
		self.send_response(status)
		self.send_header("Content-Type", content_type)
		self.send_header("Content-Length", str(len(body)))
		self.send_header("Cache-Control", "no-store, max-age=0")
		self.send_header("X-Content-Type-Options", "nosniff")
		self.send_header("Referrer-Policy", "no-referrer")
		if encoding:
			self.send_header("Content-Encoding", encoding)
		self.end_headers()
		self.wfile.write(body)

	def _file(self, path: Path, content_type: str) -> None:
		size = path.stat().st_size
		start, end, status = 0, size - 1, 200
		header = self.headers.get("Range", "")
		if header.startswith("bytes="):
			spec = header[6:].split(",")[0].strip()
			try:
				if spec.startswith("-"):
					length = int(spec[1:])
					if length > 0:
						start = max(0, size - length)
						status = 206
				elif "-" in spec:
					left, right = spec.split("-", 1)
					start = int(left) if left else 0
					end = int(right) if right else size - 1
					end = min(end, size - 1)
					if 0 <= start <= end:
						status = 206
			except ValueError:
				start, end, status = 0, size - 1, 200
			if status == 206 and (start > end or start < 0):
				start, end, status = 0, size - 1, 200
		length = end - start + 1
		self.send_response(status)
		self.send_header("Content-Type", content_type)
		self.send_header("Accept-Ranges", "bytes")
		self.send_header("Content-Length", str(length))
		if status == 206:
			self.send_header("Content-Range", "bytes %d-%d/%d" % (start, end, size))
		self.send_header("Cache-Control", "no-store, max-age=0")
		self.send_header("X-Content-Type-Options", "nosniff")
		self.end_headers()
		with path.open("rb") as stream:
			stream.seek(start)
			remaining = length
			while remaining > 0:
				chunk = stream.read(min(65536, remaining))
				if not chunk:
					break
				self.wfile.write(chunk)
				remaining -= len(chunk)

	def _html(self, status: int, document: str) -> None:
		self._send(status, document.encode("utf-8"), "text/html; charset=utf-8", True)

	def _json(self, status: int, document) -> None:
		raw = json.dumps(document, ensure_ascii=False, separators=(",", ":")).encode("utf-8")
		self._send(status, raw, "application/json; charset=utf-8", True)

	def _error(self, status: int, message: str) -> None:
		report = self.server.report
		body = ('<div class="card"><h2>%d</h2><p class="hint">%s</p>'
		        '<p class="hint"><a href="/">back to the report</a></p></div>'
		        % (status, shell.escape(message)))
		self._html(status, shell.render(view="growth", title="unfplap / report", body=body,
		                                prefix="/", repo_line=""))

	def _static(self, directory: Path, name: str, allowed: set[str]) -> None:
		if name not in allowed:
			self._error(404, "not found")
			return
		target = directory / name
		if not target.is_file():
			self._error(404, "asset missing")
			return
		content_type = mimetypes.guess_type(str(target))[0] or "application/octet-stream"
		if content_type.startswith("text/") or content_type in ("application/javascript",
		                                                       "text/javascript"):
			content_type += "; charset=utf-8"
		self._send(200, target.read_bytes(), content_type)

	def do_GET(self) -> None:
		parsed = urllib.parse.urlsplit(self.path)
		path = parsed.path
		query = urllib.parse.parse_qs(parsed.query)
		report = self.server.report
		prefix = self.server.prefix
		try:
			if path in ("/", "/map", "/map/", "/map/index.html"):
				self._html(200, report.map_page(prefix))
				return
			if path in ("/growth", "/growth/"):
				self._html(200, report.growth_page(prefix))
				return
			if path == "/api/growth":
				report.tracker.refresh()
				self._json(200, growth.payload(report.tracker, prefix))
				return
			if path in ("/perf", "/perf/"):
				self._html(200, report.perf_page("", prefix))
				return
			if path.startswith("/perf/run/"):
				rest = path[len("/perf/run/"):]
				parts = rest.split("/", 1)
				if len(parts) != 2:
					self._error(404, "not found")
				else:
					self._run_file(parts[0], parts[1])
				return
			if path.startswith("/perf/media/"):
				self._media(report.perf_dir / "media", path[len("/perf/media/"):])
				return
			if path.startswith("/perf/"):
				self._html(200, report.perf_page(path[len("/perf/"):], prefix))
				return
			if path == "/api/runs":
				self._json(200, {"runs": report.run_list(prefix=prefix)})
				return
			if path == "/api/graph":
				scope = (query.get("scope") or ["shipped"])[0]
				if scope not in ("shipped", "all"):
					self._error(400, "scope must be shipped or all")
					return
				refresh = (query.get("refresh") or ["0"])[0] in ("1", "true", "yes")
				self._json(200, report.graph(scope, refresh))
				return
			if path == "/api/doc":
				self._doc((query.get("path") or [""])[0])
				return
			if path == "/favicon.ico":
				self._send(204, b"", "image/x-icon")
				return
			if path.startswith("/web/"):
				self._static(WEB, path[len("/web/"):], STATIC_ASSETS)
				return
			if path.startswith("/map/"):
				self._static(MAP, path[len("/map/"):], MAP_ASSETS)
				return
			self._error(404, "not found")
		except (BrokenPipeError, ConnectionResetError):
			return
		except Exception as error:  # noqa: BLE001 - a bad file must not kill the server
			self._error(500, "%s: %s" % (type(error).__name__, error))

	def _run_file(self, stem: str, name: str) -> None:
		stem = urllib.parse.unquote(stem)
		name = urllib.parse.unquote(name)
		allowed = {
			"run.mp4": "video/mp4",
			"run.log": "text/plain; charset=utf-8",
			"report.html": "text/html; charset=utf-8",
			"summary.md": "text/markdown; charset=utf-8",
			"run.json": "application/json",
		}
		if (not stem or "/" in stem or ".." in stem or name not in allowed):
			self._error(404, "not found")
			return
		target = self.server.report.perf_dir / "runs" / stem / name
		if not target.is_file():
			self._error(404, "run file missing")
			return
		if name.endswith(".mp4"):
			self._file(target, allowed[name])
		else:
			self._send(200, target.read_bytes(), allowed[name])

	def _media(self, directory: Path, name: str) -> None:
		if not name or "/" in name or "\\" in name or name.startswith(".") \
				or not name.endswith((".mp4", ".webm")):
			self._error(404, "not found")
			return
		target = directory / name
		if not target.is_file():
			self._error(404, "media missing")
			return
		content_type = "video/mp4" if name.endswith(".mp4") else "video/webm"
		self._file(target, content_type)

	def _doc(self, raw: str) -> None:
		if not raw.startswith("docs/") or not raw.endswith(".md") or ".." in raw:
			self._error(400, "only docs/*.md is served")
			return
		root = self.server.report.root
		target = (root / raw).resolve()
		docs = (root / "docs").resolve()
		if docs not in target.parents or not target.is_file():
			self._error(404, "doc missing")
			return
		self._send(200, target.read_bytes(), "text/plain; charset=utf-8")


class Server(ThreadingHTTPServer):
	daemon_threads = True
	allow_reuse_address = True

	def __init__(self, address, report: Report, prefix: str = "/"):
		super().__init__(address, Handler)
		self.report = report
		self.prefix = prefix

	def handle_error(self, request, client_address):
		if isinstance(__import__("sys").exc_info()[1], (ConnectionResetError, BrokenPipeError)):
			return
		super().handle_error(request, client_address)


def start(report: Report, port: int = 0, host: str = "0.0.0.0",
          prefix: str = "/") -> Server:
	server = Server((host, port), report, prefix)
	threading.Thread(target=server.serve_forever, name="report-server", daemon=True).start()
	return server


def url_for(server: Server, host: str | None = None) -> str:
	bound = str(server.server_address[0])
	if host is None:
		host = bound if bound not in ("0.0.0.0", "::") else "127.0.0.1"
	return "http://%s:%d/" % (host, server.server_address[1])

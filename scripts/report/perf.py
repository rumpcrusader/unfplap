"""Perf-lab runs as tables and charts: the reading half of `lab-perf.sh`.

One raw run JSON becomes a scenario view (per-frame series, profiler windows, chunk tree, spikes)
and a baseline diff against an earlier run. The same view feeds the standalone page the lab writes
into `dist/perf/`, the Markdown summary and the `/perf` page of the report server.

Usage:
    scripts/report/perf.py RUN.json [--out-dir dist/perf] [--baseline auto|FILE]
        [--log FILE] [--video FILE] [--title TEXT]
    scripts/perf_report.py RUN.json ...      (the historical entry point, still supported)

The report is built on demand from a lab run, not by the test gate or CI, and it is not a gate: it
never exits nonzero for a regression.
"""
from __future__ import annotations

import argparse
import json
import math
import re
import shutil
from pathlib import Path
from statistics import mean

SCHEMA = 1
OTHER_SHARE = 0.05
## The soft per-frame target. It marks the report and never fails a run.
DEFAULT_TARGET_MOD_MS = 1.0
COLORS = [
    "#ff6b81", "#ffd166", "#7ee08a", "#70a1ff", "#c792ea", "#ffa8c7",
    "#4dd0e1", "#f6a35c", "#9ccc65", "#ba68c8", "#64b5f6", "#e57373",
    "#81c784", "#fff176", "#4fc3f7", "#a1887f", "#f06292", "#aed581",
]


def load(path: Path) -> dict:
    data = json.loads(path.read_text(encoding="utf-8"))
    if int(data.get("schema", 0)) != SCHEMA:
        raise SystemExit("%s: unsupported schema %s" % (path, data.get("schema")))
    return data


## The engine's own fallback warning: the requested mode was not available, so the frame rate is
## capped by the display even though the request and the display server still say disabled.
VSYNC_FALLBACK = "requested V-Sync mode Disabled is not available"


def vsync_label(run: dict) -> str:
    effective = str(run.get("vsync", "?"))
    requested = str(run.get("vsync_requested", ""))
    return "%s → %s" % (requested, effective) if requested and requested != effective else effective


def refresh_label(run: dict) -> str:
    hz = run.get("refresh_hz")
    if isinstance(hz, (int, float)) and hz > 0:
        return " · %.0f Hz" % hz
    return ""


def os_label(run: dict) -> str:
    name = str(run.get("os", "")) or str(run.get("display", ""))
    version = str(run.get("os_version", ""))
    alias = str(run.get("os_alias", ""))
    session = str(run.get("os_session", ""))
    text = name
    if version and version not in text:
        text += " " + version
    if alias and alias != version and alias not in text:
        text += " (%s)" % alias
    if session:
        text += " · " + session
    return text


def apply_log_notes(run: dict, log_path: Path | None) -> None:
    """Normalize a run with facts only its log carries."""
    if log_path is None or not log_path.is_file():
        return
    try:
        text = log_path.read_text(encoding="utf-8", errors="replace")
    except OSError:
        return
    if VSYNC_FALLBACK not in text:
        return
    header = run.setdefault("run", {})
    header["vsync_requested"] = header.get("vsync_requested", "disabled")
    header["vsync"] = "enabled (fallback)"
    header["vsync_fallback"] = True


def numbers(values: list) -> list[float]:
    out: list[float] = []
    for value in values:
        try:
            number = float(value)
        except (TypeError, ValueError):
            continue
        if math.isfinite(number) and number >= 0.0:
            out.append(number)
    return out


def percentile(values: list[float], part: float) -> float:
    if not values:
        return 0.0
    ordered = sorted(values)
    index = int(round((len(ordered) - 1) * part))
    return ordered[max(0, min(index, len(ordered) - 1))]


def distribution(values: list) -> dict:
    clean = numbers(values)
    if not clean:
        return {"count": 0, "mean": 0.0, "p50": 0.0, "p95": 0.0, "p99": 0.0, "max": 0.0}
    return {
        "count": len(clean),
        "mean": mean(clean),
        "p50": percentile(clean, 0.50),
        "p95": percentile(clean, 0.95),
        "p99": percentile(clean, 0.99),
        "max": max(clean),
    }


def frame_value(scenario: dict, key: str) -> list:
    return [frame.get(key, 0.0) for frame in scenario.get("frames", [])]


def row_parents(rows: list) -> list[str]:
    """The parent key of every row, from the depth-first tree order the profiler prints."""
    parents: list[str] = []
    stack: list[tuple[int, str]] = []
    for row in rows:
        depth = int(row.get("depth", 0))
        key = str(row.get("key", ""))
        while stack and stack[-1][0] >= depth:
            stack.pop()
        parents.append(stack[-1][1] if stack else "")
        stack.append((depth, key))
    return parents


def aggregate_chunks(scenario: dict) -> dict:
    duration = 0.0
    frames = scenario.get("frames", [])
    if frames:
        duration = float(frames[-1].get("t", 0.0))
    windows = scenario.get("windows", [])
    total_frames = 0
    for window in windows:
        total_frames += int(window.get("frames", 0))
    if total_frames <= 0:
        total_frames = len(frames)
    chunks: dict[str, dict] = {}
    for window in windows:
        rows = window.get("rows", [])
        parents = row_parents(rows)
        for index, row in enumerate(rows):
            key = str(row.get("key", ""))
            parent = parents[index]
            ident = key if not bool(row.get("self", False)) else (parent + " · self")
            row_out = chunks.setdefault(ident, {
                "ident": ident,
                "key": key,
                "parent": parent,
                "self": bool(row.get("self", False)),
                "depth": int(row.get("depth", 0)),
                "prefix": str(row.get("prefix", "")),
                "total_ms": 0.0,
                "calls": 0,
                "peak_ms": 0.0,
            })
            row_out["total_ms"] += float(row.get("total", 0.0))
            row_out["calls"] += int(row.get("calls", 0))
            row_out["peak_ms"] = max(row_out["peak_ms"], float(row.get("max", 0.0)))
    mod_total = 0.0
    for row in chunks.values():
        if int(row["depth"]) == 0:
            mod_total += float(row["total_ms"])
    seconds = duration if duration > 0.0 else float(len(windows))
    for row in chunks.values():
        row["ms_per_s"] = float(row["total_ms"]) / seconds if seconds > 0.0 else 0.0
        row["ms_per_frame"] = float(row["total_ms"]) / float(total_frames) if total_frames else 0.0
        row["calls_per_frame"] = float(row["calls"]) / float(total_frames) if total_frames else 0.0
        row["share"] = (float(row["total_ms"]) / mod_total * 100.0) if mod_total > 0.0 else 0.0
    return {
        "rows": list(chunks.values()),
        "mod_total_ms": mod_total,
        "frames": total_frames,
        "seconds": seconds,
    }


## The profiler now prints one row per callback root. Older runs carried direct children plus a
## self residual, so this still walks the parent chain when present; a key with no own row falls
## back to its base name and then to itself.
def root_ident(key: str, rows: dict[str, dict]) -> str:
    if key == "other":
        return key
    row = rows.get(key)
    if row is None and key.endswith(" · self"):
        row = rows.get(key[:-7])
    if row is None:
        return key
    seen = {row["ident"]}
    while row.get("parent"):
        parent = rows.get(row["parent"])
        if parent is None or parent["ident"] in seen:
            break
        row = parent
        seen.add(row["ident"])
    return str(row["ident"])


def root_rollup(frames: list[dict], keys: list[str], chunks: list[dict]) -> dict:
    rows = {str(row["ident"]): row for row in chunks}
    members: dict[str, list[int]] = {}
    for index, key in enumerate(keys):
        members.setdefault(root_ident(key, rows), []).append(index)
    values: dict[str, list[float]] = {}
    for key, indexes in members.items():
        series = []
        for frame in frames:
            frame_roots = frame.get("root_ms", [])
            series.append(sum(float(frame_roots[index]) for index in indexes
                              if index < len(frame_roots)))
        values[key] = series
    # The stack follows the order the roots first opened; `other` is appended last by
    # `reduce_roots`, so it stays last without a sort.
    order = list(members)
    group = {key: index for index, key in enumerate(order)}
    return {
        "keys": order,
        "of": [group[root_ident(key, rows)] for key in keys],
        "mean": [mean(values[key]) if values[key] else 0.0 for key in order],
        "p95": [percentile(values[key], 0.95) for key in order],
        "max": [max(values[key]) if values[key] else 0.0 for key in order],
    }


def root_summary(frames: list[dict], keys: list[str]) -> list[dict]:
    rows: list[dict] = []
    for index, key in enumerate(keys):
        values = [float(frame.get("root_ms", [])[index]) for frame in frames
                  if index < len(frame.get("root_ms", []))]
        clean = numbers(values)
        if not clean:
            continue
        rows.append({
            "key": key,
            "mean": mean(clean),
            "p95": percentile(clean, 0.95),
            "max": max(clean),
            "color": COLORS[index % len(COLORS)],
        })
    return rows


def reduce_roots(scenario: dict, other_share: float = OTHER_SHARE) -> tuple[list[dict], list[str]]:
    """Keep every root that matters and fold only the cheapest tail into one row: the stack stays
    a partition of the frame without hiding real work behind a top-N cut."""
    raw_keys = list(scenario.get("root_keys", []))
    raw_frames = scenario.get("frames", [])
    means = []
    maxes = []
    for index in range(len(raw_keys)):
        values = [float(frame.get("root_ms", [])[index]) for frame in raw_frames
                  if index < len(frame.get("root_ms", []))]
        means.append(mean(values) if values else 0.0)
        maxes.append(max(values) if values else 0.0)
    # Rank only decides which cheap tail folds into `other`; the output keeps the root order.
    order = sorted(range(len(raw_keys)), key=lambda index: means[index] + maxes[index] * 0.25,
                   reverse=True)
    total = sum(value for value in means if value > 0.0)
    folded: set[int] = set()
    folded_mean = 0.0
    for index in reversed(order):
        if means[index] <= 0.0:
            continue
        if folded_mean + means[index] > total * other_share:
            break
        folded.add(index)
        folded_mean += means[index]
    keep = [index for index in range(len(raw_keys))
            if means[index] > 0.0 and index not in folded]
    other = [index for index in order if index in folded]
    keys = [raw_keys[index] for index in keep]
    if other:
        keys.append("other")
    frames = []
    for frame in raw_frames:
        values = frame.get("root_ms", [])
        row = dict(frame)
        kept = [float(values[index]) if index < len(values) else 0.0 for index in keep]
        if other:
            kept.append(sum(float(values[index]) for index in other if index < len(values)))
        row["root_ms"] = kept
        frames.append(row)
    return frames, keys


def act_of(scenario: dict) -> str:
    """The act a scenario belongs to: the lab's explicit tag, or the label prefix for old runs."""
    explicit = scenario.get("act")
    if isinstance(explicit, str) and explicit:
        return explicit
    label = str(scenario.get("label", ""))
    parts = label.split(" · ")
    if parts and parts[0] == "World":
        return "world"
    if len(parts) >= 2:
        return " · ".join(parts[:2])
    return label


def scenario_view(scenario: dict, *, other_share: float = OTHER_SHARE) -> dict:
    frames, root_keys = reduce_roots(scenario, other_share)
    wall = distribution(frame_value(scenario, "wall"))
    mod = distribution(frame_value(scenario, "mod"))
    roots = root_summary(frames, root_keys)
    windows = []
    for window in scenario.get("windows", []):
        windows.append({
            "at": float(window.get("at", 0.0)),
            "frames": int(window.get("frames", 0)),
            "roots": {str(key): float(value) for key, value in window.get("roots", {}).items()},
        })
    chunks = aggregate_chunks(scenario)
    spikes = []
    for index, frame in enumerate(frames):
        spikes.append({
            "index": index,
            "t": float(frame.get("t", 0.0)),
            "wall": float(frame.get("wall", 0.0)),
            "process": float(frame.get("process", 0.0)),
            "physics": float(frame.get("physics", 0.0)),
            "mod": float(frame.get("mod", 0.0)),
            "roots": list(frame.get("root_ms", [])),
        })
    spikes.sort(key=lambda item: item["wall"], reverse=True)
    spikes = spikes[:14]
    root_total = sum(row["mean"] for row in roots)
    return {
        "id": str(scenario.get("id", "")),
        "label": str(scenario.get("label", "")),
        "act": act_of(scenario),
        "profiled": bool(scenario.get("profiled", True)),
        "ok": bool(scenario.get("ok", True)),
        "note": str(scenario.get("note", "")),
        "state_start": str(scenario.get("state_start", "")),
        "state_end": str(scenario.get("state_end", "")),
        "root_keys": [row["key"] for row in roots],
        "root_colors": [row["color"] for row in roots],
        "root_mean": [row["mean"] for row in roots],
        "root_p95": [row["p95"] for row in roots],
        "root_max": [row["max"] for row in roots],
        "root_rollup": root_rollup(frames, root_keys, chunks["rows"]),
        "frames": frames,
        "root_ms": [frame.get("root_ms", []) for frame in frames],
        "windows": windows,
        "chunks": chunks["rows"],
        "chunk_seconds": chunks["seconds"],
        "chunk_frames": chunks["frames"],
        "mod_total_ms": chunks["mod_total_ms"],
        "stats": {
            "frames": len(frames),
            "seconds": float(frames[-1].get("t", 0.0)) if frames else 0.0,
            "wall": wall,
            "process": distribution(frame_value(scenario, "process")),
            "physics": distribution(frame_value(scenario, "physics")),
            "render_cpu": distribution(frame_value(scenario, "render_cpu")),
            "render_gpu": distribution(frame_value(scenario, "render_gpu")),
            "mod": mod,
            "fps": 1000.0 / wall["mean"] if wall["mean"] > 0.0 else 0.0,
            "mod_share": (mod["mean"] / wall["mean"] * 100.0) if wall["mean"] > 0.0 else 0.0,
            "root_total": root_total,
            "draws": distribution(frame_value(scenario, "draws")),
            "prims": distribution(frame_value(scenario, "prims")),
            "nodes": distribution(frame_value(scenario, "nodes")),
            "objects": distribution(frame_value(scenario, "objects")),
            "vram_mb": distribution(frame_value(scenario, "vram_mb")),
            "pairs": distribution(frame_value(scenario, "pairs")),
        },
        "spikes": spikes,
    }


## The fixed scoreboard for the whole run: every act scenario, start through finish. World
## captures are excluded because they mix profiler-off and profiler-on frames; the act blocks are
## the only comparable total.
def act_total(scenarios: list[dict], target_mod: float) -> dict | None:
    frames = [frame for scenario in scenarios if scenario.get("act") != "world"
              for frame in scenario.get("frames", [])]
    if not frames:
        return None
    wall = distribution([frame.get("wall", 0.0) for frame in frames])
    mod = distribution([frame.get("mod", 0.0) for frame in frames])
    total_wall = sum(float(frame.get("wall", 0.0)) for frame in frames)
    total_mod = sum(float(frame.get("mod", 0.0)) for frame in frames)
    value = float(mod["mean"])
    return {
        "label": "All acts",
        "profiled": True,
        "stats": {
            "frames": len(frames),
            "wall": wall,
            "mod": mod,
            "fps": 1000.0 / wall["mean"] if wall["mean"] > 0.0 else 0.0,
            "mod_share": total_mod / total_wall * 100.0 if total_wall > 0.0 else 0.0,
        },
        "within_target": value <= target_mod,
        "target_delta": ((value - target_mod) / target_mod * 100.0
                         if target_mod > 0.0 else 0.0),
    }


def chunk_sources() -> dict[str, str]:
    """`PERF.begin("key")` -> the shipped file that opens it (first occurrence wins)."""
    here = Path(__file__).resolve().parent.parent
    root = here.parent
    skip = {"tests", "tools", "dist", "assets", "sources", ".git", ".godot"}
    sources: dict[str, str] = {}
    for path in sorted(root.rglob("*.gd")):
        rel = path.relative_to(root)
        if skip & set(rel.parts):
            continue
        try:
            text = path.read_text(encoding="utf-8")
        except OSError:
            continue
        marker = 'PERF.begin("'
        for line in text.splitlines():
            at = line.find(marker)
            if at < 0:
                continue
            rest = line[at + len(marker):]
            end = rest.find('"')
            if end > 0:
                sources.setdefault(rest[:end], rel.as_posix())
    return sources


def source_chunks() -> list[str]:
    """Every `PERF.begin("…")` key in the shipped script tree."""
    return sorted(chunk_sources())


def coverage(scenarios: list[dict]) -> dict:
    seen: dict[str, int] = {}
    for scenario in scenarios:
        for window in scenario.get("windows", []):
            for row in window.get("rows", []):
                key = str(row.get("key", ""))
                if not bool(row.get("self", False)):
                    seen[key] = seen.get(key, 0) + 1
    expected = source_chunks()
    missing = [key for key in expected if key not in seen]
    return {
        "expected": len(expected),
        "seen": len(seen),
        "missing": missing,
        "seen_keys": sorted(seen.keys()),
    }


def baseline_view(run: dict) -> dict:
    return {
        "when": str(run.get("run", {}).get("when", "")),
        "scenarios": {str(item.get("id", "")): scenario_view(item)["stats"]
                      for item in run.get("scenarios", [])},
        "chunks": {str(item.get("id", "")): {row["ident"]: row
                   for row in aggregate_chunks(item)["rows"]}
                   for item in run.get("scenarios", [])},
    }


def compare(run: dict, base: dict) -> dict:
    current = {str(item.get("id", "")): scenario_view(item)["stats"]
               for item in run.get("scenarios", [])}
    rows = []
    for ident, stats in current.items():
        old = base["scenarios"].get(ident)
        if not old:
            continue
        row = {"id": ident, "p50": stats["wall"]["p50"], "p95": stats["wall"]["p95"],
               "mod": stats["mod"]["mean"], "old_p50": old["wall"]["p50"],
               "old_p95": old["wall"]["p95"], "old_mod": old["mod"]["mean"]}
        row["p95_delta"] = _delta(row["p95"], row["old_p95"])
        row["mod_delta"] = _delta(row["mod"], row["old_mod"])
        rows.append(row)
    chunks = []
    for item in run.get("scenarios", []):
        ident = str(item.get("id", ""))
        old_chunks = base["chunks"].get(ident, {})
        for row in aggregate_chunks(item)["rows"]:
            old = old_chunks.get(row["ident"])
            if not old:
                continue
            entry = {"scenario": ident, "key": row["ident"], "ms_per_s": row["ms_per_s"],
                     "old_ms_per_s": float(old.get("ms_per_s", 0.0))}
            entry["delta"] = _delta(entry["ms_per_s"], entry["old_ms_per_s"])
            chunks.append(entry)
    chunks.sort(key=lambda item: abs(item["ms_per_s"] - item["old_ms_per_s"]), reverse=True)
    return {"scenarios": rows, "chunks": chunks[:20]}


def _delta(value: float, old: float) -> float:
    if old <= 0.0:
        return 0.0 if value <= 0.0 else 100.0
    return (value - old) / old * 100.0


def write_markdown(view: dict, path: Path) -> None:
    run = view["run"]
    lines = ["# unfplap perf", ""]
    lines.append("`%s` · Godot %s · %s · %s · %s · mod %s · game %s" % (
        run.get("when", ""), run.get("engine", {}).get("string", ""),
        run.get("gpu", ""), os_label(run), run.get("display", ""), run.get("mod_version", ""),
        run.get("game_version", "")))
    lines.append("")
    lines.append("%d live (%d test) · window %s · disabled in lab: %s" % (
        int(run.get("population", 0)),
        int(run.get("test_population", run.get("population", 0))),
        " × ".join(str(v) for v in run.get("window", [])) or "?",
        ", ".join(str(v) for v in run.get("disabled", [])) or "nothing"))
    lines.append("V-Sync %s · max fps %s%s" % (
        vsync_label(run), run.get("max_fps", "?"), refresh_label(run)))
    target = float(view.get("targets", {}).get("mod_ms_per_frame", DEFAULT_TARGET_MOD_MS))
    lines.append("")
    lines.append("Soft target: mod mean ≤ %.2f ms/frame. It is a marker, not a gate." % target)
    act = view.get("act_total")
    if act:
        stats = act["stats"]
        lines.append("All acts: %d frames · mean wall %.2f ms · p95 %.2f ms · mod %.3f ms/f "
                     "(%.1f%%)." % (stats["frames"], stats["wall"]["mean"], stats["wall"]["p95"],
                                    stats["mod"]["mean"], stats["mod_share"]))
    lines.append("")
    lines.append("| scenario | frames | wall p50 | p95 | p99 | max | fps | mod ms/f | share | target | top root |")
    lines.append("|---|---:|---:|---:|---:|---:|---:|---:|---:|---|---|")
    for scenario in view["scenarios"]:
        stats = scenario["stats"]
        top = "-"
        best = -1.0
        for index, key in enumerate(scenario["root_keys"]):
            if key == "other":
                continue
            value = float(scenario["root_mean"][index])
            if value > best:
                best = value
                top = key
        lines.append("| %s | %d | %.2f | %.2f | %.2f | %.2f | %.0f | %.3f | %.1f%% | %s | %s |" % (
            scenario["label"], stats["frames"], stats["wall"]["p50"], stats["wall"]["p95"],
            stats["wall"]["p99"], stats["wall"]["max"], stats["fps"],
            stats["mod"]["mean"], stats["mod_share"],
            "n/a" if scenario.get("within_target") is None
            else ("within" if scenario["within_target"] else "over"), top))
    lines.append("")
    for scenario in view["scenarios"]:
        lines.append("## %s" % scenario["label"])
        if scenario["note"]:
            lines.append("%s · %s → %s" % (scenario["note"], scenario["state_start"],
                                           scenario["state_end"]))
        lines.append("")
        lines.append("| chunk | ms/s | ms/frame | peak | calls/f | share |")
        lines.append("|---|---:|---:|---:|---:|---:|")
        for row in scenario["chunks"][:12]:
            name = row.get("ident", row["prefix"] + row["key"])
            lines.append("| %s | %.3f | %.3f | %.2f | %.2f | %.1f%% |" % (
                name, row["ms_per_s"], row["ms_per_frame"], row["peak_ms"],
                row["calls_per_frame"], row["share"]))
        lines.append("")
    lines.append("## Coverage")
    lines.append("%d of %d profiler keys seen; missing: %s" % (
        view["coverage"]["seen"], view["coverage"]["expected"],
        ", ".join(view["coverage"]["missing"]) or "none"))
    lines.append("")
    if view["baseline"]:
        lines.append("## Baseline · %s" % view["baseline"]["when"])
        lines.append("")
        lines.append("| scenario | p50 | old | p95 | old | mod ms/f | old |")
        lines.append("|---|---:|---:|---:|---:|---:|---:|")
        for row in view["baseline"]["scenarios"]:
            lines.append("| %s | %.2f | %.2f | %.2f | %.2f | %.3f | %.3f |" % (
                row["id"], row["p50"], row["old_p50"], row["p95"], row["old_p95"],
                row["mod"], row["old_mod"]))
        lines.append("")
        if view["baseline"].get("chunks"):
            lines.append("| scenario | chunk | ms/s | old | delta |")
            lines.append("|---|---|---:|---:|---:|")
            for row in view["baseline"]["chunks"][:12]:
                lines.append("| %s | %s | %.3f | %.3f | %+.1f%% |" % (
                    row.get("scenario", ""), row["key"], row["ms_per_s"],
                    row["old_ms_per_s"], row["delta"]))
            lines.append("")
    if view["errors"]:
        lines.append("## Errors")
        for error in view["errors"]:
            lines.append("- %s" % error)
    path.write_text("\n".join(lines) + "\n", encoding="utf-8")


def write_html(view: dict, path: Path) -> None:
    data = json.dumps(view, separators=(",", ":")).replace("</", "<\\/")
    template = HTML_TEMPLATE.replace("__DATA__", data)
    path.write_text(template, encoding="utf-8")


CSS = r"""
:root{--bg:#12101a}
section{margin-top:18px}
.page-perf .cards{display:grid;grid-template-columns:repeat(auto-fit,minmax(140px,1fr));gap:10px}
.page-perf .card{background:var(--panel);border:1px solid var(--line);border-radius:10px;padding:14px}
.page-perf .metric{font-size:20px;font-weight:650;white-space:nowrap}
.page-perf .metric .sub{font-size:12px;color:var(--muted);font-weight:400}
.page-perf .label{color:var(--muted);font-size:12px;text-transform:uppercase;letter-spacing:.06em}
.page-perf .good{color:var(--up,#7ee08a)}
.page-perf .warn{color:var(--warn,#ffd166)}
.page-perf .bad{color:var(--down,#ff6b81)}
.page-perf .sub{color:var(--muted)}
.page-perf .specs{display:grid;grid-template-columns:1fr 1fr;gap:22px;margin:0 0 18px}
.page-perf .spec-col h3{margin:0 0 6px;font-size:11px;color:var(--faint);text-transform:uppercase;letter-spacing:.08em}
.page-perf .spec-row{display:grid;grid-template-columns:112px 1fr;gap:10px;padding:2px 0;font-size:12.5px;line-height:1.45}
.page-perf .spec-k{color:var(--muted);font-size:11px;text-transform:uppercase;letter-spacing:.05em}
.page-perf .spec-v{font-family:var(--mono);word-break:break-word}
.page-perf table{width:100%;border-collapse:collapse;font-size:13px}
.page-perf th,.page-perf td{padding:6px 8px;border-bottom:1px solid var(--line);text-align:right;white-space:nowrap}
.page-perf th:first-child,.page-perf td:first-child{text-align:left}
.page-perf th{color:var(--muted);font-weight:600;position:sticky;top:0;background:var(--panel)}
.page-perf tr.click{cursor:pointer}
.page-perf tr.click:hover{background:#241d36}
.page-perf tr.sel{background:#2c2344}
.page-perf canvas{width:100%;height:auto;display:block;background:#100e17;border:1px solid var(--line);border-radius:8px}
.legend{display:block;margin:10px 0 0;font-size:12px;color:var(--muted);line-height:1.9}
.legend span{cursor:pointer;border:0;background:none;padding:0;border-radius:0}
.legend span + span::before{content:' · ';color:var(--line2)}
.legend.static span{cursor:default}
.legend span.off{opacity:.35;text-decoration:line-through}
.page-perf .section-head{display:flex;align-items:center;justify-content:space-between;gap:12px;flex-wrap:wrap}
.page-perf .section-head h2{margin:0}
.page-perf .seg{display:inline-flex;border:1px solid var(--line);border-radius:8px;overflow:hidden}
.page-perf .seg button{border:0;background:var(--panel);color:var(--muted);font:inherit;font-size:12px;padding:5px 11px;cursor:pointer}
.page-perf .seg button + button{border-left:1px solid var(--line)}
.page-perf .seg button:hover{color:var(--text)}
.page-perf .seg button.on{background:#33253d;color:var(--text)}
.page-perf .grid{display:grid;grid-template-columns:1fr 1fr;gap:14px}
@media(max-width:1000px){.page-perf .grid{grid-template-columns:1fr}}
@media(max-width:820px){.page-perf #baseline{overflow-x:auto}
.page-perf .specs{grid-template-columns:1fr;gap:16px}
.chart-scroll,.perf-scroll{overflow-x:auto}
.chart-scroll canvas{min-width:760px}}
.page-perf .bar{height:7px;background:#2a233c;border-radius:4px;overflow:hidden}
.page-perf .bar>i{display:block;height:100%;background:var(--accent)}
.page-perf .runs{display:flex;gap:6px;flex-wrap:wrap;margin:0 0 18px}
.page-perf .runs a{color:var(--muted);text-decoration:none;border:1px solid var(--line);
  border-radius:7px;padding:4px 9px;font-size:12px}
.page-perf .runs a:hover{color:var(--text)}
.page-perf .runs a.on{color:var(--text);border-color:var(--accent);background:#33253d}
.page-perf video{width:100%;height:auto;display:block;border-radius:8px;background:#0b0d12}
.page-perf video[hidden]{display:none}
"""

BODY = r"""
<div class="page-perf">
<div class="runs" id="runs"></div>

<section class="specs" id="specs"></section>

<h2 id="cardsTitle">All acts · total</h2>
<section class="cards" id="cards"></section>

<section id="videoSection" hidden><h2>Run window</h2><div class="card">
<video id="runVideo" controls preload="none" playsinline></video>
<p class="hint"><a id="runLog" target="_blank" rel="noopener">Open run log</a></p></div></section>

<section><h2>Scenarios</h2><div class="card">
<div class="perf-scroll"><table><thead><tr><th>scenario</th><th>frames</th><th>fps</th><th>p50 ms</th><th>p95 ms</th><th>p99 ms</th><th>max ms</th><th>mod ms/f</th><th>share</th><th>state</th></tr></thead><tbody id="summary"></tbody></table></div>
</div></section>

<section><div class="section-head"><h2 id="title">Selected scenario</h2>
<div class="seg" id="metricMode" role="group" aria-label="metric grouping"><button type="button" data-mode="detail" class="on">as-is</button><button type="button" data-mode="root">by root</button></div></div><div class="card">
<div class="chart-scroll"><canvas id="frames" width="1400" height="430"></canvas></div>
<div class="legend static" id="lineLegend"><span style="color:#d7dce8">wall mean</span><span style="color:#e06c75">wall peak</span><span style="color:#79b8ff">process</span><span style="color:#61c878">physics</span><span style="color:#e0b060">mod peak</span><span style="color:#b58cff">target</span></div>
<div class="legend" id="legend"></div>
<div class="hint" id="frameHint">Hover for a bucket; the spike table below names exact frames.</div>
</div></section>
<section class="grid">
<div class="card"><h3>Profiler windows · mod roots</h3><div class="chart-scroll"><canvas id="windows" width="700" height="260"></canvas></div><div class="legend" id="windowLegend"></div><div class="hint">One bar per closed window, stacked by outer chunk in ms/s; this chart is always at root level. Click a chunk to hide it.</div></div>
<div class="card"><h3>Chunk tree</h3><div class="perf-scroll" style="max-height:300px;overflow:auto"><table><thead><tr><th>chunk</th><th>ms/s</th><th>ms/f</th><th>peak</th><th>calls/f</th><th>share</th></tr></thead><tbody id="chunks"></tbody></table></div></div>
</section>
<section class="grid">
<div class="card"><h3>Frame spikes</h3><div class="perf-scroll"><table><thead><tr><th>t s</th><th>wall</th><th>process</th><th>physics</th><th>mod</th><th>top root</th></tr></thead><tbody id="spikes"></tbody></table></div></div>
<div class="card"><h3>Root stack</h3><div class="perf-scroll"><table><thead><tr><th>root</th><th>mean ms/f</th><th>p95</th><th>max</th></tr></thead><tbody id="roots"></tbody></table></div></div>
</section>
<section><h2>Coverage</h2><div class="card"><div id="coverage"></div></div></section>
<section><h2>Baseline</h2><div class="card" id="baseline"></div></section>
<section><h2>Errors</h2><div class="card" id="errors"></div></section>
<section><h2>Method</h2><div class="card hint" id="method"></div></section>
</div>
"""

STANDALONE_CSS = r"""
:root{--bg:#12101a;--panel:#1a1624;--line:#2d2740;--text:#f4f1ff;--muted:#a79fbe;--accent:#ffa8c7;--up:#7ee08a;--down:#ff6b81;--warn:#ffd166;--faint:#8b84a0}
*{box-sizing:border-box}body{margin:0;background:var(--bg);color:var(--text);font:14px/1.45 ui-sans-serif,system-ui,-apple-system,"Segoe UI",sans-serif}
header{padding:22px 26px;border-bottom:1px solid var(--line);background:linear-gradient(180deg,#1d172a,#14111f)}
h1{margin:0 0 4px;font-size:24px;letter-spacing:.2px}h2{margin:28px 0 10px;font-size:18px}h3{margin:16px 0 8px;font-size:15px}
main{padding:18px 26px 60px;max-width:1500px;margin:0 auto}
"""


def script_text() -> str:
    return (Path(__file__).resolve().parent / "web" / "perf.js").read_text(encoding="utf-8")


def standalone_html(view: dict) -> str:
    """The self-contained page `lab-perf.sh` writes: no network, no external assets."""
    data = json.dumps(view, separators=(",", ":")).replace("</", "<\\/")
    return (
        '<!doctype html>\n<html lang="en">\n<head>\n<meta charset="utf-8">\n'
        '<meta name="viewport" content="width=device-width, initial-scale=1">\n'
        '<title>unfplap perf</title>\n<style>%s%s</style>\n</head>\n<body class="page-perf">\n'
        '<header><h1>unfplap perf</h1></header>\n<main>\n%s\n</main>\n'
        '<script type="application/json" id="report-data">%s</script>\n'
        '<script>%s</script>\n</body>\n</html>\n'
    ) % (STANDALONE_CSS, CSS, BODY, data, script_text())


def write_html(view: dict, path: Path) -> None:
    path.write_text(standalone_html(view), encoding="utf-8")


def text_summary(view: dict) -> str:
    run = view["run"]
    target = float(view.get("targets", {}).get("mod_ms_per_frame", DEFAULT_TARGET_MOD_MS))
    lines = ["unfplap perf · %s" % run.get("when", ""),
             "%s · %s · %s · game %s · mod %s · %d live (%d test) · window %s · disabled in lab: %s" % (
                 (run.get("engine", {}) or {}).get("string", ""), run.get("gpu", ""),
                 os_label(run), run.get("game_version", ""), run.get("mod_version", ""),
                 int(run.get("population", 0)),
                 int(run.get("test_population", run.get("population", 0))),
                 " × ".join(str(v) for v in run.get("window", [])) or "?",
                 ", ".join(str(v) for v in run.get("disabled", [])) or "nothing"),
             "V-Sync %s · max fps %s%s" % (
                 vsync_label(run), run.get("max_fps", "?"), refresh_label(run)),
             "soft target: mod mean <= %.2f ms/frame (not a gate)" % target]
    act = view.get("act_total")
    if act:
        stats = act["stats"]
        lines.append("all acts: %d frames · mean wall %.2f ms · p95 %.2f ms · mod %.3f ms/f "
                     "(%.1f%%)" % (stats["frames"], stats["wall"]["mean"],
                                    stats["wall"]["p95"], stats["mod"]["mean"],
                                    stats["mod_share"]))
    lines.append("%-28s %6s %8s %8s %8s %8s %7s %8s" % (
        "scenario", "frames", "p50 ms", "p95 ms", "p99 ms", "mod ms/f", "share", "target"))
    for scenario in view["scenarios"]:
        stats = scenario["stats"]
        target_state = ("n/a" if scenario.get("within_target") is None
                        else ("within" if scenario["within_target"] else "over"))
        lines.append("%-28s %6d %8.2f %8.2f %8.2f %8.3f %6.1f%% %8s" % (
            scenario["label"][:28], stats["frames"], stats["wall"]["p50"],
            stats["wall"]["p95"], stats["wall"]["p99"], stats["mod"]["mean"],
            stats["mod_share"], target_state))
    return "\n".join(lines)


def run_stem(path: Path) -> str:
    """A run's directory name: `runs/<stem>/run.json`, or a flat `runs/<stem>.json`."""
    return path.parent.name if path.name == "run.json" else path.stem


def run_label(path: Path) -> str:
    """The run's wall-clock label, from the lab's `live-YYYY-MM-DDTHH-MM-SS` stem."""
    stem = run_stem(path)
    match = re.search(r"(\d{4}-\d\d-\d\d)T(\d\d)-(\d\d)", stem)
    if match:
        return "%s %s:%s" % (match.group(1), match.group(2), match.group(3))
    return stem


def run_stamp(path: Path) -> str:
    """The run's own start timestamp from its stem, independent of when a report was rebuilt."""
    match = re.search(r"(\d{4}-\d\d-\d\d)T(\d\d)-(\d\d)-(\d\d)", run_stem(path))
    return match.group(0) if match else ""


def run_files(out_dir: Path) -> list[Path]:
    """Every run, newest start first; a rebuilt report must not reorder the list."""
    runs = out_dir / "runs"
    if not runs.is_dir():
        return []
    files = [path for path in runs.glob("*/run.json") if path.is_file()]
    files += [path for path in runs.glob("*.json") if path.is_file()]
    return sorted(files, key=lambda path: (run_stamp(path), path.stat().st_mtime),
                  reverse=True)


def run_entries(out_dir: Path, current: str, base: str) -> list[dict]:
    """The standalone page's run chips: index hrefs, or sibling hrefs from a run page."""
    entries = []
    for path in run_files(out_dir):
        if path.name != "run.json":
            continue
        stem = run_stem(path)
        href = "report.html" if base == "../" and stem == current else "%s%s/report.html" % (
            base, stem)
        entries.append({"stem": stem, "label": run_label(path), "href": href,
                        "active": stem == current})
    if current and not any(entry["stem"] == current for entry in entries):
        # The index is built before the run's own `run.json` lands in `runs/`; the current
        # report must still appear in its own chip row.
        href = "report.html" if base == "../" else "%s%s/report.html" % (base, current)
        entries.append({"stem": current, "label": run_label(Path(current)), "href": href,
                        "active": True})
        entries.sort(key=lambda entry: (entry["label"], entry["stem"]), reverse=True)
    return entries


def find_baseline(out_dir: Path, current: str, choice: str) -> Path | None:
    if not choice or choice == "none":
        return None
    if choice != "auto":
        path = Path(choice).expanduser()
        return path if path.is_file() else None
    candidates = [path for path in run_files(out_dir) if run_stem(path) != current]
    if not candidates:
        return None
    return candidates[0]



def build_view(run: dict, *, title: str = "unfplap perf",
               target_mod: float = DEFAULT_TARGET_MOD_MS,
               other_share: float = OTHER_SHARE,
               baseline_path: Path | None = None,
               map_href: str = "/map",
               runs: list[dict] | None = None) -> dict:
    """One run's view: scenarios, coverage, baseline diff and the map link data."""
    target_mod = max(0.0, float(target_mod))
    other_share = max(0.0, min(1.0, float(other_share)))
    scenarios = [scenario_view(item, other_share=other_share) for item in run.get("scenarios", [])]
    for scenario in scenarios:
        value = float(scenario["stats"]["mod"]["mean"])
        scenario["target_mod_ms"] = target_mod
        # A profiler-off capture has no mod series: it is not "within", it is not measured.
        scenario["within_target"] = (value <= target_mod
                                     if scenario.get("profiled", True) else None)
        scenario["target_delta"] = ((value - target_mod) / target_mod * 100.0
                                    if target_mod > 0.0 else 0.0)
    view = {
        "schema": SCHEMA,
        "title": title,
        "run": run.get("run", {}),
        "scenarios": scenarios,
        "coverage": coverage(run.get("scenarios", [])),
        "errors": run.get("errors", []),
        "palette": COLORS,
        "baseline": None,
        "act_total": act_total(scenarios, target_mod),
        "chunk_sources": chunk_sources(),
        "map_href": map_href,
        "runs": runs or [],
        "targets": {"mod_ms_per_frame": target_mod, "other_share": other_share},
        "method": {"root_note": "the outer callbacks"},
    }
    if baseline_path is not None:
        try:
            base = load(Path(baseline_path))
            diff = compare(run, baseline_view(base))
            view["baseline"] = {
                "when": str(base.get("run", {}).get("when", Path(baseline_path).stem)),
                "file": Path(baseline_path).name,
                "scenarios": diff["scenarios"],
                "chunks": diff["chunks"],
            }
        except (OSError, ValueError, KeyError) as error:
            view["baseline"] = {"when": "unreadable baseline: %s" % error, "scenarios": [],
                                "chunks": []}
    return view


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("run", type=Path)
    parser.add_argument("--out-dir", type=Path, default=Path("dist/perf"))
    parser.add_argument("--baseline", default="auto")
    parser.add_argument("--log", type=Path, default=None, help="the run log to copy beside the report")
    parser.add_argument("--video", type=Path, default=None, help="the run recording to move beside the report")
    parser.add_argument("--title", default="unfplap perf")
    parser.add_argument("--target-mod-ms", type=float, default=DEFAULT_TARGET_MOD_MS,
                        help="soft target for the mod's mean per-frame cost; never fails a run")
    parser.add_argument("--other-share", type=float, default=OTHER_SHARE,
                        help="fraction of the root stack folded into `other`; 0 disables")
    args = parser.parse_args()
    run_path = args.run.expanduser()
    if not run_path.is_file():
        raise SystemExit("no such run: %s" % run_path)
    run = load(run_path)
    out_dir = args.out_dir.expanduser()
    out_dir.mkdir(parents=True, exist_ok=True)
    runs = out_dir / "runs"
    runs.mkdir(parents=True, exist_ok=True)
    stem = run_stem(run_path)
    run_dir = runs / stem
    run_dir.mkdir(parents=True, exist_ok=True)
    video = args.video.expanduser() if args.video is not None else out_dir / "media" / (stem + ".mp4")
    if video.is_file():
        target_video = run_dir / "run.mp4"
        if video.resolve() != target_video.resolve():
            shutil.move(str(video), str(target_video))
        run.setdefault("run", {})["video"] = target_video.name
    if args.log is not None and args.log.expanduser().is_file():
        source = args.log.expanduser()
        target_log = run_dir / "run.log"
        if source.resolve() != target_log.resolve():
            shutil.copy2(source, target_log)
        run.setdefault("run", {})["log"] = "run.log"
    notes = run_dir / "run.log"
    if not notes.is_file() and args.log is not None:
        notes = args.log.expanduser()
    if not notes.is_file() and (run_path.parent / "run.log").is_file():
        notes = run_path.parent / "run.log"
    apply_log_notes(run, notes)
    baseline_path = find_baseline(out_dir, stem, args.baseline)
    view = build_view(run, title=args.title, target_mod=args.target_mod_ms,
                      other_share=max(0.0, min(1.0, args.other_share)),
                      baseline_path=baseline_path,
                      runs=run_entries(out_dir, stem, "runs/"))
    view["run_dir"] = stem
    view["media"] = "runs/%s/" % stem
    target = run_dir / "run.json"
    target.write_text(json.dumps(run, ensure_ascii=False), encoding="utf-8")
    html_path = out_dir / "index.html"
    write_html(view, html_path)
    own = dict(view)
    own["media"] = "./"
    own["runs"] = run_entries(out_dir, stem, "../")
    write_html(own, run_dir / "report.html")
    write_markdown(view, out_dir / "summary.md")
    write_markdown(own, run_dir / "summary.md")
    if (run_dir / "run.mp4").is_file():
        print("PERF_VIDEO %s" % (run_dir / "run.mp4").resolve())
    if (run_dir / "run.log").is_file():
        print("PERF_LOG %s" % (run_dir / "run.log").resolve())
    print(text_summary(view))
    print("PERF_REPORT_HTML %s" % (html_path.resolve()))
    print("PERF_REPORT_MD %s" % (out_dir / "summary.md").resolve())
    return 0


if __name__ == "__main__":
    raise SystemExit(main())

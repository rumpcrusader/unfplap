#!/usr/bin/env python3
"""Turn one unfplap perf-lab run into a readable HTML page, Markdown summary and baseline diff.

The lab writes the raw JSON under ``user://``. This tool is the reading half: it aggregates the
profiler's window rows into per-chunk costs, keeps the per-frame series for the charts, compares
against an earlier run and writes a self-contained page (no network, no external assets).

Usage:
    scripts/perf_report.py RUN.json [--out-dir dist/perf] [--baseline auto|FILE] [--title TEXT]

The report is built on demand from a lab run, not by the test gate or CI, and it is not a gate: it
never exits nonzero for a regression.
"""
from __future__ import annotations

import argparse
import json
import math
import shutil
from pathlib import Path
from statistics import mean

SCHEMA = 1
MAX_ROOTS = 12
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
        "rows": sorted(chunks.values(), key=lambda item: item["ms_per_s"], reverse=True),
        "mod_total_ms": mod_total,
        "frames": total_frames,
        "seconds": seconds,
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


def reduce_roots(scenario: dict) -> tuple[list[dict], list[str]]:
    """Keep the largest roots per frame and fold the rest into one row: the chart stays readable
    and the stack stays a partition of the frame."""
    raw_keys = list(scenario.get("root_keys", []))
    raw_frames = scenario.get("frames", [])
    means = []
    maxes = []
    for index in range(len(raw_keys)):
        values = [float(frame.get("root_ms", [])[index]) for frame in raw_frames
                  if index < len(frame.get("root_ms", []))]
        means.append(mean(values) if values else 0.0)
        maxes.append(max(values) if values else 0.0)
    # A spike-only row has a low mean and a high peak; rank by both so the rebuild row survives
    # the chart's top-N cut instead of disappearing into "other".
    order = sorted(range(len(raw_keys)), key=lambda index: means[index] + maxes[index] * 0.25,
                   reverse=True)
    keep = [index for index in order if means[index] > 0.0][:MAX_ROOTS]
    other = [index for index in order if means[index] > 0.0 and index not in keep]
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


def scenario_view(scenario: dict) -> dict:
    frames, root_keys = reduce_roots(scenario)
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


def source_chunks() -> list[str]:
    """Every `PERF.begin("…")` key in the shipped script tree."""
    root = Path(__file__).resolve().parent.parent
    skip = {"tests", "tools", "dist", "assets", "sources", ".git", ".godot"}
    keys: set[str] = set()
    for path in root.rglob("*.gd"):
        if skip & set(path.relative_to(root).parts):
            continue
        try:
            text = path.read_text(encoding="utf-8")
        except OSError:
            continue
        for line in text.splitlines():
            marker = line.find('PERF.begin("')
            if marker < 0:
                continue
            rest = line[marker + len('PERF.begin("'):]
            end = rest.find('"')
            if end > 0:
                keys.add(rest[:end])
    return sorted(keys)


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
    lines.append("`%s` · Godot %s · %s · %s · mod %s · game %s" % (
        run.get("when", ""), run.get("engine", {}).get("string", ""),
        run.get("gpu", ""), run.get("display", ""), run.get("mod_version", ""),
        run.get("game_version", "")))
    lines.append("")
    lines.append("World `%s` · %d live (%d test) · profiler panel on · window %s · %s" % (
        run.get("world_id", ""), int(run.get("population", 0)),
        int(run.get("test_population", run.get("population", 0))),
        run.get("window", ""), run.get("profiler", "")))
    target = float(view.get("targets", {}).get("mod_ms_per_frame", DEFAULT_TARGET_MOD_MS))
    lines.append("")
    lines.append("Soft target: mod mean ≤ %.2f ms/frame. It is a marker, not a gate." % target)
    lines.append("")
    lines.append("| scenario | frames | wall p50 | p95 | p99 | max | fps | mod ms/f | share | target | top root |")
    lines.append("|---|---:|---:|---:|---:|---:|---:|---:|---:|---|---|")
    for scenario in view["scenarios"]:
        stats = scenario["stats"]
        top = next((key for key in scenario["root_keys"] if key != "other"), "-")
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


HTML_TEMPLATE = r"""<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>unfplap perf</title>
<style>
:root{--bg:#12101a;--panel:#1a1624;--line:#2d2740;--ink:#f4f1ff;--muted:#a79fbe;--accent:#ffa8c7;--green:#7ee08a;--red:#ff6b81;--amber:#ffd166}
*{box-sizing:border-box}body{margin:0;background:var(--bg);color:var(--ink);font:14px/1.45 ui-sans-serif,system-ui,-apple-system,"Segoe UI",sans-serif}
header{padding:22px 26px;border-bottom:1px solid var(--line);background:linear-gradient(180deg,#1d172a,#14111f)}
h1{margin:0 0 4px;font-size:24px;letter-spacing:.2px}h2{margin:28px 0 10px;font-size:18px}h3{margin:16px 0 8px;font-size:15px}
.sub{color:var(--muted)}.chips{display:flex;gap:8px;flex-wrap:wrap;margin-top:12px}.chip{background:#261f36;border:1px solid var(--line);border-radius:999px;padding:3px 10px;color:var(--muted);font-size:12px}
main{padding:18px 26px 60px;max-width:1500px;margin:0 auto}section{margin-top:18px}
.card{background:var(--panel);border:1px solid var(--line);border-radius:10px;padding:14px}
.cards{display:grid;grid-template-columns:repeat(auto-fit,minmax(140px,1fr));gap:10px}
.metric{font-size:20px;font-weight:650;white-space:nowrap}.label{color:var(--muted);font-size:12px;text-transform:uppercase;letter-spacing:.06em}
table{width:100%;border-collapse:collapse;font-size:13px}th,td{padding:6px 8px;border-bottom:1px solid var(--line);text-align:right;white-space:nowrap}
th:first-child,td:first-child{text-align:left}th{color:var(--muted);font-weight:600;position:sticky;top:0;background:var(--panel)}
tr.click{cursor:pointer}tr.click:hover{background:#241d36}tr.sel{background:#2c2344}
.tabs{display:flex;gap:6px;flex-wrap:wrap;margin:8px 0 12px}.tab{background:#211a30;border:1px solid var(--line);color:var(--muted);border-radius:7px;padding:6px 10px;cursor:pointer;font-size:12px}
.tab.on{color:var(--ink);border-color:var(--accent);background:#33253d}
.bad{color:var(--red)}.good{color:var(--green)}.warn{color:var(--amber)}
canvas{width:100%;height:auto;display:block;background:#100e17;border:1px solid var(--line);border-radius:8px}
.legend{display:flex;gap:10px;flex-wrap:wrap;margin:8px 0;font-size:12px;color:var(--muted)}
.legend span{cursor:pointer;border:1px solid var(--line);border-radius:6px;padding:2px 7px}.legend span.off{opacity:.35;text-decoration:line-through}
.grid{display:grid;grid-template-columns:1fr 1fr;gap:14px}@media(max-width:1000px){.grid{grid-template-columns:1fr}}
.hint{color:var(--muted);font-size:12px}.mono{font-family:ui-monospace,SFMono-Regular,Menlo,monospace}
.bar{height:7px;background:#2a233c;border-radius:4px;overflow:hidden}.bar>i{display:block;height:100%;background:var(--accent)}
</style>
</head>
<body>
<header><h1>unfplap perf</h1><div class="sub" id="sub"></div><div class="chips" id="chips"></div></header>
<main>
<section class="cards" id="cards"></section>
<section><h2>Scenarios</h2><div class="card"><div class="tabs" id="tabs"></div>
<table><thead><tr><th>scenario</th><th>frames</th><th>p50 ms</th><th>p95 ms</th><th>p99 ms</th><th>max ms</th><th>fps</th><th>mod ms/f</th><th>share</th><th>target</th><th>state</th></tr></thead><tbody id="summary"></tbody></table></div></section>
<section><h2 id="title">Timeline</h2><div class="card">
<div class="legend" id="lineLegend"><span style="color:#f4f1ff">wall mean</span><span style="color:#ff6b81">wall peak</span><span style="color:#70a1ff">process</span><span style="color:#7ee08a">physics</span><span style="color:#ffd166">mod peak</span><span style="color:#c792ea">target</span></div>
<div class="legend" id="legend"></div>
<canvas id="frames" width="1400" height="430"></canvas>
<div class="hint" id="frameHint">Drag-free chart: hover for a bucket; the spike table below names exact frames.</div>
</div></section>
<section class="grid">
<div class="card"><h3>Profiler windows · mod roots</h3><canvas id="windows" width="700" height="260"></canvas><div class="hint">One bar per closed window, stacked by outer chunk in ms/s.</div></div>
<div class="card"><h3>Chunk tree</h3><div style="max-height:300px;overflow:auto"><table><thead><tr><th>chunk</th><th>ms/s</th><th>ms/f</th><th>peak</th><th>calls/f</th><th>share</th></tr></thead><tbody id="chunks"></tbody></table></div></div>
</section>
<section class="grid">
<div class="card"><h3>Frame spikes</h3><table><thead><tr><th>t s</th><th>wall</th><th>process</th><th>physics</th><th>mod</th><th>top root</th></tr></thead><tbody id="spikes"></tbody></table></div>
<div class="card"><h3>Root stack</h3><table><thead><tr><th>root</th><th>mean ms/f</th><th>p95</th><th>max</th></tr></thead><tbody id="roots"></tbody></table></div>
</section>
<section><h2>Coverage</h2><div class="card"><div id="coverage"></div></div></section>
<section><h2>Baseline</h2><div class="card" id="baseline"></div></section>
<section><h2>Errors</h2><div class="card" id="errors"></div></section>
<section><h2>Method</h2><div class="card hint" id="method"></div></section>
</main>
<script>
const DATA=__DATA__;
const initialScenario=Math.max(0,DATA.scenarios.findIndex(s=>/_active$/.test(s.id)));
const state={scenario:initialScenario,bucket:0,hidden:new Set(),spike:-1};
const COLORS=DATA.palette;
const $=(id)=>document.getElementById(id);
function fmt(n,d=2){return (Math.round(n*Math.pow(10,d))/Math.pow(10,d)).toFixed(d)}
function pct(n){return n.toFixed(1)+'%'}
function heat(el,text,bad){el.textContent=text;el.className=bad?'bad':''}
function draw(){
  const s=DATA.scenarios[state.scenario]; if(!s)return;
  $('title').textContent=s.label+' · timeline';
  $('frameHint').textContent=s.note+' · '+s.state_start+' → '+s.state_end;
  drawFrames(s);drawWindows(s);
}
function buckets(s,max=1100){
  const n=s.frames.length;const size=Math.max(1,Math.ceil(n/max));const out=[];
  for(let i=0;i<n;i+=size){const end=Math.min(n,i+size);const rows=s.frames.slice(i,end);
    let t=0,wall=0,wmax=0,process=0,physics=0,rcpu=0,rgpu=0,mod=0,mmax=0;
    const roots=new Array(s.root_keys.length).fill(0);
    for(const f of rows){t+=f.t;wall+=f.wall;wmax=Math.max(wmax,f.wall);process+=f.process;physics+=f.physics;rcpu+=f.render_cpu;rgpu+=f.render_gpu;mod+=f.mod;mmax=Math.max(mmax,f.mod);
      for(let k=0;k<roots.length;k++){roots[k]+=((f.root_ms||[])[k]||0)}}
    const c=rows.length;out.push({t:t/c,wall:wall/c,wmax,process:process/c,physics:physics/c,rcpu:rcpu/c,rgpu:rgpu/c,mod:mod/c,mmax,roots:roots.map(v=>v/c),first:i,count:c});}
  return out;
}
function drawFrames(s){
  const c=$('frames'),ctx=c.getContext('2d'),w=c.width,h=c.height;
  ctx.clearRect(0,0,w,h);const b=buckets(s);if(!b.length)return;
  const topH=Math.round(h*0.40),gap=18,botY=topH+gap,botH=h-botY-22;
  const tMax=Math.max(0.001,b[b.length-1].t);
  const target=DATA.targets.mod_ms_per_frame;
  const wallMax=Math.max(1,...b.map(x=>x.wmax),...b.map(x=>x.process));
  const modMax=Math.max(0.01,target*1.12,...b.map(x=>x.mmax),...b.map(x=>x.mod));
  const x=(i)=>18+(w-36)*(i/(b.length-1||1));
  const yTop=(v)=>topH-8-(topH-18)*(v/wallMax);
  const yBot=(v)=>h-14-(botH-6)*(v/modMax);
  // axes
  ctx.strokeStyle='#2d2740';ctx.fillStyle='#a79fbe';ctx.font='11px ui-monospace,monospace';
  for(let g=0;g<=4;g++){const y=yTop(wallMax*g/4);ctx.beginPath();ctx.moveTo(18,y);ctx.lineTo(w-18,y);ctx.stroke();ctx.fillText(fmt(wallMax*g/4,1),20,y-2);}
  for(let g=0;g<=4;g++){const y=yBot(modMax*g/4);ctx.beginPath();ctx.moveTo(18,y);ctx.lineTo(w-18,y);ctx.stroke();ctx.fillText(fmt(modMax*g/4,2),20,y-2);}
  // wall max / mean and process
  const line=(arr,ys,color,width)=>{ctx.strokeStyle=color;ctx.lineWidth=width;ctx.beginPath();arr.forEach((v,i)=>{const px=x(i),py=ys(v);i?ctx.lineTo(px,py):ctx.moveTo(px,py)});ctx.stroke();};
  line(b.map(x=>x.wmax),yTop,'#ff6b8144',1);line(b.map(x=>x.wall),yTop,'#f4f1ff',1.6);line(b.map(x=>x.process),yTop,'#70a1ff',1.1);line(b.map(x=>x.physics),yTop,'#7ee08a',1.1);
  // the soft target zone sits behind the stack, then a dashed line and a label on top
  const ty=yBot(target);
  ctx.fillStyle='rgba(199,146,234,0.09)';ctx.fillRect(18,ty,w-36,(h-14)-ty);
  // stacked roots
  for(let i=0;i<b.length;i++){const bx=x(i);const bw=Math.max(1,(w-36)/b.length-0.4);
    let y=h-14;const vis=s.root_keys.map((k,idx)=>idx).filter(idx=>!state.hidden.has(s.root_keys[idx]));
    for(const idx of vis){const v=b[i].roots[idx];if(v<=0)continue;const bh=(botH-6)*(v/modMax);y-=bh;ctx.fillStyle=COLORS[idx%COLORS.length];ctx.fillRect(bx-bw/2,y,bw,bh);}
  }
  line(b.map(x=>x.mmax),yBot,'#ffd166',1.2);
  // the soft target: a dashed marker, never a failure
  ctx.save();ctx.setLineDash([6,5]);ctx.strokeStyle='#e0b0ff';ctx.lineWidth=1.3;
  ctx.beginPath();ctx.moveTo(18,ty);ctx.lineTo(w-18,ty);ctx.stroke();ctx.restore();
  const tLabel='target '+fmt(target,2)+' ms/f';
  const tWidth=ctx.measureText(tLabel).width;
  ctx.fillStyle='rgba(18,16,26,0.86)';ctx.fillRect(w-24-tWidth,ty-13,tWidth+6,13);
  ctx.fillStyle='#e0b0ff';ctx.fillText(tLabel,w-21-tWidth,ty-3);
  // time axis under the stack
  const firstT=s.frames.length?s.frames[0].t:0,lastT=s.frames.length?s.frames[s.frames.length-1].t:0;
  for(let g=0;g<=4;g++){const px=x(Math.round((b.length-1)*g/4));const t=firstT+(lastT-firstT)*g/4;ctx.fillStyle='#a79fbe';ctx.fillText(fmt(t,1)+'s',px-8,h-2);}
  // spike marker
  if(state.spike>=0&&state.spike<s.root_ms.length){const t=s.frames[state.spike].t;const i=Math.min(b.length-1,Math.round(t/tMax*(b.length-1)));const px=x(i);ctx.strokeStyle='#ffa8c7';ctx.lineWidth=1.5;ctx.beginPath();ctx.moveTo(px,8);ctx.lineTo(px,h-8);ctx.stroke();}
  ctx.fillStyle='#f4f1ff';ctx.fillText('frame ms',w-90,14);ctx.fillText('unfplap ms',w-90,botY+12);
}
function drawWindows(s){
  const c=$('windows'),ctx=c.getContext('2d'),w=c.width,h=c.height;
  ctx.clearRect(0,0,w,h);const ws=s.windows;if(!ws.length)return;
  const keys=[];for(const win of ws){for(const k in win.roots){if(!keys.includes(k))keys.push(k);}}
  const colorOf=(k)=>{const i=s.root_keys.indexOf(k);return COLORS[(i>=0?i:keys.indexOf(k)+s.root_keys.length)%COLORS.length];};
  let max=0.001;
  for(const win of ws){let total=0;for(const k of keys){if(state.hidden.has(k))continue;total+=win.roots[k]||0;}max=Math.max(max,total);}
  const pad=28,bar=(w-pad-12)/Math.max(1,ws.length);
  ctx.font='11px ui-monospace,monospace';ctx.fillStyle='#a79fbe';
  for(let g=0;g<=4;g++){const y=h-20-(h-36)*g/4;ctx.strokeStyle='#2d2740';ctx.beginPath();ctx.moveTo(pad,y);ctx.lineTo(w-8,y);ctx.stroke();ctx.fillText(fmt(max*g/4,2),2,y-2);}
  ws.forEach((win,i)=>{let y=h-20;const bx=pad+i*bar+bar*0.12;const bw=bar*0.76;
    for(const k of keys){if(state.hidden.has(k))continue;const v=win.roots[k]||0;if(v<=0)continue;const bh=(h-36)*(v/max);y-=bh;ctx.fillStyle=colorOf(k);ctx.fillRect(bx,y,bw,bh);}
    ctx.fillStyle='#a79fbe';ctx.fillText(fmt(win.at,1)+'s',bx-2,h-4);
  });
}
function topRoot(s){const i=s.root_keys.findIndex(k=>k!=='other');return i>=0?s.root_keys[i]:'—';}
function summary(){
  const body=$('summary');body.innerHTML='';
  DATA.scenarios.forEach((s,i)=>{const st=s.stats;const tr=document.createElement('tr');tr.className='click'+(i===state.scenario?' sel':'');
    tr.onclick=()=>{state.scenario=i;state.spike=-1;summary();detail();draw();};
    const target=s.within_target===null?'n/a':(s.within_target?'within':'over');
    const targetClass=s.within_target===null?'sub':(s.within_target?'good':'warn');
    tr.innerHTML=`<td>${s.label}${s.ok?'':' <span class="bad">!</span>'}</td><td>${st.frames}</td><td>${fmt(st.wall.p50)}</td><td>${fmt(st.wall.p95)}</td><td>${fmt(st.wall.p99)}</td><td>${fmt(st.wall.max)}</td><td>${fmt(st.fps,0)}</td><td>${fmt(st.mod.mean,3)}</td><td>${pct(st.mod_share)}</td><td class="${targetClass}">${target}</td><td class="sub">${s.state_end}</td>`;
    body.appendChild(tr);});
}
function tabs(){
  const box=$('tabs');box.innerHTML='';
  DATA.scenarios.forEach((s,i)=>{const b=document.createElement('button');b.className='tab'+(i===state.scenario?' on':'');b.textContent=s.label;
    b.onclick=()=>{state.scenario=i;state.spike=-1;tabs();summary();detail();draw();};box.appendChild(b);});
}
function detail(){
  const s=DATA.scenarios[state.scenario];const st=s.stats;
  const cards=$('cards');cards.innerHTML='';
  const add=(label,value,cls='')=>{const d=document.createElement('div');d.className='card';d.innerHTML=`<div class="label">${label}</div><div class="metric ${cls}">${value}</div>`;cards.appendChild(d);};
  const targetState=s.within_target===null?'n/a':(s.within_target?'within':'over');
  const targetClass=s.within_target===null?'':(s.within_target?'good':'warn');
  add('frames',st.frames);add('mean wall',fmt(st.wall.mean,2)+' ms');add('p95 wall',fmt(st.wall.p95,2)+' ms');add('p99 wall',fmt(st.wall.p99,2)+' ms');add('capacity fps',fmt(st.fps,0));add('mod mean',fmt(st.mod.mean,3)+' ms/f');add('mod share',pct(st.mod_share));add('mod target',fmt(DATA.targets.mod_ms_per_frame,2)+' ms/f');add('vs target',targetState,targetClass);add('top root',topRoot(s));
  const legends=$('legend');legends.innerHTML='';
  s.root_keys.forEach((k,i)=>{const sp=document.createElement('span');sp.className=state.hidden.has(k)?'off':'';sp.style.color=COLORS[i%COLORS.length];sp.textContent=k;
    sp.onclick=()=>{if(state.hidden.has(k))state.hidden.delete(k);else state.hidden.add(k);detail();draw();};legends.appendChild(sp);});
  const chunks=$('chunks');chunks.innerHTML='';
  const maxMs=Math.max(0.001,...s.chunks.map(x=>x.ms_per_s));
  s.chunks.slice(0,60).forEach((row,idx)=>{const tr=document.createElement('tr');tr.innerHTML=`<td>${row.ident||((row.prefix||'')+row.key)}</td><td>${fmt(row.ms_per_s,3)}</td><td>${fmt(row.ms_per_frame,3)}</td><td>${fmt(row.peak_ms,2)}</td><td>${fmt(row.calls_per_frame,2)}</td><td>${pct(row.share)}</td>`;chunks.appendChild(tr);});
  const roots=$('roots');roots.innerHTML='';
  s.root_keys.forEach((k,i)=>{const tr=document.createElement('tr');tr.innerHTML=`<td>${k}</td><td>${fmt(s.root_mean[i],3)}</td><td>${fmt(s.root_p95[i],3)}</td><td>${fmt(s.root_max[i],3)}</td>`;roots.appendChild(tr);});
  const spikes=$('spikes');spikes.innerHTML='';
  s.spikes.forEach((sp)=>{const top=(sp.roots||[]).map((v,i)=>[v,i]).filter(([v,i])=>s.root_keys[i]!=='other').sort((a,b)=>b[0]-a[0])[0];const tr=document.createElement('tr');tr.className='click';
    tr.onclick=()=>{state.spike=sp.index;draw();};
    tr.innerHTML=`<td>${fmt(sp.t,2)}</td><td>${fmt(sp.wall,2)}</td><td>${fmt(sp.process,2)}</td><td>${fmt(sp.physics,2)}</td><td>${fmt(sp.mod,3)}</td><td>${top&&top[0]>0?s.root_keys[top[1]]:'—'}</td>`;spikes.appendChild(tr);});
  const errors=$('errors');errors.innerHTML=DATA.errors.length?DATA.errors.map(e=>`<div>${e}</div>`).join(''):'<span class="good">none</span>';
  const cov=$('coverage');cov.innerHTML=`<div>${DATA.coverage.seen} of ${DATA.coverage.expected} profiler keys seen.</div>`+(DATA.coverage.missing.length?`<div class="warn">missing: ${DATA.coverage.missing.join(', ')}</div>`:'<div class="good">every shipped key was seen.</div>');
  const base=$('baseline');base.innerHTML=DATA.baseline?baselineTable(DATA.baseline):'<span class="sub">No earlier run in this directory; the first run is its own baseline.</span>';
}
function baselineTable(base){
  let html='<div class="sub">'+base.when+'</div><table><thead><tr><th>scenario</th><th>p95</th><th>old</th><th>delta</th><th>mod ms/f</th><th>old</th><th>delta</th></tr></thead><tbody>';
  for(const row of base.scenarios){const c=v=>v>=0?'good':'bad';html+=`<tr><td>${row.id}</td><td>${fmt(row.p95,2)}</td><td>${fmt(row.old_p95,2)}</td><td class="${c(row.p95_delta)}">${fmt(row.p95_delta,1)}%</td><td>${fmt(row.mod,3)}</td><td>${fmt(row.old_mod,3)}</td><td class="${c(row.mod_delta)}">${fmt(row.mod_delta,1)}%</td></tr>`;}
  html+='</tbody></table><h3>Largest chunk moves</h3><table><thead><tr><th>scenario</th><th>chunk</th><th>ms/s</th><th>old</th><th>delta</th></tr></thead><tbody>';
  for(const row of base.chunks){const c=v=>v>=0?'bad':'good';html+=`<tr><td>${row.scenario||''}</td><td>${row.key}</td><td>${fmt(row.ms_per_s,3)}</td><td>${fmt(row.old_ms_per_s,3)}</td><td class="${c(row.delta)}">${fmt(row.delta,1)}%</td></tr>`;}
  return html+'</tbody></table>';
}
function header(){
  const run=DATA.run;$('sub').textContent=`${run.when} · Godot ${(run.engine||{}).string||''} · ${run.gpu||''} · ${run.display||''} · world ${run.world_id||''}`;
  const chips=$('chips');chips.innerHTML='';
  const add=(k,v)=>{const c=document.createElement('span');c.className='chip';c.textContent=k+': '+v;chips.appendChild(c);};
  add('mod',run.mod_version||'?');add('game',run.game_version||'?');add('population',(run.population||0)+' live');add('test mares',run.test_population??run.population);add('anatomy',(run.settings||{}).anatomy_mode||'?');add('estrus',(run.settings||{}).estrus_cycle?'on':'off');add('vsync',run.vsync||'?');add('window',(run.window||[]).join('×'));add('target','mod ≤ '+fmt(DATA.targets.mod_ms_per_frame,2)+' ms/f');
  $('method').innerHTML=`<p>Per-frame wall, process, physics, viewport render CPU/GPU and object counters are read once per rendered frame. The profiler's panel is on (Show) so its window rows exist without the console print; its window boundary adds a small spike about once a second.</p><p>The stacked chart is a partition of the mod's per-frame cost. Each row is one outer callback the mod owns; the act's callback roots are split one level into their direct children and a self residual, so the stack shows the act's functional parts. Nested parts below that level are in the chunk tree, summed over the capture's profiler windows. Frame timing is measured with vsync disabled and <span class="mono">max_fps=0</span>: the fps column is capacity, not the player's capped rate.</p><p><strong>Soft target:</strong> mod mean ≤ ${fmt(DATA.targets.mod_ms_per_frame,2)} ms/frame. It is a marker only; a scenario over it is coloured, never failed. <span class="mono">--target-mod-ms</span> changes it.</p><p>Runs and this page are on demand: no test gate or CI job builds it.</p><p>World setup: ${run.world_setup||''}. Profiler: ${run.profiler||''}.</p>`;
}
header();tabs();summary();detail();draw();
</script>
</body>
</html>"""


def text_summary(view: dict) -> str:
    run = view["run"]
    target = float(view.get("targets", {}).get("mod_ms_per_frame", DEFAULT_TARGET_MOD_MS))
    lines = ["unfplap perf · %s" % run.get("when", ""),
             "%s · %s · mod %s · world %s · %d live (%d test) mares" % (
                 (run.get("engine", {}) or {}).get("string", ""), run.get("gpu", ""),
                 run.get("mod_version", ""), run.get("world_id", ""),
                 int(run.get("population", 0)),
                 int(run.get("test_population", run.get("population", 0)))),
             "soft target: mod mean <= %.2f ms/frame (not a gate)" % target]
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


def find_baseline(out_dir: Path, current: str, choice: str) -> Path | None:
    if not choice or choice == "none":
        return None
    if choice != "auto":
        path = Path(choice).expanduser()
        return path if path.is_file() else None
    runs = out_dir / "runs"
    if not runs.is_dir():
        return None
    candidates = [path for path in runs.glob("*.json") if path.stem != current]
    if not candidates:
        return None
    return max(candidates, key=lambda path: path.stat().st_mtime)


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("run", type=Path)
    parser.add_argument("--out-dir", type=Path, default=Path("dist/perf"))
    parser.add_argument("--baseline", default="auto")
    parser.add_argument("--title", default="unfplap perf")
    parser.add_argument("--target-mod-ms", type=float, default=DEFAULT_TARGET_MOD_MS,
                        help="soft target for the mod's mean per-frame cost; never fails a run")
    args = parser.parse_args()
    run_path = args.run.expanduser()
    if not run_path.is_file():
        raise SystemExit("no such run: %s" % run_path)
    run = load(run_path)
    target_mod = max(0.0, float(args.target_mod_ms))
    scenarios = [scenario_view(item) for item in run.get("scenarios", [])]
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
        "title": args.title,
        "run": run.get("run", {}),
        "scenarios": scenarios,
        "coverage": coverage(run.get("scenarios", [])),
        "errors": run.get("errors", []),
        "palette": COLORS,
        "baseline": None,
        "targets": {"mod_ms_per_frame": target_mod},
        "method": {"root_note": "the outer callbacks"},
    }
    out_dir = args.out_dir.expanduser()
    out_dir.mkdir(parents=True, exist_ok=True)
    runs = out_dir / "runs"
    runs.mkdir(parents=True, exist_ok=True)
    stem = run_path.stem
    baseline_path = find_baseline(out_dir, stem, args.baseline)
    if baseline_path is not None:
        try:
            base = load(baseline_path)
            diff = compare(run, baseline_view(base))
            view["baseline"] = {
                "when": str(base.get("run", {}).get("when", baseline_path.stem)),
                "file": baseline_path.name,
                "scenarios": diff["scenarios"],
                "chunks": diff["chunks"],
            }
        except (OSError, ValueError, KeyError) as error:
            view["baseline"] = {"when": "unreadable baseline: %s" % error, "scenarios": [],
                                "chunks": []}
    target = runs / (stem + ".json")
    if run_path.resolve() != target.resolve():
        shutil.copy2(run_path, target)
    html_path = out_dir / "index.html"
    write_html(view, html_path)
    write_html(view, runs / (stem + ".html"))
    write_markdown(view, out_dir / "summary.md")
    write_markdown(view, runs / (stem + ".md"))
    print(text_summary(view))
    print("PERF_REPORT_HTML %s" % (html_path.resolve()))
    print("PERF_REPORT_MD %s" % (out_dir / "summary.md").resolve())
    return 0


if __name__ == "__main__":
    raise SystemExit(main())

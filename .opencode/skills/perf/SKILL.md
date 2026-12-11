---
name: Performance lab
description: Answer Unfplap performance questions from the perf lab's runs and reports, and run the lab only when the existing evidence cannot. Use for frame time, spikes, chunk cost, act totals, before/after comparisons, or the /perf report.
metadata:
  opencode/autoinvoke: true
---

# Unfplap performance

Run from the mod repository root (`mods/unfplap`). The lab is `./lab-perf.sh`; its runs are under
`dist/perf/runs/`. Read `scripts/report/README.md` for the report's views and charts; this file is
how to reason about them.

## Hard rules

- An existing run answers the question. Do not start the lab to explain a number the report already
  holds. Start it only when the user asks to measure, a change landed since the last run, the needed
  scenario or profiler key is absent, or the run failed.
- One run at a time. Never edit `lab-perf.sh`, `tools/lab_perf.gd` or the report scripts while a run
  is in flight; bash reads the script as it executes.
- The game window must have focus. An unfocused window aborts every act at `POSING_IN`; the lab
  waits for focus and now fails the run instead of writing a partial act-start run. There is no lab
  state to reset: focus the game and rerun. `PERF_WINDOW ... focus=false` and a run with only
  act starts are that defect, not a stuck world.
- Numbers come from `run.json`, named with their scenario and metric. A claim with no baseline row
  is unmeasured. A scenario over the soft target is marked, never failed.
- `shared/perf.gd` is frozen. It is the only profiler: no second clock, no ad-hoc prints, no timing
  source outside its chunks and `PERF` handle.
- Never delete or prune `dist/perf/runs/`. Every run is evidence; the `auto` baseline needs an
  earlier one.

## Where the evidence is

- Each run is a directory: `run.json` (source of truth), `summary.md` (the table as text),
  `report.html` (the page), `run.log` (the game log), and `run.mp4` when the capture worked.
- `dist/perf/index.html` is the newest run; `last-run.log` and `last-record.log` are the last
  attempt.
- The run log's `PERF_SCREEN` and `PERF_CAPTURE` lines name the display the clip came from.
  `PERF_VIDEO_SKIP` says why there is no clip.
- `/perf` on `scripts/report.sh` renders the same runs; opening `dist/perf/index.html` directly does
  not need the server.

## Explain a run

Read in this order; stop as soon as the question is answered.

1. **Header** — versions, population, quality, the requested and effective V-Sync, `max_fps`,
   disabled-in-lab and the window. The fps column is capacity only when V-Sync is effectively off;
   if the header shows a fallback to enabled, the fps is the display cap and says nothing about
   headroom.
2. **Scenario table** — pick the scenario the question is about and compare act scenarios with the
   world rows. Check `ok`, `note`, the state path, and whether the capture is profiler-off (`n/a`
   target: there is no mod series to compare).
3. **Stats** — wall, process, physics, render CPU/GPU, mod mean and share, p50/p95/p99/max. A high
   max with a normal p95 is a spike, not a regression. `mod` is the mod's per-frame cost, not the
   whole frame.
4. **Timeline and profiler windows** — which root row grows. A once-a-second one-frame ripple is the
   profiler's window boundary, not a finding.
5. **Chunk tree** — compare `ms/s` (cost per second), `ms/frame`, `peak`, `calls/frame` and share.
   A chunk links to its source class in the map.
6. **Spikes** — the largest wall frames and the dominant root in each. That names the owner of a
   hitch.
7. **Coverage** — a missing key means no scenario ran that code; do not call it fast or unused.
8. **Baseline diff** — p95 and mod deltas, then the largest chunk moves. Only meaningful when the
   machine, settings and scenario set match.
9. **Clip and log** — confirm the act, pose, stage and shape change from the clip. Never time from
   the video; the frame series is the timing.

Map a symptom to the first read:

- constant slow frames: scenario stats, mod share, chunk tree;
- a hitch or stutter: spikes, p99/max against p95, the dominant root;
- act-only cost: the stage scenarios against the act's `active` and the world rows;
- GPU-bound: render GPU against CPU, draws/prims/vram, and the mod's share;
- CPU or physics: process and physics, collision pairs;
- a regression: baseline p95/mod and the chunk moves;
- a scenario over target: report the row and value; the target is a marker, not a gate.

Caveats: capacity against capped fps; profiler-off rows; the profiler boundary spike; unfinished or
`ok=false` scenarios; comparing across machines or mod sets; runs whose baseline was deleted.

## The page's summary facts

- The cards above the table are one fixed total over every act scenario in the run, start through
  finish, with World rows excluded. They do not follow the selected row; the row carries its own
  numbers.
- `other` is the folded cheapest roots under `targets.other_share`; it is not one module. The method
  text names the active threshold, and `--other-share` moves it.
- The lab puts one pair of panties on five non-act test mares before the world rows; the **Panties**
  row says how many took it. The **OS** row names the distribution and desktop session, not just
  `Linux`.
- `summary.md` and the text summary carry the same act total and effective V-Sync.

## Measure with the lab

Preconditions: the mod source checkout beside the game project, fetched assets, `godot` and
`python3` on `PATH` (the session tools live in `~/.local/bin`), a live display, the game window
focused, no other game instance, and a clean tree. The run takes several minutes and owns the
display.

```bash
./lab-perf.sh                    # compare with the newest earlier run
./lab-perf.sh --baseline FILE    # compare with a named run
```

It starts the game, waits for the normal world, records the game's screen with ffmpeg's kmsgrab when
the local cap'd binary and `/dev/dri` are available, and writes a new run. The old runs stay.

Settings: `PERF_TIMEOUT` caps the run, `PERF_TARGET_MOD_MS` moves the soft target,
`PERF_OTHER_SHARE` sets the `other` fold. A missing encoder or capability prints
`PERF_VIDEO_SKIP <reason>` and the report is still written.

After the run:

- `PERF_LAB_DONE` means the report was built; `PERF_LAB_PARTIAL` lists an unfinished run and
  `PERF_LAB_FAIL` means no report.
- Check `errors` and every expected scenario is present.
- Confirm `PERF_SCREEN` and `PERF_CAPTURE` name the game's screen, and sample the clip: it must show
  the game, not a desktop, another display or another workspace. A wrong clip is a capture defect,
  not timing evidence.
- Keep the run directory. Do not clean old runs.

## Instrumentation

- `PERF.begin("key")` and `PERF.end("key")` are one unconditional pair, in one file, with no early
  `return` between them. A pair that crosses a frame boundary is a bug the profiler reports.
- Name a key for the work, not for the function; coverage picks up shipped `PERF.begin` keys, so a
  new key must be exercised by a scenario or suite.
- Measure first. Add a chunk only when the existing rows cannot name the cost; the profiler is not a
  place for temporary prints.

## Answer shape

State the scenario, metric, value and comparison: world row, baseline, or target; then the owning
chunk or source file. Mark measured versus inferred, and name any missing coverage, profiler-off
row or partial run that limits the answer.

Do not edit `README.md`; report a needed change with the exact replacement text.
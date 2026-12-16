# unfplap / report

One local server for three development views of the mod: an interactive class map, the perf lab's
runs and repo growth. `/` opens the map; the nav reads map, perf, growth. This is tooling, never
part of the pack. It needs Python 3.10+ and git; no Godot and no game checkout beyond this
repository.

## Run

```bash
scripts/report.sh                       # http://0.0.0.0:8000/ (opens the browser)
scripts/report.sh --port 9000 --no-open
scripts/report.sh --repo /path/to/mods/unfplap
scripts/report.sh --dump dist/report-site
scripts/report.sh --other-share 0.02
scripts/report.sh --self-test
```

The growth history is read from git on start and kept incrementally in
`dist/report/history.json`, so a restart resumes at the first commit whose hash changed. The class
map rescans the working tree on start. The perf view reads `dist/perf/runs/` read-only. The server
binds all interfaces by default; pass `--host 127.0.0.1` on a network you do not trust. It makes no
external requests and writes only inside `dist/`.

`--dump DIR` writes a static copy: `index.html` (a landing page), `growth.html`, `perf.html` (the
newest run) and `map/index.html` with `map/graph.json`. Serve that directory over HTTP; opening it
from `file://` works for growth and perf, but the map's JSON fetch needs an origin. A dump has no
`/api/doc`, so the map's doc button reports it unavailable.

## Views

### `/map`

The interactive class map, unchanged from its own tool:

- packages and classes on an unbounded canvas; wheel zooms, drag or arrows pan, `0`/`F` fits;
- `shipped`/`all scripts` scope; a card shows its name until its `+` expands its members;
- edges are `extends`, `preload`, runtime `load`, integration `runtime` dependencies and toggleable
  member-type associations, drawn once per class pair and coloured by kind; a pair that runs both
  ways is one line with arrows at both ends;
- the base row carries the base game and each external mod package; an integration adapter’s
  runtime reach to its pack is a package-level mod card, not a scanned class;
- selecting a class keeps its relations, hides the rest and dims unrelated classes; its neighbours
  and the edges they share are coloured by dependency direction: incoming red (they depend on the
  selection), outgoing green (the selection depends on them), both blue. Selecting a package name
  does the same for its external files; the inspector shows lines at HEAD, members, and copy
  buttons;
- ❗ marks a non-entry class another package reaches into directly; ⚠️ a shared class used by one
  module; 💀 a class with no edges. The relations panel explains all three and hides
  `shared/log.gd`, `shared/perf.gd` and `config/api.gd` if asked;
- `/` searches classes and members, `R` rescans, `Esc` clears, `?` lists the controls;
- edges are hidden while nothing is selected; the relations panel can switch that off.

Deep links: `/map?select=<path>` focuses a class, `/map#section=<package>` fits a package.

On a phone the map gives the canvas the full width: the package list is an off-canvas drawer, the
inspector is a bottom sheet, the minimap is hidden, and the toolbar wraps into touch-sized rows.
The growth and perf charts scroll horizontally at a readable width instead of shrinking.

### `/perf`

The newest run in `dist/perf/runs/`; the run chips switch between runs. Each run is a directory
with `run.json`, `report.html`, `summary.md` and, when present, `run.mp4` and `run.log`. The page
plays the video under the stat badges and links the run log (opened on click, never loaded by
default). The view is the same one `./lab-perf.sh` writes into `dist/perf/`: scenario table,
per-frame stacked timeline, profiler windows, chunk tree, spikes, coverage, baseline diff and the
soft target. A chunk whose `PERF.begin("key")` lives in one file links to that class in the map.
Chunk-derived metrics switch between the printed chunks and the same metrics folded into their
outermost callback; the profiler-windows chart is always outer-root stacked.
The video is optional: once the lab reports the normal world, `lab-perf.sh` samples the display's
scanout buffer with ffmpeg's kmsgrab and encodes it on the GPU, so the picture stays correct while
a fullscreen game owns the display. It needs a static ffmpeg with libdrm and VAAPI at
`dist/tools/ffmpeg-kmsgrab` and `sudo setcap cap_sys_admin+ep dist/tools/ffmpeg-kmsgrab` once;
without either, the run still writes its report and `PERF_VIDEO_SKIP` says why it has no video.
Nothing here runs the lab: it needs the live session's display, so `./lab-perf.sh` stays the only
way to produce a run.

### `/growth`

Per-commit growth, stacked in four bands: shipped, tests, docs and tooling. Below it, the shipped
`.gd` split (comments/blank, declarations, bodies, preloads), facade and component sizes, shipped
lines by directory, and the per-day table with additions and deletions. Bars link into the map: a
facade or component opens its class, a directory opens its package.

- Lines follow `scripts/pack_report.py`: blank lines and comments are not code; a Markdown file
  counts its non-blank lines.
- Shipped is every text file that is not under `tests/`, `docs/`, `tools/`, `scripts/`, `.opencode/`,
  `.github/`, `sources/` or `dist/`, and not Markdown.
- Facades are `api.gd`, `service.gd` and `node.gd` grouped by directory; components come from the component rows in
  `architecture/modules.json` and sum their public files.

## Wiring

- `main.py` — arguments, warm-up, the static dump and `--self-test`.
- `server.py` — routes, static files, gzip JSON, the shell frame around each view.
- `shell.py` — the shared dark frame: palette, header, nav, JSON data block.
- `repo.py` — git history, per-blob measurement, the history cache and HEAD sizes.
- `growth.py` — the growth page body, data and map links.
- `perf.py` — the perf view and standalone page; `scripts/perf_report.py` is its CLI wrapper.
- `map/scan.py`, `map/outline.py` — the class graph. Imports and ownership come from the
  architecture gate's own resolver; the outline parser is a browsing aid, not a compiler.
- `web/growth.js`, `web/perf.js` — the two chart scripts, shared by the server and the dump.

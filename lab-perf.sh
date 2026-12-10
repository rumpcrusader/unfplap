#!/usr/bin/env bash
# Run the automated perf lab (world, missionary, standing, Chrysalis) and build its report.
# On demand only: not part of the test gate or CI; needs display :0.
# Usage: ./lab-perf.sh [--baseline auto|FILE]
# Godot 4.5 and python3 must be on PATH. The game window must be visible on the primary display.
# The lab writes its raw JSON under user://; the report is copied into dist/perf/ (gitignored).

set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "$ROOT/../.." && pwd)"

BASELINE="auto"
if [[ "${1:-}" == "--baseline" && $# -ge 2 ]]; then
	BASELINE="$2"
fi

# A local contract is an explicit opt-in by `pack_assets.sh --local`; the manual labs use it
# automatically so an unuploaded mesh can be tested without prefixing every lab command.
LOCAL_ASSET_CONTRACT="$ROOT/dist/asset_pack.local.json"
if [ -z "${UNFPLAP_ASSET_CONTRACT:-}" ] && [ -f "$LOCAL_ASSET_CONTRACT" ]; then
	export UNFPLAP_ASSET_CONTRACT="$LOCAL_ASSET_CONTRACT"
	printf 'Using local asset contract: %s\n' "$LOCAL_ASSET_CONTRACT"
fi

python3 "$ROOT/scripts/asset_pack.py" verify --root "$ROOT"

# The act start's world gate needs a captured mouse. On Wayland capture needs pointer focus, so
# the lab pins display :0 and the X11 driver, where the grab succeeds on its own.
export DISPLAY=":0"
unset WAYLAND_DISPLAY
display=x11

printf 'Perf log: %s\n' "$ROOT/last-run.log"
printf 'Perf report: %s\n' "$ROOT/dist/perf/index.html"

status=0
timeout "${PERF_TIMEOUT:-1200}" godot --xr-mode off \
	--display-driver "$display" \
	--path "$PROJECT_ROOT" \
	-- --mod-src unfplap \
	--skip-title \
	--world-id unfplap-test-perf-world \
	--lab res://mods/unfplap/tools/lab_perf.gd \
	--season=summer \
	2>&1 | tee "$ROOT/last-run.log" || status=$?

report="$(sed -n 's/^\[unfplap perf\] PERF_REPORT //p' "$ROOT/last-run.log" | tail -n 1)"
if [[ -z "$report" ]]; then
	printf 'PERF_LAB_FAIL no report written (exit %s)\n' "$status"
	tail -n 40 "$ROOT/last-run.log" || true
	exit 1
fi

python3 "$ROOT/scripts/perf_report.py" "$report" \
	--out-dir "$ROOT/dist/perf" --baseline "$BASELINE" \
	--target-mod-ms "${PERF_TARGET_MOD_MS:-1.0}" \
	2>&1 | tee -a "$ROOT/last-run.log"

if [[ "$status" -ne 0 ]]; then
	printf 'PERF_LAB_PARTIAL exit=%s (the report lists the unfinished scenarios)\n' "$status"
fi
printf 'PERF_LAB_DONE open %s\n' "$ROOT/dist/perf/index.html"

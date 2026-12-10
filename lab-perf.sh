#!/usr/bin/env bash
# Run the automated perf lab (world, missionary, standing, Chrysalis) and build its report.
# On demand only: not part of the test gate or CI; needs display :0.
# Usage: ./lab-perf.sh [--baseline auto|FILE]
# Godot 4.5 and python3 must be on PATH. The game window must be visible on the primary display.
# Recording is optional; scripts/report/record_kmsgrab.sh is the default adapter and starts once
# the world is up, so the clip is the run and not the loading screen.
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
WAYLAND_SAVED="${WAYLAND_DISPLAY:-}"
unset WAYLAND_DISPLAY
display=x11

printf 'Perf log: %s\n' "$ROOT/last-run.log"
printf 'Perf report: %s\n' "$ROOT/dist/perf/index.html"

# Recording is optional. A recorder is any command that records until SIGINT/SIGTERM and then
# writes its video to the path it was given. With no recorder, or when it cannot start, the
# report is still written without a video.
media="$ROOT/dist/perf/media"
mkdir -p "$media"
video_tmp="$media/.recording-$$.mp4"
recorder="${UNFPLAP_PERF_RECORDER:-$ROOT/scripts/report/record_kmsgrab.sh}"
# A recorder killed before its final stop leaves a fragment next to the next run's clip.
find "$media" -maxdepth 1 -name '.recording-*' -type f -delete 2>/dev/null || true
rec_pid=""
cleanup_recorder() {
	if [[ -n "${rec_pid:-}" ]]; then
		kill -INT "$rec_pid" 2>/dev/null || true
		for _ in $(seq 1 20); do
			kill -0 "$rec_pid" 2>/dev/null || break
			sleep 0.5
		done
		kill -TERM "$rec_pid" 2>/dev/null || true
		wait "$rec_pid" 2>/dev/null || true
		rec_pid=""
	fi
}
trap cleanup_recorder EXIT

# A recorder that samples the display stops seeing frames when the screen blanks, and the run has
# no input for minutes, so the idle timer is held back for its length.
inhibit=()
if command -v systemd-inhibit >/dev/null 2>&1; then
	inhibit=(systemd-inhibit --what=idle --who=unfplap-perf --why="perf lab run" --mode=block)
fi

status=0
if ! command -v godot >/dev/null 2>&1; then
	printf 'PERF_LAB_FAIL godot is not on PATH\n' >&2
	exit 1
fi
timeout "${PERF_TIMEOUT:-1200}" "${inhibit[@]}" godot --xr-mode off \
	--display-driver "$display" \
	--path "$PROJECT_ROOT" \
	-- --mod-src unfplap \
	--skip-title \
	--world-id unfplap-test-perf-world \
	--lab res://mods/unfplap/tools/lab_perf.gd \
	--season=summer \
	> "$ROOT/last-run.log" 2>&1 &
game_pid=$!
printf 'Running the lab (log: %s)\n' "$ROOT/last-run.log"

# The recorder starts with the world, not with the process: the game has taken the display by
# then, so the framebuffer it samples keeps its size, and the clip is the run, not the load.
for _ in $(seq 1 360); do
	grep -q '\[unfplap perf\] normal world' "$ROOT/last-run.log" 2>/dev/null && break
	kill -0 "$game_pid" 2>/dev/null || break
	sleep 0.5
done

# Records only a live run: a failed launch leaves no half-written clip behind.
if [[ -x "$recorder" ]] && kill -0 "$game_pid" 2>/dev/null; then
	rm -f "$video_tmp" "$video_tmp.ready"
	WAYLAND_DISPLAY="$WAYLAND_SAVED" DISPLAY=":0" "$recorder" "$video_tmp" \
		> "$ROOT/last-record.log" 2>&1 &
	rec_pid=$!
	printf 'Recording the display (log: %s)\n' "$ROOT/last-record.log"
	for _ in $(seq 1 80); do
		if [[ -f "$video_tmp.ready" ]] || ! kill -0 "$rec_pid" 2>/dev/null; then
			break
		fi
		sleep 0.5
	done
else
	printf 'No recorder at %s; the report will have no video.\n' "$recorder"
fi

wait "$game_pid" || status=$?
cleanup_recorder

report="$(sed -n 's/^\[unfplap perf\] PERF_REPORT //p' "$ROOT/last-run.log" | tail -n 1)"
if [[ -z "$report" ]]; then
	printf 'PERF_LAB_FAIL no report written (exit %s)\n' "$status"
	tail -n 40 "$ROOT/last-run.log" || true
	exit 1
fi

video_args=()
if [[ -s "$video_tmp" ]]; then
	video_args=(--video "$video_tmp")
else
	rm -f "$video_tmp" "$video_tmp.ready"
fi

python3 "$ROOT/scripts/perf_report.py" "$report" \
	--out-dir "$ROOT/dist/perf" --baseline "$BASELINE" \
	--log "$ROOT/last-run.log" "${video_args[@]}" \
	--target-mod-ms "${PERF_TARGET_MOD_MS:-1.0}" \
	2>&1 | tee -a "$ROOT/last-run.log"

if [[ "$status" -ne 0 ]]; then
	printf 'PERF_LAB_PARTIAL exit=%s (the report lists the unfinished scenarios)\n' "$status"
fi
printf 'PERF_LAB_DONE open %s\n' "$ROOT/dist/perf/index.html"

#!/usr/bin/env bash
# Run the automated perf lab (world, missionary, standing, Chrysalis) and build its report.
# On demand only: not part of the test gate or CI; needs the live session's display.
# Usage: ./lab-perf.sh [--baseline auto|FILE]
# Godot 4.5 and python3 must be on PATH. The optional recorder uses the local
# dist/tools/ffmpeg-kmsgrab binary; getcap is only checked when it exists. The video starts with
# the world, so the clip is the run and not the load.
# The lab writes its raw JSON under user://; the report is copied into dist/perf/ (gitignored).

set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "$ROOT/../.." && pwd)"

# Real labs load the exported install's bundled mods; tests keep their empty fixture dir.
BUNDLED_DIR="$HOME/HomeEquestria/mods/bundled"
if [[ ! -d "$BUNDLED_DIR" ]]; then
	printf 'Bundled mods directory not found: %s\n' "$BUNDLED_DIR" >&2
	exit 1
fi
if [[ ! -f "$BUNDLED_DIR/bundled_mods.json" ]]; then
	printf 'Bundled mods manifest not found: %s/bundled_mods.json\n' "$BUNDLED_DIR" >&2
	exit 1
fi

BASELINE="auto"
if [[ "${1:-}" == "--baseline" ]]; then
	if [[ $# -lt 2 ]]; then
		printf 'Usage: ./lab-perf.sh [--baseline auto|FILE]\n' >&2
		exit 2
	fi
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

# The act start's world gate wants a captured mouse, and the game takes its pointer lock from the
# session's own compositor, so the lab runs it on Wayland. Recording does not depend on this: the
# display's scanout buffer is sampled below, which no display server owns.
display=wayland

printf 'Perf log: %s\n' "$ROOT/last-run.log"
printf 'Perf report: %s\n' "$ROOT/dist/perf/index.html"

# The video is the display's scanout buffer: ffmpeg's kmsgrab samples it and the GPU encodes it,
# the one capture that stays correct while a fullscreen game owns the display. Two local,
# untracked things are needed, once:
#   a static ffmpeg with libdrm and VAAPI at dist/tools/ffmpeg-kmsgrab
#   sudo setcap cap_sys_admin+ep dist/tools/ffmpeg-kmsgrab
# Without them the run still measures and writes its report; only the video is missing.
FFMPEG="$ROOT/dist/tools/ffmpeg-kmsgrab"
video_tmp="$ROOT/dist/perf/.recording-$$.mp4"
ffmpeg_pid=""
capture_note=""
stop_video() {
	if [[ -n "${ffmpeg_pid:-}" ]]; then
		# The mp4 index is written on a clean stop, so the sample is interrupted, not killed.
		kill -INT "$ffmpeg_pid" 2>/dev/null || true
		for _ in $(seq 1 60); do
			kill -0 "$ffmpeg_pid" 2>/dev/null || break
			sleep 0.25
		done
		kill -TERM "$ffmpeg_pid" 2>/dev/null || true
		wait "$ffmpeg_pid" 2>/dev/null || true
		ffmpeg_pid=""
	fi
}
trap stop_video EXIT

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
# --new-game reuses the test world's context but not its autosave: a run stopped mid-act can save
# Anon lying or mid-change, and the next lab must start him standing.
timeout "${PERF_TIMEOUT:-1200}" "${inhibit[@]}" godot --xr-mode off \
	--display-driver "$display" \
	--path "$PROJECT_ROOT" \
	-- --mod-src unfplap \
	--bundled-dir "$BUNDLED_DIR" \
	--skip-title \
	--new-game \
	--world-id unfplap-test-perf-world \
	--lab res://mods/unfplap/tools/lab_perf.gd \
	--season=summer \
	> "$ROOT/last-run.log" 2>&1 &
game_pid=$!
printf 'Running the lab (log: %s)\n' "$ROOT/last-run.log"

# The video starts with the world, not with the process: the game has taken the display by then,
# so the framebuffer it samples keeps its size, and the clip is the run, not the load.
for _ in $(seq 1 360); do
	grep -q '\[unfplap perf\] normal world' "$ROOT/last-run.log" 2>/dev/null && break
	kill -0 "$game_pid" 2>/dev/null || break
	sleep 0.5
done

video_gap=""
if [[ ! -x "$FFMPEG" ]]; then
	video_gap="no ffmpeg at $FFMPEG"
elif command -v getcap >/dev/null 2>&1 \
		&& ! getcap "$FFMPEG" 2>/dev/null | grep -q cap_sys_admin; then
	video_gap="no cap_sys_admin; run: sudo setcap cap_sys_admin+ep $FFMPEG"
elif ! kill -0 "$game_pid" 2>/dev/null; then
	video_gap="the game is not running"
fi
if [[ -n "$video_gap" ]]; then
	printf 'PERF_VIDEO_SKIP %s\n' "$video_gap"
else
	# The game prints the display it settled on, so the sample follows it instead of assuming the
	# primary: on Wayland the compositor places a fullscreen window itself. No line means the lab
	# never reached its recording point; capturing a guess would produce a wrong clip.
	screen="$(sed -n 's/^\[unfplap perf\] PERF_SCREEN //p' "$ROOT/last-run.log" | tail -n 1)"
	CRTC=""
	point=""
	if [[ -z "$screen" ]]; then
		printf 'PERF_VIDEO_SKIP no PERF_SCREEN line\n'
	else
		read -r screen_x screen_y screen_w screen_h <<< "$screen"
		point="$((screen_x + screen_w / 2)),$((screen_y + screen_h / 2))"
		CRTC="$(python3 "$ROOT/scripts/report/kmsgrab_crtc.py" --point "$point" 2>/dev/null || true)"
	fi
	if [[ -z "$CRTC" ]]; then
		printf 'PERF_VIDEO_SKIP no display CRTC resolved\n'
	else
		capture_note="[unfplap perf] PERF_CAPTURE crtc=$CRTC point=$point screen=$screen"
		rm -f "$video_tmp"
		"$FFMPEG" -hide_banner -nostdin -loglevel warning \
			-device /dev/dri/card0 -crtc_id "$CRTC" -framerate 30 -f kmsgrab -i - \
			-vaapi_device /dev/dri/renderD128 \
			-vf 'hwmap=derive_device=vaapi,scale_vaapi=w=1920:h=1080:format=nv12' \
			-c:v h264_vaapi -qp 24 -movflags +faststart -y "$video_tmp" \
			>/dev/null 2>"$ROOT/last-record.log" &
		ffmpeg_pid=$!
		for _ in $(seq 1 80); do
			[[ -s "$video_tmp" ]] && break
			kill -0 "$ffmpeg_pid" 2>/dev/null || break
			sleep 0.25
		done
		if [[ -s "$video_tmp" ]]; then
			printf 'Recording the display (CRTC %s, log: %s)\n' "$CRTC" "$ROOT/last-record.log"
		else
			stop_video
			printf 'PERF_VIDEO_SKIP the encoder never started\n'
			grep -v 'SIVPE ERROR' "$ROOT/last-record.log" 2>/dev/null | tail -n 4 >&2 || true
		fi
	fi
fi

wait "$game_pid" || status=$?
stop_video
if [[ -n "$capture_note" ]]; then
	# The game has stopped writing, so the line stays in the log the report copies.
	printf '%s\n' "$capture_note" >> "$ROOT/last-run.log"
fi

report="$(sed -n 's/^\[unfplap perf\] PERF_REPORT //p' "$ROOT/last-run.log" | tail -n 1)"
if [[ -z "$report" ]]; then
	printf 'PERF_LAB_FAIL no report written (exit %s)\n' "$status"
	tail -n 40 "$ROOT/last-run.log" || true
	exit 1
fi

video_args=()
if [[ -s "$video_tmp" ]]; then
	video_args=(--video "$video_tmp")
fi

python3 "$ROOT/scripts/perf_report.py" "$report" \
	--out-dir "$ROOT/dist/perf" --baseline "$BASELINE" \
	--log "$ROOT/last-run.log" "${video_args[@]}" \
	--target-mod-ms "${PERF_TARGET_MOD_MS:-1.0}" \
	--other-share "${PERF_OTHER_SHARE:-0.05}" \
	2>&1 | tee -a "$ROOT/last-run.log"
rm -f "$video_tmp"

if [[ "$status" -ne 0 ]]; then
	printf 'PERF_LAB_PARTIAL exit=%s (the report lists the unfinished scenarios)\n' "$status"
fi
printf 'PERF_LAB_DONE open %s\n' "$ROOT/dist/perf/index.html"

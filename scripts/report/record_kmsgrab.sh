#!/usr/bin/env bash
# The perf report's recorder: ffmpeg samples the display's scanout framebuffer through kmsgrab.
#
# Usage:
#   scripts/report/record_kmsgrab.sh OUTPUT.mp4
#
# A fullscreen game is handed straight to the display, so a compositor screencast (OBS's portal
# source included) sees a frozen or black desktop. The scanout buffer is what the monitor shows,
# which is also why a windowed game records correctly. The command blocks until SIGINT/SIGTERM,
# finalises OUTPUT and exits; OUTPUT.ready appears once frames are on disk. A missing tool or
# capability exits 0 without a file, so the caller simply has no video.
#
# The ffmpeg copy needs CAP_SYS_ADMIN, granted once:
#   sudo setcap cap_sys_admin+ep dist/tools/ffmpeg-kmsgrab
# A local, ignored dist/perf/recorder.env (or KMSGRAB_ENV_FILE) may set the KMSGRAB_* overrides.
open_fail() {
	printf 'record_kmsgrab: %s\n' "$*" >&2
	exit 0
}

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
OUT="${1:-}"
[[ -n "$OUT" ]] || open_fail "no output path"

ENV_FILE="${KMSGRAB_ENV_FILE:-$ROOT/dist/perf/recorder.env}"
if [[ -f "$ENV_FILE" ]]; then
	# shellcheck disable=SC1090
	. "$ENV_FILE"
fi

FFMPEG="${KMSGRAB_FFMPEG:-$ROOT/dist/tools/ffmpeg-kmsgrab}"
[[ -x "$FFMPEG" ]] || open_fail "no ffmpeg at $FFMPEG"
DEVICE="${KMSGRAB_DEVICE:-/dev/dri/card0}"
VAAPI="${KMSGRAB_VAAPI:-/dev/dri/renderD128}"
WIDTH="${KMSGRAB_WIDTH:-1920}"
HEIGHT="${KMSGRAB_HEIGHT:-1080}"
FPS="${KMSGRAB_FPS:-30}"
QP="${KMSGRAB_QP:-24}"

# The scanout framebuffer handle is only handed out with this capability; without it ffmpeg
# opens the card and fails at the first frame.
if command -v getcap >/dev/null 2>&1 && ! getcap "$FFMPEG" 2>/dev/null | grep -q cap_sys_admin; then
	open_fail "no capability on $FFMPEG; run: sudo setcap cap_sys_admin+ep $FFMPEG"
fi

CRTC="${KMSGRAB_CRTC:-}"
if [[ -z "$CRTC" ]]; then
	CRTC="$(python3 "$ROOT/scripts/report/kmsgrab_crtc.py" "$DEVICE" 2>/dev/null)" \
		|| open_fail "cannot resolve the display's CRTC"
fi
[[ -n "$CRTC" ]] || open_fail "no CRTC to record"

READY="$OUT.ready"
LOG="$(mktemp "${TMPDIR:-/tmp}/kmsgrab-XXXXXX.log")"
rm -f "$READY" "$OUT"

FFMPEG_PID=""
cleanup() {
	if [[ -n "$FFMPEG_PID" ]]; then
		kill -INT "$FFMPEG_PID" 2>/dev/null || true
		for _ in $(seq 1 60); do
			kill -0 "$FFMPEG_PID" 2>/dev/null || break
			sleep 0.25
		done
		kill -TERM "$FFMPEG_PID" 2>/dev/null || true
		wait "$FFMPEG_PID" 2>/dev/null || true
		FFMPEG_PID=""
	fi
	rm -f "$READY"
	if [[ -s "$OUT" ]]; then
		printf 'record_kmsgrab: %s (CRTC %s)\n' "$OUT" "$CRTC" >&2
	else
		rm -f "$OUT"
		printf 'record_kmsgrab: no video written (CRTC %s)\n' "$CRTC" >&2
	fi
	rm -f "$LOG"
}
trap cleanup EXIT

# Frames stay on the GPU: the import, the scale to the report's frame and the encode are one
# VAAPI chain, so the run costs a few percent of a core instead of a full one.
"$FFMPEG" -hide_banner -nostdin -loglevel warning \
	-device "$DEVICE" -crtc_id "$CRTC" -framerate "$FPS" -f kmsgrab -i - \
	-vaapi_device "$VAAPI" \
	-vf "hwmap=derive_device=vaapi,scale_vaapi=w=$WIDTH:h=$HEIGHT:format=nv12" \
	-c:v h264_vaapi -qp "$QP" -movflags +faststart -y "$OUT" \
	>/dev/null 2>"$LOG" &
FFMPEG_PID=$!

for _ in $(seq 1 80); do
	if [[ -s "$OUT" ]] && [[ "$(stat -c%s "$OUT" 2>/dev/null || echo 0)" -gt 4096 ]] \
		&& kill -0 "$FFMPEG_PID" 2>/dev/null; then
		: > "$READY"
		break
	fi
	kill -0 "$FFMPEG_PID" 2>/dev/null || break
	sleep 0.25
done
if [[ ! -f "$READY" ]]; then
	grep -v 'SIVPE ERROR' "$LOG" 2>/dev/null | tail -n 12 >&2 || true
	open_fail "the encoder never started"
fi

STOP=0
trap 'STOP=1' INT TERM
while [[ "$STOP" -eq 0 ]]; do
	sleep 0.25
done

# The mp4 index is written on a clean stop; SIGINT lets ffmpeg finish it.
kill -INT "$FFMPEG_PID" 2>/dev/null || true
for _ in $(seq 1 60); do
	kill -0 "$FFMPEG_PID" 2>/dev/null || break
	sleep 0.25
done
kill -TERM "$FFMPEG_PID" 2>/dev/null || true
wait "$FFMPEG_PID" 2>/dev/null || true
FFMPEG_PID=""
#!/usr/bin/env bash
# Optional OBS recorder for the perf report.
#
# Usage:
#   scripts/report/record_obs.sh OUTPUT.mp4
#
# The command starts OBS recording and waits. Send it SIGINT/SIGTERM when the run is over; it
# stops OBS, moves the recording to OUTPUT and exits. If OBS is not usable it exits 0 without a
# file, so the caller simply has no video.
#
# Nothing here assumes a machine: the OBS config comes from the Flatpak or the XDG config dir,
# the profile is created in that config, and the output is the caller's path. A local, ignored
# `dist/perf/recorder.env` (or OBS_ENV_FILE) can name the scene:
#   OBS_COLLECTION, OBS_SCENE, OBS_CAPTURE_SOURCE, OBS_HIDDEN_SOURCES
open_fail() {
	printf 'record_obs: %s\n' "$*" >&2
	exit 0
}

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
OUT="${1:-}"
[[ -n "$OUT" ]] || open_fail "no output path"

ENV_FILE="${OBS_ENV_FILE:-$ROOT/dist/perf/recorder.env}"
if [[ -f "$ENV_FILE" ]]; then
	# shellcheck disable=SC1090
	. "$ENV_FILE"
fi

if [[ -z "${OBS_CONFIG:-}" ]]; then
	if flatpak info "${OBS_APP:-com.obsproject.Studio}" >/dev/null 2>&1; then
		OBS_CONFIG="$HOME/.var/app/${OBS_APP:-com.obsproject.Studio}/config/obs-studio"
		OBS_RUN=(flatpak run "${OBS_APP:-com.obsproject.Studio}")
	else
		OBS_CONFIG="${XDG_CONFIG_HOME:-$HOME/.config}/obs-studio"
		OBS_RUN=(obs)
	fi
fi
[[ -d "$OBS_CONFIG" ]] || open_fail "OBS config not found at $OBS_CONFIG"
if ! command -v "${OBS_RUN[0]}" >/dev/null 2>&1; then
	open_fail "OBS command ${OBS_RUN[0]} not found"
fi

OUT_DIR="$(cd "$(dirname "$OUT")" && pwd)" || open_fail "output directory missing"
# The OBS Flatpak has its own /tmp; a record dir outside $HOME would be invisible to it.
case "$OUT_DIR/" in
	"$HOME"/*) REC_BASE="$OUT_DIR" ;;
	*) REC_BASE="$HOME/.cache/unfplap-perf" ;;
esac
mkdir -p "$REC_BASE"
REC_DIR="$REC_BASE/.obs-rec-$$"
mkdir -p "$REC_DIR"
READY="$OUT.ready"
rm -f "$READY"

# A killed OBS leaves sentinel markers and then waits on its safe-mode prompt, never recording.
rm -rf "$OBS_CONFIG/.sentinel"

# An optional scene source to make visible for the run; the user's scene is restored afterwards.
SCENE_BACKUP=""
if [[ -n "${OBS_COLLECTION:-}" ]]; then
	SCENE_FILE="$OBS_CONFIG/basic/scenes/$OBS_COLLECTION.json"
	if [[ -f "$SCENE_FILE" ]]; then
		SCENE_BACKUP="$REC_DIR/scene.json"
		cp "$SCENE_FILE" "$SCENE_BACKUP"
		if [[ -n "${OBS_CAPTURE_SOURCE:-}" ]]; then
			python3 - "$SCENE_FILE" "$OBS_CAPTURE_SOURCE" "${OBS_HIDDEN_SOURCES:-}" "${OBS_SCENE:-}" <<'PY'
import json, sys
path, shown, hidden, only = sys.argv[1], sys.argv[2], set(sys.argv[3].split()), sys.argv[4]
data = json.load(open(path))
# A hidden monitor source still initializes in OBS and can fail its PipeWire buffer, which
# leaves the recording black. Drop the unused sources entirely for the run; the scene backup
# puts them back afterwards.
data["sources"] = [s for s in data.get("sources", []) if s.get("name") not in hidden]
for source in data.get("sources", []):
	if source.get("id") != "scene" and source.get("name") != "Scene":
		continue
	if only and source.get("name") != only:
		continue
	items = source.get("settings", {}).get("items", [])
	items = [i for i in items if i.get("name") not in hidden]
	for item in items:
		if item.get("name") == shown:
			item["visible"] = True
	source.setdefault("settings", {})["items"] = items
json.dump(data, open(path, "w"))
PY
		fi
	fi
fi

# A dedicated OBS profile keeps the report at 1080p30 without touching the user's profile.
PROFILE="${OBS_PROFILE:-unfplap-perf}"
PROFILE_DIR="$OBS_CONFIG/basic/profiles/$PROFILE"
mkdir -p "$PROFILE_DIR"
cat > "$PROFILE_DIR/basic.ini" <<EOF
[General]
Name=$PROFILE

[Output]
Mode=Simple

[SimpleOutput]
FilePath=$REC_DIR
RecFormat2=hybrid_mp4
RecEncoder=x264
RecQuality=Stream
VBitrate=6000
ABitrate=160
UseAdvanced=false
RecTracks=1
StreamEncoder=x264
StreamAudioEncoder=aac
RecAudioEncoder=aac

[Video]
BaseCX=${OBS_WIDTH:-1920}
BaseCY=${OBS_HEIGHT:-1080}
OutputCX=${OBS_WIDTH:-1920}
OutputCY=${OBS_HEIGHT:-1080}
FPSType=0
FPSCommon=${OBS_FPS:-30}
EOF

ARGS=(--profile "$PROFILE" --startrecording --minimize-to-tray --disable-shutdown-check)
[[ -n "${OBS_COLLECTION:-}" ]] && ARGS+=(--collection "$OBS_COLLECTION")
[[ -n "${OBS_SCENE:-}" ]] && ARGS+=(--scene "$OBS_SCENE")

"${OBS_RUN[@]}" "${ARGS[@]}" > "$REC_DIR/obs.log" 2>&1 &
OBS_PID=$!

STOP=0
trap 'STOP=1' INT TERM
for _ in $(seq 1 80); do
	FOUND="$(find "$REC_DIR" -maxdepth 1 -name '*.mp4' -print -quit 2>/dev/null)"
	[[ -n "$FOUND" ]] && break
	sleep 0.25
done
if [[ -n "$FOUND" ]]; then
	: > "$READY"
else
	tail -n 12 "$REC_DIR/obs.log" >&2 || true
	flatpak kill "${OBS_APP:-com.obsproject.Studio}" >/dev/null 2>&1 || kill "$OBS_PID" 2>/dev/null || true
	sleep 1
	[[ -n "$SCENE_BACKUP" ]] && cp "$SCENE_BACKUP" "$SCENE_FILE"
	rm -rf "$REC_DIR"
	open_fail "OBS never started recording"
fi

while [[ "$STOP" -eq 0 ]]; do
	sleep 0.25
done

flatpak kill "${OBS_APP:-com.obsproject.Studio}" >/dev/null 2>&1 || kill "$OBS_PID" 2>/dev/null || true
sleep 2
FILE="$(find "$REC_DIR" -maxdepth 1 -name '*.mp4' -printf '%T@ %p\n' 2>/dev/null | sort -n | tail -1 | cut -d' ' -f2-)"
rm -f "$READY"
if [[ -n "$SCENE_BACKUP" ]]; then
	cp "$SCENE_BACKUP" "$SCENE_FILE"
fi
if [[ -n "$FILE" && -s "$FILE" ]]; then
	mv -f "$FILE" "$OUT"
fi
rm -rf "$REC_DIR"

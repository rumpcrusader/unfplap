#!/usr/bin/env bash
# Run the manual unfplap lab and tee the session to ./last-run.log.
# Usage: ./lab.sh
# Godot 4.5 and python3 must be on PATH. DISPLAY_DRIVER=x11|wayland overrides the default.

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

# A local contract is an explicit opt-in by `pack_assets.sh --local`; the manual labs use it
# automatically so an unuploaded mesh can be tested without prefixing every lab command.
LOCAL_ASSET_CONTRACT="$ROOT/dist/asset_pack.local.json"
if [ -z "${UNFPLAP_ASSET_CONTRACT:-}" ] && [ -f "$LOCAL_ASSET_CONTRACT" ]; then
	export UNFPLAP_ASSET_CONTRACT="$LOCAL_ASSET_CONTRACT"
	printf 'Using local asset contract: %s\n' "$LOCAL_ASSET_CONTRACT"
fi

python3 "$ROOT/scripts/asset_pack.py" verify --root "$ROOT"

# A built pack in the game's mods folder is mounted with file replacement, so its res:// files
# shadow the source. Warn before the session silently tests the old pack.
for pack in "$HOME/.local/share/home-equestria-public/mods/unfplap.pck" \
		"$HOME/.local/share/home-equestria-private/mods/unfplap.pck"; do
	if [ -f "$pack" ]; then
		printf 'warning: %s shadows the source; move it aside to test source edits.\n' "$pack"
	fi
done

display="${DISPLAY_DRIVER:-}"
if [[ -z "$display" ]]; then
	if [[ -n "${WAYLAND_DISPLAY:-}" ]]; then display=wayland; else display=x11; fi
fi

godot --xr-mode off \
	--display-driver "$display" \
	--path "$PROJECT_ROOT" \
	-- --mod-src unfplap \
	--bundled-dir "$BUNDLED_DIR" \
	--skip-title \
	--world-id unfplap-test-world \
	--lab res://mods/unfplap/tools/lab.gd \
	--season=summer \
	2>&1 | tee "$ROOT/last-run.log"

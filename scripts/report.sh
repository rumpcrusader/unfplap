#!/usr/bin/env bash
# Serve the unfplap report (growth, perf, class map) on one port, or write a static copy.
# Development tooling: nothing here ships. Godot is not needed; python3 is.
# Usage: scripts/report.sh [--repo PATH] [--host ADDR] [--port N] [--no-open] [--dump DIR]
#                          [--other-share FRACTION] [--self-test]

set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
exec python3 "$HERE/report/main.py" "$@"

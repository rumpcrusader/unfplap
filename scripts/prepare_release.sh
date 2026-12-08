#!/usr/bin/env bash
# Prepare the mechanical part of a release.
#
#   scripts/prepare_release.sh              -> print the current version, target game and tags
#   scripts/prepare_release.sh 0.3.2        -> bump mod.json and insert the changelog section
#   scripts/prepare_release.sh 0.3.2-rc.1   -> the same for a release candidate
#
# The script refuses a dirty tree, an existing tag, a version that does not increase by SemVer
# precedence, a version that does not match the latest v* tag, a changelog whose top section does
# not match it, and a mod.json game_version that does not match project.godot. It never commits.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

fail() { echo "RELEASE_PREPARE_FAIL $*" >&2; exit 1; }

usage() { sed -n '2,10p' "$0"; }

# Git's version:refname sort puts a candidate above its final release, so pick the latest tag by
# SemVer precedence instead.
last_tag() {
	local tags
	tags="$(git tag --merged HEAD --list 'v[0-9]*')" || return 1
	[ -n "$tags" ] || return 0
	printf '%s\n' "$tags" | python3 -c '
import re
import sys

pattern = re.compile(r"v(\d+)\.(\d+)\.(\d+)(?:-rc\.(\d+))?$")
best = None
for line in sys.stdin:
	tag = line.strip()
	match = pattern.fullmatch(tag)
	if match is None:
		continue
	major, minor, patch, candidate = match.groups()
	key = (int(major), int(minor), int(patch), 1 if candidate is None else 0, int(candidate or 0))
	if best is None or key > best[0]:
		best = (key, tag)
if best is not None:
	print(best[1])
'
}

case "${1:-}" in
	-h|--help) usage; exit 0 ;;
esac
if [ "$#" -gt 1 ]; then fail "usage: scripts/prepare_release.sh [VERSION]"; fi

if [ ! -f "$ROOT/mod.json" ] || [ ! -f "$ROOT/changelog.txt" ]; then
	fail "run from the mod repository root (mod.json and changelog.txt missing)"
fi

LAST_TAG="$(last_tag || true)"

if [ "$#" -eq 0 ]; then
	python3 - "$ROOT" <<'PY'
import json
import pathlib
import sys

root = pathlib.Path(sys.argv[1])
mod = json.loads((root / "mod.json").read_text(encoding="utf-8"))
print("current_version=%s" % mod.get("version", ""))
print("target_game=%s" % mod.get("game_version", ""))
PY
	echo "last_tag=${LAST_TAG:-none}"
	echo "branch=$(git branch --show-current)"
	if [ -n "$LAST_TAG" ]; then
		echo "commits_since=$(git rev-list --count "$LAST_TAG"..HEAD)"
	else
		echo "commits_since=$(git rev-list --count HEAD)"
	fi
	exit 0
fi

VERSION="$1"
[[ "$VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+(-rc\.[0-9]+)?$ ]] || fail "version must be MAJOR.MINOR.PATCH or MAJOR.MINOR.PATCH-rc.N: $VERSION"
[ -f "$ROOT/../../project.godot" ] || fail "run from the mod inside the full game project"
[ -z "$(git status --porcelain)" ] || fail "working tree is not clean"
if git rev-parse --verify --quiet "refs/tags/v$VERSION" >/dev/null; then
	fail "tag v$VERSION already exists"
fi

python3 - "$ROOT" "$VERSION" "$LAST_TAG" <<'PY'
import json
import pathlib
import re
import sys

root = pathlib.Path(sys.argv[1])
version = sys.argv[2]
last_tag = sys.argv[3]
mod_path = root / "mod.json"
changelog_path = root / "changelog.txt"
project_path = root.parent.parent / "project.godot"

def fail(why):
    raise SystemExit("RELEASE_PREPARE_FAIL " + why)

def semver(text):
    match = re.fullmatch(r"(\d+)\.(\d+)\.(\d+)(?:-rc\.(\d+))?", str(text))
    if match is None:
        return None
    major, minor, patch, candidate = match.groups()
    # A stable release sorts above every candidate of the same base; candidates compare by their
    # counter.
    return (int(major), int(minor), int(patch), 1 if candidate is None else 0, int(candidate or 0))

mod = json.loads(mod_path.read_text(encoding="utf-8"))
current = str(mod.get("version", ""))
game_version = str(mod.get("game_version", ""))
if semver(current) is None:
    fail("mod.json version is not semver: %s" % current)
if semver(version) <= semver(current):
    fail("new version %s must be greater than %s" % (version, current))
if not game_version:
    fail("mod.json game_version is empty")
if last_tag and last_tag != "v" + current:
    fail("mod.json version %s does not match the latest release tag %s" % (current, last_tag))

project = project_path.read_text(encoding="utf-8")
match = re.search(r'^config/version="([^"]+)"', project, re.MULTILINE)
if match is None:
    fail("project.godot has no config/version")
project_version = match.group(1)
if project_version != game_version:
    fail("mod.json game_version %s does not match project.godot %s; update compatibility in a separate commit" % (game_version, project_version))

changelog = changelog_path.read_text(encoding="utf-8")
first = next((line.strip() for line in changelog.splitlines() if line.strip()), "")
if first == "v" + version:
    fail("changelog already has a v%s section" % version)
if last_tag and first != last_tag:
    fail("changelog must start with the current release section %s, found %s" % (last_tag, first or "nothing"))

mod["version"] = version
mod_path.write_text(json.dumps(mod, indent="\t", ensure_ascii=False) + "\n", encoding="utf-8")
changelog_path.write_text("v%s\n- TODO\n\n%s" % (version, changelog), encoding="utf-8")
print("RELEASE_PREPARE_EDIT version=%s game_version=%s" % (version, game_version))
PY

echo "RELEASE_PREPARE_OK $VERSION"
if [ -n "$LAST_TAG" ]; then
	echo "Commits since $LAST_TAG:"
	git log --oneline "$LAST_TAG"..HEAD
else
	echo "Commits:"
	git log --oneline
fi
echo "Next: replace the TODO with user-facing bullets, commit mod.json and changelog.txt, then run scripts/check_release.sh."

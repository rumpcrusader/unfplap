#!/usr/bin/env python3
"""Sync the installed game's bundled mods into a source-run mods folder.

Reads the install's mods/bundled/bundled_mods.json, backs up player packs that are the same or older
than the bundled version, copies the bundled .pck files, and preserves the player's file-name
switches in mods.cfg. The backup lives beside the mods folder, outside the loader's scan.

Usage:
  sync_bundled_mods.py [--dry-run] [--install PATH] [--user-mods PATH] [--backup PATH]

The defaults match the standard Linux install (~/HomeEquestria) and user folder
(~/.local/share/home-equestria-public/mods).
"""
from __future__ import annotations

import argparse
import hashlib
import json
import pathlib
import re
import shutil
import sys
import time

ROOT = pathlib.Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT / "scripts"))
from pack_report import pck_entries  # noqa: E402


def numbers(value: str) -> list[int]:
    out: list[int] = []
    for part in str(value).replace("-", ".").split("."):
        try:
            out.append(int(part))
        except ValueError:
            break
    return out


def version_older(a: str, b: str) -> bool:
    x, y = numbers(a), numbers(b)
    if not x or not y:
        return False
    for i in range(max(len(x), len(y))):
        p = x[i] if i < len(x) else 0
        q = y[i] if i < len(y) else 0
        if p != q:
            return p < q
    return False


def sha256(path: pathlib.Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as file:
        for chunk in iter(lambda: file.read(1 << 20), b""):
            digest.update(chunk)
    return digest.hexdigest()


def player_manifest(path: pathlib.Path) -> dict:
    try:
        blobs, _size, _fmt = pck_entries(path)
    except SystemExit:
        return {}
    for name, data in blobs.items():
        if name.startswith("res://"):
            name = name[len("res://"):]
        if name.startswith("mods/") and name.count("/") == 2 and name.endswith("/mod.json"):
            try:
                return json.loads(data.decode("utf-8-sig", "replace"))
            except ValueError:
                return {}
    return {}


def read_disabled(text: str) -> list[str]:
    match = re.search(r"^disabled=PackedStringArray\((.*?)\)\s*$", text, re.M)
    return re.findall(r'"([^"]*)"', match.group(1)) if match else []


def rewrite_cfg(text: str, disabled: list[str], allowed: dict[str, str]) -> str:
    line = "disabled=PackedStringArray(%s)" % ", ".join('"%s"' % name for name in disabled)
    text = re.sub(r"^disabled=PackedStringArray\(.*?\)\s*$", line, text, count=1, flags=re.M)
    if allowed:
        body = ",\n".join('"%s": "%s"' % (key, value) for key, value in sorted(allowed.items()))
        block = "allowed_old={\n%s\n}" % body
    else:
        block = "allowed_old={}"
    return re.sub(r"^allowed_old=\{.*?\}\s*$", block, text, count=1, flags=re.M | re.S)


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--install", default=str(pathlib.Path.home() / "HomeEquestria"))
    parser.add_argument("--user-mods", default=str(pathlib.Path.home() / ".local/share/home-equestria-public/mods"))
    parser.add_argument("--backup", default="")
    parser.add_argument("--dry-run", action="store_true")
    args = parser.parse_args()

    install = pathlib.Path(args.install).expanduser()
    mods = pathlib.Path(args.user_mods).expanduser()
    bundled_dir = install / "mods" / "bundled"
    cfg = mods / "mods.cfg"
    stamp = time.strftime("%Y%m%d-%H%M%S")
    backup = pathlib.Path(args.backup).expanduser() if args.backup else mods.parent / f"mods-backup-{stamp}"

    manifest_path = bundled_dir / "bundled_mods.json"
    if not manifest_path.is_file():
        print("no %s" % manifest_path)
        return 1
    manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
    entries = [m for m in manifest.get("mods", []) if isinstance(m, dict) and m.get("file")]
    bundled = {str(m.get("id", "")): m for m in entries}
    if not bundled:
        print("no bundled entries")
        return 1

    players: dict[str, tuple[pathlib.Path, str]] = {}
    for path in sorted(mods.glob("*.pck")):
        doc = player_manifest(path)
        mid = str(doc.get("id", ""))
        if mid:
            players[mid] = (path, str(doc.get("version", "")))

    moves: list[tuple[pathlib.Path, str, str]] = []
    copies: list[tuple[pathlib.Path, pathlib.Path, dict]] = []
    same: list[tuple[pathlib.Path, str, str]] = []
    keep: list[tuple[pathlib.Path, str, str]] = []
    missing: list[str] = []
    for mid, entry in bundled.items():
        source = bundled_dir / str(entry["file"])
        if not source.is_file():
            missing.append(str(entry["file"]))
            continue
        expected = str(entry.get("sha256", "")).lower()
        if expected and sha256(source) != expected:
            print("sha mismatch, skipping %s" % source.name)
            missing.append(source.name)
            continue
        if mid in players:
            path, version = players[mid]
            if path.name == source.name and expected and sha256(path) == expected:
                same.append((path, mid, version))
            elif version_older(version, str(entry.get("version", ""))) or version == str(entry.get("version", "")):
                moves.append((path, mid, version))
                copies.append((source, mods / source.name, entry))
            else:
                keep.append((path, mid, version))
        else:
            copies.append((source, mods / source.name, entry))

    own = [(path, mid, version) for mid, (path, version) in players.items() if mid not in bundled]
    print("bundled=%d player=%d same=%d move=%d copy=%d keep=%d own=%d missing=%d"
          % (len(bundled), len(players), len(same), len(moves), len(copies), len(keep), len(own), len(missing)))
    for path, mid, version in moves:
        print("  move  %-34s %-22s %s" % (path.name, mid, version))
    for source, target, entry in copies:
        print("  copy  %-34s %-22s %s" % (source.name, entry.get("id", ""), entry.get("version", "")))
    for path, mid, version in keep:
        print("  keep  %-34s %-22s %s (newer)" % (path.name, mid, version))
    for path, mid, version in own:
        print("  own   %-34s %-22s %s" % (path.name, mid, version))
    for name in missing:
        print("  MISSING %s" % name)

    text = cfg.read_text(encoding="utf-8") if cfg.is_file() else "[mods]\n\n"
    disabled = read_disabled(text)
    allowed_match = re.search(r"^allowed_old=\{(.*?)\}\s*$", text, re.M | re.S)
    allowed = dict(re.findall(r'"([^"]+)":\s*"([^"]*)"', allowed_match.group(1))) if allowed_match else {}

    moved = {path.name for path, _mid, _version in moves}
    present = {path.name for path in mods.glob("*.pck") if path.name not in moved}
    present |= {target.name for _source, target, _entry in copies}
    present |= {path.name for path in (install / "mods").glob("*.pck")}
    new_disabled = [name for name in disabled if name in present]
    for _source, target, entry in copies:
        if bool(entry.get("default_on", True)) and not bool(entry.get("debug_only", False)):
            continue
        if target.name not in new_disabled:
            new_disabled.append(target.name)
    new_allowed = {key: value for key, value in allowed.items() if key in present}
    print("disabled: %d -> %d" % (len(disabled), len(new_disabled)))
    print("added disabled:", [name for name in new_disabled if name not in disabled])
    print("removed disabled:", [name for name in disabled if name not in new_disabled])
    print("allowed_old:", allowed, "->", new_allowed)

    if args.dry_run:
        print("DRY RUN")
        return 0

    backup.mkdir(parents=True, exist_ok=True)
    for path, _mid, _version in moves:
        shutil.move(str(path), str(backup / path.name))
    for source, target, _entry in copies:
        shutil.copy2(source, target)
    if cfg.is_file():
        shutil.copy2(cfg, backup / cfg.name)
    cfg.write_text(rewrite_cfg(text, new_disabled, new_allowed), encoding="utf-8")
    print("backup", backup)
    print("done")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())

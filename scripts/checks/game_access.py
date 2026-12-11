"""Base-game access: the deprecated accessors and the autoload literals.

A service or component reads the base game where it uses it. The accessor files are frozen:
no new file, public member or base-game import. The ledger is the freeze and may only shrink.
"""
from __future__ import annotations

import re

from .context import ARCH, load_json, owner_of, read_text, shipped_sources
from .failure import Failure, rel
from .imports import import_literals, is_game_import, resolve_import

GAME_ACCESSORS = ARCH / "game_accessors.json"

FUNC_DECL = re.compile(r"^(?:static )?func ([A-Za-z][A-Za-z0-9_]*)")
CLASS_DECL = re.compile(r"^class ([A-Za-z][A-Za-z0-9_]*)")

# A service or component may name the game's autoloads directly; the entry may too. Shared code
# takes values, and the act and node trees read through service facades and node contracts.
BASE_GAME_AUTOLOADS = ('"/root/Settings"', '"/root/Mods"')


def frozen_surface(text: str, src: str) -> dict[str, list[str]]:
    """The public members and base-game imports one accessor declares."""
    members: list[str] = []
    for line in text.splitlines():
        match = FUNC_DECL.match(line) or CLASS_DECL.match(line)
        if match is None or match.group(1).startswith("_"):
            continue
        members.append(match.group(1))
    imports: set[str] = set()
    for _offset, literal in import_literals(text):
        target = resolve_import(src, literal)
        if is_game_import(target):
            imports.add(target)
    return {"members": sorted(members), "game_imports": sorted(imports)}


def accessor_ledger() -> dict[str, dict[str, list[str]]]:
    return load_json(GAME_ACCESSORS, {"accessors": {}}).get("accessors", {})


def accessor_ledger_problems(current: dict[str, dict[str, list[str]]],
        ledger: dict[str, dict[str, list[str]]]) -> list[str]:
    """The freeze's two directions: a new accessor, member or import, or a stale ledger row."""
    out: list[str] = []
    for name in sorted(set(current) - set(ledger)):
        out.append("%s: new game.gd accessor: read the base game where it is used" % name)
    for name in sorted(set(ledger) - set(current)):
        out.append("%s: stale game_accessors ledger row: remove it" % name)
    for name in sorted(set(current) & set(ledger)):
        now = current[name]
        was = ledger[name]
        for member in sorted(set(now.get("members", [])) - set(was.get("members", []))):
            out.append("%s: new member %s in a deprecated accessor: read it where it is used"
                       % (name, member))
        for member in sorted(set(was.get("members", [])) - set(now.get("members", []))):
            out.append("%s: stale frozen member %s: remove its ledger row" % (name, member))
        for path in sorted(set(now.get("game_imports", [])) - set(was.get("game_imports", []))):
            out.append("%s: new base-game import %s in a deprecated accessor: read it where it is "
                       "used" % (name, path))
        for path in sorted(set(was.get("game_imports", [])) - set(now.get("game_imports", []))):
            out.append("%s: stale base-game import %s: remove its ledger row" % (name, path))
    return out


def check_game_accessors(failure: Failure) -> None:
    """A deprecated accessor is frozen: no new file, public member or base-game import."""
    current: dict[str, dict[str, list[str]]] = {}
    for path in shipped_sources():
        if path.name != "game.gd":
            continue
        name = rel(path)
        current[name] = frozen_surface(read_text(str(path)), name)
    for message in accessor_ledger_problems(current, accessor_ledger()):
        failure.add(message)


def autoload_allowed(src: str) -> bool:
    """A service or component reads the base game directly; the entry keeps its own wiring."""
    if src == "main.gd":
        return True
    owner = owner_of(src)
    return owner is not None and owner.kind in ("service", "component")


def autoload_problems(src: str, text: str) -> list[str]:
    """The base-game autoload literals one file names outside the direct-access rule."""
    if autoload_allowed(src):
        return []
    return ["names the base-game autoload %s: a service or component reads it directly; "
            "shared takes values and the act/node trees use a facade" % literal
            for literal in BASE_GAME_AUTOLOADS if literal in text]


def check_autoloads(failure: Failure) -> None:
    """Only a service or component names a base-game autoload directly."""
    for path in shipped_sources():
        src = rel(path)
        for message in autoload_problems(src, read_text(str(path))):
            failure.add("%s %s" % (src, message))

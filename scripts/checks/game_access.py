"""Base-game access: no accessor file and the autoload literals.

A service or component reads the base game where it uses it. A `game.gd` accessor is refused.
"""
from __future__ import annotations

from pathlib import Path

from .context import owner_of, read_text, shipped_sources
from .failure import Failure, rel

# A service or component may name the game's autoloads directly; the entry may too. Shared code
# takes values, and the act and node trees read through service facades and node contracts.
BASE_GAME_AUTOLOADS = ('"/root/Settings"', '"/root/Mods"')


def check_game_accessors(failure: Failure, sources: list[Path] | None = None) -> None:
    """A game.gd accessor does not exist: read the base game where it is used."""
    for path in shipped_sources() if sources is None else sources:
        if path.name == "game.gd":
            failure.add("%s: game.gd accessor: read the base game where it is used" % rel(path))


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

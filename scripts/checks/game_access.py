"""Base-game access: no accessor file and the autoload literals.

The gate still permits any service or component; the documented rule is Core-only, and tightening
that waits for the migration. A `game.gd` accessor is refused.
"""
from __future__ import annotations

from pathlib import Path

from .context import owner_of, read_text, shipped_sources
from .failure import Failure, rel

# The gate still permits any service or component to name the game's autoloads directly; the entry
# may too. The documented rule is Core-only, and tightening that waits for the migration. Shared
# code takes values, and the act and nodes read through service facades and node contracts.
BASE_GAME_AUTOLOADS = ('"/root/Settings"', '"/root/Mods"')


def check_game_accessors(failure: Failure, sources: list[Path] | None = None) -> None:
    """A game.gd accessor does not exist: read the base game where it is used."""
    for path in shipped_sources() if sources is None else sources:
        if path.name == "game.gd":
            failure.add("%s: game.gd accessor: read the base game where it is used" % rel(path))


def autoload_allowed(src: str) -> bool:
    """The gate still permits any service or component; the entry keeps its own wiring."""
    if src == "main.gd":
        return True
    owner = owner_of(src)
    return owner is not None and owner.kind in ("service", "component")


def autoload_problems(src: str, text: str) -> list[str]:
    """The base-game autoload literals one file names outside the direct-access rule."""
    if autoload_allowed(src):
        return []
    return ["names the base-game autoload %s: the gate still permits any service or component; "
            "shared takes values and the act/nodes use a facade" % literal
            for literal in BASE_GAME_AUTOLOADS if literal in text]


def check_autoloads(failure: Failure) -> None:
    """The gate still permits any service or component to name a base-game autoload directly."""
    for path in shipped_sources():
        src = rel(path)
        for message in autoload_problems(src, read_text(str(path))):
            failure.add("%s %s" % (src, message))

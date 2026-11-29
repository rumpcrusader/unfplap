"""The one import scanner: every preload, load and extends literal, resolved against its file.

The graph, the cross-scope rule and the re-export scan share this resolver, so a relative path, a
single quote or a call split across lines names the same target as the canonical `res://` spelling.
"""
from __future__ import annotations

import posixpath
import re

from .text import line_of, mask_comments

MOD_PREFIX = "res://mods/unfplap/"
GAME_PREFIXES = ("res://world/", "res://player/")

_CALL = re.compile(
    r"(?<![\w.])(?:preload|load|ResourceLoader\s*\.\s*load)\s*\(\s*"
    r'(?:"([^"]+)"|\'([^\']+)\')\s*\)')
_EXTENDS = re.compile(
    r'^[ \t]*(?:class[ \t]+\w+[ \t]+)?extends[ \t]+(?:"([^"]+)"|\'([^\']+)\')',
    re.MULTILINE)
_ALIAS = re.compile(
    r"^(?:const|static var)\s+(\w+)\s*(?::\s*[\w.\[\]]+\s*)?(?::=|=)\s*"
    r'preload\s*\(\s*(?:"([^"]+)"|\'([^\']+)\')\s*\)',
    re.MULTILINE)
_LOAD = re.compile(r"(?<![\w.])(?:load|ResourceLoader\s*\.\s*load)\s*\(([^)]*)\)")
_ACT_LITERAL = re.compile(r'["\']res://mods/unfplap/act/')


def import_literals(text: str) -> list[tuple[int, str]]:
    """Every script import literal and its offset, comments masked first."""
    code = mask_comments(text)
    found = [(match.start(), match.group(1) or match.group(2))
             for match in _CALL.finditer(code)]
    found += [(match.start(), match.group(1) or match.group(2))
              for match in _EXTENDS.finditer(code)]
    return sorted(found)


def preload_aliases(text: str) -> dict[str, str]:
    """The `const NAME := preload(...)` aliases in one source, unresolved."""
    return {match.group(1): match.group(2) or match.group(3)
            for match in _ALIAS.finditer(mask_comments(text))}


def resolve_import(src: str, literal: str) -> str:
    """Resolve one literal against its source: a mod path, a game path, or the literal as given."""
    if literal.startswith(MOD_PREFIX):
        return posixpath.normpath(literal[len(MOD_PREFIX):])
    if literal.startswith(("res://", "user://")):
        return literal
    return posixpath.normpath(posixpath.join(posixpath.dirname(src), literal))


def is_mod_import(target: str) -> bool:
    return not target.startswith(("res://", "user://")) and target.endswith(".gd")


def is_game_import(target: str) -> bool:
    return target.startswith(GAME_PREFIXES) and target.endswith(".gd")


def dynamic_act_loads(text: str) -> list[int]:
    """The lines of a `load(...)` whose argument builds an act path instead of naming a literal."""
    code = mask_comments(text)
    out: list[int] = []
    for match in _LOAD.finditer(code):
        argument = match.group(1)
        if not _ACT_LITERAL.search(argument):
            continue
        if re.fullmatch(r'\s*["\'][^"\']+["\']\s*', argument):
            continue
        out.append(line_of(code, match.start()))
    return out

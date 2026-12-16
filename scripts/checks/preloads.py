"""The top preload block, the dependency manifest every script declares."""
from __future__ import annotations

import re

from .context import all_sources, read_text
from .failure import Failure, rel
from .imports import MOD_PREFIX, import_literals, project_target
from .text import GD_CONST, GD_LITERAL, LOAD_CALL, PRELOAD_CALL, _bracket_delta, _code_part, line_of


def _top_level_const_lines(lines: list[str]) -> set[int]:
    """Line indexes inside a top-level `const` declaration, its value table included.

    A cue or shader table is data: its entries are asset preloads, not the script dependency
    manifest the leading block carries.
    """
    out: set[int] = set()
    depth = 0
    tracking = False
    for index, line in enumerate(lines):
        code = _code_part(line)
        if not tracking:
            if depth == 0 and code.startswith("const "):
                tracking = True
            else:
                continue
        out.add(index)
        depth += _bracket_delta(code)
        if depth <= 0:
            depth = 0
            tracking = False
    return out


def _asset_literal(argument: str) -> bool:
    """True for a literal `preload("...")` of something that is not a script."""
    match = re.match(r'\s*"([^"]+)"', argument)
    return bool(match) and not match.group(1).endswith(".gd")


def preload_block_problems(text: str) -> list[tuple[int, str]]:
    """Where a script breaks the top preload block: a late or nested ``preload()`` of a script and
    a script ``load()``. The block is the contiguous top-level const region below the doc header.

    A table of asset preloads in a top-level const is cue or shader data, not a script dependency,
    so it stays legal outside the block. Asset ``load(path)``, ``ANATOMY.MEMBER`` and a `.load()`
    method stay legal: only a script is a dependency the preload graph must carry.
    """
    lines = text.splitlines()
    out: list[tuple[int, str]] = []
    cursor = 0
    while cursor < len(lines) and (not lines[cursor].strip() or lines[cursor].startswith("@")):
        cursor += 1
    if cursor < len(lines) and lines[cursor].startswith("extends "):
        cursor += 1
    # The first `##` block before any other declaration is the file's doc header. A preload
    # above it is outside the block even though it is a top-level const.
    probe = cursor
    header_at = None
    while probe < len(lines):
        line = lines[probe]
        if not line.strip() or line.lstrip().startswith("#"):
            probe += 1
            continue
        if line.startswith("const "):
            probe += 1
            continue
        break
    for at in range(cursor, probe):
        if lines[at].startswith("##"):
            header_at = at
            break
    if header_at is not None:
        cursor = header_at
        while cursor < len(lines) and lines[cursor].startswith("##"):
            cursor += 1

    allowed: set[int] = set()
    while cursor < len(lines):
        line = lines[cursor]
        if not line.strip() or line.lstrip().startswith("#"):
            cursor += 1
            continue
        if not (line.startswith("const ")
                or (line.startswith("static var ") and PRELOAD_CALL.search(_code_part(line)))):
            break
        start = cursor
        depth = _bracket_delta(line)
        while depth > 0 or lines[cursor].rstrip().endswith("\\"):
            if cursor + 1 >= len(lines):
                break
            cursor += 1
            depth += _bracket_delta(lines[cursor])
        if any(PRELOAD_CALL.search(_code_part(lines[at])) for at in range(start, cursor + 1)):
            allowed.update(range(start, cursor + 1))
        cursor += 1

    tables = _top_level_const_lines(lines)
    for number, line in enumerate(lines, start=1):
        code = _code_part(line)
        for match in PRELOAD_CALL.finditer(code):
            if number - 1 in allowed:
                continue
            if number - 1 in tables and _asset_literal(code[match.end():]):
                continue
            out.append((number, "preload() outside the leading const block: declare every "
                               "script dependency directly below the doc header"))

    scripts = {match.group(1) for match in GD_CONST.finditer(text)}
    for number, line in enumerate(lines, start=1):
        code = _code_part(line)
        for match in LOAD_CALL.finditer(code):
            argument = code[match.end():].strip()
            literal = GD_LITERAL.match(argument)
            if literal:
                out.append((number, "load() of the script %s: preload it as a top-level const"
                            % literal.group(1)))
                continue
            name = re.match(r"([A-Za-z_]\w*)\s*[,)]", argument)
            if name and name.group(1) in scripts:
                out.append((number, "load() of the script const %s: preload it and call new()"
                            % name.group(1)))
    return out


def external_import_problems(path: str, text: str) -> list[tuple[int, str]]:
    """An import outside this mod is named by its full path; everything else is internal.

    The test is the resolved target, not a list of allowed prefixes: `res://mods/unfplap/` is the
    whole inside, and the base game, another mod or an addon are all outside it.
    """
    out: list[tuple[int, str]] = []
    for offset, literal in import_literals(text):
        if literal.startswith(("res://", "user://")):
            continue
        if project_target(path, literal).startswith(MOD_PREFIX):
            continue
        out.append((line_of(text, offset),
                    "a preload outside the mod uses its full path: %s" % literal))
    return out


def check_preloads(failure: Failure) -> None:
    for path in all_sources():
        text = read_text(str(path))
        problems = [(number, message) for number, message in preload_block_problems(text)]
        problems += external_import_problems(rel(path), text)
        for number, message in problems:
            failure.add("%s:%d %s" % (rel(path), number, message))

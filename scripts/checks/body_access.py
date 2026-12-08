"""The body-access report: raw presented-body escapes outside the body package.

The first stage is advisory. It reports the act tree's remaining raw handle accesses and compares
them with a baseline ledger; it does not fail the build. The ledger is the migration list and may
only shrink before the check is promoted to enforcement.
"""
from __future__ import annotations

import json
import re

from .context import ARCH, ROOT, load_json, read_text
from .failure import Failure, rel
from .imports import preload_aliases, resolve_import
from .text import line_of, mask_comments

BODY_ACCESS = ARCH / "body_access.json"
BODY_HANDLE = "body/handle.gd"
PLAYER_BODY = "body/player_body.gd"
BODY_SESSION = "act/body/session.gd"

BODY_METHODS = ("node", "anatomy", "affection")
PLAYER_METHODS = ("node", "rig", "visible_body", "anatomy", "affection")

# The act context fields and the body-session reads that always mean a body handle.
BODY_RECEIVERS = {
    "ctx.mare", "_ctx.mare", "_ctx().mare", "context.mare",
    "session.mare()", "body_session.mare()", "ctx.body_session.mare()",
    "_ctx.body_session.mare()", "context.body_session.mare()",
}
PLAYER_RECEIVERS = {
    "ctx.player", "_ctx.player", "_ctx().player", "context.player",
    "session.player()", "body_session.player()", "ctx.body_session.player()",
    "_ctx.body_session.player()", "context.body_session.player()",
}

REASONS = {
    "body.node": "The body node is still handed to a stock scene API; waits for a typed body action.",
    "player.node": "The player node is still read directly; waits for a typed player action.",
    "player.rig": "The game rig is still the direct target of a player-side API; waits for a typed player action.",
    "player.visible_body": "The stock affection or pose API takes the visible body node; waits for a typed action.",
    "body.anatomy": "The anatomy node is still read directly; waits for a typed anatomy handle.",
    "player.anatomy": "The player anatomy node is still read directly; waits for a typed anatomy handle.",
    "body.affection": "The stock affection attachment is still read directly; waits for a typed affection handle.",
    "player.affection": "The stock affection attachment is still read directly; waits for a typed affection handle.",
}


def body_access_path_allowed(path: str) -> bool:
    """The body package, tests and tools are outside the report."""
    return path.startswith(("body/", "act/body/", "tests/", "tools/"))


def _aliases(path: str, text: str) -> dict[str, str]:
    return {
        alias: resolve_import(path, literal)
        for alias, literal in preload_aliases(text).items()
    }


def _receiver_names(path: str, text: str) -> tuple[set[str], set[str]]:
    """The body and player handle receivers named by declarations, params and simple locals."""
    code = mask_comments(text)
    aliases = _aliases(path, text)
    body_types = {alias for alias, target in aliases.items() if target == BODY_HANDLE}
    player_types = {alias for alias, target in aliases.items() if target == PLAYER_BODY}
    session_types = {alias for alias, target in aliases.items() if target == BODY_SESSION}

    body_names = set(BODY_RECEIVERS)
    player_names = set(PLAYER_RECEIVERS)
    session_names: set[str] = set()

    typed = tuple(sorted(body_types | player_types | session_types))
    if typed:
        pattern = re.compile(
            r"\b(\w+)\s*:\s*(%s)\b" % "|".join(re.escape(name) for name in typed))
        for match in pattern.finditer(code):
            name = match.group(1)
            kind = match.group(2)
            if kind in body_types:
                body_names.add(name)
            elif kind in player_types:
                player_names.add(name)
            else:
                session_names.add(name)
    for name in session_names:
        body_names.add(name + ".mare()")
        player_names.add(name + ".player()")

    if typed:
        returns = re.compile(
            r"^func\s+(\w+)\([^)]*\)\s*->\s*(%s):" % "|".join(
                re.escape(name) for name in typed), re.MULTILINE)
        for match in returns.finditer(code):
            name = match.group(1)
            kind = match.group(2)
            if kind in body_types:
                body_names.add(name + "()")
            elif kind in player_types:
                player_names.add(name + "()")

    inferred = re.compile(r"\bvar\s+(\w+)\s*:=\s*([^\n]+)")
    for match in inferred.finditer(code):
        name = match.group(1)
        value = match.group(2).strip()
        head = re.split(r"\s+(?:if|else)\s+", value, maxsplit=1)[0].strip()
        if head in body_names:
            body_names.add(name)
        elif head in player_names:
            player_names.add(name)
        elif head in session_names:
            session_names.add(name)
            body_names.add(name + ".mare()")
            player_names.add(name + ".player()")
    return body_names, player_names


def access_rows(path: str, text: str) -> list[dict[str, object]]:
    """Every high-confidence raw body access in one source, with its line and sample."""
    code = mask_comments(text)
    lines = text.splitlines()
    body_names, player_names = _receiver_names(path, text)
    receivers = sorted(body_names | player_names, key=len, reverse=True)
    rows: list[dict[str, object]] = []
    seen: set[tuple[str, int, str]] = set()
    for receiver in receivers:
        methods = PLAYER_METHODS if receiver in player_names else BODY_METHODS
        owner = "player" if receiver in player_names else "body"
        for method in methods:
            pattern = re.compile(
                r"(?<![\w.])%s\.%s\s*\(" % (re.escape(receiver), re.escape(method)))
            for match in pattern.finditer(code):
                line = line_of(code, match.start())
                access = "%s.%s" % (owner, method)
                key = (path, line, access)
                if key in seen:
                    continue
                seen.add(key)
                rows.append({
                    "from": path,
                    "line": line,
                    "access": access,
                    "sample": lines[line - 1].strip() if 0 < line <= len(lines) else "",
                })
    return sorted(rows, key=lambda row: (str(row["from"]), int(row["line"]),
                                         str(row["access"])))


def scan_body_access() -> list[dict[str, object]]:
    """The act tree's raw accesses outside the body package."""
    rows: list[dict[str, object]] = []
    for path in sorted((ROOT / "act").rglob("*.gd")):
        name = rel(path)
        if body_access_path_allowed(name):
            continue
        rows.extend(access_rows(name, read_text(str(path))))
    return rows


def body_access_keys(rows: list[dict[str, object]]) -> set[tuple[str, str]]:
    return {(str(row["from"]), str(row["access"])) for row in rows}


def body_access_diff(current: set[tuple[str, str]],
                     ledger: set[tuple[str, str]]) -> tuple[list[tuple[str, str]],
                                                             list[tuple[str, str]]]:
    """The current accesses missing from the ledger and the ledger rows no longer present."""
    return sorted(current - ledger), sorted(ledger - current)


def body_access_ledger_rows(rows: list[dict[str, object]]) -> list[dict[str, str]]:
    """One reviewed row per file and access kind; line numbers stay out of the ledger."""
    found: dict[tuple[str, str], dict[str, str]] = {}
    for row in rows:
        key = (str(row["from"]), str(row["access"]))
        if key in found:
            continue
        found[key] = {
            "from": key[0],
            "access": key[1],
            "reason": REASONS.get(key[1], "Existing raw body access; waits for a typed body action."),
            "expires": "next-review",
        }
    return [found[key] for key in sorted(found)]


def check_body_access(_failure: Failure) -> int:
    """Soft report: print new/stale rows and the summary, never add a failure."""
    rows = scan_body_access()
    saved = load_json(BODY_ACCESS, {"accesses": []}).get("accesses", [])
    ledger = {
        (str(row.get("from", "")), str(row.get("access", "")))
        for row in saved if isinstance(row, dict)
    }
    current = body_access_keys(rows)
    new, stale = body_access_diff(current, ledger)
    first = {(str(row["from"]), str(row["access"])): row for row in rows}
    for key in new:
        row = first.get(key)
        if row is not None:
            print("BODY_ACCESS_NEW %s:%d %s" % (
                key[0], int(row["line"]), key[1]))
        else:
            print("BODY_ACCESS_NEW %s %s" % key)
    for key in stale:
        print("BODY_ACCESS_STALE %s %s" % key)
    print("BODY_ACCESS occurrences=%d rows=%d ledger=%d new=%d stale=%d" % (
        len(rows), len(current), len(ledger), len(new), len(stale)))
    return len(current)


def audit_body_access() -> None:
    print(json.dumps({"accesses": scan_body_access()}, indent=2))


def write_body_access() -> None:
    rows = body_access_ledger_rows(scan_body_access())
    BODY_ACCESS.write_text(json.dumps({"accesses": rows}, indent=2) + "\n", encoding="utf-8")
    print("ARCH_BODY_ACCESS_WRITTEN entries=%d" % len(rows))

"""The preload graph: edges, layer and owner rules, re-exports and the exception ledger."""
from __future__ import annotations

import json
import re

from .components import component_edge_allowed, component_target_kind
from .context import (
    ARCH,
    EXCEPTIONS,
    ROOT,
    SERVICES,
    Owner,
    component_table,
    load_json,
    owner_of,
    read_text,
    shipped_sources,
)
from .failure import Failure
from .imports import (
    import_literals,
    is_external_import,
    is_game_import,
    is_mod_import,
    preload_aliases,
    resolve_import,
)
from .text import _code_lines

# The gate is still wider than the documented Core-only rule: any service or component may import
# the base game until the migration tightens it. Shared code takes values, and the act and the nodes
# read through service facades and node contracts; a `game.gd` accessor is refused by
# `game_access.py`, not by the import rule.
BASE_GAME_OWNERS = ("service", "component")

# The Act node is the only file of the act tree another owner may name; the rest are its parts.
# The log sink: each file's `L` is a view handle, never a preload const another file re-exports.
LOG_MODULE = "shared/log.gd"


def is_game(path: str) -> bool:
    return path.startswith("res://world/") or path.startswith("res://player/")


def scan_edges() -> set[tuple[str, str]]:
    edges: set[tuple[str, str]] = set()
    for path in shipped_sources():
        text = read_text(str(path))
        src = path.relative_to(ROOT).as_posix()
        for _offset, literal in import_literals(text):
            target = resolve_import(src, literal)
            if is_mod_import(target) or is_game_import(target) or is_external_import(target):
                edges.add((src, target))
    return edges


def edge_kind(src: str, tgt: str) -> tuple[str, Owner | None, Owner | None]:
    so = owner_of(src)
    to = owner_of(tgt)
    if is_game(tgt):
        return "game", so, None
    if to is None:
        return "external", so, None
    if so and to and so.id == to.id:
        return "self", so, to
    if to.kind == "component":
        component = component_table().get(to.id)
        public = component.public if component is not None else frozenset()
        return component_target_kind(tgt, public), so, to
    if to.kind == "service":
        return ("service-private" if to.private else "service"), so, to
    if to.kind == "shared":
        return "shared", so, to
    # A node or the act module is public only through its `public` files; the rest are its parts.
    if to.kind == "node":
        return ("node-private" if to.private else "node"), so, to
    if to.kind == "act":
        return ("act-private" if to.private else "act"), so, to
    if to.kind == "orchestrator":
        return "host", so, to
    return "external", so, to


def is_allowed(src: str, tgt: str) -> tuple[bool, str, Owner | None, Owner | None]:
    kind, so, to = edge_kind(src, tgt)
    # The act tree is public only through its contract: no orchestrator, service or node may
    # preload a part, even when the ledger would let the owner through.
    if kind == "act-private":
        return False, kind, so, to
    # A component is public only through its reviewed files; every other file is private.
    if kind == "component-private":
        return False, kind, so, to
    # The gate still permits any service or component to read the base game; the documented rule
    # is Core-only and the migration has not tightened this yet. Shared code and the act/nodes read
    # through facades and contracts.
    if kind == "game" and (so is None or so.kind not in BASE_GAME_OWNERS):
        return False, kind, so, to
    if so is None or to is None:
        return True, kind, so, to
    if so.kind == "orchestrator":
        return True, kind, so, to

    # A component reads service facades, node contracts, shared data and other public
    # components; it never reads a private file of another owner.
    if so.kind == "component":
        return component_edge_allowed(kind), kind, so, to

    # Anatomy is a presentation leaf: every file reads the world facade, identity, settings, the
    # cross-mod extension registry, shared data and another component's public files; it never
    # reads a domain service, and outside files may preload only its public core or a node contract.
    if so.id == "anatomy":
        if kind in ("self", "shared", "component"):
            return True, kind, so, to
        if kind == "node":
            return True, kind, so, to
        if kind == "service" and to is not None \
                and to.id in ("config", "world", "extensions"):
            return True, kind, so, to
        return False, kind, so, to
    # A node reads service facades, shared data, its own files and another node's files. It
    # never reads another service's private file or the act's parts.
    if so.kind == "node":
        if kind in ("self", "service", "service-private", "node", "node-private",
                    "shared", "component"):
            return True, kind, so, to
        return False, kind, so, to
    # The act node reads service facades and their typed helpers, nodes, components, shared
    # data and its own parts. It never reads another service's internals across a lifetime boundary;
    # the cross-side rule names that edge.
    if so.kind == "act":
        if kind in ("self", "service", "service-private", "node", "node-private",
                    "shared", "component"):
            return True, kind, so, to
        return False, kind, so, to
    if so.kind == "shared":
        # A shared module takes its values as arguments: it reads no base-game script and no
        # service, but a component owns its own model, so its public files are readable.
        if kind in ("shared", "self", "component"):
            return True, kind, so, to
        return False, kind, so, to
    if so.kind == "service":
        # Settings depends on no domain service; its own file, shared data and base-game import
        # are other edge kinds.
        if so.id == "config" and to.kind in ("service", "node", "act") and to.id != "config":
            return False, "layer", so, to
        if kind in ("self", "service", "shared", "component"):
            # Config and world do not read each other's facade.
            if so.id == "world" and to.id == "config":
                return False, "layer", so, to
            return True, kind, so, to
        # A service names a node contract as a typed handle; it never reads the act, which is
        # reachable only from the entry and the debug contract.
        if kind == "node":
            return True, kind, so, to
        if kind == "act" and so.id == "debug":
            return True, kind, so, to
        return False, kind, so, to
    return True, kind, so, to


def reexport_rows(text_of: dict[str, str], aliases: dict[str, dict[str, str]]) -> list[dict[str, str]]:
    """The cross-module preload-const reach-throughs in one resolved alias map.

    Enums, nested classes and plain consts stay reachable; only a preload const is a re-export,
    and a re-export is either removed or carried by the exception ledger. The per-file log view is
    a static handle rather than a preload const, so `<module>.L` is a member read, not a re-export.
    """
    found: dict[tuple[str, str, str], dict[str, str]] = {}
    for src, consts in aliases.items():
        for alias, target in consts.items():
            for const, const_target in aliases.get(target, {}).items():
                if const == "L" and const_target == LOG_MODULE:
                    continue
                if not re.search(r"(?<![\w.])%s\.%s\b" % (re.escape(alias), re.escape(const)),
                                 text_of.get(src, "")):
                    continue
                owner = owner_of(src)
                found[(src, const_target, "re-export")] = {
                    "from": src,
                    "to": const_target,
                    "kind": "re-export",
                    "owner": owner.id if owner else "",
                    "reason": "separation of concerns; deferred",
                    "expires": "next-review",
                }
    return [found[key] for key in sorted(found)]


def scan_reexports() -> list[dict[str, str]]:
    text_of: dict[str, str] = {}
    aliases: dict[str, dict[str, str]] = {}
    for path in shipped_sources():
        name = path.relative_to(ROOT).as_posix()
        raw = read_text(str(path))
        text_of[name] = _code_lines(raw)
        aliases[name] = {
            alias: resolve_import(name, target)
            for alias, target in preload_aliases(raw).items()
        }
    return reexport_rows(text_of, aliases)


def scan_violations() -> list[dict[str, str]]:
    found: dict[tuple[str, str, str], dict[str, str]] = {}
    for src, tgt in sorted(scan_edges()):
        ok, kind, so, to = is_allowed(src, tgt)
        if ok:
            continue
        row_kind = "game-import" if kind == "game" else kind
        row = {
            "from": src,
            "to": tgt,
            "kind": row_kind,
            "owner": so.id if so else "",
            "reason": "a new boundary exception; name the fix it waits for",
            "expires": "next-review",
        }
        if row_kind == "game-import":
            row["reason"] = ("base-game import outside a service or component; the gate is still "
                             "wider than the Core-only rule, and shared/act/nodes keep their "
                             "contracts")
            row.pop("expires", None)
        found[(src, tgt, row_kind)] = row
    for row in scan_reexports():
        found[exception_key(row)] = row
    return [found[key] for key in sorted(found)]


def exception_key(row: dict) -> tuple[str, str, str]:
    return (str(row.get("from", "")), str(row.get("to", "")), str(row.get("kind", "")))


def check_exceptions(failure: Failure, violations: list[dict[str, str]]) -> int:
    rows = load_json(EXCEPTIONS, {"exceptions": []}).get("exceptions", [])
    allowed = {exception_key(row) for row in rows}
    current = {exception_key(row) for row in violations}
    for key in sorted(allowed - current):
        failure.add("stale architecture exception: %s -> %s (%s)" % key)
    for key in sorted(current - allowed):
        failure.add("new architecture violation: %s -> %s (%s)" % key)
    return len(rows)


def graph() -> None:
    print("graph TD")
    for sid in SERVICES:
        print('  %s["%s"]' % (sid, sid))
    for src, tgt in sorted(scan_edges()):
        so = owner_of(src)
        to = owner_of(tgt)
        if so is None or to is None or so.kind != "service" or to.kind != "service":
            continue
        if so.id == to.id:
            continue
        print("  %s --> %s" % (so.id, to.id))


def write_exceptions() -> None:
    """Merge the current violations into the ledger, keeping a still-live row verbatim."""
    ARCH.mkdir(exist_ok=True)
    saved = {
        exception_key(row): row
        for row in load_json(EXCEPTIONS, {"exceptions": []}).get("exceptions", [])
    }
    rows = [saved.get(exception_key(row), row) for row in scan_violations()]
    EXCEPTIONS.write_text(json.dumps({"exceptions": rows}, indent=2) + "\n", encoding="utf-8")
    print("ARCH_EXCEPTIONS_WRITTEN entries=%d" % len(rows))
    for row in rows:
        print("  %s -> %s (%s)" % (row["from"], row["to"], row["kind"]))

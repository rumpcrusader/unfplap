"""The preload graph: edges, layer and owner rules, re-exports and the exception ledger."""
from __future__ import annotations

import json
import re

from .components import component_edge_allowed, component_target_kind
from .context import (
    ARCH,
    ACT_ROOT,
    EXCEPTIONS,
    ROOT,
    SERVICES,
    Owner,
    component_table,
    is_node_contract,
    load_json,
    owner_of,
    read_text,
    shipped_sources,
)
from .failure import Failure
from .imports import (
    import_literals,
    is_game_import,
    is_mod_import,
    preload_aliases,
    resolve_import,
)
from .text import _code_lines

# Service files another owner may extend or preload as a documented extension point. The source
# base is a provider contract, not a second facade; the world handles are the typed view of the
# scene entry; the anatomy locator is the node tree's public entry the entry constructs and hands
# to the roster, the nodes and the Act.
PUBLIC_SERVICE_FILES = {"body_change/source.gd", "world/handles.gd"}
PUBLIC_NODE_FILES = {"anatomy/api.gd"}
# Base-game imports are direct in a service or component. Shared code takes values, and the act and
# the node trees read through service facades and node contracts; a `game.gd` accessor is refused by
# `game_access.py`, not by the import rule.
BASE_GAME_OWNERS = ("service", "component")

# The Act node is the only file of the act tree another owner may name; the rest are its parts.
ACT_NODE = ACT_ROOT + "/node.gd"
# The log sink: each file's `L` is a view handle, never a preload const another file re-exports.
LOG_MODULE = "shared/log.gd"


def is_game(path: str) -> bool:
    return path.startswith("res://world/") or path.startswith("res://player/")


def game_rel(path: str) -> str:
    return path


def scan_edges() -> set[tuple[str, str]]:
    edges: set[tuple[str, str]] = set()
    for path in shipped_sources():
        text = read_text(str(path))
        src = path.relative_to(ROOT).as_posix()
        for _offset, literal in import_literals(text):
            target = resolve_import(src, literal)
            if is_mod_import(target) or is_game_import(target):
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
        if tgt in PUBLIC_SERVICE_FILES:
            return "service", so, to
        return ("service-private" if to.private else "service"), so, to
    if to.kind == "shared":
        return "shared", so, to
    # A node tree or the act tree is public only through its contract; the files below it are its
    # own parts.
    if to.kind == "node":
        if is_node_contract(tgt) or tgt in PUBLIC_NODE_FILES:
            return "node", so, to
        return "node-private", so, to
    if to.kind == "act":
        return ("act" if tgt == ACT_NODE else "act-private"), so, to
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
    # A service or component reads the base game where it uses it. Shared code and the act/node
    # trees read through facades and contracts.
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

    # Anatomy is a presentation leaf: every file reads the world facade, identity, settings,
    # shared data and another component's public files; it never reads a domain service, and
    # outside files may preload only its public core or a node contract.
    if so.id == "anatomy":
        if kind in ("self", "shared", "component"):
            return True, kind, so, to
        if kind == "node":
            return True, kind, so, to
        if kind == "service" and to is not None \
                and to.id in ("config", "world"):
            return True, kind, so, to
        return False, kind, so, to
    # A node tree reads service facades, shared data, its own files and another tree's files. It
    # never reads another service's private file or the act's parts.
    if so.kind == "node":
        if kind in ("self", "service", "service-private", "node", "node-private",
                    "shared", "component"):
            return True, kind, so, to
        return False, kind, so, to
    # The act tree reads service facades and their typed helpers, node trees, components, shared
    # data and its own parts. It never reads another service's internals across a scope boundary;
    # the cross-scope rule names that edge.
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
            # The two process statics do not read each other's facade.
            if so.id == "world" and to.id == "config":
                return False, "layer", so, to
            return True, kind, so, to
        # A service names a node contract or the Act node as a typed handle; it never reads a
        # part or an act internal.
        if kind in ("node", "act"):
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
            row["reason"] = ("base-game import outside a service or component; shared, the act "
                             "and the node trees keep their facades")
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

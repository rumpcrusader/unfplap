"""Build the class-diagram document from a mod checkout.

The import resolution and ownership rules are the architecture gate's own: `checks.imports` finds
every preload/load/extends literal and `checks.context` names its owner. The member outline is this
tool's own parser, a browsing aid rather than a compiler.
"""
from __future__ import annotations

import bisect
import json
import posixpath
import re
import subprocess
import time
from pathlib import Path

from checks.context import (
    ROOT,
    SERVICES,
    is_node_contract,
    owner_of,
)
from checks.imports import (
    import_literals,
    is_game_import,
    is_mod_import,
    preload_aliases,
    resolve_import,
)
from checks.text import mask_comments

from outline import parse_outline

MEMBER_IDENT = re.compile(r"[A-Za-z_][A-Za-z0-9_]*")
WRITE_VERBS = {
    "set", "apply", "write", "push", "add", "remove", "clear", "open", "close", "start",
    "stop", "begin", "finish", "release", "bind", "mount", "unmount", "attach", "detach",
    "reset", "enable", "disable", "force", "drive", "request", "command", "spawn", "create",
    "build", "present", "update", "tick", "move", "assign", "store", "save", "load", "enter",
    "leave", "join", "run", "fire", "trigger", "send", "emit", "play", "show", "hide", "fade",
    "aim", "turn", "thrust", "settle", "restore", "invalidate", "mark", "notify", "accept",
    "reject", "cancel", "consume", "register", "unregister", "install", "remove", "delete",
}
READ_VERBS = {
    "get", "is", "has", "can", "read", "find", "count", "at", "current", "value", "id",
    "name", "status", "info", "view", "state", "snapshot", "list", "keys", "size", "check",
    "validate", "resolve", "format", "to", "as", "headset", "desktop", "collect", "query",
    "lookup", "peek", "compute", "evaluate", "measure", "estimate", "detect", "contains",
    "supports", "accepts", "want", "wants", "ready", "blocked", "available", "visible",
}


def _method_flow(name: str) -> str:
    token = name.lstrip("_").lower()
    head = token.split("_", 1)[0]
    if head in WRITE_VERBS:
        return "write"
    if head in READ_VERBS:
        return "read"
    return ""


def _edge_flow(code: str, aliases: list[str], kind: str) -> str:
    """Heuristic data direction: reads, writes, or both through the target alias."""
    if kind == "extends":
        return "mixed"
    if kind == "type":
        return "read"
    reads = 0
    writes = 0
    for alias in aliases:
        pattern = re.compile(r"\b%s\s*\.\s*([A-Za-z_]\w*)" % re.escape(alias))
        for match in pattern.finditer(code):
            member = match.group(1)
            tail = code[match.end():].lstrip()
            if member == "new":
                writes += 1
                continue
            if tail.startswith("("):
                flow = _method_flow(member)
                if flow == "write":
                    writes += 1
                elif flow == "read":
                    reads += 1
                else:
                    reads += 1
            elif tail.startswith("=") and not tail.startswith("=="):
                writes += 1
            else:
                reads += 1
    if writes and reads:
        return "mixed"
    if writes:
        return "write"
    return "read"


def _flatten_members(members: list[dict], prefix: str = "") -> list[tuple[int, str, str]]:
    rows: list[tuple[int, str, str]] = []
    for member in members:
        name = member.get("n", "")
        path = prefix + name
        rows.append((member.get("line") or 0, path, name))
        rows.extend(_flatten_members(member.get("members", []), path + "."))
    return rows


def _member_spans(members: list[dict]) -> tuple[list[int], list[str]]:
    rows = sorted((row for row in _flatten_members(members) if row[0] > 0), key=lambda row: row[0])
    return [row[0] for row in rows], [row[1] for row in rows]


def _member_lookup(members: list[dict]) -> dict[str, str]:
    lookup: dict[str, str] = {}
    for _line, path, name in _flatten_members(members):
        lookup.setdefault(name, path)
    return lookup


def _member_at(spans: tuple[list[int], list[str]], line: int) -> str:
    lines, paths = spans
    if not lines:
        return ""
    index = bisect.bisect_right(lines, line) - 1
    return paths[index] if index >= 0 else ""


def _usage_flow(code: str, match: re.Match) -> str:
    member = match.group(1)
    tail = code[match.end():].lstrip()
    if member == "new":
        return "write"
    if tail.startswith("("):
        return _method_flow(member) or "read"
    if tail.startswith("=") and not tail.startswith("=="):
        return "write"
    return "read"


def _line_starts(code: str) -> list[int]:
    starts = [0]
    starts.extend(index + 1 for index, char in enumerate(code) if char == "\n")
    return starts


def _add_member_edge(store: dict, s: str, sm: str, t: str, tm: str, kind: str,
                     flow: str, alias: str = "", roles: tuple[str, ...] = ()) -> None:
    key = (s, sm, t, tm, kind)
    row = store.setdefault(key, {
        "s": s, "sm": sm, "t": t, "tm": tm, "k": kind,
        "count": 0, "flows": set(), "aliases": set(), "roles": set(),
    })
    row["count"] += 1
    row["flows"].add(flow)
    if alias:
        row["aliases"].add(alias)
    row["roles"].update(roles)


SKIP_SHIPPED = {
    ".git", ".godot", "dist", "assets", "sources", "tests", "tools", "scripts", "pose",
    ".opencode", ".github", "docs", "architecture",
}
SKIP_ALL = {".git", ".godot", "dist", "assets", "sources", ".opencode", ".github"}

ENTRY_POINTS = {"api", "service", "node"}


def _compute_flags(files: list[dict], edges: list[dict], type_edges: list[dict]) -> None:
    """Mark foreign reach-ins and isolated classes for the map's warning glyphs.

    A reach-in is a dependency on a class in another package that is not one of the agreed entry
    points (`api.gd`, `service.gd`, `node.gd`). A shared class used from only one outside module is
    also flagged. Isolation counts both structural and type edges.
    """
    by_id = {row["id"]: row for row in files}
    incoming: set[str] = set()
    outgoing: set[str] = set()
    reach: dict[str, set[str]] = {}
    shared_modules: dict[str, set[str]] = {}
    for edge in (*edges, *type_edges):
        source = edge["s"]
        target = edge["t"]
        outgoing.add(source)
        incoming.add(target)
        src = by_id.get(source)
        tgt = by_id.get(target)
        if not src or not tgt:
            continue
        if target.startswith("shared/") and not source.startswith("shared/"):
            if src["scope"] not in ("game", "other"):
                shared_modules.setdefault(target, set()).add(src["section"].split("/")[0])
        if target.startswith("shared/"):
            continue
        if src["section"] == tgt["section"]:
            continue
        if tgt["scope"] in ("game", "other"):
            continue
        if posixpath.basename(target).removesuffix(".gd") in ENTRY_POINTS:
            continue
        reach.setdefault(target, set()).add(source)
    for row in files:
        row["reach_in"] = sorted(reach.get(row["id"], ()))
        modules = sorted(shared_modules.get(row["id"], ()))
        row["single_module"] = modules if len(modules) == 1 else []
        row["isolated"] = (not row.get("external")
                           and row["id"] not in incoming
                           and row["id"] not in outgoing)


def _compute_usage(files: list[dict], edges: list[dict], type_edges: list[dict]) -> None:
    """Unique incoming sources: the most used class is the one other classes reach for most."""
    incoming: dict[str, set[str]] = {}
    for edge in edges:
        incoming.setdefault(edge["t"], set()).add(edge["s"])
    for edge in type_edges:
        incoming.setdefault(edge["t"], set()).add(edge["s"])
    for row in files:
        sources = incoming.get(row["id"], set())
        sources.discard(row["id"])
        row["usage"] = len(sources)


SECTION_ORDER = [
    "entry", "config", "world", "hud", "body", "dialogue", "audio", "mares", "history",
    "anatomy", "body_change", "integrations", "stool", "debug", "act_lock", "act",
    "heat", "player_initiator", "mare_initiator", "shared", "game", "tests", "tools", "pose",
]


def _scope_of(rel: str) -> str:
    if rel.startswith("tests/"):
        return "test"
    if rel.startswith("tools/"):
        return "tool"
    if rel.startswith("pose/"):
        return "pose"
    return "shipped"


def _section_of(rel: str) -> str:
    if rel in ("main.gd", "api.gd"):
        return "entry"
    if rel.startswith("tests/"):
        parts = rel.split("/")
        return "tests/" + parts[1] if len(parts) > 2 else "tests"
    if rel.startswith("tools/"):
        return "tools"
    if rel.startswith("pose/"):
        return "pose"
    parts = rel.split("/")
    top = parts[0]
    if top in ("act", "anatomy", "config") and len(parts) > 2:
        return top + "/" + parts[1]
    if top == "shared":
        return "shared"
    if top in SERVICES:
        return top
    return top


def _section_order(key: str) -> tuple:
    base = key.split("/")[0]
    try:
        index = SECTION_ORDER.index(base)
    except ValueError:
        index = len(SECTION_ORDER)
    return (index, 0 if key == base else 1, key)


def _count_members(members: list[dict]) -> int:
    return sum(1 + _count_members(member.get("members", [])) for member in members)


def _walk(members: list[dict], prefix: str = ""):
    for member in members:
        name = member.get("n", "")
        path = prefix + name
        yield member, path
        yield from _walk(member.get("members", []), path + ".")


def _member_types(member: dict) -> list[tuple[str, str]]:
    kind = member.get("k")
    out: list[tuple[str, str]] = []
    if kind in ("var", "const"):
        if member.get("type"):
            out.append((member["type"], kind))
    elif kind == "func":
        for arg in member.get("args", []):
            if arg.get("t"):
                out.append((arg["t"], "arg"))
        if member.get("ret"):
            out.append((member["ret"], "return"))
    elif kind == "signal":
        for arg in member.get("args", []):
            if arg.get("t"):
                out.append((arg["t"], "signal"))
    elif kind == "class":
        if member.get("base_raw"):
            out.append((member["base_raw"], "base"))
    return out


def _doc_for(rel: str, owner_id: str) -> str:
    candidate = ""
    if owner_id:
        candidate = "docs/%s.md" % owner_id
    if candidate and (ROOT / candidate).is_file():
        return candidate
    return ""


def _stereotype(rel: str, owner) -> str:
    if rel in ("main.gd", "api.gd"):
        return "entry"
    if owner is None:
        return _scope_of(rel)
    if owner.kind == "service":
        return "service part" if owner.private else "service"
    if owner.kind == "act":
        return "act" if rel == "act/node.gd" else "act part"
    if owner.kind == "node":
        return "node" if is_node_contract(rel) else "node part"
    if owner.kind in ("shared", "store", "read model"):
        return owner.kind
    if owner.kind == "orchestrator":
        return "entry"
    return owner.kind


def _is_facade(rel: str) -> bool:
    return rel in ("main.gd", "api.gd") or rel.endswith("/api.gd") or is_node_contract(rel)


def _source_paths(scope: str) -> list[Path]:
    skip = SKIP_ALL if scope == "all" else SKIP_SHIPPED
    paths = []
    for path in ROOT.rglob("*.gd"):
        parts = path.relative_to(ROOT).parts
        if not parts or parts[0] in skip:
            continue
        paths.append(path)
    return sorted(paths)


def _signature(paths: list[Path]) -> tuple:
    rows = []
    for path in paths:
        try:
            stat = path.stat()
        except OSError:
            continue
        rows.append((path.relative_to(ROOT).as_posix(), stat.st_mtime_ns, stat.st_size))
    return tuple(rows)


def _commit() -> str:
    try:
        result = subprocess.run(
            ["git", "-C", str(ROOT), "rev-parse", "--short", "HEAD"],
            check=True, capture_output=True, text=True, timeout=3,
        )
        return result.stdout.strip()
    except Exception:
        return ""


def _component_registry() -> dict[str, dict]:
    path = ROOT / "architecture" / "components.json"
    try:
        data = json.loads(path.read_text(encoding="utf-8"))
    except (FileNotFoundError, OSError, ValueError):
        return {}
    components: dict[str, dict] = {}
    for row in data.get("components", []):
        if not isinstance(row, dict):
            continue
        cid = row.get("id")
        if not isinstance(cid, str) or not cid:
            continue
        public = [path for path in row.get("public", []) if isinstance(path, str)]
        components[cid] = {"id": cid, "scope": row.get("scope", ""), "public": public}
    return components


def _component_of(rel: str, components: dict[str, dict]) -> str:
    for cid in components:
        if rel.startswith(cid + "/"):
            return cid
    return ""


def _build(scope: str) -> dict:
    started = time.perf_counter()
    paths = _source_paths(scope)
    wanted = {path.relative_to(ROOT).as_posix() for path in paths}
    files: list[dict] = []
    raw_edges: dict[tuple[str, str, str], dict] = {}
    type_rows: dict[tuple[str, str], dict] = {}
    member_raw_edges: dict[tuple[str, str, str, str, str], dict] = {}
    code_by_source: dict[str, str] = {}
    components = _component_registry()
    spans_by_source: dict[str, tuple[list[int], list[str]]] = {}
    lookup_by_id: dict[str, dict[str, str]] = {}
    line_starts_by_source: dict[str, list[int]] = {}
    warnings: list[dict] = []

    for path in paths:
        rel = path.relative_to(ROOT).as_posix()
        text = path.read_text(encoding="utf-8")
        owner = owner_of(rel)
        outline = parse_outline(text)
        members = outline["members"]
        member_count = _count_members(members)
        if outline["warnings"]:
            warnings.append({"path": rel, "messages": outline["warnings"]})
        aliases = {
            alias: resolve_import(rel, literal)
            for alias, literal in preload_aliases(text).items()
            if is_mod_import(resolve_import(rel, literal))
        }
        local_section = _section_of(rel)
        component = _component_of(rel, components)
        if component:
            stereotype = "component" if rel in components[component]["public"] else "component part"
        else:
            stereotype = _stereotype(rel, owner)
        spans_by_source[rel] = _member_spans(members)
        lookup_by_id[rel] = _member_lookup(members)
        files.append({
            "id": rel,
            "path": rel,
            "label": posixpath.basename(rel).removesuffix(".gd"),
            "scope": _scope_of(rel),
            "section": local_section,
            "owner": owner.id if owner else "",
            "kind": owner.kind if owner else _scope_of(rel),
            "private": owner.private if owner else False,
            "stereotype": stereotype,
            "component": component,
            "facade": _is_facade(rel),
            "base": outline["base"],
            "extends": outline["extends"],
            "class_name": outline["class_name"],
            "doc": _doc_for(rel, owner.id if owner else ""),
            "lines": text.count("\n") + 1,
            "bytes": len(text.encode("utf-8")),
            "members": members,
            "member_count": member_count,
            "warnings": outline["warnings"],
            "external": False,
        })
        code = mask_comments(text)
        code_by_source[rel] = code
        line_starts_by_source[rel] = _line_starts(code)
        aliases_for_target: dict[str, list[str]] = {}
        for alias, target in aliases.items():
            aliases_for_target.setdefault(target, []).append(alias)
        for offset, literal in import_literals(text):
            target = resolve_import(rel, literal)
            if not (is_mod_import(target) or is_game_import(target)):
                continue
            segment = code[offset:offset + 24]
            if segment.startswith("extends"):
                kind = "extends"
            elif segment.startswith("preload"):
                kind = "preload"
            else:
                kind = "load"
            key = (rel, target, kind)
            row = raw_edges.setdefault(key, {"s": rel, "t": target, "k": kind, "aliases": set(), "count": 0})
            row["count"] += 1
            row["aliases"].update(aliases_for_target.get(target, []))
        for member, member_path in _walk(members):
            for type_text, role in _member_types(member):
                for ident in MEMBER_IDENT.findall(type_text):
                    target = aliases.get(ident)
                    if target is None:
                        continue
                    key = (rel, target)
                    row = type_rows.setdefault(key, {"s": rel, "t": target, "k": "type", "count": 0, "roles": set(), "examples": []})
                    row["count"] += 1
                    row["roles"].add(role)
                    if len(row["examples"]) < 6 and member_path not in row["examples"]:
                        row["examples"].append(member_path)
                    _add_member_edge(member_raw_edges, rel, member_path, target, "", "type",
                                     "read", roles=(role,))

    by_id = {row["id"]: row for row in files}
    for key in [key for key in raw_edges if key[1] not in wanted]:
        target = key[1]
        if target.startswith("res://"):
            by_id.setdefault(target, {
                "id": target,
                "path": target,
                "label": posixpath.basename(target).removesuffix(".gd"),
                "scope": "game",
                "section": "game",
                "owner": "",
                "kind": "game",
                "private": False,
                "stereotype": "game boundary",
                "facade": False,
                "base": "",
                "extends": "",
                "class_name": "",
                "doc": "",
                "lines": 0,
                "bytes": 0,
                "members": [],
                "member_count": 0,
                "warnings": [],
                "external": True,
            })
        else:
            by_id.setdefault(target, {
                "id": target,
                "path": target,
                "label": posixpath.basename(target).removesuffix(".gd"),
                "scope": "other",
                "section": "other",
                "owner": "",
                "kind": "other",
                "private": False,
                "stereotype": "outside scope",
                "facade": False,
                "base": "",
                "extends": "",
                "class_name": "",
                "doc": "",
                "lines": 0,
                "bytes": 0,
                "members": [],
                "member_count": 0,
                "warnings": [],
                "external": True,
            })
    files = sorted(by_id.values(), key=lambda row: row["id"])

    edges = []
    for row in raw_edges.values():
        aliases = sorted(row["aliases"])
        row["aliases"] = aliases
        row["static"] = bool(aliases) and set(aliases) <= {"C", "L"}
        row["count"] = max(1, row["count"])
        row["flow"] = _edge_flow(code_by_source.get(row["s"], ""), aliases, row["k"])
        code = code_by_source.get(row["s"], "")
        spans = spans_by_source.get(row["s"], ([], []))
        starts = line_starts_by_source.get(row["s"], [0])
        target_lookup = lookup_by_id.get(row["t"], {})
        matched = False
        for alias in aliases:
            pattern = re.compile(r"\b%s\s*\.\s*([A-Za-z_]\w*)" % re.escape(alias))
            for match in pattern.finditer(code):
                matched = True
                line = bisect.bisect_right(starts, match.start())
                sm = _member_at(spans, line)
                tm = target_lookup.get(match.group(1), "")
                _add_member_edge(member_raw_edges, row["s"], sm, row["t"], tm,
                                 row["k"], _usage_flow(code, match), alias)
        if not matched:
            _add_member_edge(member_raw_edges, row["s"], "", row["t"], "", row["k"], row["flow"])
        edges.append(row)
    edges.sort(key=lambda row: (row["s"], row["t"], row["k"]))

    type_edges = []
    for row in type_rows.values():
        if row["s"] == row["t"]:
            continue
        row["roles"] = sorted(row["roles"])
        row["flow"] = "read"
        type_edges.append(row)
    type_edges.sort(key=lambda row: (row["s"], row["t"]))

    member_edges = []
    for row in member_raw_edges.values():
        flows = row["flows"]
        flow = "mixed" if "read" in flows and "write" in flows else "write" if "write" in flows else "read"
        member_edges.append({
            "s": row["s"], "sm": row["sm"], "t": row["t"], "tm": row["tm"], "k": row["k"],
            "flow": flow, "count": max(1, row["count"]),
            "aliases": sorted(row["aliases"]), "roles": sorted(row["roles"]),
        })
    member_edges.sort(key=lambda row: (row["s"], row["sm"], row["t"], row["tm"], row["k"]))

    _compute_flags(files, edges, type_edges)
    _compute_usage(files, edges, type_edges)

    sections: dict[str, dict] = {}
    for row in files:
        key = row["section"]
        section = sections.setdefault(key, {
            "key": key,
            "label": key.replace("/", " / "),
            "order": _section_order(key),
            "kind": key.split("/")[0],
            "files": 0,
            "members": 0,
        })
        section["files"] += 1
        section["members"] += row["member_count"]
    sections_list = sorted(sections.values(), key=lambda row: row["order"])
    for index, row in enumerate(sections_list):
        row["order"] = index

    counts = {"extends": 0, "preload": 0, "load": 0}
    for row in edges:
        counts[row["k"]] = counts.get(row["k"], 0) + 1

    elapsed = round((time.perf_counter() - started) * 1000, 1)
    return {
        "schema": 1,
        "root": str(ROOT),
        "commit": _commit(),
        "scope": scope,
        "generated": time.strftime("%Y-%m-%dT%H:%M:%S"),
        "scan_ms": elapsed,
        "files": files,
        "sections": sections_list,
        "edges": edges,
        "type_edges": type_edges,
        "member_edges": member_edges,
        "components": sorted(components.values(), key=lambda row: row["id"]),
        "warnings": warnings,
        "stats": {
            "files": len(files),
            "members": sum(row["member_count"] for row in files),
            "sections": len(sections_list),
            "edges": len(edges),
            "edge_kinds": counts,
            "type_edges": len(type_edges),
            "member_edges": len(member_edges),
            "components": len(components),
            "reach_in": sum(1 for row in files if row["reach_in"]),
            "single_module": sum(1 for row in files if row["single_module"]),
            "isolated": sum(1 for row in files if row["isolated"]),
            "warnings": len(warnings),
            "scan_ms": elapsed,
        },
    }


class Scanner:
    """One per server process: a scope is rescanned when its files change."""

    def __init__(self) -> None:
        self._cache: dict[str, tuple[tuple, dict]] = {}

    def get(self, scope: str, refresh: bool = False) -> dict:
        scope = "all" if scope == "all" else "shipped"
        paths = _source_paths(scope)
        signature = _signature(paths)
        cached = self._cache.get(scope)
        if not refresh and cached is not None and cached[0] == signature:
            return cached[1]
        document = _build(scope)
        self._cache[scope] = (signature, document)
        return document


def dumps(document: dict) -> bytes:
    return json.dumps(document, ensure_ascii=False, separators=(",", ":")).encode("utf-8")

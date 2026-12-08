"""The component contract: one concept, a reviewed public file surface, private internals.

A component is a top-level directory with no fixed entry file. The registry in
``architecture/components.json`` names the files other owners may preload; every other file in
the directory is private. The checks here are pure where the fixtures need both directions.
"""
from __future__ import annotations

import json
import posixpath
import re

from .context import COMPONENTS, ROOT, SCOPES
from .failure import Failure

COMPONENT_ID = re.compile(r"^[a-z][a-z0-9_]*$")
# Roots that already belong to the entry, the act, a node tree, a service namespace or tooling.
RESERVED_ROOTS = {
    "act",
    "anatomy",
    "assets",
    "api",
    "architecture",
    "build",
    "component",
    "dist",
    "docs",
    "heat",
    "kiss",
    "main",
    "mare_initiator",
    "player_initiator",
    "quality",
    "scripts",
    "shared",
    "sources",
    "tests",
    "tools",
    "vr",
}
# The owner kinds a component may read. A public component is its own kind; the private kind is
# never readable.
COMPONENT_READ_KINDS = {
    "self",
    "shared",
    "store",
    "read model",
    "service",
    "node",
    "component",
}


def component_target_kind(path: str, public: frozenset[str]) -> str:
    """The edge kind one component file presents to a consumer."""
    return "component" if path in public else "component-private"


def component_edge_allowed(kind: str) -> bool:
    """Whether a component may read an edge of this kind."""
    return kind in COMPONENT_READ_KINDS


def component_registry_failures(entries, exists, root_exists) -> list[str]:
    """Validate the registry's shape and its public file surface."""
    if not isinstance(entries, list):
        return ["architecture/components.json: components must be a list"]
    out: list[str] = []
    seen_ids: set[str] = set()
    seen_public: set[str] = set()
    for index, row in enumerate(entries):
        where = "architecture/components.json[%d]" % index
        if not isinstance(row, dict):
            out.append("%s: a component is an object" % where)
            continue
        cid = row.get("id")
        if not isinstance(cid, str) or not COMPONENT_ID.fullmatch(cid):
            out.append("%s: component id must be lower_snake_case" % where)
            cid = ""
        elif cid in RESERVED_ROOTS:
            out.append("%s: component id %s is a reserved root" % (where, cid))
        elif cid in seen_ids:
            out.append("%s: duplicate component id %s" % (where, cid))
        if cid:
            seen_ids.add(cid)
        scope = row.get("scope")
        if not isinstance(scope, str) or scope not in SCOPES:
            out.append("%s: component scope must be one of %s" % (
                where, "|".join(SCOPES)))
        public = row.get("public")
        if not isinstance(public, list) or not public:
            out.append("%s: component public surface is empty" % where)
            public = []
        if cid:
            if not root_exists(cid):
                out.append("%s: component root %s/ is missing" % (where, cid))
            if exists(cid + "/api.gd"):
                out.append("%s: component root %s/ carries api.gd; a component has no facade" % (
                    where, cid))
        for raw in public:
            if not isinstance(raw, str) or not raw.strip():
                out.append("%s: a public file must be a path" % where)
                continue
            path = posixpath.normpath(raw)
            if path != raw:
                out.append("%s: public file %s is not normalized" % (where, raw))
                continue
            if cid and not path.startswith(cid + "/"):
                out.append("%s: public file %s is outside %s/" % (where, path, cid))
                continue
            if not path.endswith(".gd"):
                out.append("%s: public file %s is not a script" % (where, path))
                continue
            if path in seen_public:
                out.append("%s: duplicate public file %s" % (where, path))
                continue
            seen_public.add(path)
            if not exists(path):
                out.append("%s: public file %s is missing" % (where, path))
    return out


def check_components(failure: Failure) -> None:
    """The registry exists, is readable and names only real public files."""
    try:
        data = json.loads(COMPONENTS.read_text(encoding="utf-8"))
    except FileNotFoundError:
        failure.add("missing architecture/components.json: the component registry")
        return
    except (OSError, ValueError) as exc:
        failure.add("architecture/components.json is unreadable: %s" % exc)
        return
    if not isinstance(data, dict):
        failure.add("architecture/components.json must hold an object")
        return
    failure.extend(component_registry_failures(
        data.get("components"),
        lambda path: (ROOT / path).is_file(),
        lambda cid: (ROOT / cid).is_dir(),
    ))

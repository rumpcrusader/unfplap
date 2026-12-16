"""The component contract: one concept as a collection of classes, a reviewed public file surface,
private internals.

A component is a top-level module with no fixed entry file. Its row in
``architecture/modules.json`` names the public files other owners may preload; every other file in
the directory is private. The checks here are pure where the fixtures need both directions.
"""
from __future__ import annotations

import json
import posixpath
import re

from .context import MODULES, ROOT
from .failure import Failure

COMPONENT_ID = re.compile(r"^[a-z][a-z0-9_]*$")
# Roots that already belong to the entry, the act, a node, a service namespace or tooling.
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
    "shaders",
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


def component_public_failures(rows, exists, root_exists) -> list[str]:
    """The component-only table rules: id shape, a real root, no facade and normalized files.

    The module table owns the public list's type, naming and existence checks.
    """
    if not isinstance(rows, list):
        return []
    out: list[str] = []
    for index, row in enumerate(rows):
        where = "architecture/modules.json[%d]" % index
        if not isinstance(row, dict) or row.get("kind") != "component":
            continue
        cid = row.get("id")
        if not isinstance(cid, str) or not COMPONENT_ID.fullmatch(cid):
            out.append("%s: component id must be lower_snake_case" % where)
            cid = ""
        elif cid in RESERVED_ROOTS:
            out.append("%s: component id %s is a reserved root" % (where, cid))
        if cid:
            if not root_exists(cid):
                out.append("%s: component root %s/ is missing" % (where, cid))
            if exists(cid + "/api.gd"):
                out.append("%s: component root %s/ carries api.gd; a component has no facade" % (
                    where, cid))
        public = row.get("public")
        if not isinstance(public, list):
            continue
        for raw in public:
            if not isinstance(raw, str) or not raw.strip():
                continue
            path = posixpath.normpath(raw)
            if path != raw:
                out.append("%s: public file %s is not normalized" % (where, raw))
    return out


def check_components(failure: Failure) -> None:
    """The component rows follow the component contract: a real root, no facade, normalized files."""
    try:
        data = json.loads(MODULES.read_text(encoding="utf-8"))
    except (OSError, ValueError):
        # The module table step owns the table's shape and unreadable-file report.
        return
    if not isinstance(data, dict):
        return
    failure.extend(component_public_failures(
        data.get("modules"),
        lambda path: (ROOT / path).is_file(),
        lambda cid: (ROOT / cid).is_dir(),
    ))

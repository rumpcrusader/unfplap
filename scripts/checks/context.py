"""The one tree walk and identity table the checks share.

Every check reads files and asks who owns a path through this module, so a run walks the tree once
and caches each read, owner and facade lookup.
"""
from __future__ import annotations

import json
import posixpath
import re
from dataclasses import dataclass
from functools import lru_cache
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent.parent
DOCS = ROOT / "docs"
ARCH = ROOT / "architecture"
EXCEPTIONS = ARCH / "exceptions.json"
TYPING_DEBT = ARCH / "typing_debt.json"
DUCK_TYPING = ARCH / "duck_typing.json"
COMPONENTS = ARCH / "components.json"
TESTS = ROOT / "tests"

SOURCE_SKIP_DIRS = {
    ".git", "dist", "assets", "sources", "tests", "tools", "scripts", "docs", ".godot",
    # Local scaffold under review: pose/ is in .git/info/exclude and has no module owner yet.
    # Remove this skip when the module is unignored and registered as a module in owner_of().
    "pose",
}
# Every `.gd` in the repository: only the generated and fetched trees are not source, plus the
# local redesign workspace `.gitignore` excludes.
ALL_SOURCE_SKIP_DIRS = {".git", ".godot", "dist", "assets", "sources", "_redesign"}

# A service facade carries one name, `api.gd`, so an entry point is never ambiguous. The base class
# under `shared/` is not a facade and keeps its own name.
FACADE_NAMES = ("api.gd",)
# A store holds a resolved document another service reads directly, with no scene work of its own.
STORE_SERVICES = set()
ORCHESTRATORS = {"main.gd", "api.gd"}
# The act tree: one Act node per act and its private parts. It is not a service and it has no
# facade; `act/node.gd` is its contract.
ACT_ROOT = "act"
# The per-body node trees: a node contract and its private modules, no service facade. The roster
# creates the mare nodes on her body and the entry creates the player ones.
NODE_ROOTS = ("player_initiator", "mare_initiator", "anatomy", "heat")
# The node contract of each tree, relative to the tree's root. Anatomy is one contract per body.
NODE_CONTRACTS = {
    "act": ("act/node.gd",),
    "player_initiator": ("player_initiator/node.gd",),
    "mare_initiator": ("mare_initiator/node.gd",),
    "heat": ("heat/node.gd",),
    "anatomy": ("anatomy/mare/node.gd", "anatomy/anon/node.gd"),
}
NODE_CONTRACT_NAME = "node.gd"
SHARED_KINDS = {
    "act_history.gd": "store",
    "act_facts.gd": "read model",
}

# The one World facade that is not a Node: the static scene read surface. The header cannot say
# so, because staticness is a shape of the module, not a value a facade declares.
WORLD_STATIC = "world/api.gd"
# The plain-object facades: the entry holds them as values, never as children. The header cannot
# say so, because a plain object is a shape, not a declaration field.
PLAIN_FACADES = {
    WORLD_STATIC: "the static scene read facade",
    "act_lock/api.gd": "the act lock is a plain RefCounted the entry owns",
}
# A facade the entry never attaches: the static read facade is bound, the config handle is read
# through its one static.
UNATTACHED_FACADES = {WORLD_STATIC, "config/api.gd"}
# The two modules whose frozen header is their contract. They are the only non-facades allowed a
# declaration; editing either needs the user's explicit approval.
FROZEN_HEADERS = ("shared/log.gd", "shared/perf.gd")
# The two composition scopes. A per-body node tree is scene work and joins the world scope without
# a declaration; `Other` is derived from the path, never declared.
SCOPES = ("process", "world")
DECLARATION_FIELDS = ("Scope",)
# The removed fields: still a declaration when they survive, on a facade or elsewhere.
LEGACY_DECLARATION_FIELDS = ("Import", "Static")
DECLARATION = re.compile(r"^##\s+([A-Z][A-Za-z]*):\s*(.*?)\s*$", re.MULTILINE)
# The header's own scope sentence: `## MARES -- world service. ...` is the declaration for a facade
# whose first line names the service instead of the field.
DECLARATION_SCOPE = re.compile(
    r"^##\s+[A-Z][A-Z0-9_]*\s+--\s+([a-z]+)\s+service\b", re.MULTILINE)
EXTENDS = re.compile(r"^extends\b.*$", re.MULTILINE)


@dataclass(frozen=True)
class Owner:
    id: str
    path: str
    private: bool
    kind: str


@dataclass(frozen=True)
class Component:
    id: str
    scope: str
    public: frozenset[str]


@lru_cache(maxsize=None)
def read_text(path: str) -> str:
    return Path(path).read_text(encoding="utf-8")


def load_json(path: Path, default):
    if not path.exists():
        return default
    return json.loads(path.read_text(encoding="utf-8"))


@lru_cache(maxsize=1)
def component_table() -> dict[str, Component]:
    """The reviewed component registry; a malformed file is reported by the component gate."""
    try:
        data = load_json(COMPONENTS, {"components": []})
    except (OSError, ValueError):
        return {}
    rows = data.get("components", []) if isinstance(data, dict) else []
    out: dict[str, Component] = {}
    if not isinstance(rows, list):
        return out
    for row in rows:
        if not isinstance(row, dict):
            continue
        cid = str(row.get("id", "")).strip()
        scope = str(row.get("scope", "")).strip()
        public = row.get("public", [])
        if not cid or not isinstance(public, list):
            continue
        paths = frozenset(
            str(path).strip() for path in public
            if isinstance(path, str) and str(path).strip()
        )
        out[cid] = Component(cid, scope, paths)
    return out


def component_ids() -> tuple[str, ...]:
    return tuple(sorted(component_table()))


def component_scope(cid: str) -> str:
    component = component_table().get(cid)
    return component.scope if component is not None else ""


def is_component_public(path: str) -> bool:
    return any(path in component.public for component in component_table().values())


@lru_cache(maxsize=None)
def facade_for(sid: str) -> str:
    for name in FACADE_NAMES:
        if (ROOT / sid / name).is_file():
            return name
    return "api.gd"


def declaration_block(text: str) -> str:
    """The contiguous `##` run directly under the file's `extends` line."""
    match = EXTENDS.search(text)
    if not match:
        return ""
    block: list[str] = []
    for line in text[match.end():].lstrip("\n").splitlines():
        if line.startswith("##"):
            block.append(line)
            continue
        break
    return "\n".join(block)


def declaration_of(text: str) -> dict[str, str]:
    """The declaration fields under `extends`, keyed by field name.

    A purpose sentence with a longer lead-in stays prose; only a single capitalized word before
    the colon is a declaration field, so `## The face owner: ...` is not one.
    """
    return {
        match.group(1): match.group(2)
        for match in DECLARATION.finditer(declaration_block(text))
    }


def declared_scope(text: str) -> str:
    """The scope a facade declares, in the `## Scope:` field or in its header sentence."""
    field = declaration_of(text).get("Scope", "")
    if field:
        return field
    match = DECLARATION_SCOPE.search(declaration_block(text))
    return match.group(1) if match else ""


@lru_cache(maxsize=None)
def facade_scope(sid: str) -> str:
    path = ROOT / sid / facade_for(sid)
    if not path.is_file():
        return ""
    return declared_scope(read_text(str(path)))


def service_ids() -> list[str]:
    found: set[str] = set()
    components = set(component_ids())
    for name in FACADE_NAMES:
        found.update(
            p.parent.name
            for p in ROOT.glob(f"*/{name}")
            if not p.parent.name.startswith(".")
            and p.parent.name != "shared"
            and p.parent.name not in components
        )
    return sorted(found)


SERVICES = service_ids()


def node_root_of(path: str) -> str:
    """The node tree a shipped path belongs to, or ""."""
    for root in (ACT_ROOT,) + NODE_ROOTS:
        if path.startswith(root + "/"):
            return root
    return ""


def is_node_contract(path: str) -> bool:
    """True only for a tree's contract file, never for a private module below it."""
    for root, contracts in NODE_CONTRACTS.items():
        if path in contracts:
            return True
    return False


@lru_cache(maxsize=None)
def owner_of(path: str) -> Owner | None:
    path = posixpath.normpath(path.strip())
    if path in ORCHESTRATORS:
        return Owner(path[:-3], path, False, "orchestrator")
    # A component is a top-level concept with a reviewed public file surface. Its public files
    # are its contract; every other file below the root is private.
    for cid, component in component_table().items():
        if path == cid or path.startswith(cid + "/"):
            return Owner(cid, path, path not in component.public, "component")
    # The act tree and the per-body node trees are their own owners: they may preload service
    # facades, and a service that preloads their contract is a host import, not an edge.
    if path.startswith(ACT_ROOT + "/"):
        return Owner(ACT_ROOT, path, False, "act")
    for root in NODE_ROOTS:
        if path.startswith(root + "/"):
            return Owner(root, path, False, "node")
    if path.startswith("shared/"):
        name = path.split("/")[-1]
        kind = SHARED_KINDS.get(name, "shared")
        return Owner("shared:" + name, path, False, kind)
    for sid in SERVICES:
        if path == f"{sid}/{facade_for(sid)}":
            kind = "store" if sid in STORE_SERVICES else "service"
            return Owner(sid, path, False, kind)
        if path.startswith(f"{sid}/"):
            return Owner(sid, path, True, "service")
    return None


@lru_cache(maxsize=1)
def _shipped_sources() -> tuple[Path, ...]:
    # The skip names are root directories. Matching any component would hide a nested `act/pose/`
    # behind the root `pose/` scaffold's skip.
    return tuple(sorted(
        path for path in ROOT.rglob("*.gd")
        if path.relative_to(ROOT).parts[0] not in SOURCE_SKIP_DIRS
    ))


def shipped_sources() -> list[Path]:
    return list(_shipped_sources())


@lru_cache(maxsize=1)
def _all_sources() -> tuple[Path, ...]:
    return tuple(sorted(
        path for path in ROOT.rglob("*.gd")
        if not (set(path.relative_to(ROOT).parts) & ALL_SOURCE_SKIP_DIRS)
    ))


def all_sources() -> list[Path]:
    return list(_all_sources())

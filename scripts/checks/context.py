"""The one tree walk and identity table the checks share.

Every check reads files and asks who owns a path through this module, so a run walks the tree once
and caches each read, owner and facade lookup.
"""
from __future__ import annotations

import json
import posixpath
from dataclasses import dataclass
from functools import lru_cache
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent.parent
DOCS = ROOT / "docs"
ARCH = ROOT / "architecture"
EXCEPTIONS = ARCH / "exceptions.json"
TYPING_DEBT = ARCH / "typing_debt.json"
DUCK_TYPING = ARCH / "duck_typing.json"
MODULES = ARCH / "modules.json"
TESTS = ROOT / "tests"

SOURCE_SKIP_DIRS = {
    ".git", "dist", "assets", "sources", "tests", "tools", "scripts", "docs", ".godot",
}
# Every `.gd` in the repository: only the generated and fetched trees are not source, plus the
# local redesign workspace `.gitignore` excludes.
ALL_SOURCE_SKIP_DIRS = {".git", ".godot", "dist", "assets", "sources", "_redesign"}

# A service facade carries one name, `api.gd`, so an entry point is never ambiguous. The base class
# under `shared/` is not a facade and keeps its own name. A node may name its own public
# locator `api.gd`; that file stays node-owned and is not a service.
FACADE_NAMES = ("api.gd",)
ORCHESTRATORS = {"main.gd", "api.gd"}
# The act node: one Act per act and its private parts. It is not a service and it has no
# facade; `act/node.gd` is its contract.
ACT_ROOT = "act"
# The per-body nodes: a node contract and its private modules, no service facade. The roster
# creates the mare nodes on her body and the entry creates the player ones.
NODE_ROOTS = ("player_initiator", "mare_initiator", "anatomy", "heat")
NODE_CONTRACT_NAME = "node.gd"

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
# The module lifetimes. A service is constructed once by the entry; its lifetime says what its
# standing data is bound to, not when the instance is created.
MODULE_KINDS = ("entry", "contract", "service", "component", "node", "shared")
MODULE_LAYERS = ("core", "feature", "shared")
MODULE_LIFETIMES = ("process", "world", "act", "body")
SERVICE_LIFETIMES = ("process", "world")
COMPONENT_LIFETIMES = ("body",)
NODE_LIFETIMES = ("act", "body")


@dataclass(frozen=True)
class Owner:
    id: str
    path: str
    private: bool
    kind: str


@dataclass(frozen=True)
class Module:
    id: str
    kind: str
    layer: str
    lifetime: str
    public: tuple[str, ...]


@dataclass(frozen=True)
class Component:
    id: str
    lifetime: str
    public: frozenset[str]


@lru_cache(maxsize=None)
def read_text(path: str) -> str:
    return Path(path).read_text(encoding="utf-8")


def load_json(path: Path, default):
    if not path.exists():
        return default
    return json.loads(path.read_text(encoding="utf-8"))


@lru_cache(maxsize=1)
def module_table() -> dict[str, Module]:
    """The single module table; a malformed file is reported by the module gate."""
    try:
        data = load_json(MODULES, {"modules": []})
    except (OSError, ValueError):
        return {}
    rows = data.get("modules", []) if isinstance(data, dict) else []
    out: dict[str, Module] = {}
    if not isinstance(rows, list):
        return out
    for row in rows:
        if not isinstance(row, dict):
            continue
        mid = str(row.get("id", "")).strip()
        if not mid:
            continue
        public = row.get("public", [])
        out[mid] = Module(
            mid,
            str(row.get("kind", "")).strip(),
            str(row.get("layer", "")).strip(),
            str(row.get("lifetime", "")).strip(),
            tuple(
                str(path).strip() for path in public
                if isinstance(path, str) and str(path).strip()
            ) if isinstance(public, list) else (),
        )
    return out


@lru_cache(maxsize=1)
def component_table() -> dict[str, Component]:
    """The module table's component rows; a malformed row is reported by the component gate."""
    out: dict[str, Component] = {}
    for mid, module in module_table().items():
        if module.kind != "component":
            continue
        out[mid] = Component(mid, module.lifetime, frozenset(module.public))
    return out


def component_ids() -> tuple[str, ...]:
    return tuple(sorted(component_table()))


def component_lifetime(cid: str) -> str:
    component = component_table().get(cid)
    return component.lifetime if component is not None else ""


@lru_cache(maxsize=None)
def facade_for(sid: str) -> str:
    module = module_table().get(sid)
    if module is not None:
        for path in module.public:
            if path == f"{sid}/api.gd":
                return "api.gd"
    for name in FACADE_NAMES:
        if (ROOT / sid / name).is_file():
            return name
    return "api.gd"


@lru_cache(maxsize=None)
def facade_lifetime(sid: str) -> str:
    module = module_table().get(sid)
    return module.lifetime if module is not None else ""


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
            and p.parent.name not in NODE_ROOTS
        )
    return sorted(found)


SERVICES = service_ids()


@lru_cache(maxsize=1)
def node_contracts() -> dict[str, tuple[str, ...]]:
    """Each node module's public `node.gd` contracts, taken from its module row."""
    out: dict[str, tuple[str, ...]] = {}
    for mid in (ACT_ROOT, *NODE_ROOTS):
        module = module_table().get(mid)
        if module is None:
            continue
        contracts = tuple(
            path for path in module.public if path.endswith("/" + NODE_CONTRACT_NAME)
        )
        if contracts:
            out[mid] = contracts
    return out


def is_node_contract(path: str) -> bool:
    """True only for a node's contract file, never for a private module below it."""
    return any(path in contracts for contracts in node_contracts().values())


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
    # The act tree and the per-body nodes are their own owners: they may preload service
    # facades, and a service that preloads their contract is a host import, not an edge.
    module = module_table().get(ACT_ROOT)
    if path.startswith(ACT_ROOT + "/"):
        return Owner(ACT_ROOT, path, module is None or path not in module.public, "act")
    for root in NODE_ROOTS:
        if path.startswith(root + "/"):
            module = module_table().get(root)
            return Owner(root, path, module is None or path not in module.public, "node")
    if path.startswith("shared/"):
        return Owner("shared:" + path.split("/")[-1], path, False, "shared")
    for sid in SERVICES:
        module = module_table().get(sid)
        public = set(module.public) if module is not None else {
            f"{sid}/{facade_for(sid)}"
        }
        if path in public:
            return Owner(sid, path, False, "service")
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

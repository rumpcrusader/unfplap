"""The module table, roots, node contracts, attachment and cross-side edges.

Each rule is a pure function over a path and its text so ``fixtures.py`` can drive both
directions; the ``check_*`` wrappers only feed the real tree into them.
"""
from __future__ import annotations

import re

from .context import (
    ACT_ROOT,
    COMPONENT_LIFETIMES,
    EXCEPTIONS,
    MODULES,
    MODULE_KINDS,
    MODULE_LAYERS,
    MODULE_LIFETIMES,
    NODE_CONTRACT_NAME,
    NODE_LIFETIMES,
    NODE_ROOTS,
    PLAIN_FACADES,
    ROOT,
    SERVICE_LIFETIMES,
    SERVICES,
    UNATTACHED_FACADES,
    WORLD_STATIC,
    component_ids,
    component_lifetime,
    facade_for,
    facade_lifetime,
    node_contracts,
    load_json,
    owner_of,
    read_text,
    shipped_sources,
)
from .failure import Failure, rel
from .imports import dynamic_act_loads, import_literals, resolve_import
from .text import PRELOAD_CONST, enclosing_function, function_body, function_offsets, line_of

SERVICE_BASE = "shared/service.gd"
NODE_BASES = {"Node", "CanvasLayer", SERVICE_BASE}
NODE_BASE_LIFETIMES = {"world"}
# The one root per lifetime: the entry constructs every process- and world-lifetime service. A
# per-body node is not a service and is created by its owner, not by a composition root.
ROOT_FOR_LIFETIME = {"process": "main.gd", "world": "main.gd"}
WORLD_GROUP = "unfplap_world"
WORLD_HELPER = "_attach"
WORLD_ROOT = "_build"
FIXED_CHILD_NAMES = ("UnfplapApi",)
STATIC_VAR = re.compile(r"^static\s+var\s+(\w+)", re.MULTILINE)
# The per-file log view is a handle, not state the facade owns: it lives on every consumer.
LOGGER_HANDLE = re.compile(
    r'^\s*static\s+var\s+L\s*:=\s*preload\(\s*"[^"]*shared/log\.gd"\s*\)\.L\(')
WORLD_FACADE = "res://mods/unfplap/world/api.gd"

# The node each node module's contract may be constructed by. A node is a scene object owned by one
# creator: the entry for the player body and the mare initiator, the roster for the mare body.
NODE_FACTORY_OWNERS = {
    "act/node.gd": {"main.gd"},
    "player_initiator/node.gd": {"main.gd"},
    "anatomy/anon/node.gd": {"anatomy/api.gd"},
    "mare_initiator/node.gd": {"main.gd"},
    "anatomy/mare/node.gd": {"mares/api.gd"},
    "heat/node.gd": {"mares/api.gd"},
}
# The act lock's whole surface. `active` is the one read main needs to free the live act on a
# world close; the lock owns no other query.
LOCK_SURFACE = {"locked", "acquire", "release", "active"}

EXTENDS = re.compile(r"^extends\s+(.+)$", re.MULTILINE)
NEW_ASSIGN = re.compile(
    r"^\s*(?:var\s+)?([A-Za-z_]\w*)\s*(?::\s*[\w.\[\]]+\s*)?(?:=|:=)\s*"
    r"([A-Z][A-Z0-9_]*)\.new\(", re.MULTILINE)
NEW_CALL = re.compile(r"\b([A-Z][A-Z0-9_]*)\.new\(")
ATTACH = re.compile(r'\b_attach\(\s*([A-Za-z_]\w*)\s*,\s*"([A-Za-z_]\w*)"\s*\)')
ADD_CHILD = re.compile(r"\badd_child\(")
SELF_NAME = re.compile(r"^\s*(?:self\.)?name\s*=", re.MULTILINE)
GROUP_CALL = re.compile(
    r"(?:([A-Za-z_]\w*)\.)?add_to_group\(\s*([A-Za-z_]\w*|\"[^\"]*\")\s*\)")


def service_facades() -> dict[str, str]:
    """Service id -> facade path, the one direction that names a service's facade."""
    return {sid: f"{sid}/{facade_for(sid)}" for sid in SERVICES}


def facade_paths() -> dict[str, str]:
    """Facade path -> service id, the one map the construction rule reads."""
    return {path: sid for sid, path in service_facades().items()}


def facade_lifetimes() -> dict[str, str]:
    """Facade path -> module lifetime."""
    return {
        f"{sid}/{facade_for(sid)}": facade_lifetime(sid)
        for sid in SERVICES
    }


# --------------------------------------------------------------------------- the facade name


def facade_name_failures(path: str) -> list[str]:
    """The one facade name is `api.gd`; the base class under `shared/` keeps its name."""
    if not path.endswith("/service.gd") or path.startswith("shared/"):
        return []
    return ["%s: the facade name is api.gd" % path]


def check_facade_names(failure: Failure) -> None:
    for path in shipped_sources():
        failure.extend(facade_name_failures(rel(path)))


def extends_parent(path: str) -> str:
    """The parent a mod file extends, as a mod-relative path or an engine type name."""
    target = ROOT / path
    if not target.is_file():
        return ""
    match = EXTENDS.search(read_text(str(target)))
    if not match:
        return ""
    value = match.group(1).strip()
    if value.startswith('"') and value.endswith('"'):
        value = value[1:-1]
        if value.startswith("res://mods/unfplap/"):
            return value.removeprefix("res://mods/unfplap/")
        return value
    return value


def base_chain(path: str) -> list[str]:
    """The `extends` chain above a mod file, engine base included as its last name."""
    chain: list[str] = []
    seen: set[str] = set()
    current = path
    while current and current not in seen:
        seen.add(current)
        parent = extends_parent(current)
        if not parent:
            break
        chain.append(parent)
        if not (ROOT / parent).is_file():
            break
        current = parent
    return chain


# --------------------------------------------------------------------------- rule 1: modules


def module_table_failures(rows, services, components, nodes, facade_exists=None) -> list[str]:
    """The single module table covers every module and carries valid lifetimes.

    A service facade may be a Node instance; the table's kind is the module shape, not the base
    class. A service or node has one boundary file; the anatomy module's `api.gd` is its locator.
    """
    if not isinstance(rows, list):
        return ["architecture/modules.json: modules must be a list"]
    required = {"main.gd", "api.gd", "shared"} | set(services) | set(components) | set(nodes)
    out: list[str] = []
    seen: set[str] = set()
    for index, row in enumerate(rows):
        where = "architecture/modules.json[%d]" % index
        if not isinstance(row, dict):
            out.append("%s: a module is an object" % where)
            continue
        mid = row.get("id")
        if not isinstance(mid, str) or not mid.strip():
            out.append("%s: module id must be a non-empty string" % where)
            continue
        if mid in seen:
            out.append("%s: duplicate module id %s" % (where, mid))
        seen.add(mid)
        kind = row.get("kind")
        if not isinstance(kind, str) or kind not in MODULE_KINDS:
            out.append("%s: kind must be one of %s" % (where, "|".join(MODULE_KINDS)))
        layer = row.get("layer")
        if not isinstance(layer, str) or layer not in MODULE_LAYERS:
            out.append("%s: layer must be one of %s" % (where, "|".join(MODULE_LAYERS)))
        lifetime = row.get("lifetime")
        if not isinstance(lifetime, str) or lifetime not in MODULE_LIFETIMES:
            out.append("%s: lifetime must be one of %s" % (
                where, "|".join(MODULE_LIFETIMES)))
        public = row.get("public", [])
        if "facade" in row:
            out.append("%s: facade is no longer a field; declare public" % where)
        if isinstance(public, list):
            public = [path for path in public if isinstance(path, str)]
        else:
            out.append("%s: public must be a list" % where)
            public = []
        if len(set(public)) != len(public):
            out.append("%s: duplicate public file" % where)
        if mid in services:
            if kind != "service":
                out.append("%s: service %s has kind %s" % (where, mid, kind))
            if not (isinstance(lifetime, str) and lifetime in SERVICE_LIFETIMES):
                out.append("%s: service %s lifetime must be one of %s" % (
                    where, mid, "|".join(SERVICE_LIFETIMES)))
            expected = f"{mid}/api.gd"
            if public.count(expected) != 1:
                out.append("%s: service %s public must name exactly one %s" % (
                    where, mid, expected))
            for path in public:
                if not path.startswith(mid + "/") or not path.endswith(".gd"):
                    out.append("%s: service public file %s is outside %s/" % (
                        where, path, mid))
                elif facade_exists is not None and not facade_exists(path):
                    out.append("%s: service public file %s is missing" % (where, path))
            if layer == "shared":
                out.append("%s: service %s cannot be in the shared layer" % (where, mid))
        elif mid in components:
            if kind != "component":
                out.append("%s: component %s has kind %s" % (where, mid, kind))
            if not (isinstance(lifetime, str) and lifetime in COMPONENT_LIFETIMES):
                out.append("%s: component %s lifetime must be one of %s" % (
                    where, mid, "|".join(COMPONENT_LIFETIMES)))
            if not public:
                out.append("%s: component %s public surface is empty" % (where, mid))
            if layer == "shared":
                out.append("%s: component %s cannot be in the shared layer" % (where, mid))
        elif mid in nodes:
            if kind != "node":
                out.append("%s: node %s has kind %s" % (where, mid, kind))
            expected = "act" if mid == ACT_ROOT else "body"
            if not (isinstance(lifetime, str) and lifetime in NODE_LIFETIMES):
                out.append("%s: node %s lifetime must be one of %s" % (
                    where, mid, "|".join(NODE_LIFETIMES)))
            elif lifetime != expected:
                out.append("%s: node %s has lifetime %s, expected %s" % (
                    where, mid, lifetime, expected))
            if not any(path.endswith("/" + NODE_CONTRACT_NAME) for path in public):
                out.append("%s: node %s public must name its %s" % (
                    where, mid, NODE_CONTRACT_NAME))
            for path in public:
                if not path.startswith(mid + "/") or not path.endswith(".gd"):
                    out.append("%s: node public file %s is outside %s/" % (
                        where, path, mid))
                elif facade_exists is not None and not facade_exists(path):
                    out.append("%s: node public file %s is missing" % (where, path))
            if layer == "shared":
                out.append("%s: node %s cannot be in the shared layer" % (where, mid))
        elif mid == "main.gd":
            if kind != "entry" or lifetime != "process" or layer != "core" or public:
                out.append("%s: main.gd must be the core process entry" % where)
        elif mid == "api.gd":
            if kind != "contract" or lifetime != "process" or layer != "core" \
                    or public != ["api.gd"]:
                out.append("%s: api.gd must be the core cross-mod contract" % where)
            elif facade_exists is not None and not facade_exists("api.gd"):
                out.append("%s: api.gd is missing" % where)
        elif mid == "shared":
            if kind != "shared" or lifetime != "process" or layer != "shared" or public:
                out.append("%s: shared must be the shared-layer process module" % where)
        else:
            out.append("%s: unknown module %s" % (where, mid))
    for mid in sorted(required - seen):
        out.append("architecture/modules.json: missing module %s" % mid)
    return out


def check_module_table(failure: Failure) -> None:
    data = load_json(MODULES, {})
    rows = data.get("modules") if isinstance(data, dict) else None
    failure.extend(module_table_failures(
        rows, SERVICES, component_ids(), (*NODE_ROOTS, ACT_ROOT),
        lambda path: (ROOT / path).is_file()))


# --------------------------------------------------------------------------- rule 2: the Node base


def service_base_failures(path: str, lifetime: str, chain: list[str]) -> list[str]:
    """A world-lifetime facade is a Node; a process-lifetime facade may be anything, and the plain
    facades are the named exceptions."""
    if lifetime not in NODE_BASE_LIFETIMES or path in PLAIN_FACADES:
        return []
    if any(base in NODE_BASES for base in chain):
        return []
    found = chain[0] if chain else "no extends"
    return [
        "%s: a %s facade must extend Node, CanvasLayer or %s (found %s)" % (
            path, lifetime, SERVICE_BASE, found)
    ]


def check_facade_bases(failure: Failure) -> None:
    for sid in SERVICES:
        path = f"{sid}/{facade_for(sid)}"
        failure.extend(service_base_failures(path, facade_lifetime(sid), base_chain(path)))


# --------------------------------------------------------------------------- rule 3: construction


def facade_constructions(text: str, facades: dict[str, str]) -> list[tuple[int, str, str]]:
    """(line, const, facade) for every `<FACADE_CONST>.new(` site in one file."""
    consts = {
        match.group(1): match.group(2).removeprefix("res://mods/unfplap/")
        for match in PRELOAD_CONST.finditer(text)
    }
    out: list[tuple[int, str, str]] = []
    for match in NEW_CALL.finditer(text):
        target = consts.get(match.group(1), "")
        if target in facades:
            out.append((line_of(text, match.start()), match.group(1), target))
    return out


def construction_failures(path: str, text: str,
                          facade_lifetimes_by_path: dict[str, str] | None = None,
                          roots: dict[str, str] | None = None) -> list[str]:
    """A service is constructed only by its lifetime's root; a node helper is not a facade."""
    lifetimes = facade_lifetimes() if facade_lifetimes_by_path is None else facade_lifetimes_by_path
    roots = ROOT_FOR_LIFETIME if roots is None else roots
    out: list[str] = []
    for line, _const, target in facade_constructions(text, lifetimes):
        lifetime = lifetimes[target]
        root = roots.get(lifetime)
        if root is None or path == root:
            continue
        out.append(
            "%s:%d constructs the %s facade %s; only %s constructs a %s-lifetime service" % (
                path, line, lifetime, target, root, lifetime))
    return out


def check_module_construction(failure: Failure) -> None:
    lifetimes = facade_lifetimes()
    for path in shipped_sources():
        name = rel(path)
        failure.extend(construction_failures(name, read_text(str(path)), lifetimes))


# --------------------------------------------------------------------------- rule 4: node factories


def node_factory_failures(path: str, text: str, owners: dict[str, set[str]]) -> list[str]:
    """A node contract is constructed by its owner and by no other file."""
    consts = {
        match.group(1): match.group(2).removeprefix("res://mods/unfplap/")
        for match in PRELOAD_CONST.finditer(text)
    }
    out: list[str] = []
    for match in NEW_CALL.finditer(text):
        target = consts.get(match.group(1), "")
        if target not in owners:
            continue
        allowed = owners[target]
        if path in allowed:
            continue
        out.append(
            "%s:%d constructs the node %s; only %s constructs it" % (
                path, line_of(text, match.start()), target, " and ".join(sorted(allowed))))
    return out


def check_node_factories(failure: Failure) -> None:
    for path in shipped_sources():
        failure.extend(node_factory_failures(
            rel(path), read_text(str(path)), NODE_FACTORY_OWNERS))


# --------------------------------------------------------------------------- rule 5: node contracts


def node_contract_failures(contracts: dict[str, tuple[str, ...]],
                           files: list[str]) -> list[str]:
    """Every node carries its contract; only its root may name the public locator api.gd."""
    out: list[str] = []
    for root, expected in sorted(contracts.items()):
        present = [name for name in expected if name in files]
        if not present:
            out.append("%s/ has no %s: a node names its contract" % (root, NODE_CONTRACT_NAME))
        for name in sorted(files):
            if name.startswith(root + "/") and name.endswith("/api.gd") \
                    and name != root + "/api.gd":
                out.append("%s carries a service facade; a node has a %s" % (
                    name, NODE_CONTRACT_NAME))
    return out


def check_node_contracts(failure: Failure) -> None:
    files = [rel(path) for path in shipped_sources()]
    failure.extend(node_contract_failures(node_contracts(), files))
    # Every node exists, and no node.gd outside the contract set is a second entry point.
    for root in (ACT_ROOT,) + NODE_ROOTS:
        if not any(path.startswith(root + "/") for path in files):
            failure.add("missing the %s/ node" % root)
            continue
    for path in shipped_sources():
        name = rel(path)
        if not name.endswith("/" + NODE_CONTRACT_NAME):
            continue
        if not any(name in contracts for contracts in node_contracts().values()):
            failure.add("%s is a stray %s; a node has one contract per module" % (
                name, NODE_CONTRACT_NAME))


# --------------------------------------------------------------------------- rule 6: attachment


def attach_failures(path: str, text: str, expected: dict[str, str],
                    function: str = WORLD_ROOT) -> list[str]:
    """The root preloads, constructs and attaches every service facade of its lifetime, and names it."""
    out: list[str] = []
    consts = {
        match.group(1): match.group(2).removeprefix("res://mods/unfplap/")
        for match in PRELOAD_CONST.finditer(text)
    }
    offsets = function_offsets(text)
    assigned: dict[str, str] = {}
    for match in NEW_ASSIGN.finditer(text):
        if enclosing_function(offsets, match.start()) == function:
            assigned[match.group(1)] = match.group(2)
    attached: dict[str, tuple[int, str]] = {}
    for match in ATTACH.finditer(text):
        if enclosing_function(offsets, match.start()) != function:
            out.append(
                "%s:%d attaches a service in %s(); %s is the only caller" % (
                    path, line_of(text, match.start()),
                    enclosing_function(offsets, match.start()), function))
            continue
        attached.setdefault(match.group(1), (line_of(text, match.start()), match.group(2)))
    for const, sid in sorted(expected.items()):
        if const not in consts:
            out.append("%s: the root does not preload the %s facade" % (path, sid))
            continue
        local = next((name for name, used in assigned.items() if used == const), "")
        if not local:
            out.append(
                "%s: %s does not construct the %s facade (%s)" % (path, function, sid, const))
            continue
        if local not in attached:
            out.append(
                "%s: %s does not attach the %s service (%s)" % (
                    path, function, sid, local))
            continue
        line, node_name = attached[local]
        if not node_name:
            out.append("%s:%d attaches the %s service without a name" % (path, line, sid))
    return out


def plain_facade_failures(path: str, text: str, plain: dict[str, str],
                          function: str = WORLD_ROOT) -> list[str]:
    """A plain facade is preloaded, constructed where it has a constructor, held as a field and
    never attached as a child."""
    out: list[str] = []
    consts = {
        match.group(1): match.group(2).removeprefix("res://mods/unfplap/")
        for match in PRELOAD_CONST.finditer(text)
    }
    assigned = {
        match.group(2): match.group(1) for match in NEW_ASSIGN.finditer(text)
    }
    for target, reason in sorted(plain.items()):
        const = next((name for name, used in consts.items() if used == target), "")
        if not const:
            out.append("%s: the root does not preload the plain facade %s (%s)" % (
                path, target, reason))
            continue
        local = assigned.get(const, "")
        if not local and target != WORLD_STATIC:
            out.append("%s: %s does not construct the plain facade %s (%s)" % (
                path, function, target, reason))
            continue
        if local and re.search(r'\b_attach\(\s*%s\s*,' % re.escape(local), text):
            out.append("%s: attaches the plain facade %s; only a Node service is attached" % (
                path, target))
    return out


def child_site_failures(path: str, text: str, helpers: set[str]) -> list[str]:
    """Only the attach helper may parent a service."""
    offsets = function_offsets(text)
    out: list[str] = []
    for match in ADD_CHILD.finditer(text):
        owner = enclosing_function(offsets, match.start())
        if owner in helpers:
            continue
        out.append(
            "%s:%d creates a child node in %s(); %s is the one attach site" % (
                path, line_of(text, match.start()), owner, " and ".join(sorted(helpers))))
    return out


def entry_name_failures(path: str, text: str) -> list[str]:
    """The loader owns the host name; the entry never renames itself."""
    return [
        "%s:%d renames the entry; the loader defines the host name" % (
            path, line_of(text, match.start()))
        for match in SELF_NAME.finditer(text)
    ]


def fixed_name_failures(path: str, text: str,
                        names: tuple[str, ...] = FIXED_CHILD_NAMES) -> list[str]:
    """The cross-mod API node keeps its fixed child name, by literal or by its one const."""
    out: list[str] = []
    for name in names:
        literal = '"%s"' % re.escape(name)
        if re.search(literal, text) and re.search(r"\b_add_node\(", text):
            continue
        out.append("%s: the fixed child name %s is never assigned" % (path, name))
    return out


def facade_consts(text: str, lifetime: str) -> dict[str, str]:
    """The preloaded facades of one lifetime, keyed by their const name, valued by service id."""
    paths = facade_paths()
    out: dict[str, str] = {}
    for match in PRELOAD_CONST.finditer(text):
        target = match.group(2).removeprefix("res://mods/unfplap/")
        if target in UNATTACHED_FACADES:
            continue
        sid = paths.get(target, "")
        if sid and facade_lifetime(sid) == lifetime:
            out[match.group(1)] = sid
    return out


def entry_facades(text: str) -> dict[str, str]:
    """Every facade the entry must attach: both service lifetimes, minus the plain objects."""
    facades = service_facades()
    out: dict[str, str] = {}
    for lifetime in SERVICE_LIFETIMES:
        for const, sid in facade_consts(text, lifetime).items():
            if facades[sid] in PLAIN_FACADES:
                continue
            out[const] = sid
    return out


def check_module_attachment(failure: Failure) -> None:
    main_path = ROOT / "main.gd"
    if not main_path.is_file():
        failure.add("missing main.gd")
        return
    main_text = read_text(str(main_path))
    failure.extend(entry_name_failures("main.gd", main_text))
    failure.extend(fixed_name_failures("main.gd", main_text))
    failure.extend(child_site_failures(
        "main.gd", main_text, {"_attach", "_add_node", "_make_act", "_on_player"}))
    failure.extend(attach_failures(
        "main.gd", main_text, entry_facades(main_text), WORLD_ROOT))
    failure.extend(plain_facade_failures("main.gd", main_text, PLAIN_FACADES, WORLD_ROOT))


# --------------------------------------------------------------------------- rule 7: act lock


def act_lock_failures(text: str) -> list[str]:
    """The act lock takes the entry's factory, allocates the serial and releases only its holder."""
    out: list[str] = []
    init = function_body(text, "_init")
    if "act_factory: Callable" not in init:
        out.append("act_lock/api.gd:_init() must take the Act factory as `act_factory: Callable`")
    if "_act_factory = act_factory" not in init:
        out.append("act_lock/api.gd:_init() must store the Act factory")
    acquire = function_body(text, "acquire")
    if "_act_factory.call(" not in acquire:
        out.append("act_lock/api.gd:acquire() must ask the Act factory for the new act")
    if not re.search(r"^\s*_act\s*=\s*act\b", acquire, re.MULTILINE):
        out.append("act_lock/api.gd:acquire() must hold the factory's act")
    release = function_body(text, "release")
    if "act == _act" not in release:
        out.append("act_lock/api.gd:release() must compare the act it is given with its holder")
    public = {
        name for name in re.findall(r"^func ([A-Za-z]\w*)\(", text, re.MULTILINE)
        if not name.startswith("_")
    }
    for name in sorted(public - LOCK_SURFACE):
        out.append("act_lock/api.gd:%s() is a new public member; the lock surface is fixed" % name)
    for name in ("locked", "acquire", "release"):
        if name not in public:
            out.append("act_lock/api.gd is missing the lock member %s()" % name)
    return out


def act_factory_failures(main_text: str) -> list[str]:
    """The entry binds one Act factory to the lock, and only that factory constructs the Act."""
    out: list[str] = []
    match = re.search(
        r"\bACT_LOCK\.new\(\s*(?:Callable\(\s*self\s*,\s*\"(?P<callable>[A-Za-z_]\w*)\"\s*\)"
        r"|(?P<method>[A-Za-z_]\w*\b)(?!\s*\())",
        main_text)
    if match is None:
        out.append("main.gd must pass the Act factory to the act lock")
        return out
    name = match.group("callable") or match.group("method") or ""
    body = function_body(main_text, name)
    if not body:
        out.append("main.gd must define the Act factory %s()" % name)
    elif "ACT.new(" not in body:
        out.append("main.gd:%s() must construct the Act node" % name)
    return out


def check_act_lock(failure: Failure) -> None:
    lock_path = ROOT / "act_lock" / "api.gd"
    if not lock_path.is_file():
        failure.add("missing act_lock/api.gd: the one live act owns the lock")
    else:
        failure.extend(act_lock_failures(read_text(str(lock_path))))
    main_path = ROOT / "main.gd"
    if main_path.is_file():
        failure.extend(act_factory_failures(read_text(str(main_path))))


# --------------------------------------------------------------------------- rule 8: groups


def group_failures(path: str, text: str, group: str, helper: str) -> list[str]:
    """The world group is added by its attach helper, to the service it is attaching."""
    consts = {
        match.group(1): match.group(2)
        for match in re.finditer(r'^const\s+(\w+)\s*:=\s*"([^"]+)"', text, re.MULTILINE)
    }
    offsets = function_offsets(text)
    out: list[str] = []
    hits = 0
    for match in GROUP_CALL.finditer(text):
        argument = match.group(2)
        value = consts.get(argument, argument.strip('"'))
        if value != group:
            continue
        hits += 1
        owner = enclosing_function(offsets, match.start())
        if owner != helper:
            out.append(
                "%s:%d adds the %s world group in %s(); %s is the one site" % (
                    path, line_of(text, match.start()), group, owner, helper))
        if not match.group(1):
            out.append(
                "%s:%d adds the %s world group to the file's own node" % (
                    path, line_of(text, match.start()), group))
    if hits == 0:
        out.append("%s: %s never adds the %s world group" % (path, helper, group))
    return out


def check_world_group(failure: Failure) -> None:
    main_path = ROOT / "main.gd"
    if not main_path.is_file():
        return
    failure.extend(group_failures(
        "main.gd", read_text(str(main_path)), WORLD_GROUP, WORLD_HELPER))


# --------------------------------------------------------------------------- rule 9: cross-side


def file_side(path: str) -> str:
    """The private-boundary side a shipped path belongs to; the entry and `shared/` answer ""."""
    if path == "main.gd" or path == "api.gd":
        return ""
    owner = owner_of(path)
    if owner is None:
        return ""
    if owner.kind in ("act", "node"):
        return "world"
    if owner.kind == "component":
        return component_lifetime(owner.id)
    if owner.kind != "service":
        return ""
    return facade_lifetime(owner.id)


def act_private_exceptions() -> set[tuple[str, str]]:
    """The ledger's exact `act-private` pairs; another kind or a wildcard pardons nothing."""
    rows = load_json(EXCEPTIONS, {"exceptions": []}).get("exceptions", [])
    return {
        (str(row.get("from", "")), str(row.get("to", "")))
        for row in rows
        if row.get("kind") == "act-private"
    }


def cross_side_failures(path: str, text: str, side_of=None,
                        facades: dict[str, str] | None = None,
                        exceptions: set[tuple[str, str]] | None = None) -> list[str]:
    """A facade is public across sides; a private file is not, except the typed records.

    A root composes its side's nodes, so the private-file rule applies to services only;
    the construction rule names the one root a service may be built in. A node is public
    through its `public` files. An act-private preload needs its own
    ledger row, matched on the exact `(from, to)` pair.
    """
    side_of = file_side if side_of is None else side_of
    facades = facade_paths() if facades is None else facades
    exceptions = act_private_exceptions() if exceptions is None else exceptions
    source_side = side_of(path)
    if not source_side:
        return []
    owner = owner_of(path)
    out: list[str] = []
    for offset, literal in import_literals(text):
        target = resolve_import(path, literal)
        if target.startswith(("res://", "user://")):
            continue
        target_side = side_of(target)
        if not target_side or target_side == source_side:
            continue
        target_owner = owner_of(target)
        if target in facades or (target_owner is not None and not target_owner.private):
            continue
        if (path, target) in exceptions:
            continue
        if owner is None or owner.kind not in ("service", "act", "node", "component"):
            continue
        out.append(
            "%s:%d preloads the %s file %s from the %s side" % (
                path, line_of(text, offset), target_side, target, source_side))
    return out


def check_cross_side(failure: Failure) -> None:
    facades = facade_paths()
    for path in shipped_sources():
        name = rel(path)
        text = read_text(str(path))
        failure.extend(cross_side_failures(name, text, facades=facades))
        for line in dynamic_act_loads(text):
            failure.add(
                "%s:%d builds an act script path in load(); name the preload literal" % (
                    name, line))


# --------------------------------------------------------------------------- rule 10: static lifetime


def static_lifetime_failures(path: str, lifetime: str, text: str) -> list[str]:
    """A world-lifetime facade is an instance; static state belongs to the process class and the
    one static read facade."""
    if lifetime not in NODE_BASE_LIFETIMES or path == WORLD_STATIC:
        return []
    out: list[str] = []
    lines = text.splitlines()
    for match in STATIC_VAR.finditer(text):
        line = lines[line_of(text, match.start()) - 1]
        # The config handle is the mandated import form on every consumer, a facade included.
        if "config/api.gd" in line and ".CFG" in line:
            continue
        if LOGGER_HANDLE.match(line):
            continue
        out.append(
            "%s:%d declares `static var %s`; a %s facade is an instance, not a registry" % (
                path, line_of(text, match.start()), match.group(1), lifetime))
    return out


def world_alias_failures(path: str, text: str) -> list[str]:
    """`WORLD` may name only the static read facade; a non-preload const (the settings section
    name) is not an alias."""
    out: list[str] = []
    for match in PRELOAD_CONST.finditer(text):
        if match.group(1) == "WORLD" and match.group(2) != WORLD_FACADE:
            out.append(
                "%s:%d aliases WORLD to %s; %s is the one static read facade" % (
                    path, line_of(text, match.start()), match.group(2), WORLD_FACADE))
    return out


def check_static_lifetime(failure: Failure) -> None:
    lifetimes = facade_lifetimes()
    for path in shipped_sources():
        name = rel(path)
        text = read_text(str(path))
        lifetime = lifetimes.get(name)
        if lifetime is not None:
            failure.extend(static_lifetime_failures(name, lifetime, text))
        failure.extend(world_alias_failures(name, text))

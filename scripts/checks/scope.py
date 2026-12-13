"""The scope tree: declarations, roots, node contracts, attachment and cross-scope edges.

Each rule is a pure function over a path and its text so ``fixtures.py`` can drive both
directions; the ``check_*`` wrappers only feed the real tree into them.
"""
from __future__ import annotations

import re

from .context import (
    ACT_ROOT,
    DECLARATION_FIELDS,
    EXCEPTIONS,
    FROZEN_HEADERS,
    LEGACY_DECLARATION_FIELDS,
    NODE_CONTRACTS,
    NODE_CONTRACT_NAME,
    NODE_ROOTS,
    PLAIN_FACADES,
    ROOT,
    SCOPES,
    SERVICES,
    UNATTACHED_FACADES,
    WORLD_STATIC,
    component_scope,
    declaration_of,
    facade_for,
    facade_scope,
    is_component_public,
    is_node_contract,
    load_json,
    owner_of,
    read_text,
    shipped_sources,
)
from .failure import Failure, rel
from .graph import ACT_NODE, PUBLIC_NODE_FILES, PUBLIC_SERVICE_FILES
from .imports import dynamic_act_loads, import_literals, resolve_import
from .text import PRELOAD_CONST, enclosing_function, function_body, function_offsets, line_of

SERVICE_BASE = "shared/service.gd"
NODE_BASES = {"Node", "CanvasLayer", SERVICE_BASE}
NODE_SCOPES = {"world"}
# The one root per scope: the entry constructs every process and World service. A per-body node is
# not a service and is created by its owner, not by a composition root.
ROOT_FOR_SCOPE = {"process": "main.gd", "world": "main.gd"}
WORLD_GROUP = "unfplap_world"
WORLD_HELPER = "_attach"
WORLD_ROOT = "_build"
FIXED_CHILD_NAMES = ("UnfplapApi",)
STATIC_VAR = re.compile(r"^static\s+var\s+(\w+)", re.MULTILINE)
# The per-file log view is a handle, not state the facade owns: it lives on every consumer.
LOGGER_HANDLE = re.compile(
    r'^\s*static\s+var\s+L\s*:=\s*preload\(\s*"[^"]*shared/log\.gd"\s*\)\.L\(')
WORLD_FACADE = "res://mods/unfplap/world/api.gd"

# The node each tree's contract may be constructed by. A node is a scene object owned by one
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


def facade_scopes() -> dict[str, str]:
    """Facade path -> declared scope."""
    return {
        f"{sid}/{facade_for(sid)}": facade_scope(sid)
        for sid in SERVICES
    }


# --------------------------------------------------------------------------- the facade name


def facade_name_failures(path: str) -> list[str]:
    """The one facade name is `api.gd`; the base class under `shared/` keeps its name."""
    if not path.endswith("/service.gd") or path.startswith("shared/"):
        return []
    return ["%s: the facade name is api.gd" % path]


def check_scope_facade_names(failure: Failure) -> None:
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


# --------------------------------------------------------------------------- rule 1: declarations


def declaration_failures(path: str, text: str, sid: str | None) -> list[str]:
    """A facade declares the Scope field and nothing else; a non-facade declares none.

    The scope arrives in the `## Scope:` field or in the header's `## NAME -- world service.`
    sentence; either way it is one of the two composition scopes.
    """
    fields = declaration_of(text)
    if sid is None:
        found = [
            field for field in DECLARATION_FIELDS + LEGACY_DECLARATION_FIELDS
            if field in fields
        ]
        return [
            "%s: a non-facade carries a declaration field ## %s:" % (path, field)
            for field in found
        ]
    out: list[str] = []
    scope = fields.get("Scope", "")
    if not scope:
        sentence = re.search(
            r"^##\s+[A-Z][A-Z0-9_]*\s+--\s+([a-z]+)\s+service\b", text, re.MULTILINE)
        scope = sentence.group(1) if sentence else ""
    if not scope:
        out.append("%s: a facade is missing the ## Scope: field" % path)
    for field in fields:
        if field not in DECLARATION_FIELDS:
            out.append("%s: a facade declares an unknown field ## %s:" % (path, field))
    if scope and scope not in SCOPES:
        out.append(
            "%s: ## Scope: is %s, expected one of %s" % (path, scope, "|".join(SCOPES)))
    return out


def check_scope_declarations(failure: Failure) -> None:
    facades = facade_paths()
    for path in shipped_sources():
        name = rel(path)
        if name in FROZEN_HEADERS:
            continue
        failure.extend(declaration_failures(name, read_text(str(path)), facades.get(name)))


# --------------------------------------------------------------------------- rule 2: the Node base


def node_base_failures(path: str, scope: str, chain: list[str]) -> list[str]:
    """A World facade is a Node; a process facade may be anything, and the plain facades are the
    named exceptions."""
    if scope not in NODE_SCOPES or path in PLAIN_FACADES:
        return []
    if any(base in NODE_BASES for base in chain):
        return []
    found = chain[0] if chain else "no extends"
    return [
        "%s: a %s facade must extend Node, CanvasLayer or %s (found %s)" % (
            path, scope, SERVICE_BASE, found)
    ]


def check_scope_bases(failure: Failure) -> None:
    for sid in SERVICES:
        path = f"{sid}/{facade_for(sid)}"
        failure.extend(node_base_failures(path, facade_scope(sid), base_chain(path)))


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
                          facade_scopes_by_path: dict[str, str] | None = None,
                          roots: dict[str, str] | None = None) -> list[str]:
    """A service is constructed only by its scope's root; a node helper is not a facade."""
    scopes = facade_scopes() if facade_scopes_by_path is None else facade_scopes_by_path
    roots = ROOT_FOR_SCOPE if roots is None else roots
    out: list[str] = []
    for line, _const, target in facade_constructions(text, scopes):
        scope = scopes[target]
        root = roots.get(scope)
        if root is None or path == root:
            continue
        out.append(
            "%s:%d constructs the %s facade %s; only %s constructs a %s service" % (
                path, line, scope, target, root, scope))
    return out


def check_scope_construction(failure: Failure) -> None:
    scopes = facade_scopes()
    for path in shipped_sources():
        name = rel(path)
        failure.extend(construction_failures(name, read_text(str(path)), scopes))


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


def check_scope_node_factories(failure: Failure) -> None:
    for path in shipped_sources():
        failure.extend(node_factory_failures(
            rel(path), read_text(str(path)), NODE_FACTORY_OWNERS))


# --------------------------------------------------------------------------- rule 5: node contracts


def node_contract_failures(contracts: dict[str, tuple[str, ...]],
                           files: list[str]) -> list[str]:
    """Every node tree carries its contract; only its root may name the public locator api.gd."""
    out: list[str] = []
    for root, expected in sorted(contracts.items()):
        present = [name for name in expected if name in files]
        if not present:
            out.append("%s/ has no %s: a node tree names its contract" % (root, NODE_CONTRACT_NAME))
        for name in sorted(files):
            if name.startswith(root + "/") and name.endswith("/api.gd") \
                    and name != root + "/api.gd":
                out.append("%s carries a service facade; a node tree has a %s" % (
                    name, NODE_CONTRACT_NAME))
    return out


def check_scope_node_contracts(failure: Failure) -> None:
    files = [rel(path) for path in shipped_sources()]
    failure.extend(node_contract_failures(NODE_CONTRACTS, files))
    # Every node tree exists, and no node.gd outside the contract set is a second entry point.
    for root in (ACT_ROOT,) + NODE_ROOTS:
        if not any(path.startswith(root + "/") for path in files):
            failure.add("missing the %s/ node tree" % root)
            continue
    for path in shipped_sources():
        name = rel(path)
        if not name.endswith("/" + NODE_CONTRACT_NAME):
            continue
        if not any(name in contracts for contracts in NODE_CONTRACTS.values()):
            failure.add("%s is a stray %s; a node tree has one contract per tree" % (
                name, NODE_CONTRACT_NAME))


# --------------------------------------------------------------------------- rule 6: attachment


def attach_failures(path: str, text: str, expected: dict[str, str],
                    helper: str = WORLD_HELPER,
                    function: str = WORLD_ROOT) -> list[str]:
    """The root preloads, constructs and attaches every Node service of its scope, and names it."""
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


def facade_consts(text: str, scope: str) -> dict[str, str]:
    """The preloaded facades of one scope, keyed by their const name, valued by service id."""
    paths = facade_paths()
    out: dict[str, str] = {}
    for match in PRELOAD_CONST.finditer(text):
        target = match.group(2).removeprefix("res://mods/unfplap/")
        if target in UNATTACHED_FACADES:
            continue
        sid = paths.get(target, "")
        if sid and facade_scope(sid) == scope:
            out[match.group(1)] = sid
    return out


def entry_facades(text: str) -> dict[str, str]:
    """Every facade the entry must attach: both scopes, minus the plain objects."""
    facades = service_facades()
    out: dict[str, str] = {}
    for scope in SCOPES:
        for const, sid in facade_consts(text, scope).items():
            if facades[sid] in PLAIN_FACADES:
                continue
            out[const] = sid
    return out


def check_scope_attachment(failure: Failure) -> None:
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
        "main.gd", main_text, entry_facades(main_text), WORLD_HELPER, WORLD_ROOT))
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


def check_scope_act_lock(failure: Failure) -> None:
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
    """A scope group is added by its attach helper, to the service it is attaching."""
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
                "%s:%d adds the %s scope group in %s(); %s is the one site" % (
                    path, line_of(text, match.start()), group, owner, helper))
        if not match.group(1):
            out.append(
                "%s:%d adds the %s scope group to the file's own node" % (
                    path, line_of(text, match.start()), group))
    if hits == 0:
        out.append("%s: %s never adds the %s scope group" % (path, helper, group))
    return out


def check_scope_groups(failure: Failure) -> None:
    main_path = ROOT / "main.gd"
    if not main_path.is_file():
        return
    failure.extend(group_failures(
        "main.gd", read_text(str(main_path)), WORLD_GROUP, WORLD_HELPER))


# --------------------------------------------------------------------------- rule 9: cross-scope


def file_scope(path: str) -> str:
    """The scope a shipped path belongs to; `Other`, `shared/` and the entry answer ""."""
    if path == "main.gd" or path == "api.gd":
        return ""
    owner = owner_of(path)
    if owner is None:
        return ""
    if owner.kind in ("act", "node"):
        return "world"
    if owner.kind == "component":
        return component_scope(owner.id)
    if owner.kind != "service":
        return ""
    return facade_scope(owner.id)


def act_private_exceptions() -> set[tuple[str, str]]:
    """The ledger's exact `act-private` pairs; another kind or a wildcard pardons nothing."""
    rows = load_json(EXCEPTIONS, {"exceptions": []}).get("exceptions", [])
    return {
        (str(row.get("from", "")), str(row.get("to", "")))
        for row in rows
        if row.get("kind") == "act-private"
    }


def cross_scope_failures(path: str, text: str, scope_of=None,
                         facades: dict[str, str] | None = None,
                         exceptions: set[tuple[str, str]] | None = None) -> list[str]:
    """A facade is public across scopes; a private file is not, except the typed records.

    A root composes its scope's node trees, so the private-file rule applies to services only;
    the construction rule names the one root a service may be built in. A node tree is public
    through its contract and the shared public node files. An act-private preload needs its own
    ledger row, matched on the exact `(from, to)` pair.
    """
    scope_of = file_scope if scope_of is None else scope_of
    facades = facade_paths() if facades is None else facades
    exceptions = act_private_exceptions() if exceptions is None else exceptions
    source = scope_of(path)
    if not source:
        return []
    owner = owner_of(path)
    out: list[str] = []
    for offset, literal in import_literals(text):
        target = resolve_import(path, literal)
        if target.startswith(("res://", "user://")):
            continue
        target_scope = scope_of(target)
        if not target_scope or target_scope == source:
            continue
        if target in facades or target in PUBLIC_SERVICE_FILES:
            continue
        if target == ACT_NODE or is_node_contract(target) or target in PUBLIC_NODE_FILES:
            continue
        if is_component_public(target):
            continue
        if (path, target) in exceptions:
            continue
        if owner is None or owner.kind not in ("service", "act", "node", "component"):
            continue
        out.append(
            "%s:%d preloads the %s file %s from the %s scope" % (
                path, line_of(text, offset), target_scope, target, source))
    return out


def check_scope_cross(failure: Failure) -> None:
    facades = facade_paths()
    for path in shipped_sources():
        name = rel(path)
        text = read_text(str(path))
        failure.extend(cross_scope_failures(name, text, facades=facades))
        for line in dynamic_act_loads(text):
            failure.add(
                "%s:%d builds an act script path in load(); name the preload literal" % (
                    name, line))


# --------------------------------------------------------------------------- rule 10: static state


def static_state_failures(path: str, scope: str, text: str) -> list[str]:
    """A world facade is an instance; static state belongs to the process class and the one
    static read facade."""
    if scope not in NODE_SCOPES or path == WORLD_STATIC:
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
                path, line_of(text, match.start()), match.group(1), scope))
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


def check_scope_statics(failure: Failure) -> None:
    scopes = facade_scopes()
    for path in shipped_sources():
        name = rel(path)
        text = read_text(str(path))
        scope = scopes.get(name)
        if scope is not None:
            failure.extend(static_state_failures(name, scope, text))
        failure.extend(world_alias_failures(name, text))

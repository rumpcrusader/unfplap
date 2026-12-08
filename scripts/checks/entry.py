"""The entry, the ownership rule, the lifecycle list and the one-sink rule."""
from __future__ import annotations

import re
from pathlib import Path

from .context import ROOT, all_sources, owner_of, read_text, shipped_sources
from .failure import Failure, rel
from .text import (
    CALLABLE_TARGET,
    INFERRED_VAR,
    MOD_EXTENDS,
    PRELOAD_CONST,
    TYPED_VAR,
    _code_lines,
    line_of,
)

MAIN_CONST = re.compile(
    r'^const\s+([A-Z][A-Z0-9_]*)\s*:=\s*preload\("(res://[^"]+)"\)', re.MULTILINE)
MAIN_WORLD = re.compile(r"^func _build\(\) -> void:\n(.*?)(?=^func )", re.MULTILINE | re.DOTALL)
MAIN_WORLD_NEW = re.compile(r"\b([A-Z][A-Z0-9_]*)\.new\(")
ENTRY_MEMBER = re.compile(r"(?<![\w.])main\.(?!gd\b)[A-Za-z_]\w*")
ENTRY_DECLARATION = re.compile(r"^\s*(?:var|const)\s+main\b", re.MULTILINE)
ENTRY_PRELOAD = re.compile(r'(?:preload|load)\(\s*"[^"]*main\.gd"')
ENTRY_ARGUMENT = re.compile(r"[(,]\s*main\s*[:,)]")
# The world facade is the scene read surface: the game, the player rig and the shared modules.
WORLD_ALLOWED = ("res://world/", "res://player/", "res://mods/unfplap/shared/",
                 "res://mods/unfplap/world/")
WORLD_IMPORT = re.compile(r'(?:preload|load)\("(res://[^"]+\.gd)"\)')
WORLD_EXTENDS = re.compile(r'^extends\s+"(res://[^"]+)"', re.MULTILINE)
# The lifecycle base is a no-behaviour contract; the HUD is the one non-base Node service.
SERVICE_BASE = "shared/service.gd"
HUD_FACADE = "hud/api.gd"
ACT_LOCK_FACADE = "act_lock/api.gd"
API_FACADE = "api.gd"
# The entry's service list holds Node services only; the plain facades are held as fields.
SERVICE_LIST = re.compile(r"^var _services:\s*Array\[Node\]", re.MULTILINE)
SERVICE_APPEND = re.compile(r"_services\.append\(\s*([A-Za-z_]\w*)\s*\)")
HOOKS = ("on_world", "on_world_closed", "on_player", "shutdown")
# A file over this many lines is reported as a smell, never as a failure. Size is a hint that a
# module may be mixing concerns; the ownership and boundary rules below are the hard gates.
LARGE_FILE_LINES = 1000
# One sink and one profiler: every other script reaches them through its own `L` view and `PERF`.
LOG_MODULES = {"shared/log.gd", "shared/perf.gd"}
LOG_MODULE = "shared/log.gd"
# A consumer's logger use, its one declaration, and the removed module-static handle.
LOGGER_USE = re.compile(r"(?<![\w.])L\.(?:debug|warning|error|block|enabled|set_debug)\b")
LOGGER_DECL = re.compile(
    r'^static\s+var\s+L\s*:=\s*preload\(\s*"([^"]+)"\s*\)\.L\(\s*"([^"]*)"\s*\)\s*$',
    re.MULTILINE)
OLD_LOGGER = re.compile(r"(?<![\w.])LOG\.|^\s*const\s+LOG\b", re.MULTILINE)
LOG_BLEED = (
    "print(",
    "printerr(",
    "push_warning(",
    "push_error(",
    '"[unfplap] "',
    "get_ticks_usec() -",
    "Performance.get_monitor",
    "Engine.get_frames_per_second",
    "RenderingServer.get_rendering_info",
)


def _script_methods(path: Path, seen: set[Path]) -> tuple[bool, set[str]]:
    """(fully_scanned, functions) for one mod script and its mod ancestors."""
    if path in seen or not path.is_file():
        return False, set()
    seen.add(path)
    text = _code_lines(read_text(str(path)))
    names = set(re.findall(r"^(?:static\s+)?func\s+(\w+)\(", text, re.MULTILINE))
    parent = MOD_EXTENDS.search(text)
    if parent:
        target = ROOT / parent.group(1).replace("res://mods/unfplap/", "")
        nested, inherited = _script_methods(target, seen)
        return nested, names | inherited
    if re.search(r"^extends\b", text, re.MULTILINE):
        return False, names
    return True, names


def check_callable_targets(failure: Failure) -> None:
    """A named callback must name a method that exists.

    `Callable(self, "name")` is checked against the same file. `Callable(obj, "name")` is checked
    when `obj` is a module-level field or constant whose declared or inferred type is one of the
    mod's preloaded scripts; an unresolvable receiver is skipped. This is the guard that keeps a
    renamed helper from silently returning its fallback forever.
    """
    cache: dict[Path, tuple[bool, set[str]]] = {}
    for path in shipped_sources():
        text = _code_lines(read_text(str(path)))
        funcs = set(re.findall(r"^(?:static\s+)?func\s+(\w+)\(", text, re.MULTILINE))
        consts = {m.group(1): m.group(2) for m in PRELOAD_CONST.finditer(text)}
        types: dict[str, str] = {}
        for match in TYPED_VAR.finditer(text):
            name, declared = match.group(1), match.group(2)
            if declared in consts:
                types[name] = consts[declared]
        for match in INFERRED_VAR.finditer(text):
            name, declared = match.group(1), match.group(2)
            if declared in consts:
                types.setdefault(name, consts[declared])
        for match in CALLABLE_TARGET.finditer(text):
            receiver, method = match.group(1), match.group(2)
            line = line_of(text, match.start())
            if receiver == "self":
                if method not in funcs:
                    failure.add("%s:%d binds Callable(self, \"%s\") but defines no %s()" % (
                        rel(path), line, method, method))
                continue
            target = types.get(receiver)
            if not target:
                continue
            script = ROOT / target.replace("res://mods/unfplap/", "")
            if not script.is_file():
                continue
            if script not in cache:
                cache[script] = _script_methods(script, set())
            scanned, names = cache[script]
            if scanned and method not in names:
                failure.add("%s:%d binds Callable(%s, \"%s\") but %s defines no %s()" % (
                    rel(path), line, receiver, method, rel(script), method))


def check_owners(failure: Failure) -> None:
    """Every shipped `.gd` must belong to a service, a node tree, `shared/` or the entry."""
    for path in shipped_sources():
        name = rel(path)
        if owner_of(name) is None:
            failure.add("%s has no owner: a shipped .gd belongs to a service, to a node tree, to "
                        "a component, to shared/ or to main.gd, api.gd" % name)


def check_boundaries(failure: Failure) -> None:
    """The composition-root rules: nothing but the entry names the entry, no reach-in into the
    entry, and a scene-only world facade."""
    reach_in = re.compile(r'\bmain\.(?:call|get)\("_')
    entry_rules = (
        (ENTRY_MEMBER, "a preloaded facade, a `WORLD` read or a host parameter"),
        (ENTRY_DECLARATION, "a preloaded facade, a `WORLD` read or a host parameter"),
        (ENTRY_PRELOAD, "the facade it needs or `WORLD`"),
        (ENTRY_ARGUMENT, "a typed host parameter"),
    )
    for path in shipped_sources():
        if path == ROOT / "main.gd":
            continue
        text = read_text(str(path))
        for match in reach_in.finditer(text):
            failure.add("%s:%d reaches into a private member: %s" % (
                rel(path), line_of(text, match.start()), match.group(0)))
        for pattern, instead in entry_rules:
            for match in pattern.finditer(text):
                failure.add(
                    "%s:%d names the entry (%s): use %s; only main.gd and tests/ may name `main`"
                    % (rel(path), line_of(text, match.start()), match.group(0).strip(), instead))

    # The world facade answers where and what from the scene alone: it imports the game and the
    # shared pure modules, never a service facade, a node tree or the entry.
    world = ROOT / "world" / "api.gd"
    if not world.is_file():
        failure.add("missing world/api.gd")
        return
    source = "\n".join(
        line for line in read_text(str(world)).splitlines()
        if not line.lstrip().startswith("#"))
    imports = [(m.group(1), m.start()) for m in WORLD_IMPORT.finditer(source)]
    imports += [(m.group(1), m.start()) for m in WORLD_EXTENDS.finditer(source)]
    for target, at in imports:
        if target.startswith(WORLD_ALLOWED):
            continue
        failure.add("world/api.gd:%d may not import %s" % (line_of(source, at), target))


def entry_shape_failures(path: str, text: str) -> list[str]:
    """The entry constructs and binds; it never builds a runtime, dispatches by string or owns an
    action handler."""
    out: list[str] = []
    text = _code_lines(text)
    for needle in (".call(", '.get("', '.set("'):
        for match in re.finditer(re.escape(needle), text):
            out.append(
                "%s:%d dispatches by string (%s); name the typed member"
                % (path, line_of(text, match.start()), needle))
    for match in re.finditer(r"\baction_[A-Za-z0-9_]", text):
        out.append(
            "%s:%d registers an action handler; the debug service owns its actions"
            % (path, line_of(text, match.start())))
    for match in re.finditer(r"\b_new_runtime\b|runtime\.gd|(?<![\w.])runtime\.", text):
        out.append(
            "%s:%d names the removed runtime (%s); the Act node and the node trees replaced it"
            % (path, line_of(text, match.start()), match.group(0).strip()))
    return out


def check_entry_shape(failure: Failure) -> None:
    main_path = ROOT / "main.gd"
    if not main_path.is_file():
        failure.add("missing main.gd")
        return
    failure.extend(entry_shape_failures("main.gd", read_text(str(main_path))))


def lifecycle_failures(text: str) -> list[str]:
    """The entry owns one Node service list; the plain lock is not in it; every hook is broadcast."""
    out: list[str] = []
    if not SERVICE_LIST.search(text):
        out.append("main.gd must declare the one typed `_services: Array[Node]` list")
    for match in SERVICE_APPEND.finditer(text):
        if match.group(1) == "act_lock":
            out.append("main.gd appends act_lock to the service list; the lock is a plain value")
    for hook in HOOKS:
        if re.search(r"\.%s\(" % hook, text) is None:
            out.append("main.gd does not broadcast %s() over the service list" % hook)
    return out


def check_entry_lifecycle(failure: Failure) -> None:
    main_path = ROOT / "main.gd"
    if not main_path.is_file():
        return
    failure.extend(lifecycle_failures(read_text(str(main_path))))


def check_service_bases(failure: Failure) -> None:
    """Every Node service the world root constructs is a `shared/service.gd` descendant; the HUD
    is the one `CanvasLayer`, the act lock the one plain object."""
    main_path = ROOT / "main.gd"
    if not main_path.is_file():
        return
    text = read_text(str(main_path))
    consts = {
        match.group(1): match.group(2).replace("res://mods/unfplap/", "")
        for match in MAIN_CONST.finditer(text)
    }

    def chain(name: str) -> set[str]:
        seen: set[str] = set()
        while name and name not in seen:
            seen.add(name)
            current = ROOT / name
            if not current.is_file():
                break
            match = MOD_EXTENDS.search(read_text(str(current)))
            name = match.group(1).replace("res://mods/unfplap/", "") if match else ""
        return seen

    world = MAIN_WORLD.search(text)
    if world is None:
        failure.add("main.gd defines no _build(); the entry is the one service list")
        return
    for match in MAIN_WORLD_NEW.finditer(world.group(1)):
        const = match.group(1)
        name = consts.get(const, "")
        if not name:
            failure.add("_build() builds %s but no preloaded const resolves it" % const)
        elif name in (HUD_FACADE, ACT_LOCK_FACADE, API_FACADE):
            continue
        elif SERVICE_BASE not in chain(name):
            failure.add(
                "_build() builds %s, which does not extend %s; the world root constructs "
                "only services" % (name, SERVICE_BASE))
    hud_path = ROOT / HUD_FACADE
    if hud_path.is_file():
        hud_text = read_text(str(hud_path))
        for hook in ("on_world", "on_world_closed", "on_player", "shutdown"):
            if not re.search(r"^func %s\(" % hook, hud_text, re.MULTILINE):
                failure.add(
                    "hud/api.gd is missing %s(); it is the one non-base list service" % hook)


def logger_name_failures(path: str, text: str) -> list[str]:
    """Every file logs through its own tagged view; the module-static handle is gone.

    The tag is the file's path below the mod root without `.gd`, so a line names its source
    without the message repeating it. The sink itself is the one exempt file.
    """
    if path == LOG_MODULE:
        return []
    out: list[str] = []
    for match in OLD_LOGGER.finditer(text):
        out.append("%s:%d uses the removed LOG handle; declare its own `static var L`" % (
            path, line_of(text, match.start())))
    use = LOGGER_USE.search(text)
    if use is None:
        return out
    declarations = list(LOGGER_DECL.finditer(text))
    if len(declarations) != 1:
        out.append("%s:%d logs through L but declares %d `static var L` views; declare exactly one"
                   % (path, line_of(text, use.start()), len(declarations)))
        return out
    target, tag = declarations[0].group(1), declarations[0].group(2)
    if not target.endswith(LOG_MODULE):
        out.append("%s:%d declares its log view from %s; the one sink is %s" % (
            path, line_of(text, declarations[0].start()), target, LOG_MODULE))
    if tag != path.removesuffix(".gd"):
        out.append("%s:%d tags its log lines %s; the tag is the file's own path without .gd" % (
            path, line_of(text, declarations[0].start()), tag))
    return out


def check_log_bleed(failure: Failure) -> None:
    """Only the log sink prints and only the profiler reads a clock or an engine monitor."""
    for path in all_sources():
        failure.extend(logger_name_failures(rel(path), read_text(str(path))))
    for path in shipped_sources():
        name = rel(path)
        if name in LOG_MODULES:
            continue
        for number, line in enumerate(read_text(str(path)).splitlines(), start=1):
            if line.lstrip().startswith("#"):
                continue
            for needle in LOG_BLEED:
                if needle in line:
                    failure.add("%s:%d writes outside the one sink (%s): use L or PERF" % (
                        name, number, needle))


def report_large_files() -> None:
    """Report files over the smell threshold. Size is information, not a gate."""
    for path in sorted(shipped_sources()):
        lines = len(read_text(str(path)).splitlines())
        if lines > LARGE_FILE_LINES:
            print("SMELL large file: %s (%d lines)" % (rel(path), lines))

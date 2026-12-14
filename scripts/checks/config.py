"""The config import form, the read-only member contract and the one-facade rule.

Every consumer outside ``config/`` imports the one handle in exactly one shape and reads only public
members. The config service itself is the only process facade allowed public fields.
"""
from __future__ import annotations

import re
from pathlib import Path

from .context import ROOT, facade_lifetime, read_text, shipped_sources
from .failure import Failure, rel
from .text import _code_lines, line_of

CONFIG_FACADE = "config/api.gd"
CONFIG_IMPORT = 'static var C := preload("res://mods/unfplap/config/api.gd").CFG'
CONFIG_PRELOAD = re.compile(r'preload\(\s*"res://mods/unfplap/config/api\.gd"\s*\)')
CONFIG_MEMBER = re.compile(r'(?<![\w.])C\.([A-Za-z_]\w*)')
CONFIG_WRITE = re.compile(
    r'(?<![\w.])C\.([A-Za-z_]\w*)\s*(?:[+\-*/%]?=)(?!=)'
    r'|(?<![\w.])C\.chars\s*\[[^\]]*\]\s*='
    r'|(?<![\w.])C\.chars\.(?:erase|clear|merge|sort|assign)\('
    r'|(?<![\w.])C\.updated\.emit\('
    r'|(?<![\w.])C\.(?:set|call)\(')
TOP_VAR = re.compile(r'^(?:static\s+)?var\s+([A-Za-z_]\w*)')
# The per-file log view: a handle like the config one, not a field the facade exposes.
LOGGER_HANDLE = re.compile(
    r'^static\s+var\s+L\s*:=\s*preload\(\s*"[^"]*shared/log\.gd"\s*\)\.L\(\s*"[^"]*"\s*\)$')
CONFIG_MEMBER_DECL = re.compile(
    r'^(?:var|func|const|static var|signal)\s+([A-Za-z_]\w*)')


def config_members() -> set[str]:
    """The public members of the one config facade: fields, methods, signals and constants."""
    path = ROOT / CONFIG_FACADE
    if not path.is_file():
        return set()
    out: set[str] = set()
    for line in path.read_text(encoding="utf-8").splitlines():
        match = CONFIG_MEMBER_DECL.match(line)
        # The logger handle is machinery, not a setting a consumer may read through `C`.
        if match and not match.group(1).startswith("_") and match.group(1) != "L":
            out.add(match.group(1))
    return out


def import_failures(path: str, text: str) -> list[str]:
    """A consumer imports the config handle in exactly one shape."""
    if path == CONFIG_FACADE:
        return []
    out: list[str] = []
    for number, line in enumerate(text.splitlines(), start=1):
        code = line.split("#", 1)[0]
        if not CONFIG_PRELOAD.search(code):
            continue
        if line.strip() != CONFIG_IMPORT:
            out.append("%s:%d imports config as %s; use `%s`" % (
                path, number, line.strip(), CONFIG_IMPORT))
    return out


def member_failures(path: str, text: str, members: set[str]) -> list[str]:
    """Every `C.<member>` names a public member of the config facade."""
    out: list[str] = []
    code = _code_lines(text)
    for match in CONFIG_MEMBER.finditer(code):
        name = match.group(1)
        if name not in members:
            out.append("%s:%d reads C.%s, which is not a public config member" % (
                path, line_of(code, match.start()), name))
    return out


def write_failures(path: str, text: str) -> list[str]:
    """A consumer never writes the service: no field assignment and no signal emission."""
    out: list[str] = []
    code = _code_lines(text)
    for match in CONFIG_WRITE.finditer(code):
        token = match.group(0).strip()
        out.append("%s:%d writes the config service (%s); use the service's action" % (
            path, line_of(code, match.start()), token))
    return out


def facade_field_failures(path: str, lifetime: str, text: str) -> list[str]:
    """Only config exposes public fields; every other process-lifetime facade keeps them private.

    The mandated `static var C := ...CFG` handle is the one import every consumer carries; it is
    a handle, not a field the facade exposes. The per-file `static var L` log view is the second
    handle and obeys the same rule.
    """
    if lifetime != "process" or path == CONFIG_FACADE:
        return []
    out: list[str] = []
    for number, line in enumerate(text.splitlines(), start=1):
        if line.strip() == CONFIG_IMPORT:
            continue
        if LOGGER_HANDLE.match(line.strip()):
            continue
        match = TOP_VAR.match(line)
        if match and not match.group(1).startswith("_"):
            out.append("%s:%d declares the public field %s; only config exposes fields" % (
                path, number, match.group(1)))
    return out


def nested_facade_failures(path: str) -> list[str]:
    """`api.gd` names a service root, never a module inside one."""
    parts = Path(path).parts
    if Path(path).name != "api.gd" or len(parts) <= 2:
        return []
    return ["%s is a nested facade; a service has exactly one api.gd at its root" % path]


def check_config(failure: Failure) -> None:
    members = config_members()
    for path in shipped_sources():
        name = rel(path)
        text = read_text(str(path))
        failure.extend(import_failures(name, text))
        if not name.startswith("config/"):
            failure.extend(member_failures(name, text, members))
            failure.extend(write_failures(name, text))
        relative = path.relative_to(ROOT).parts
        if path.name == "api.gd" and len(relative) == 2:
            failure.extend(facade_field_failures(name, facade_lifetime(path.parent.name),
                text))
        failure.extend(nested_facade_failures(name))

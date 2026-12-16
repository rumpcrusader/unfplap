"""Fixture checks for the static gate's rules.

The real tree is checked by ``architecture.py --check``; these fixtures pin the two directions of
the graph, node and act boundaries, the re-export scan, the facade note rules and the doc naming
rules with synthetic fixtures, so the gate fails when a rule silently disappears.
"""
from __future__ import annotations

import tempfile
from pathlib import Path

from .act import (
    finish_order_failures,
    lock_release_failures,
    part_callback_failures,
    phase_leak_failures,
    pose_facade_failures,
    start_gate_failures,
    state_failures,
)
from .act_body import (
    body_construction_failures,
    context_handle_failures,
    debug_manifest_failures,
    engine_callback_failures,
    forbidden_act_failures,
    handle_writer_failures,
    lifecycle_call_failures,
    manifest_failures,
    physical_construction_failures,
    physical_instance_failures,
    physical_method_failures,
    physical_reader_failures,
    preload_alias_failures,
    presentation_field_failures,
    production_debug_failures,
    raw_world_failures,
    relative_preload_failures,
    resume_definition_failures,
    surface_failures,
    swap_seam_failures,
    tick_order_failures,
)
from .body_access import (
    access_rows,
    body_access_diff,
    body_access_keys,
    body_access_ledger_rows,
    body_access_path_allowed,
)
from .components import (
    component_edge_allowed,
    component_public_failures,
    component_target_kind,
)
from .config import (
    import_failures,
    member_failures,
    nested_facade_failures,
    facade_field_failures,
    write_failures,
)
from .context import ROOT
from .docs import (
    REQUIRED_PROJECT_DOCS,
    check_docs,
    member_note_failures,
    type_note_failures,
)
from .entry import entry_shape_failures, lifecycle_failures, logger_name_failures
from .failure import Failure
from .game_access import autoload_problems, check_game_accessors
from .graph import is_allowed, reexport_rows, scan_reexports
from .imports import dynamic_act_loads, import_literals, preload_aliases, resolve_import
from .preloads import preload_block_problems
from .modules import (
    act_factory_failures,
    act_lock_failures,
    attach_failures,
    construction_failures,
    cross_side_failures,
    entry_facades,
    entry_name_failures,
    facade_name_failures,
    fixed_name_failures,
    group_failures,
    module_table_failures,
    service_base_failures,
    node_contract_failures,
    node_factory_failures,
    plain_facade_failures,
    static_lifetime_failures,
    world_alias_failures,
)
from .tests_rules import file_read_row_failures, suite_result_failures
from .wiring import (
    injection_failures,
    peer_field_failures,
    peer_param_failures,
    root_purity_failures,
    wire_call_failures,
    wire_purity_failures,
    wire_sites_failures,
)

ALLOWED = (
    ("act/node.gd", "poses/session.gd"),
    ("act/states/progress.gd", "act/readiness/part.gd"),
    ("act/states/start.gd", "act/checks.gd"),
    ("act/node.gd", "act_lock/api.gd"),
    ("act/node.gd", "anatomy/mare/node.gd"),
    ("act/node.gd", "anatomy/api.gd"),
    ("act/node.gd", "dialogue/api.gd"),
    ("act/stool.gd", "stool/prop.gd"),
    ("act/states/finish.gd", "history/api.gd"),
    ("player_initiator/place.gd", "stool/measure.gd"),
    ("mares/api.gd", "anatomy/mare/node.gd"),
    ("mares/api.gd", "heat/node.gd"),
    ("player_initiator/node.gd", "act_lock/api.gd"),
    ("player_initiator/node.gd", "hud/api.gd"),
    ("anatomy/mare/node.gd", "heat/node.gd"),
    ("anatomy/api.gd", "world/api.gd"),
    ("anatomy/api.gd", "config/api.gd"),
    ("anatomy/api.gd", "shared/dock_fit.gd"),
    ("anatomy/mare/coat/deform.gd", "body/coat_surface.gd"),
    ("shared/body_change.gd", "body/form.gd"),
    ("mares/scene.gd", "world/api.gd"),
    ("world/api.gd", "world/privacy_rules.gd"),
    ("history/api.gd", "shared/act_history.gd"),
    ("act/node.gd", "body/body.gd"),
    ("act/body/session.gd", "body/player_body.gd"),
    ("body/body.gd", "world/api.gd"),
    ("body/body.gd", "anatomy/mare/node.gd"),
    ("body/player_body.gd", "anatomy/anon/node.gd"),
)
FORBIDDEN = (
    ("anatomy/api.gd", "mares/api.gd"),
    ("anatomy/api.gd", "history/api.gd"),
    ("anatomy/api.gd", "res://world/life/player_form.gd"),
    ("anatomy/api.gd", "world/privacy_rules.gd"),
    ("main.gd", "res://world/life/player_form.gd"),
    ("player_initiator/node.gd", "res://world/life/player_form.gd"),
    ("shared/x.gd", "res://world/life/player_form.gd"),
    ("shared/x.gd", "world/privacy_rules.gd"),
    ("shared/x.gd", "world/api.gd"),
    ("shared/act_face.gd", "res://world/characters/hybrid_mare/face_poses.gd"),
    ("debug/x.gd", "world/privacy_rules.gd"),
    ("config/api.gd", "world/api.gd"),
    ("config/api.gd", "act/node.gd"),
    ("world/api.gd", "config/api.gd"),
    ("act/states/start.gd", "res://world/life/player_form.gd"),
    ("stool/api.gd", "act/stool.gd"),
    ("debug/host.gd", "poses/engine.gd"),
    ("main.gd", "act/types.gd"),
    ("config/api.gd", "poses/engine.gd"),
    ("act/body/face.gd", "body/physical.gd"),
    ("body/body.gd", "act/types.gd"),
    ("anatomy/mare/coat/deform.gd", "body/physical.gd"),
    ("shared/x.gd", "body/physical.gd"),
    ("body/body.gd", "world/views/navigator.gd"),
    ("body/body.gd", "world/privacy_rules.gd"),
    ("world/api.gd", "body/physical.gd"),
)
GAME_ALLOWED = (
    ("debug/ui.gd", "res://world/ui/menu_style.gd"),
    ("body/body.gd", "res://world/characters/hybrid_mare/pony_flank_touch.gd"),
    ("audio/api.gd", "res://world/audio/interaction_sounds.gd"),
    ("config/profile.gd", "res://world/population/pony_population_config.gd"),
    ("config/ui/page.gd", "res://world/ui/menu_style.gd"),
    ("config/ui/characters.gd", "res://world/ui/menu_picker.gd"),
    ("hud/api.gd", "res://world/ui/control_card.gd"),
)
# Real cross-module preload-const reach-throughs, one per known site.
REEXPORTS = ()
NOTE_CASES = (
    ("noted type", "## A note.\nclass Noted:\n\tpass\n", 0),
    ("unnoted type", "class Unnoted:\n\tpass\n", 1),
    ("underscore type", "class _Private:\n\tpass\n", 0),
)
MEMBER_CASES = (
    ("noted member", "## A note.\nconst PUBLIC := 1\n", 0),
    ("unnoted member", "const PUBLIC := 1\n", 1),
    ("preload const", "const SCRIPT := preload(\"res://a.gd\")\n", 0),
)
SUITE_RESULT_CASES = (
    ("quiet suite", "func run() -> void:\n\tcheck(1 == 1, \"x\")\n", 0),
    ("printed result line", "func run() -> void:\n\tprint(\"X_RESULT checks=1 failures=0\")\n", 1),
)
FILE_READ_CASES = (
    ("file-read row names a suite", {"tests/act/test_node.gd": "the act fixture"},
     {"tests/act/test_node.gd"}, None),
    ("stale file-read row", {"tests/act/hands/test_caress.gd": "the areas fixture"},
     {"tests/act/test_node.gd"}, "no such suite"),
)
def module_rows(overrides=None, drop=(), extra=()) -> list[dict]:
    """The pure module table a module fixture drives; an override changes one row in place."""
    rows = [
        {"id": "main.gd", "kind": "entry", "layer": "core", "lifetime": "process",
         "public": []},
        {"id": "api.gd", "kind": "contract", "layer": "core", "lifetime": "process",
         "public": ["api.gd"]},
        {"id": "alpha", "kind": "service", "layer": "core", "lifetime": "process",
         "public": ["alpha/api.gd"]},
        {"id": "beta", "kind": "component", "layer": "feature", "lifetime": "body",
         "public": ["beta/a.gd"]},
        {"id": "act", "kind": "node", "layer": "feature", "lifetime": "act",
         "public": ["act/node.gd"]},
        {"id": "heat", "kind": "node", "layer": "feature", "lifetime": "body",
         "public": ["heat/node.gd"]},
        {"id": "shared", "kind": "shared", "layer": "shared", "lifetime": "process",
         "public": []},
    ]
    out = [dict(row) for row in rows if row["id"] not in drop]
    for row in out:
        if overrides and row["id"] in overrides:
            row.update(overrides[row["id"]])
    out.extend(extra)
    return out


MODULE_TABLE_CASES = (
    ("module table valid", module_rows(), ("alpha",), ("beta",), ("act", "heat"), None),
    ("module table missing node", module_rows(drop=("heat",)), ("alpha",), ("beta",),
     ("act", "heat"), "missing module heat"),
    ("module table duplicate id",
     module_rows(extra=({"id": "alpha", "kind": "service", "layer": "core",
                         "lifetime": "process", "public": ["alpha/api.gd"]},)),
     ("alpha",), ("beta",), ("act", "heat"), "duplicate module id alpha"),
    ("module table bad kind", module_rows({"alpha": {"kind": "module"}}),
     ("alpha",), ("beta",), ("act", "heat"), "kind must be one of"),
    ("module table bad layer", module_rows({"alpha": {"layer": "foundation"}}),
     ("alpha",), ("beta",), ("act", "heat"), "layer must be one of"),
    ("module table bad lifetime", module_rows({"alpha": {"lifetime": "body"}}),
     ("alpha",), ("beta",), ("act", "heat"), "lifetime must be one of"),
    ("module table service lifetime", module_rows({"alpha": {"lifetime": "body"}}),
     ("alpha",), ("beta",), ("act", "heat"), "service alpha lifetime must be one of"),
    ("module table component lifetime", module_rows({"beta": {"lifetime": "world"}}),
     ("alpha",), ("beta",), ("act", "heat"), "component beta lifetime must be one of"),
    ("module table service public",
     module_rows({"alpha": {"public": ["alpha/facade.gd"]}}),
     ("alpha",), ("beta",), ("act", "heat"), "public must name exactly one alpha/api.gd"),
    ("module table component public",
     module_rows({"beta": {"public": []}}),
     ("alpha",), ("beta",), ("act", "heat"), "component beta public surface is empty"),
    ("module table removed facade field",
     module_rows({"alpha": {"facade": "alpha/api.gd"}}),
     ("alpha",), ("beta",), ("act", "heat"), "facade is no longer a field"),
    ("module table node public",
     module_rows({"act": {"public": []}}),
     ("alpha",), ("beta",), ("act", "heat"), "node act public must name its node.gd"),
    ("module table contract public",
     module_rows({"api.gd": {"public": []}}),
     ("alpha",), ("beta",), ("act", "heat"), "api.gd must be the core cross-mod contract"),
    ("module table node lifetime", module_rows({"act": {"lifetime": "body"}}),
     ("alpha",), ("beta",), ("act", "heat"), "expected act"),
    ("module table unknown", module_rows(extra=({"id": "gamma", "kind": "node",
                                                 "layer": "feature", "lifetime": "body"},)),
     ("alpha",), ("beta",), ("act", "heat"), "unknown module gamma"),
    ("module table shared layer", module_rows({"shared": {"layer": "feature"}}),
     ("alpha",), ("beta",), ("act", "heat"), "shared must be the shared-layer"),
)
SERVICE_BASE_CASES = (
    ("service base world-lifetime service", "alpha/api.gd", "world", ["shared/service.gd", "Node"], None),
    ("service base world canvas", "alpha/api.gd", "world", ["CanvasLayer"], None),
    ("service base process refcounted", "alpha/api.gd", "process", ["RefCounted"], None),
    ("service base world refcounted", "alpha/api.gd", "world", ["RefCounted"],
     "must extend Node"),
    ("service base act lock", "act_lock/api.gd", "world", ["RefCounted"], None),
    ("service base static world", "world/api.gd", "world", ["RefCounted"], None),
)
FACADE_NAME_CASES = (
    ("facade name api", "alpha/api.gd", None),
    ("facade name service", "alpha/service.gd", "the facade name is api.gd"),
    ("facade name base", "shared/service.gd", None),
)
STATIC_CASES = (
    ("world static var", "alpha/api.gd", "world",
     "static var anatomy: Node = null\n", "declares `static var anatomy`"),
    ("process-lifetime static var", "alpha/api.gd", "process",
     "static var instance: Node = null\n", None),
    ("read facade static var", "world/api.gd", "world",
     "static var _game: Node = null\n", None),
    ("plain lock static var", "act_lock/api.gd", "world",
     "static var _act: Node = null\n", "declares `static var _act`"),
    ("instance facade clean", "alpha/api.gd", "world",
     "var peer: Node = null\n", None),
)
WORLD_ALIAS_CASES = (
    ("read facade alias", "alpha/api.gd",
     'const WORLD := preload("res://mods/unfplap/world/api.gd")\n', None),
    ("wrong alias", "alpha/api.gd",
     'const WORLD := preload("res://mods/unfplap/act/node.gd")\n',
     "is the one static read facade"),
    ("string const", "alpha/api.gd", 'const WORLD := "world"\n', None),
)
CONSTRUCTION_CASES = (
    ("construction in the world root", "main.gd",
     'const ALPHA := preload("res://mods/unfplap/alpha/api.gd")\n'
     "func _build() -> void:\n\talpha = ALPHA.new()\n",
     {"alpha/api.gd": "world"}, None),
    ("construction outside its root", "hud/api.gd",
     'const ALPHA := preload("res://mods/unfplap/alpha/api.gd")\n'
     "func _ready() -> void:\n\talpha = ALPHA.new()\n",
     {"alpha/api.gd": "world"}, "only main.gd constructs a world-lifetime service"),
    ("process-lifetime construction in the same root", "main.gd",
     'const ALPHA := preload("res://mods/unfplap/alpha/api.gd")\n'
     "func _build() -> void:\n\talpha = ALPHA.new()\n",
     {"alpha/api.gd": "process"}, None),
    ("process-lifetime construction outside its root", "debug/api.gd",
     'const ALPHA := preload("res://mods/unfplap/alpha/api.gd")\n'
     "func _ready() -> void:\n\talpha = ALPHA.new()\n",
     {"alpha/api.gd": "process"}, "only main.gd constructs a process-lifetime service"),
    ("construction of a node helper", "hud/api.gd",
     'const RECORD := preload("res://mods/unfplap/anatomy/api.gd")\n'
     "func _ready() -> void:\n\tvar record := RECORD.new()\n",
     {"alpha/api.gd": "world"}, None),
)
ATTACH_CASES = (
    ("attach valid", "main.gd",
     'const ALPHA := preload("res://mods/unfplap/alpha/api.gd")\n'
     "func _build() -> void:\n\talpha = ALPHA.new()\n"
     '\t_attach(alpha, "UnfplapAlpha")\n', {"ALPHA": "alpha"}, None),
    ("attach missing", "main.gd",
     'const ALPHA := preload("res://mods/unfplap/alpha/api.gd")\n'
     "func _build() -> void:\n\talpha = ALPHA.new()\n",
     {"ALPHA": "alpha"}, "does not attach the alpha service"),
    ("attach outside its root", "main.gd",
     'const ALPHA := preload("res://mods/unfplap/alpha/api.gd")\n'
     "func _build() -> void:\n\talpha = ALPHA.new()\n"
     '\t_attach(alpha, "UnfplapAlpha")\n'
     "func _ready() -> void:\n\t_attach(alpha, \"UnfplapAlpha\")\n",
     {"ALPHA": "alpha"}, "attaches a service in _ready()"),
    ("attach missing construction", "main.gd",
     'const ALPHA := preload("res://mods/unfplap/alpha/api.gd")\n'
     "func _build() -> void:\n\tpass\n",
     {"ALPHA": "alpha"}, "does not construct the alpha facade"),
)
PLAIN = {"act_lock/api.gd": "the act lock is a plain RefCounted the entry owns"}
PLAIN_CASES = (
    ("plain lock held", "main.gd",
     'const ACT_LOCK := preload("res://mods/unfplap/act_lock/api.gd")\n'
     "var act_lock: ACT_LOCK\n"
     "func _build() -> void:\n\tact_lock = ACT_LOCK.new(Callable(self, \"_new_act\"))\n",
     PLAIN, None),
    ("plain lock attached", "main.gd",
     'const ACT_LOCK := preload("res://mods/unfplap/act_lock/api.gd")\n'
     "var act_lock: ACT_LOCK\n"
     "func _build() -> void:\n\tact_lock = ACT_LOCK.new(Callable(self, \"_new_act\"))\n"
     '\t_attach(act_lock, "UnfplapActLock")\n',
     PLAIN, "attaches the plain facade"),
    ("plain lock never built", "main.gd",
     'const ACT_LOCK := preload("res://mods/unfplap/act_lock/api.gd")\n'
     "func _build() -> void:\n\tpass\n",
     PLAIN, "does not construct the plain facade"),
)
# The entry's attach list is built from preloaded facades: const -> service id, both lifetimes, and
# the plain or unattached facades left out. A const resolved twice was the crash this pins.
ENTRY_FACADES_CASES = (
    ("entry facades name services",
     'const HUD := preload("res://mods/unfplap/hud/api.gd")\n'
     'const HISTORY := preload("res://mods/unfplap/history/api.gd")\n',
     {"HUD": "hud", "HISTORY": "history"}),
    ("entry facades are both lifetimes",
     'const DIALOGUE := preload("res://mods/unfplap/dialogue/api.gd")\n'
     'const MARES := preload("res://mods/unfplap/mares/api.gd")\n',
     {"DIALOGUE": "dialogue", "MARES": "mares"}),
    ("plain facades are not attached",
     'const ACT_LOCK := preload("res://mods/unfplap/act_lock/api.gd")\n'
     'const WORLD := preload("res://mods/unfplap/world/api.gd")\n'
     'static var C := preload("res://mods/unfplap/config/api.gd").CFG\n',
     {}),
)
ENTRY_NAME_CASES = (
    ("entry keeps its name", "func _ready() -> void:\n\tservice.name = \"UnfplapX\"\n", None),
    ("entry renames itself", "func _ready() -> void:\n\tself.name = \"UnfplapEntry\"\n",
     "renames the entry"),
)
FIXED_NAME_CASES = (
    ("fixed child name", 'const API_NODE := "UnfplapApi"\n'
     '_add_node(API.new(), API_NODE)\n', None),
    ("fixed child name missing", 'const API_NODE := "UnfplapOther"\n'
     '_add_node(API.new(), API_NODE)\n', "UnfplapApi is never assigned"),
)
# The per-file log view: one tagged declaration, no module-static handle and the sink exempt.
LOGGER_OK = ('static var L := preload("res://mods/unfplap/shared/log.gd").L("act/x")\n'
             "func run() -> void:\n\tL.debug(\"hello\")\n")
LOGGER_CASES = (
    ("logger view valid", "act/x.gd", LOGGER_OK, None),
    ("logger view relative and read-only", "act/x.gd",
     'static var L := preload("../shared/log.gd").L("act/x")\n'
     "var _gate: Variant = L.enabled\n", None),
    ("logger view unused", "act/x.gd", "func run() -> void:\n\tpass\n", None),
    ("logger view missing", "act/x.gd", "var _gate: Variant = L.enabled\n",
     "declares 0 `static var L` views"),
    ("logger view declared twice", "act/x.gd", LOGGER_OK + LOGGER_OK, "declare exactly one"),
    ("logger tag names another file", "act/x.gd",
     'static var L := preload("res://mods/unfplap/shared/log.gd").L("act/y")\n'
     "var _gate: Variant = L.enabled\n", "tags its log lines act/y"),
    ("logger view from another sink", "act/x.gd",
     'static var L := preload("res://mods/unfplap/shared/perf.gd").L("act/x")\n'
     "var _gate: Variant = L.enabled\n", "the one sink is shared/log.gd"),
    ("logger old handle", "act/x.gd",
     'const LOG := preload("res://mods/unfplap/shared/log.gd")\n'
     "func run() -> void:\n\tLOG.debug(\"hello\")\n", "removed LOG handle"),
    ("logger old declaration only", "act/x.gd",
     'const LOG := preload("res://mods/unfplap/shared/log.gd")\n', "removed LOG handle"),
    ("logger sink exempt", "shared/log.gd", "var _gate: Variant = L.enabled\n", None),
)
GROUP_CASES = (
    ("group in the helper", 'const GROUP := "unfplap_world"\n'
     "func _attach(service: Node) -> void:\n\tservice.add_to_group(GROUP)\n",
     "unfplap_world", "_attach", None),
    ("group outside the helper", 'const GROUP := "unfplap_world"\n'
     "func _ready() -> void:\n\tadd_to_group(GROUP)\n",
     "unfplap_world", "_attach", "adds the unfplap_world world group in _ready()"),
    ("group never added", "func _attach(service: Node) -> void:\n\tpass\n",
     "unfplap_world", "_attach", "never adds the unfplap_world world group"),
)
CROSS_CASES = (
    ("cross-side process-lifetime facade", "world/x.gd",
     {"world/x.gd": "world", "dialogue/api.gd": "process"},
     'const DIALOGUE := preload("res://mods/unfplap/dialogue/api.gd")\n',
     {"dialogue/api.gd": "process"}, set(), None),
    ("cross-side public provider", "act/node.gd",
     {"act/node.gd": "world", "body_change/source.gd": "process"},
     'const SOURCE := preload("res://mods/unfplap/body_change/source.gd")\n',
     {}, set(), None),
    ("cross-side private preload", "act/node.gd",
     {"act/node.gd": "world", "dialogue/private/act_lines.gd": "process"},
     'const LINES := preload("res://mods/unfplap/dialogue/private/act_lines.gd")\n',
     {}, set(), "preloads the process file dialogue/private/act_lines.gd from the world side"),
    ("cross-side process private", "debug/x.gd",
     {"debug/x.gd": "process", "mares/policy.gd": "world"},
     'const POLICY := preload("res://mods/unfplap/mares/policy.gd")\n',
     {}, set(), "preloads the world file mares/policy.gd from the process side"),
    ("cross-side act contract", "debug/executor.gd",
     {"debug/executor.gd": "process", "act/node.gd": "world"},
     'const ACT := preload("res://mods/unfplap/act/node.gd")\n',
     {}, set(), None),
    ("cross-side node contract", "debug/executor.gd",
     {"debug/executor.gd": "process", "heat/node.gd": "world"},
     'const HEAT := preload("res://mods/unfplap/heat/node.gd")\n',
     {}, set(), None),
    ("cross-side public node file", "debug/executor.gd",
     {"debug/executor.gd": "process", "anatomy/api.gd": "world"},
     'const CORE := preload("res://mods/unfplap/anatomy/api.gd")\n',
     {}, set(), None),
    ("cross-side act part still fails", "debug/executor.gd",
     {"debug/executor.gd": "process", "act/body/face.gd": "world"},
     'const FACE := preload("res://mods/unfplap/act/body/face.gd")\n',
     {}, set(), "preloads the world file act/body/face.gd from the process side"),
    ("cross-side act-private exception", "debug/executor.gd",
     {"debug/executor.gd": "process", "act/types.gd": "world"},
     'const TYPES := preload("res://mods/unfplap/act/types.gd")\n',
     {}, {("debug/executor.gd", "act/types.gd")}, None),
    ("cross-side exception is pair-exact", "debug/executor.gd",
     {"debug/executor.gd": "process", "act/body/face.gd": "world"},
     'const FACE := preload("res://mods/unfplap/act/body/face.gd")\n',
     {}, {("debug/executor.gd", "act/types.gd")},
     "preloads the world file act/body/face.gd from the process side"),
)
NODE_FACTORY_OWNERS = {"act/node.gd": {"main.gd"}, "heat/node.gd": {"mares/api.gd"}}
IMPORT_CASES = (
    ("relative parent", "act/states/x.gd", 'const T := preload("../types.gd")\n',
     ["act/types.gd"]),
    ("dot relative", "main.gd", 'const T := preload("./act/types.gd")\n',
     ["act/types.gd"]),
    ("normalized path", "main.gd", 'const T := preload("shared/../act/types.gd")\n',
     ["act/types.gd"]),
    ("spaced and multiline", "act/node.gd",
     'const T := preload(\n\t"res://mods/unfplap/act/types.gd"\n)\n', ["act/types.gd"]),
    ("inner class extends", "debug/x.gd",
     'class A extends "res://mods/unfplap/act/types.gd":\n\tpass\n', ["act/types.gd"]),
    ("single quotes", "act/node.gd", "const T := preload('types.gd')\n", ["act/types.gd"]),
    ("commented out", "act/node.gd", '# const T := preload("types.gd")\n', []),
    ("comment after code", "act/node.gd",
     'const T := preload("types.gd") # preload("other.gd")\n', ["act/types.gd"]),
)
DYNAMIC_LOAD_CASES = (
    ("dynamic act path", 'var s := load("res://mods/unfplap/act/" + name + ".gd")\n', 1),
    ("literal act path", 'const T := load("res://mods/unfplap/act/types.gd")\n', 0),
    ("dynamic other path", 'var s := load("res://mods/unfplap/shared/" + name + ".gd")\n', 0),
    ("commented dynamic", '# load("res://mods/unfplap/act/" + name + ".gd")\n', 0),
)
ACT_IMPORT = 'const ACT := preload("res://mods/unfplap/act/node.gd")\n'
HEAT_IMPORT = 'const HEAT := preload("res://mods/unfplap/heat/node.gd")\n'
NODE_FACTORY_CASES = (
    ("node built by its owner", "main.gd",
     ACT_IMPORT + "func _new_act() -> Node:\n\treturn ACT.new()\n", None),
    ("node built by another file", "history/api.gd",
     ACT_IMPORT + "func _ready() -> void:\n\tvar act := ACT.new()\n",
     "only main.gd constructs it"),
    ("second owner of a mare node", "main.gd",
     HEAT_IMPORT + "func _ready() -> void:\n\tvar heat := HEAT.new()\n",
     "only mares/api.gd constructs it"),
)
NODE_CONTRACT_CASES = (
    ("node has its contract", {"act": ("act/node.gd",)},
     ["act/node.gd", "act/states/start.gd"], None),
    ("node without a contract", {"act": ("act/node.gd",)},
     ["act/states/start.gd"], "has no node.gd"),
    ("node with a public locator", {"anatomy": ("anatomy/mare/node.gd",)},
     ["anatomy/mare/node.gd", "anatomy/api.gd"], None),
    ("node with a nested facade", {"anatomy": ("anatomy/mare/node.gd",)},
     ["anatomy/mare/node.gd", "anatomy/mare/api.gd"], "carries a service facade"),
)
LOCK_OK = (
    "extends RefCounted\n"
    "var _act: Node = null\n"
    "var _act_factory: Callable\n"
    "func _init(act_factory: Callable) -> void:\n\t_act_factory = act_factory\n"
    "func locked() -> bool:\n\treturn _act != null\n"
    "func acquire(request) -> Node:\n"
    "\tvar act: Variant = _act_factory.call(request)\n\t_act = act\n\treturn act\n"
    "func release(act: Node) -> void:\n\tif act == _act:\n\t\t_act = null\n"
)
ACT_LOCK_CASES = (
    ("lock valid", LOCK_OK, None),
    ("lock loses its factory", LOCK_OK.replace("_act_factory.call(request)", "null"),
     "must ask the Act factory"),
    ("lock releases any act", LOCK_OK.replace("if act == _act:", "if act != null:"),
     "must compare the act"),
    ("lock grows its surface", LOCK_OK + "func peek() -> Node:\n\treturn _act\n",
     "new public member"),
)
FACTORY_BOUND = (
    "func _ready() -> void:\n"
    "\tlock = ACT_LOCK.new(Callable(self, \"_make_act\"))\n"
    "func _make_act(request) -> Node:\n\treturn ACT.new(request, lock)\n"
)
FACTORY_REFERENCE = (
    "func _build() -> void:\n"
    "\tact_lock = ACT_LOCK.new(_make_act)\n"
    "func _make_act(request) -> Node:\n\treturn ACT.new(request, act_lock)\n"
)
ACT_FACTORY_CASES = (
    ("factory bound", FACTORY_BOUND, None),
    ("factory method reference", FACTORY_REFERENCE, None),
    ("factory missing", FACTORY_BOUND.replace(
        'Callable(self, "_make_act")', "Callable()"), "must pass the Act factory"),
    ("factory builds nothing", FACTORY_BOUND.replace(
        "return ACT.new(request, lock)", "return null"), "must construct the Act node"),
)
NODE_OK = (
    "var _state: T.State\n\n"
    "func _ready() -> void:\n\tprocess_priority = 100\n\t_state = Start.new()\n\n"
    "func _process(dt: float) -> void:\n\t_state.present(dt, _ctx)\n\n"
    "func _physics_process(dt: float) -> void:\n"
    "\tvar next: T.State = _state.update(dt, _ctx)\n"
    "\tif next != null:\n\t\t_transition(next)\n\n"
    "func _transition(next: T.State) -> void:\n\t_state = next\n"
)
STATE_CASES = (
    ("one state and one update", NODE_OK, None),
    ("two updates in a step", NODE_OK.replace(
        "_state.update(dt, _ctx)", "_state.update(dt, _ctx)\n\t_state.update(dt, _ctx)"),
     "update the state exactly once"),
    ("two transitions in a step", NODE_OK.replace(
        "_transition(next)\n", "_transition(next)\n\t\t_transition(next)\n"),
     "one transition per step"),
    ("a second state writer", NODE_OK + "\nfunc _reset() -> void:\n\t_state = null\n",
     "is the one writer"),
    ("no render present", NODE_OK.replace("_state.present(dt, _ctx)", "pass"),
     "call the state's present"),
    ("no process priority", NODE_OK.replace("process_priority = 100", "pass"),
     "must set process_priority"),
    ("no state field", NODE_OK.replace("var _state: T.State", "var current"), "_state"),
)
START_OK = (
    "func enter(ctx: T.Context) -> void:\n"
    "\tif not Checks.can_start(ctx):\n\t\t_abort = true\n\n"
    "func update(dt: float, ctx: T.Context) -> T.State:\n"
    "\tif _abort:\n\t\treturn Finish.new(Types.FinishReason.ABORTED)\n\treturn null\n"
)
START_GATE_CASES = (
    ("start runs the checks", START_OK, None),
    ("start skips the checks", START_OK.replace("Checks.can_start(ctx)", "true"),
     "must run the last checks"),
    ("abort never enters finish", START_OK.replace("FinishReason.ABORTED", "FinishReason.EARLY"),
     "must enter Finish(ABORTED)"),
)
FINISH_OK = (
    "func enter(act: T.Act, parts: T.Parts) -> void:\n"
    "\t_grade_and_commit(act, parts)\n"
    "\tparts.pose.exit()\n\n"
    "func update(dt: float, act: T.Act, parts: T.Parts) -> T.State:\n"
    "\tparts.pose.update(dt)\n\tif not parts.pose.idle():\n\t\treturn null\n"
    "\t_release(act, parts)\n\tact.done = true\n\treturn null\n\n"
    "func _grade_and_commit(act: T.Act, parts: T.Parts) -> void:\n"
    "\tif _reason == Types.FinishReason.ABORTED:\n\t\treturn\n"
    "\tif act.verdict == null:\n\t\tact.verdict = grade(act, parts)\n"
    "\tparts.history.commit_summary(act.verdict)\n"
)
FINISH_ORDER_CASES = (
    ("the finish order", FINISH_OK, None),
    ("commit before grade", FINISH_OK.replace(
        "\tif act.verdict == null:\n\t\tact.verdict = grade(act, parts)\n"
        "\tparts.history.commit_summary(act.verdict)\n",
        "\tparts.history.commit_summary(act.verdict)\n"
        "\tif act.verdict == null:\n\t\tact.verdict = grade(act, parts)\n"),
     "grade before it commits"),
    ("pose exit before the grade", FINISH_OK.replace(
        "\t_grade_and_commit(act, parts)\n\tparts.pose.exit()\n",
        "\tparts.pose.exit()\n\t_grade_and_commit(act, parts)\n"),
     "must keep parts.pose.exit("),
    ("done before release", FINISH_OK.replace(
        "\t_release(act, parts)\n\tact.done = true\n",
        "\tact.done = true\n\t_release(act, parts)\n"),
     "release the parts before done"),
    ("aborted act commits", FINISH_OK.replace(
        "\tif _reason == Types.FinishReason.ABORTED:\n\t\treturn\n", ""),
     "skip history for an aborted act"),
    ("finish skips the pose idle", FINISH_OK.replace(
        "\tif not parts.pose.idle():\n\t\treturn null\n", ""), "wait for the pose"),
)
LOCK_OK_TEXT = "func _exit_tree() -> void:\n\t_act_lock.release(self)\n"
LOCK_RELEASE_CASES = (
    ("lock released on exit", LOCK_OK_TEXT, FINISH_OK, None),
    ("no exit release", "func _exit_tree() -> void:\n\tpass\n", FINISH_OK,
     "must release the act lock"),
    ("finish releases the lock", LOCK_OK_TEXT,
     FINISH_OK + "func exit(ctx: T.Context) -> void:\n\t_act_lock.release(self)\n",
     "must not release the act lock"),
)
POSE_OK = (
    "func request(pose_id: String) -> bool:\n\treturn true\n"
    "func exit() -> bool:\n\treturn true\n"
    "func update(dt: float) -> void:\n\tpass\n"
    "func present(dt: float) -> void:\n\tpass\n"
    "func steady() -> bool:\n\treturn true\n"
    "func idle() -> bool:\n\treturn true\n"
    "func view() -> Variant:\n\treturn null\n"
)
POSE_CASES = (
    ("pose facade complete", POSE_OK, None),
    ("pose facade loses idle", POSE_OK.replace(
        "func idle() -> bool:\n\treturn true\n", ""), "missing idle()"),
)
PHASE_CASES = (
    ("pose owns the phase", "poses/session.gd", "var _phase := PT.Phase.NONE\n", None),
    ("act state names the pose phase", "act/states/progress.gd",
     "var p := PT.Phase.NONE\n", "only poses/ reads it"),
)
CALLBACK_CASES = (
    ("part has explicit calls", "act/hands/hands.gd",
     "func update(dt: float) -> void:\n\tpass\n", None),
    ("part uses a frame", "act/hands/hands.gd",
     "func _process(dt: float) -> void:\n\tpass\n", "engine callback"),
    ("act node owns the frame", "act/node.gd",
     "func _process(dt: float) -> void:\n\tpass\n", None),
    ("part switches process", "act/hands/hands.gd",
     "func enter() -> void:\n\tset_process(true)\n", "switches an engine frame"),
)
ENTRY_SHAPE_CASES = (
    ("entry builds the act", "func _new_act(request) -> Node:\n\treturn ACT.new(request)\n",
     None),
    ("entry names a runtime", "func _new_runtime(pony: Node) -> Node:\n\tpass\n",
     "removed runtime"),
    ("entry dispatches by string", 'main.get("_private")\n', "dispatches by string"),
)
LIFECYCLE_OK = (
    "var _services: Array[Node] = []\n"
    "func _ready() -> void:\n"
    "\tservice.on_world(host)\n"
    "\tservice.on_world_closed()\n"
    "\tservice.on_player(body)\n"
    "\tservice.shutdown()\n"
    "\t_services.append(alpha)\n"
)
LIFECYCLE_CASES = (
    ("lifecycle valid", LIFECYCLE_OK, None),
    ("lock in the service list", LIFECYCLE_OK + "\t_services.append(act_lock)\n",
     "appends act_lock"),
    ("no typed service list", LIFECYCLE_OK.replace(
        "var _services: Array[Node] = []\n", ""), "typed `_services: Array[Node]` list"),
    ("hook never broadcast", LIFECYCLE_OK.replace("\tservice.shutdown()\n", ""),
     "does not broadcast shutdown()"),
)
PROJECT_DOC_FILES = tuple("%s.md" % sid for sid in REQUIRED_PROJECT_DOCS)
DOC_CASES = (
    ("doc naming valid", ["alpha"], ["alpha"], PROJECT_DOC_FILES, (), (), None),
    ("doc missing service doc", ["alpha"], ["alpha", "beta"], PROJECT_DOC_FILES, (), (),
     "missing service doc: docs/beta.md"),
    ("doc empty service doc", ["alpha"], ["alpha"], PROJECT_DOC_FILES, ("alpha",), (),
     "empty service doc: docs/alpha.md"),
    ("doc stray doc", ["alpha"], ["alpha"], PROJECT_DOC_FILES + ("stray.md",), (), (),
     "docs/stray.md is not a service doc"),
    ("doc no readme", ["alpha"], ["alpha"], PROJECT_DOC_FILES + ("README.md",), (), (),
     "docs/README.md must not exist"),
    ("doc node doc valid", ["heat"], [], PROJECT_DOC_FILES, (), ("heat",), None),
    ("doc missing node doc", [], [], PROJECT_DOC_FILES, (), ("heat",),
     "missing node doc: docs/heat.md"),
    ("doc stray node doc", [], [], PROJECT_DOC_FILES + ("poses.md",), (), ("heat",),
     "docs/poses.md is not a service doc"),
)
COMPONENT_DOC_CASES = (
    ("component doc valid", ["alpha"], ["alpha.md"], None),
    ("component doc missing", ["alpha"], [], "missing component doc: docs/alpha.md"),
)
COMPONENT_PUBLIC_CASES = (
    ("component public valid",
     [{"id": "alpha", "kind": "component", "public": ["alpha/a.gd"]}],
     {"alpha/a.gd"}, {"alpha"}, None),
    ("component duplicate id",
     [{"id": "alpha", "kind": "component", "public": ["alpha/a.gd"]},
      {"id": "alpha", "kind": "component", "public": ["alpha/b.gd"]}],
     {"alpha/a.gd", "alpha/b.gd"}, {"alpha"}, "duplicate component id"),
    ("component bad id",
     [{"id": "Alpha", "kind": "component", "public": ["Alpha/a.gd"]}],
     {"Alpha/a.gd"}, {"Alpha"}, "component id must be lower_snake_case"),
    ("component empty public",
     [{"id": "alpha", "kind": "component", "public": []}],
     set(), {"alpha"}, "component public surface is empty"),
    ("component outside root",
     [{"id": "alpha", "kind": "component", "public": ["beta/a.gd"]}],
     {"beta/a.gd"}, {"alpha"}, "is outside alpha/"),
    ("component missing public",
     [{"id": "alpha", "kind": "component", "public": ["alpha/a.gd"]}],
     set(), {"alpha"}, "public file alpha/a.gd is missing"),
    ("component api facade",
     [{"id": "alpha", "kind": "component", "public": ["alpha/a.gd"]}],
     {"alpha/a.gd", "alpha/api.gd"}, {"alpha"}, "carries api.gd"),
    ("component reserved root",
     [{"id": "shared", "kind": "component", "public": ["shared/a.gd"]}],
     {"shared/a.gd"}, {"shared"}, "is a reserved root"),
    ("component missing root",
     [{"id": "alpha", "kind": "component", "public": ["alpha/a.gd"]}],
     {"alpha/a.gd"}, set(), "component root alpha/ is missing"),
)
COMPONENT_EDGE_CASES = (
    ("public target", "alpha/a.gd", frozenset({"alpha/a.gd"}), "component"),
    ("private target", "alpha/b.gd", frozenset({"alpha/a.gd"}), "component-private"),
)
COMPONENT_READ_CASES = (
    ("component reads self", "self", True),
    ("component reads shared", "shared", True),
    ("component reads service", "service", True),
    ("component reads node", "node", True),
    ("component reads component", "component", True),
    ("component reads act", "act", False),
    ("component reads act-private", "act-private", False),
    ("component reads service-private", "service-private", False),
    ("component reads node-private", "node-private", False),
    ("component reads component-private", "component-private", False),
)
BODY_ACCESS_ALIAS = 'const Body := preload("res://mods/unfplap/body/body.gd")\n'
PLAYER_ACCESS_ALIAS = 'const PlayerBody := preload("res://mods/unfplap/body/player_body.gd")\n'
BODY_ACCESS_CASES = (
    ("typed field body node", "act/x.gd",
     BODY_ACCESS_ALIAS + "var body: Body\nfunc f() -> void:\n\tbody.node()\n",
     ["body.node"]),
    ("typed param player rig", "act/x.gd",
     PLAYER_ACCESS_ALIAS + "func f(player: PlayerBody) -> void:\n\tplayer.rig()\n",
     ["player.rig"]),
    ("inferred local body", "act/x.gd",
     BODY_ACCESS_ALIAS + "func f(ctx: Ctx) -> void:\n\tvar body := ctx.mare\n\tbody.node()\n",
     ["body.node"]),
    ("direct ctx mare", "act/x.gd",
     "func f(ctx: Ctx) -> void:\n\tctx.mare.node()\n", ["body.node"]),
    ("direct ctx player", "act/x.gd",
     "func f(ctx: Ctx) -> void:\n\tctx.player.node()\n", ["player.node"]),
    ("direct player rig", "act/x.gd",
     "func f(ctx: Ctx) -> void:\n\tctx.player.rig()\n", ["player.rig"]),
    ("session mare", "act/x.gd",
     "func f(session: BodySession) -> void:\n\tsession.mare().node()\n", ["body.node"]),
    ("typed views allowed", "act/x.gd",
     BODY_ACCESS_ALIAS + "func f(body: Body) -> void:\n"
     "\tbody.navigator()\n\tbody.physical()\n"
     "\tbody.coat()\n\tbody.tail()\n", []),
    ("typed body affection", "act/x.gd",
     BODY_ACCESS_ALIAS + "func f(body: Body) -> void:\n\tbody.affection()\n",
     ["body.affection"]),
    ("comment ignored", "act/x.gd",
     BODY_ACCESS_ALIAS + "func f(body: Body) -> void:\n\t# body.node()\n", []),
    ("player visible body", "act/x.gd",
     PLAYER_ACCESS_ALIAS + "func f(player: PlayerBody) -> void:\n\tplayer.visible_body()\n",
     ["player.visible_body"]),
    ("player affection", "act/x.gd",
     PLAYER_ACCESS_ALIAS + "func f(player: PlayerBody) -> void:\n\tplayer.affection()\n",
     ["player.affection"]),
    ("body rig is not an access", "act/x.gd",
     BODY_ACCESS_ALIAS + "func f(body: Body) -> void:\n\tbody.rig()\n", []),
)
BODY_ACCESS_PATH_CASES = (
    ("body component exempt", "body/body.gd", True),
    ("body tests exempt", "tests/body/test_body.gd", True),
    ("act body package reported", "act/body/face.gd", False),
    ("other suites reported", "tests/act/test_node.gd", False),
    ("tools reported", "tools/x.gd", False),
    ("act consumer reported", "act/rejoin.gd", False),
    ("debug consumer reported", "debug/executor.gd", False),
)
BODY_ACCESS_DIFF_CASES = (
    ("new and stale rows",
     {("a.gd", "body.node"), ("b.gd", "player.rig")},
     {("b.gd", "player.rig"), ("c.gd", "body.node")},
     ([("a.gd", "body.node")], [("c.gd", "body.node")])),
)
BODY_CONTEXT_CASES = (
    ("context handles", "var mare: Body\nvar player: PlayerBody\n"
     "var body_session: BodySession\n", None),
    ("context raw mare", "var mare: Node3D\nvar player: PlayerBody\n"
     "var body_session: BodySession\n", "Context.mare must be a Body handle"),
    ("context raw player", "var mare: Body\nvar player: Node\n"
     "var body_session: BodySession\n", "Context.player must be a PlayerBody"),
)
BODY_WRITER_CASES = (
    ("handle retarget in the component", "body/body.gd",
     "func for_id(id: String) -> Self:\n\t_bind(null, null)\n", None),
    ("handle clear in finish", "act/states/finish.gd",
     "func flush() -> void:\n\tctx.mare._clear()\n", "only the body package retargets"),
    ("handle built in the act", "act/body/session.gd",
     "func enter_act() -> void:\n\tvar body := Body.new(null)\n", None),
    ("handle built in the act node", "act/node.gd",
     "func _build() -> void:\n\tvar body := Body.new(null)\n", None),
    ("handle built in a world-lifetime service",
     "mares/api.gd", "func f(node: Node3D) -> void:\n\tvar body := Body.new(node)\n", None),
    ("player handle built outside the act", "debug/executor.gd",
     "func f(rig: Node3D) -> void:\n\tvar player := PlayerBody.new(rig)\n", None),
)
BODY_LIFECYCLE_CASES = (
    ("lifecycle driven by the session", "act/body/session.gd",
     "func enter_act() -> void:\n\tctx.camera.finish_act()\n", None),
    ("presentation drives a body part", "act/body/presentation.gd",
     "func _init() -> void:\n\tctx.pose.rebuild(\"\", Vector3.ZERO, Vector3.ZERO)\n",
     "only act/body/session.gd"),
    ("camera exit from finish", "act/states/finish.gd",
     "func flush() -> void:\n\tctx.camera.exit()\n", "only act/body/session.gd"),
    ("pose snapshot in start", "act/states/start.gd",
     "func enter(ctx: T.Context) -> void:\n\tctx.pose.snapshot_bones()\n",
     "only act/body/session.gd"),
    ("anatomy stage step in node", "act/node.gd",
     "func _physics_process(dt: float) -> void:\n\tctx.anatomy_stage.step(dt)\n", None),
    ("finish flush pose release", "act/states/finish.gd",
     "func flush() -> void:\n\tctx.pose.release_pose()\n\tctx.pose.restore_bones()\n", None),
    ("finish release pose elsewhere", "act/states/finish.gd",
     "func _release() -> void:\n\tctx.pose.release_pose()\n", "only act/body/session.gd"),
)
BODY_SWAP_CASES = (
    ("swap seam session resume", "act/body/session.gd",
     "func resume_after_swap(body: Node3D) -> bool:\n\treturn true\n", None),
    ("legacy rebind", "act/node.gd",
     "func _rebind(body: Node3D) -> void:\n\tpass\n", "one body retarget path"),
    ("legacy swap class", "act/body/legacy.gd",
     "class Swap:\n\tpass\n", "one body retarget path"),
    ("hooks outside the types", "act/node.gd",
     "class Hooks:\n\tpass\n", "one body retarget path"),
    ("second lifecycle definition", "act/body/legacy.gd",
     "func resume_after_swap() -> void:\n\tpass\n", "only act/body/session.gd"),
    ("legacy forwarding name", "act/body/presentation.gd",
     "func release_parts() -> void:\n\tpass\n", "the body session owns the lifecycle"),
    ("body resume hook", "act/body/legacy.gd",
     "func resume_body(body: Body) -> void:\n\tpass\n", "body-shaped resume_body"),
    ("state resume hook", "act/states/progress.gd",
     "func resume_body(act: Act, parts: Parts) -> void:\n\tpass\n", None),
)
BODY_RESUME_CASES = (
    ("no second act resume", "act/node.gd",
     "func f() -> void:\n\tpass\n", None),
    ("second act resume", "act/node.gd",
     "func resume() -> bool:\n\treturn true\n",
     "act/body/session.gd owns the one resume_after_swap()"),
)
BODY_RAW_WORLD_CASES = (
    ("raw world in body package", "body/body.gd",
     "func f(node: Node3D) -> void:\n\tvar view := World.navigator(node)\n", None),
    ("node construction exception", "act/node.gd",
     "func _build() -> void:\n\t_ctx.player = "
     "PlayerBody.new(World.player_rig(), World.player_body())\n", None),
    ("raw player body in camera", "act/camera/camera.gd",
     "func enter() -> void:\n\tvar view := World.player_body()\n",
     "the body handle owns the world views"),
    ("raw player body in progress", "act/states/progress.gd",
     "func update() -> void:\n\tvar view := World.player_body()\n",
     "the body handle owns the world views"),
    ("raw navigator in hold", "act/hold.gd",
     "func claim_nav() -> void:\n\tvar view := World.navigator(pony)\n",
     "the body handle owns the world views"),
    ("second node construction", "act/node.gd",
     "func _build() -> void:\n\t_ctx.player = "
     "PlayerBody.new(World.player_rig(), World.player_body())\n"
     "\t_ctx.mare = World.player_body()\n", "the body handle owns the world views"),
    ("raw player body in start", "act/states/start.gd",
     "func _read_profile(ctx: T.Context) -> void:\n"
     "\tctx.metrics.player_pony = World.player_body() != null\n",
     "the body handle owns the world views"),
)
BODY_MANIFEST_CASES = (
    ("manifest complete", "act/body/session.gd",
     "const BODY_PARTS: Array[String] = [\n\t\"act/a.gd\",\n\t\"act/b.gd\",\n]\n",
     "BODY_PARTS", ("act/a.gd", "act/b.gd"), lambda _unit: True, None),
    ("manifest missing unit", "act/body/session.gd",
     "const BODY_PARTS: Array[String] = [\n\t\"act/a.gd\",\n]\n",
     "BODY_PARTS", ("act/a.gd", "act/b.gd"), lambda _unit: True,
     "act/b.gd is not in the BODY_PARTS registry"),
    ("manifest extra unit", "act/body/session.gd",
     "const BODY_PARTS: Array[String] = [\n\t\"act/a.gd\",\n\t\"act/body_extra.gd\",\n]\n",
     "BODY_PARTS", ("act/a.gd",), lambda _unit: True,
     "registry has an unowned unit"),
    ("manifest missing file", "act/body/session.gd",
     "const BODY_PARTS: Array[String] = [\n\t\"act/missing.gd\",\n]\n",
     "BODY_PARTS", ("act/missing.gd",), lambda _unit: False,
     "names a missing file"),
)
BODY_CONSTRUCTION_CASES = (
    ("session built by node", "act/node.gd",
     'const BodySession := preload("../body/session.gd")\n'
     "func _build() -> void:\n\tvar session := BodySession.new()\n", None),
    ("session built by start", "act/states/start.gd",
     'const BodySession := preload("../body/session.gd")\n'
     "func enter() -> void:\n\tvar session := BodySession.new()\n",
     "only act/node.gd constructs the session"),
    ("session built by tests", "tests/act/body/test_session.gd",
     'const BodySession := preload("../../act/body/session.gd")\n'
     "func build() -> void:\n\tvar session := BodySession.new()\n", None),
    ("presentation built by session", "act/body/session.gd",
     'const BodyPresentation := preload("presentation.gd")\n'
     "func _init() -> void:\n\t_presentation = BodyPresentation.new()\n", None),
    ("presentation built by progress", "act/states/progress.gd",
     'const BodyPresentation := preload("../body/presentation.gd")\n'
     "func enter() -> void:\n\tvar presentation := BodyPresentation.new()\n",
     "only act/body/session.gd constructs the presentation"),
    ("presentation built by node", "act/node.gd",
     'const BodyPresentation := preload("body/presentation.gd")\n'
     "func _build() -> void:\n\tvar presentation := BodyPresentation.new()\n",
     "only act/body/session.gd constructs the presentation"),
)
BODY_CALLBACK_CASES = (
    ("body session explicit", "act/body/session.gd",
     "func enter_act() -> void:\n\tpass\n", None),
    ("body session process", "act/body/session.gd",
     "func _physics_process(dt: float) -> void:\n\tpass\n",
     "body session is not a frame owner"),
    ("wings own the switch", "act/body/wings.gd",
     "func fold() -> void:\n\tbody.wings().set_process(true)\n", None),
)
BODY_SURFACE_CASES = (
    ("typed body function",
     "func resume_after_swap(body: Node3D, form: BodyForm.BodyForm) -> bool:\n\treturn true\n",
     None),
    ("weak body function",
     "func resume_after_swap(body):\n\treturn true\n",
     "public body surface has a weak signature"),
    ("variant body function",
     "func impact(event: Variant) -> void:\n\tpass\n",
     "public body surface has a weak signature"),
)
BODY_ALIAS_CASES = (
    ("Pascal body alias", "body/body.gd",
     'const BodyForm := preload("../../shared/body_form.gd")\n', None),
    ("upper snake body alias", "body/body.gd",
     'const BODY_FORM := preload("../../shared/body_form.gd")\n',
     "body imports are PascalCase"),
)
BODY_RELATIVE_CASES = (
    ("relative body preload", "body/body.gd",
     'const BodyForm := preload("../../shared/body_form.gd")\n', None),
    ("res body preload", "body/body.gd",
     'const BodyForm := preload("res://mods/unfplap/shared/body_form.gd")\n',
     "touched body modules use relative preloads"),
    ("fixed config preload", "act/body/kiss.gd",
     'static var C := preload("res://mods/unfplap/config/api.gd").CFG\n', None),
    ("game resource full path", "body/body.gd",
     'const PonyAffection := preload("res://world/relationships/pony_affection.gd")\n', None),
    ("game resource relative escape", "body/body.gd",
     'const PonyAffection := preload("../../../world/relationships/pony_affection.gd")\n',
     "game resources use their full path"),
)
BODY_FORBIDDEN_CASES = (
    ("body calls pose rebuild", "act/body/session.gd",
     "func prepare_act() -> void:\n\tctx.pose.rebuild(\"\", Vector3.ZERO, Vector3.ZERO)\n", None),
    ("body reads readiness", "act/body/session.gd",
     "func prepare_act() -> void:\n\tvar ready := ctx.readiness\n",
     "the body package has no story state"),
    ("body releases the lock", "act/body/session.gd",
     "func release_graph() -> void:\n\t_act_lock.release(self)\n",
     "the Act owns the one lock release"),
    ("body reads consent", "act/body/session.gd",
     "func suspend_for_swap() -> void:\n\tif ctx.consent != null:\n"
     "\t\tctx.consent.set_live(false)\n", "the body package has no story state"),
)
BODY_PRESENTATION_CASES = (
    ("body presentation in body", "act/body/presentation.gd",
     "func begin_act() -> void:\n\t_face.enter()\n", None),
    ("ctx face in progress", "act/states/progress.gd",
     "func update() -> void:\n\tvar face := ctx.face\n",
     "the body presentation is owned by the body session"),
    ("ctx face in consent", "act/consent.gd",
     "func enter() -> void:\n\tvar face := ctx.face\n",
     "the body presentation is owned by the body session"),
    ("ctx kiss resolved", "act/camera/view.gd",
     "func enter() -> void:\n\tvar kiss := _ctx().kiss\n",
     "resolve _ctx() in the presentation field gate"),
    ("session face verb passes", "act/states/progress.gd",
     "func update() -> void:\n\tctx.body_session.face_enter()\n", None),
)
BODY_DEBUG_CASES = (
    ("debug session surface", "manifest", "act/body/session.gd",
     "func debug_face_rows(context: FaceBeat) -> Array[String]:\n\treturn []\n"
     "func debug_face_force(face: String) -> bool:\n\treturn true\n"
     "func debug_impact_rows() -> Array[String]:\n\treturn []\n", None),
    ("unprefixed debug verb", "manifest", "act/body/session.gd",
     "func face_rows(context: FaceBeat) -> Array[String]:\n\treturn []\n",
     "debug-only body surface must be debug_*"),
    ("production debug call", "production", "act/states/progress.gd",
     "func update() -> void:\n\tctx.body_session.debug_face_force(\"happy\")\n",
     "debug-only body surface must be debug_*"),
    ("production unprefixed debug call", "production", "act/states/progress.gd",
     "func update() -> void:\n\tctx.body_session.face_force(\"happy\")\n",
     "debug-only body surface must be debug_*"),
    ("debug action body call", "production", "debug/actions/show_data.gd",
     "func force() -> void:\n\tctx.body_session.debug_face_force(\"happy\")\n", None),
)
BODY_PHYSICAL_CONSTRUCTION_CASES = (
    ("physical built by handle", "body/body.gd",
     'const BodyPhysical := preload("physical.gd")\n'
     "func _init() -> void:\n\t_physical = BodyPhysical.new(self)\n", None),
    ("physical built by consumer", "act/hands/hands.gd",
     'const BodyPhysical := preload("../../body/physical.gd")\n'
     "func _ready() -> void:\n\tvar physical := BodyPhysical.new(null)\n",
     "Body.physical() owns the one instance"),
)
BODY_PHYSICAL_READER_CASES = (
    ("physical reader allowed", "act/hold.gd",
     "func update() -> void:\n\tvar physical := body.physical()\n", None),
    ("physical reader denied", "act/states/progress.gd",
     "func update() -> void:\n\tvar physical := ctx.mare.physical()\n",
     "only the physical consumers read BodyPhysical"),
)
BODY_PHYSICAL_METHOD_CASES = (
    ("body has no physical method", "body/body.gd",
     "func node() -> Node3D:\n\treturn null\n", None),
    ("body defines flank", "body/body.gd",
     "func flank() -> World.Flank:\n\treturn null\n",
     "physical parts live on BodyPhysical"),
)
BODY_PHYSICAL_INSTANCE_CASES = (
    ("one physical instance",
     "func _init() -> void:\n\t_physical = BodyPhysical.new(self)\n"
     "func physical() -> BodyPhysical:\n\treturn _physical\n", None),
    ("two physical instances",
     "func _init() -> void:\n\t_physical = BodyPhysical.new(self)\n"
     "\tvar extra := BodyPhysical.new(self)\n"
     "func physical() -> BodyPhysical:\n\treturn _physical\n",
     "Body must create exactly one BodyPhysical"),
)
BODY_TICK_CASES = (
    ("fixed step order", "act/node.gd",
     "func _physics_process(dt: float) -> void:\n"
     "\t_sync_scene()\n"
     "\t_emit_progress(_state_name(), _pose_id())\n"
     "\t_parts.input.set_phase(_state_name())\n"
     "\t_parts.input.set_climaxes(0)\n"
     "\t_parts.input.set_suspended(_act.suspended)\n"
     "\tvar spent := _take_body_change(dt)\n"
     "\t_vr_step()\n"
     "\tvar look := _parts.input.take_look()\n"
     "\t_parts.camera.look_input(look)\n"
     "\t_anatomy_command()\n"
     "\t_parts.input.step(dt, _act.climax, _act.shaft_length, _pose_family())\n"
     "\tvar next := _state.update(dt, _act, _parts)\n"
     "\t_anatomy_step(dt)\n", None),
    ("body step after vr", "act/node.gd",
     "func _physics_process(dt: float) -> void:\n"
     "\t_sync_scene()\n"
     "\t_emit_progress(_state_name(), _pose_id())\n"
     "\t_parts.input.set_phase(_state_name())\n"
     "\t_parts.input.set_climaxes(0)\n"
     "\t_parts.input.set_suspended(_act.suspended)\n"
     "\t_vr_step()\n"
     "\tvar spent := _take_body_change(dt)\n"
     "\tvar look := _parts.input.take_look()\n"
     "\t_parts.camera.look_input(look)\n"
     "\t_anatomy_command()\n"
     "\t_parts.input.step(dt, _act.climax, _act.shaft_length, _pose_family())\n"
     "\tvar next := _state.update(dt, _act, _parts)\n"
     "\t_anatomy_step(dt)\n", "out of order"),
    ("input polled after the state", "act/node.gd",
     "func _physics_process(dt: float) -> void:\n"
     "\t_sync_scene()\n"
     "\t_emit_progress(_state_name(), _pose_id())\n"
     "\t_parts.input.set_phase(_state_name())\n"
     "\t_parts.input.set_climaxes(0)\n"
     "\t_parts.input.set_suspended(_act.suspended)\n"
     "\tvar spent := _take_body_change(dt)\n"
     "\t_vr_step()\n"
     "\tvar look := _parts.input.take_look()\n"
     "\t_parts.camera.look_input(look)\n"
     "\t_anatomy_command()\n"
     "\tvar next := _state.update(dt, _act, _parts)\n"
     "\t_parts.input.step(dt, _act.climax, _act.shaft_length, _pose_family())\n"
     "\t_anatomy_step(dt)\n", "out of order"),
    ("fixed step elsewhere", "act/states/progress.gd",
     "func _physics_process(dt: float) -> void:\n\tpass\n", None),
)
# The wiring fixtures share one synthetic world: `alpha/api.gd` is the only facade, `main.gd` its
# root. Each rule is driven in both directions so a gutted rule fails the self-test.
WIRE_FACADES = {"alpha/api.gd": "alpha"}
WIRE_LIFETIMES = {"alpha/api.gd": "world"}
WIRE_ROOTS = {"world": "main.gd", "process": "main.gd"}
ALPHA_IMPORT = 'const ALPHA := preload("res://mods/unfplap/alpha/api.gd")\n'
WIRE_CALL_CASES = (
    ("wire in its root", "main.gd", "world",
     ALPHA_IMPORT + "var alpha: ALPHA\n"
     "func _build() -> void:\n\talpha = ALPHA.new()\n\talpha.wire()\n", None),
    ("wire outside its root", "hud/api.gd", "world",
     ALPHA_IMPORT + "var alpha: ALPHA\n"
     "func _ready() -> void:\n\talpha.wire()\n", "only main.gd wires a world-lifetime service"),
    ("process wire in the same root", "main.gd", "process",
     ALPHA_IMPORT + "var alpha: ALPHA\n"
     "func _build() -> void:\n\talpha = ALPHA.new()\n\talpha.wire()\n", None),
    ("process wire outside its root", "debug/api.gd", "process",
     ALPHA_IMPORT + "var alpha: ALPHA\n"
     "func _ready() -> void:\n\talpha.wire()\n", "only main.gd wires a process-lifetime service"),
    ("wire on a local in its root", "main.gd", "world",
     ALPHA_IMPORT + "func _build() -> void:\n"
     "\tvar alpha: ALPHA = ALPHA.new()\n\talpha.wire()\n", None),
    ("wire on a local outside its root", "hud/api.gd", "world",
     ALPHA_IMPORT + "func _ready() -> void:\n"
     "\tvar alpha: ALPHA = ALPHA.new()\n\talpha.wire()\n", "only main.gd wires a world-lifetime service"),
)
WIRE_SITE_CASES = (
    ("wire called once by its root", {"alpha/api.gd": ["main.gd"]}, ["alpha/api.gd"], None),
    ("wire never called", {}, ["alpha/api.gd"], "no composition root calls it"),
    ("wire called twice", {"alpha/api.gd": ["main.gd", "main.gd"]}, ["alpha/api.gd"],
     "must be called once by main.gd"),
    ("wire called by another file", {"alpha/api.gd": ["hud/api.gd"]}, ["alpha/api.gd"],
     "must be called once by main.gd"),
    ("wire called but undefined", {"alpha/api.gd": ["main.gd"]}, [], "is wired but defines no"),
)
PEER_PARAM_CASES = (
    ("peers only in wire", ALPHA_IMPORT + "var _a: ALPHA\nvar _b: ALPHA\n"
     "func wire(a: ALPHA, b: ALPHA) -> void:\n\t_a = a\n\t_b = b\n"
     "func on_world(host: Node) -> void:\n\tpass\n"
     "func shutdown() -> void:\n\t_a = null\n", None),
    ("a second peer member", ALPHA_IMPORT + "var _a: ALPHA\nvar _b: ALPHA\n"
     "func wire(a: ALPHA, b: ALPHA) -> void:\n\t_a = a\n\t_b = b\n"
     "func bind(a: ALPHA) -> void:\n\t_b = a\n", "takes a peer outside wire()"),
    ("a peer in a query", ALPHA_IMPORT + "var _a: ALPHA\n"
     "func wire(a: ALPHA) -> void:\n\t_a = a\n"
     "func rows(a: ALPHA) -> Array:\n\treturn a.rows()\n", "takes a peer outside wire()"),
)
INJECTION_CASES = (
    ("an injection member named bind", ALPHA_IMPORT + "var _a: ALPHA = null\n"
     "func bind(a: ALPHA) -> void:\n\t_a = a\n", "the one peer-injection member is wire()"),
    ("the same facade with wire", ALPHA_IMPORT + "var _a: ALPHA = null\n"
     "func wire(a: ALPHA) -> void:\n\t_a = a\n", None),
    ("wire and a bind that stores a peer", ALPHA_IMPORT + "var _a: ALPHA = null\n"
     "var _b: ALPHA = null\n"
     "func wire(a: ALPHA) -> void:\n\t_a = a\n"
     "func bind_act(a: ALPHA) -> void:\n\t_b = a\n", "the one peer-injection member is wire()"),
    ("a bind that takes a host", ALPHA_IMPORT + "var _host: Host = null\n"
     "func bind(host: Host) -> void:\n\t_host = host\n", None),
    ("a peer passed to a query", ALPHA_IMPORT + "var _a: ALPHA = null\n"
     "func wire(a: ALPHA) -> void:\n\t_a = a\n"
     "func rows(a: ALPHA) -> Array:\n\treturn a.rows()\n", None),
)
ROOT_PURITY_CASES = (
    ("root constructs and wires", "_build",
     ALPHA_IMPORT + "var alpha: ALPHA\nvar status: ALPHA\n"
     "func _build() -> void:\n\talpha = ALPHA.new()\n\talpha.wire()\n"
     "\t_attach(alpha, \"UnfplapAlpha\")\n\tstatus.status.connect(Callable(self, \"_on\"))\n", None),
    ("root builds the API node", "_build",
     "func _build() -> void:\n\tapi = _add_node(API.new(), \"UnfplapApi\")\n", None),
    ("root runs behaviour", "_build",
     ALPHA_IMPORT + "var alpha: ALPHA\n"
     "func _build() -> void:\n\talpha.apply_settings()\n", "calls apply_settings()"),
    ("root reads a scene static", "_build",
     "func _build() -> void:\n\tL.debug(\"boot\")\n", "reads L in _build()"),
    ("peer extraction in a wire argument", "_build",
     ALPHA_IMPORT + "var alpha: ALPHA\nvar beta: ALPHA\n"
     "func _build() -> void:\n\talpha = ALPHA.new()\n"
     "\tbeta.wire(alpha.pantyhose())\n", None),
    ("peer extraction outside wire", "_build",
     ALPHA_IMPORT + "var alpha: ALPHA\n"
     "func _build() -> void:\n\talpha = ALPHA.new()\n"
     "\tvar read := alpha.pantyhose()\n", "calls pantyhose()"),
)
WIRE_PURITY_CASES = (
    ("wire assigns its peers", "func wire(a: ALPHA, b: ALPHA) -> void:\n\t_a = a\n\t_b = b\n"
     "\tassert(_a != null and _b != null)\n", None),
    ("wire builds a child", "func wire(a: ALPHA) -> void:\n\t_a = a\n\tadd_child(a)\n",
     "calls add_child() in wire()"),
    ("wire reads the world", "func wire(a: ALPHA) -> void:\n\t_a = a\n"
     "\tvar rig: Node = WORLD.player_rig()\n", "reads WORLD in wire()"),
)
PEER_FIELD_CASES = (
    ("wire sets, shutdown clears", ALPHA_IMPORT + "var _a: ALPHA = null\n"
     "func wire(a: ALPHA) -> void:\n\t_a = a\n\tassert(_a != null)\n"
     "func shutdown() -> void:\n\t_a = null\n", None),
    ("a second writer", ALPHA_IMPORT + "var _a: ALPHA = null\n"
     "func wire(a: ALPHA) -> void:\n\t_a = a\n"
     "func _ready() -> void:\n\t_a = null\n", "assigns the peer field _a in _ready()"),
    ("a second clear", ALPHA_IMPORT + "var _a: ALPHA = null\n"
     "func wire(a: ALPHA) -> void:\n\t_a = a\n"
     "func on_world_closed() -> void:\n\t_a = null\n",
     "assigns the peer field _a in on_world_closed()"),
)
# A per-act part is built and injected with its act; only a service facade answers to the wire
# rules. The same text is driven at a part and at a facade so the lifetime filter is pinned.
PART_PEER_TEXT = (
    ALPHA_IMPORT + "var _a: ALPHA = null\n"
    "func _init(a: ALPHA = null) -> void:\n\t_a = a\n"
    "func wire(a: ALPHA) -> void:\n\t_a = a\n"
    "func shutdown() -> void:\n\t_a = null\n"
)
PART_TREE_TEXT = "func wire() -> void:\n\tadd_child(self)\n"
PART_WIRING_CASES = (
    ("a part injects in its constructor", "peer_field", "act/camera/camera.gd",
     PART_PEER_TEXT, None),
    ("a part reads the tree in wire", "wire_purity", "act/camera/camera.gd",
     PART_TREE_TEXT, None),
    ("a facade writes its peer in _init", "peer_field", "alpha/api.gd",
     PART_PEER_TEXT, "assigns the peer field _a in _init()"),
    ("a facade reads the tree in wire", "wire_purity", "alpha/api.gd",
     PART_TREE_TEXT, "calls add_child() in wire()"),
)
PRELOAD_CASES = (
    ("preload block", "extends RefCounted\n## Header.\n\n"
     "const A := preload(\"res://a.gd\")\nconst B := preload(\"res://b.gd\")\n\nvar x := 1\n", 0),
    ("preload array", "extends RefCounted\n## Header.\n\nconst A := [\n"
     "\tpreload(\"res://a.gd\"),\n\tpreload(\"res://b.gd\"),\n]\n", 0),
    ("preload after plain const", "extends RefCounted\n## Header.\n\nconst A := 1\n"
     "const B := preload(\"res://b.gd\")\n", 0),
    ("preload after var", "extends RefCounted\n## Header.\n\nvar x := 1\n"
     "const A := preload(\"res://a.gd\")\n", 1),
    ("preload in class", "extends RefCounted\n## Header.\n\nclass Inner:\n"
     "\tconst A := preload(\"res://a.gd\")\n", 1),
    ("preload above header", "extends RefCounted\n"
     "const A := preload(\"res://a.gd\")\n## Header.\n\nvar x := 1\n", 1),
    ("load literal", "extends RefCounted\n## Header.\n\nfunc make():\n"
     "\treturn load(\"res://a.gd\")\n", 1),
    ("load const", "extends RefCounted\n## Header.\n\nconst PATH := \"res://a.gd\"\n\n"
     "func make():\n\treturn load(PATH)\n", 1),
    ("dynamic asset load", "extends RefCounted\n## Header.\n\nfunc make(path):\n"
     "\treturn load(path)\n", 0),
    ("asset table after the block", "extends RefCounted\n## Header.\n\nenum Cue { A }\n\n"
     "const CUE := [\n\tpreload(\"res://a.wav\"),\n]\n", 0),
    ("late asset table", "extends RefCounted\n## Header.\n\nvar x := 1\n"
     "const CUE := [\n\tpreload(\"res://a.wav\"),\n]\n", 0),
    ("late script table", "extends RefCounted\n## Header.\n\nvar x := 1\n"
     "const A := [\n\tpreload(\"res://a.gd\"),\n]\n", 1),
    ("asset preload in a function", "extends RefCounted\n## Header.\n\nfunc make():\n"
     "\treturn preload(\"res://a.wav\")\n", 1),
)
INLINE_CASE_COUNT = len(DOC_CASES)
# The two loops below run a fixed number of checks and are not table-backed.
REEXPORT_CASE_COUNT = 3
GAME_ACCESS_CASE_COUNT = 6


def docs_fixture(root: Path, services: list[str], extra_docs: tuple[str, ...],
                 empty_docs: tuple[str, ...] = ()) -> Path:
    docs = root / "docs"
    docs.mkdir(parents=True)
    for sid in services:
        text = "" if sid in empty_docs else "# %s\n\n%s\n" % (sid, sid)
        (docs / f"{sid}.md").write_text(text, encoding="utf-8")
    for name in extra_docs:
        (docs / name).write_text("# extra\n", encoding="utf-8")
    return docs


def expect(label: str, failures: list[str], wanted: str | None) -> int:
    if wanted is None:
        if failures:
            print("FAIL %s: unexpected %s" % (label, failures))
            return 1
        return 0
    if any(wanted in message for message in failures):
        return 0
    print("FAIL %s: %s not in %s" % (label, wanted, failures))
    return 1


def doc_cases() -> int:
    failures = 0
    for label, created, services, extra, empty, node_docs, wanted in DOC_CASES:
        with tempfile.TemporaryDirectory() as tmp:
            docs = docs_fixture(Path(tmp), created, extra, empty)
            failure = Failure()
            check_docs(failure, docs=docs, services=services, node_docs=node_docs,
                       project_docs=REQUIRED_PROJECT_DOCS)
            failures += expect(label, failure.messages, wanted)
    return failures


def component_doc_cases() -> int:
    failures = 0
    for label, components, extra, wanted in COMPONENT_DOC_CASES:
        with tempfile.TemporaryDirectory() as tmp:
            docs = docs_fixture(Path(tmp), [], tuple(extra))
            failure = Failure()
            check_docs(failure, docs=docs, services=[], node_docs=(), project_docs=(),
                       component_docs=tuple(components))
            failures += expect(label, failure.messages, wanted)
    return failures


def component_cases() -> int:
    """Both directions for the component public surface and read rules."""
    failures = 0
    for label, rows, files, roots, wanted in COMPONENT_PUBLIC_CASES:
        found = component_public_failures(
            rows, lambda path: path in files, lambda cid: cid in roots)
        failures += expect(label, found, wanted)
    for label, path, public, wanted in COMPONENT_EDGE_CASES:
        actual = component_target_kind(path, public)
        if actual != wanted:
            print("FAIL %s: %s != %s" % (label, actual, wanted))
            failures += 1
    for label, kind, wanted in COMPONENT_READ_CASES:
        actual = component_edge_allowed(kind)
        if actual != wanted:
            print("FAIL %s: %s != %s" % (label, actual, wanted))
            failures += 1
    return failures


def body_access_cases() -> int:
    """Both directions for the raw body-access report and its ledger rows."""
    failures = 0
    for label, path, text, wanted in BODY_ACCESS_CASES:
        found = [str(row["access"]) for row in access_rows(path, text)]
        if found != wanted:
            print("FAIL %s: %s != %s" % (label, found, wanted))
            failures += 1
    for label, path, wanted in BODY_ACCESS_PATH_CASES:
        actual = body_access_path_allowed(path)
        if actual != wanted:
            print("FAIL %s: %s != %s" % (label, actual, wanted))
            failures += 1
    for label, current, ledger, wanted in BODY_ACCESS_DIFF_CASES:
        actual = body_access_diff(current, ledger)
        if actual != wanted:
            print("FAIL %s: %s != %s" % (label, actual, wanted))
            failures += 1
    rows = [
        {"from": "a.gd", "line": 1, "access": "body.node"},
        {"from": "a.gd", "line": 2, "access": "body.node"},
        {"from": "b.gd", "line": 1, "access": "player.rig"},
    ]
    ledger_rows = body_access_ledger_rows(rows)
    if len(ledger_rows) != 2:
        print("FAIL body access ledger dedupe: %d != 2" % len(ledger_rows))
        failures += 1
    if body_access_keys(rows) != {("a.gd", "body.node"), ("b.gd", "player.rig")}:
        print("FAIL body access keys")
        failures += 1
    return failures


def body_cases() -> int:
    """Both directions for every act body rule."""
    failures = 0
    for label, text, wanted in BODY_CONTEXT_CASES:
        failures += expect(label, context_handle_failures(text), wanted)
    for label, path, text, wanted in BODY_WRITER_CASES:
        failures += expect(label, handle_writer_failures(path, text), wanted)
    for label, path, text, wanted in BODY_LIFECYCLE_CASES:
        failures += expect(label, lifecycle_call_failures(path, text), wanted)
    for label, path, text, wanted in BODY_SWAP_CASES:
        failures += expect(label, swap_seam_failures(path, text), wanted)
    for label, path, text, wanted in BODY_RESUME_CASES:
        failures += expect(label, resume_definition_failures(path, text), wanted)
    for label, path, text, wanted in BODY_RAW_WORLD_CASES:
        failures += expect(label, raw_world_failures(path, text), wanted)
    for label, path, text, name, expected, exists, wanted in BODY_MANIFEST_CASES:
        failures += expect(
            label, manifest_failures(path, text, name, expected, exists), wanted)
    for label, path, text, wanted in BODY_CONSTRUCTION_CASES:
        failures += expect(label, body_construction_failures(path, text), wanted)
    for label, path, text, wanted in BODY_CALLBACK_CASES:
        failures += expect(label, engine_callback_failures(path, text), wanted)
    for label, text, wanted in BODY_SURFACE_CASES:
        failures += expect(label, surface_failures("fixture.gd", text), wanted)
    for label, path, text, wanted in BODY_ALIAS_CASES:
        failures += expect(label, preload_alias_failures(path, text), wanted)
    for label, path, text, wanted in BODY_RELATIVE_CASES:
        failures += expect(label, relative_preload_failures(path, text), wanted)
    for label, path, text, wanted in BODY_FORBIDDEN_CASES:
        failures += expect(label, forbidden_act_failures(path, text), wanted)
    for label, path, text, wanted in BODY_PRESENTATION_CASES:
        failures += expect(label, presentation_field_failures(path, text), wanted)
    for label, rule, path, text, wanted in BODY_DEBUG_CASES:
        found = (debug_manifest_failures(text) if rule == "manifest"
                 else production_debug_failures(path, text))
        failures += expect(label, found, wanted)
    for label, path, text, wanted in BODY_PHYSICAL_CONSTRUCTION_CASES:
        failures += expect(label, physical_construction_failures(path, text), wanted)
    for label, path, text, wanted in BODY_PHYSICAL_READER_CASES:
        failures += expect(label, physical_reader_failures(path, text), wanted)
    for label, path, text, wanted in BODY_PHYSICAL_METHOD_CASES:
        failures += expect(label, physical_method_failures(path, text), wanted)
    for label, text, wanted in BODY_PHYSICAL_INSTANCE_CASES:
        failures += expect(label, physical_instance_failures(text), wanted)
    for label, path, text, wanted in BODY_TICK_CASES:
        failures += expect(label, tick_order_failures(path, text), wanted)
    return failures


def preload_cases() -> int:
    failures = 0
    for label, text, wanted in PRELOAD_CASES:
        actual = len(preload_block_problems(text))
        if actual != wanted:
            print("FAIL preload %s: wanted %d findings, got %d" % (label, wanted, actual))
            failures += 1
    return failures


def rule_cases() -> int:
    failures = 0
    for label, text, wanted in NOTE_CASES:
        actual = len(type_note_failures("fixture.gd", text))
        if actual != wanted:
            print("FAIL note %s: wanted %d findings, got %d" % (label, wanted, actual))
            failures += 1
    for label, text, wanted in MEMBER_CASES:
        actual = len(member_note_failures("fixture.gd", text))
        if actual != wanted:
            print("FAIL member %s: wanted %d findings, got %d" % (label, wanted, actual))
            failures += 1
    for label, text, wanted in SUITE_RESULT_CASES:
        actual = len(suite_result_failures("fixture.gd", text))
        if actual != wanted:
            print("FAIL suite result %s: wanted %d findings, got %d" % (label, wanted, actual))
            failures += 1
    for label, reads, suites, wanted in FILE_READ_CASES:
        failures += expect(label, file_read_row_failures(reads, suites), wanted)
    return failures


def statics_cases() -> int:
    """Both directions for the class rule: no static state on a world facade, and `WORLD` names
    only the read facade."""
    failures = 0
    for label, path, lifetime, text, wanted in STATIC_CASES:
        failures += expect(label, static_lifetime_failures(path, lifetime, text), wanted)
    for label, path, text, wanted in WORLD_ALIAS_CASES:
        failures += expect(label, world_alias_failures(path, text), wanted)
    return failures


def import_cases() -> int:
    """Both directions for the import resolver and the dynamic act-load scan."""
    failures = 0
    for label, path, text, wanted in IMPORT_CASES:
        actual = [resolve_import(path, literal) for _offset, literal in import_literals(text)]
        if actual != wanted:
            print("FAIL import %s: %s != %s" % (label, actual, wanted))
            failures += 1
    for label, text, wanted in DYNAMIC_LOAD_CASES:
        actual = len(dynamic_act_loads(text))
        if actual != wanted:
            print("FAIL import %s: wanted %d findings, got %d" % (label, wanted, actual))
            failures += 1
    return failures


def reexport_cases() -> int:
    """Both directions for the resolved alias map: a preload const is a re-export, a class is not."""
    failures = 0
    for label, sources, wanted in (
        ("relative alias re-export", {
            "a/x.gd": 'const B := preload("../b/y.gd")\nvar v := B.C.new()\n',
            "b/y.gd": 'const C := preload("z.gd")\n',
            "b/z.gd": "",
        }, [("a/x.gd", "b/z.gd")]),
        ("nested class is not a re-export", {
            "a/x.gd": 'const B := preload("../b/y.gd")\nvar v := B.Note.new()\n',
            "b/y.gd": "class Note:\n\tpass\n",
        }, []),
        ("plain const is not a re-export", {
            "a/x.gd": 'const B := preload("../b/y.gd")\nvar v := B.C\n',
            "b/y.gd": "const C := 1\n",
        }, []),
    ):
        aliases = {
            name: {alias: resolve_import(name, target)
                   for alias, target in preload_aliases(text).items()}
            for name, text in sources.items()
        }
        actual = [(row["from"], row["to"]) for row in reexport_rows(sources, aliases)]
        if actual != wanted:
            print("FAIL re-export %s: %s != %s" % (label, actual, wanted))
            failures += 1
    return failures


def module_cases() -> int:
    """Both directions for every module rule: a passing fixture and a failing message."""
    failures = 0
    for label, path, wanted in FACADE_NAME_CASES:
        failures += expect(label, facade_name_failures(path), wanted)
    for label, rows, services, components, nodes, wanted in MODULE_TABLE_CASES:
        failures += expect(
            label, module_table_failures(rows, services, components, nodes), wanted)
    for label, path, lifetime, chain, wanted in SERVICE_BASE_CASES:
        failures += expect(label, service_base_failures(path, lifetime, chain), wanted)
    for label, path, text, lifetimes, wanted in CONSTRUCTION_CASES:
        failures += expect(label, construction_failures(path, text, lifetimes), wanted)
    for label, path, text, expected, wanted in ATTACH_CASES:
        failures += expect(
            label, attach_failures(path, text, expected, "_build"), wanted)
    for label, path, text, plain, wanted in PLAIN_CASES:
        failures += expect(
            label, plain_facade_failures(path, text, plain, "_build"), wanted)
    for label, text, expected in ENTRY_FACADES_CASES:
        actual = entry_facades(text)
        if actual != expected:
            print("FAIL %s: %s != %s" % (label, actual, expected))
            failures += 1
    for label, text, wanted in ENTRY_NAME_CASES:
        failures += expect(label, entry_name_failures("main.gd", text), wanted)
    failures += statics_cases()
    for label, text, wanted in FIXED_NAME_CASES:
        failures += expect(label, fixed_name_failures("main.gd", text), wanted)
    for label, text, group, helper, wanted in GROUP_CASES:
        failures += expect(label, group_failures("main.gd", text, group, helper), wanted)
    for label, path, side_map, text, facades, exceptions, wanted in CROSS_CASES:
        failures += expect(
            label, cross_side_failures(
                path, text, side_map.get, facades, exceptions), wanted)
    for label, path, text, wanted in NODE_FACTORY_CASES:
        failures += expect(
            label, node_factory_failures(path, text, NODE_FACTORY_OWNERS), wanted)
    for label, contracts, files, wanted in NODE_CONTRACT_CASES:
        failures += expect(label, node_contract_failures(contracts, files), wanted)
    for label, text, wanted in ACT_LOCK_CASES:
        failures += expect(label, act_lock_failures(text), wanted)
    for label, text, wanted in ACT_FACTORY_CASES:
        failures += expect(label, act_factory_failures(text), wanted)
    return failures


def wiring_cases() -> int:
    """Both directions for every wiring rule: the real tree's shape passes, a break is reported."""
    failures = 0
    for label, path, lifetime, text, wanted in WIRE_CALL_CASES:
        lifetimes = {"alpha/api.gd": lifetime}
        failures += expect(
            label, wire_call_failures(path, text, lifetimes, WIRE_ROOTS), wanted)
    for label, sites, definitions, wanted in WIRE_SITE_CASES:
        failures += expect(
            label, wire_sites_failures(sites, definitions, WIRE_LIFETIMES, WIRE_ROOTS), wanted)
    for label, text, wanted in PEER_PARAM_CASES:
        failures += expect(
            label, peer_param_failures("alpha/api.gd", text, WIRE_FACADES), wanted)
    for label, text, wanted in INJECTION_CASES:
        failures += expect(label, injection_failures("alpha/api.gd", text, WIRE_FACADES), wanted)
    for label, function, text, wanted in ROOT_PURITY_CASES:
        failures += expect(
            label, root_purity_failures("main.gd", text, function, facades=WIRE_FACADES), wanted)
    for label, text, wanted in WIRE_PURITY_CASES:
        failures += expect(label, wire_purity_failures("alpha/api.gd", text), wanted)
    for label, text, wanted in PEER_FIELD_CASES:
        failures += expect(label, peer_field_failures("alpha/api.gd", text), wanted)
    for label, rule, path, text, wanted in PART_WIRING_CASES:
        found = (
            peer_field_failures(path, text, WIRE_FACADES)
            if rule == "peer_field"
            else wire_purity_failures(path, text, WIRE_FACADES)
        )
        failures += expect(label, found, wanted)
    return failures


def act_cases() -> int:
    """Both directions for the Act node's invariants: one state, the start gate, the one teardown,
    the lock release, the pose facade and the part rule."""
    failures = 0
    for label, text, wanted in STATE_CASES:
        failures += expect(label, state_failures(text), wanted)
    for label, text, wanted in START_GATE_CASES:
        failures += expect(label, start_gate_failures(text), wanted)
    for label, text, wanted in FINISH_ORDER_CASES:
        failures += expect(label, finish_order_failures(text), wanted)
    for label, node_text, finish_text, wanted in LOCK_RELEASE_CASES:
        failures += expect(label, lock_release_failures(node_text, finish_text), wanted)
    for label, text, wanted in POSE_CASES:
        failures += expect(label, pose_facade_failures(text), wanted)
    for label, path, text, wanted in PHASE_CASES:
        failures += expect(label, phase_leak_failures(path, text), wanted)
    for label, path, text, wanted in CALLBACK_CASES:
        failures += expect(label, part_callback_failures(path, text), wanted)
    return failures


def entry_cases() -> int:
    failures = 0
    for label, text, wanted in ENTRY_SHAPE_CASES:
        failures += expect(label, entry_shape_failures("main.gd", text), wanted)
    for label, text, wanted in LIFECYCLE_CASES:
        failures += expect(label, lifecycle_failures(text), wanted)
    return failures


def logger_cases() -> int:
    """Both directions for the per-file log view: the tag, the one declaration and the old handle."""
    return sum(
        expect(label, logger_name_failures(path, text), wanted)
        for label, path, text, wanted in LOGGER_CASES
    )


def wiring_case_count() -> int:
    return sum(len(cases) for cases in (
        WIRE_CALL_CASES,
        WIRE_SITE_CASES,
        PEER_PARAM_CASES,
        INJECTION_CASES,
        ROOT_PURITY_CASES,
        WIRE_PURITY_CASES,
        PEER_FIELD_CASES,
        PART_WIRING_CASES,
    ))


def module_case_count() -> int:
    return sum(len(cases) for cases in (
        MODULE_TABLE_CASES,
        SERVICE_BASE_CASES,
        FACADE_NAME_CASES,
        STATIC_CASES,
        WORLD_ALIAS_CASES,
        CONSTRUCTION_CASES,
        ATTACH_CASES,
        PLAIN_CASES,
        ENTRY_FACADES_CASES,
        ENTRY_NAME_CASES,
        FIXED_NAME_CASES,
        GROUP_CASES,
        CROSS_CASES,
        NODE_FACTORY_CASES,
        NODE_CONTRACT_CASES,
        ACT_LOCK_CASES,
        ACT_FACTORY_CASES,
    ))


def act_case_count() -> int:
    return sum(len(cases) for cases in (
        STATE_CASES,
        START_GATE_CASES,
        FINISH_ORDER_CASES,
        LOCK_RELEASE_CASES,
        POSE_CASES,
        PHASE_CASES,
        CALLBACK_CASES,
    ))


def component_case_count() -> int:
    return (len(COMPONENT_DOC_CASES) + len(COMPONENT_PUBLIC_CASES)
            + len(COMPONENT_EDGE_CASES) + len(COMPONENT_READ_CASES))


def body_access_case_count() -> int:
    return (len(BODY_ACCESS_CASES) + len(BODY_ACCESS_PATH_CASES)
            + len(BODY_ACCESS_DIFF_CASES) + 2)


def body_case_count() -> int:
    return sum(len(cases) for cases in (
        BODY_CONTEXT_CASES,
        BODY_WRITER_CASES,
        BODY_LIFECYCLE_CASES,
        BODY_SWAP_CASES,
        BODY_RESUME_CASES,
        BODY_RAW_WORLD_CASES,
        BODY_MANIFEST_CASES,
        BODY_CONSTRUCTION_CASES,
        BODY_CALLBACK_CASES,
        BODY_SURFACE_CASES,
        BODY_ALIAS_CASES,
        BODY_RELATIVE_CASES,
        BODY_FORBIDDEN_CASES,
        BODY_PRESENTATION_CASES,
        BODY_DEBUG_CASES,
        BODY_PHYSICAL_CONSTRUCTION_CASES,
        BODY_PHYSICAL_READER_CASES,
        BODY_PHYSICAL_METHOD_CASES,
        BODY_PHYSICAL_INSTANCE_CASES,
        BODY_TICK_CASES,
    ))


def entry_case_count() -> int:
    return len(ENTRY_SHAPE_CASES) + len(LIFECYCLE_CASES)


CONFIG_IMPORT_CASES = (
    ("exact import", "alpha/x.gd",
     'static var C := preload("res://mods/unfplap/config/api.gd").CFG\n', 0),
    ("const import", "alpha/x.gd",
     'const C := preload("res://mods/unfplap/config/api.gd")\n', 1),
    ("missing CFG", "alpha/x.gd",
     'static var C := preload("res://mods/unfplap/config/api.gd")\n', 1),
    ("the facade itself", "config/api.gd",
     'static var CFG := new()\n', 0),
)
CONFIG_MEMBER_CASES = (
    ("known member", "C.pace", {"pace"}, 0),
    ("unknown member", "C.pace_rate", {"pace"}, 1),
    ("chars member", "C.chars.keys()", {"chars"}, 0),
)
CONFIG_WRITE_CASES = (
    ("plain read", "var p := C.pace", 0),
    ("field write", "C.pace = 1.0", 1),
    ("compound write", "C.pace += 1.0", 1),
    ("chars write", 'C.chars["fluttershy"] = null', 1),
    ("chars mutate", 'C.chars.erase("fluttershy")', 1),
    ("signal emit", "C.updated.emit()", 1),
    ("dynamic set", 'C.set("pace", 1.0)', 1),
)
CONFIG_FIELD_CASES = (
    ("process-lifetime public field", "alpha/api.gd", "process", "var target: Node = null\n", 1),
    ("process-lifetime private field", "alpha/api.gd", "process", "var _target: Node = null\n", 0),
    ("world-lifetime public field", "alpha/api.gd", "world", "var target: Node = null\n", 0),
    ("config public field", "config/api.gd", "process", "var pace: float = 0.0\n", 0),
    ("config handle import", "audio/api.gd", "process",
     'static var C := preload("res://mods/unfplap/config/api.gd").CFG\n', 0),
    ("process-lifetime public field", "alpha/api.gd", "process",
     "static var peer: Node = null\n", 1),
)
CONFIG_FACADE_CASES = (
    ("service root", "alpha/api.gd", 0),
    ("cross-mod facade", "api.gd", 0),
    ("nested facade", "alpha/ui/api.gd", 1),
)


def expect_count(label: str, failures: list[str], wanted: int) -> int:
    if len(failures) == wanted:
        return 0
    print("FAIL %s: wanted %d findings, got %s" % (label, wanted, failures))
    return 1


def config_cases() -> int:
    """Both directions for the config import form, member read, write and facade rules."""
    failures = 0
    for label, path, text, wanted in CONFIG_IMPORT_CASES:
        failures += expect_count(label, import_failures(path, text), wanted)
    for label, line, members, wanted in CONFIG_MEMBER_CASES:
        failures += expect_count(label, member_failures("alpha/x.gd", line + "\n", members),
            wanted)
    for label, line, wanted in CONFIG_WRITE_CASES:
        failures += expect_count(label, write_failures("alpha/x.gd", line + "\n"), wanted)
    for label, path, lifetime, text, wanted in CONFIG_FIELD_CASES:
        failures += expect_count(label, facade_field_failures(path, lifetime, text), wanted)
    for label, path, wanted in CONFIG_FACADE_CASES:
        failures += expect_count(label, nested_facade_failures(path), wanted)
    return failures


def game_access_cases() -> int:
    """No game.gd accessor, and the direct-autoload rule in both directions."""
    failures = 0
    failure = Failure()
    check_game_accessors(failure, [ROOT / "world" / "api.gd"])
    failures += expect("no accessor", failure.messages, None)
    failure = Failure()
    check_game_accessors(failure, [ROOT / "act" / "game.gd"])
    failures += expect("game accessor refused", failure.messages, "game.gd accessor")
    failures += expect("service autoload", autoload_problems("audio/api.gd", '"/root/Settings"'),
                       None)
    failures += expect("entry autoload", autoload_problems("main.gd", '"/root/Mods"'), None)
    failures += expect("shared autoload", autoload_problems("shared/x.gd", '"/root/Settings"'),
                       "base-game autoload")
    failures += expect("act autoload", autoload_problems("act/node.gd", '"/root/Mods"'),
                       "base-game autoload")
    return failures


def main() -> int:
    failures = 0
    for src, tgt in ALLOWED:
        ok, _kind, _so, _to = is_allowed(src, tgt)
        if not ok:
            print("FAIL allowed edge refused: %s -> %s" % (src, tgt))
            failures += 1
    for src, tgt in FORBIDDEN:
        ok, _kind, _so, _to = is_allowed(src, tgt)
        if ok:
            print("FAIL forbidden edge allowed: %s -> %s" % (src, tgt))
            failures += 1
    for src, tgt in GAME_ALLOWED:
        ok, _kind, _so, _to = is_allowed(src, tgt)
        if not ok:
            print("FAIL game allowed edge refused: %s -> %s" % (src, tgt))
            failures += 1
    found = {(row["from"], row["to"]) for row in scan_reexports()}
    for src, to in REEXPORTS:
        if (src, to) not in found:
            print("FAIL re-export not detected: %s -> %s" % (src, to))
            failures += 1
    failures += doc_cases()
    failures += component_doc_cases()
    failures += component_cases()
    failures += body_access_cases()
    failures += rule_cases()
    failures += import_cases()
    failures += reexport_cases()
    failures += preload_cases()
    failures += game_access_cases()
    failures += module_cases()
    failures += wiring_cases()
    failures += act_cases()
    failures += body_cases()
    failures += entry_cases()
    failures += logger_cases()
    failures += config_cases()
    if failures:
        print("ARCH_RULES_FAIL %d" % failures)
        return 1
    print("ARCH_RULES_PASS %d" % (
        len(ALLOWED) + len(FORBIDDEN) + len(GAME_ALLOWED) + len(REEXPORTS)
        + len(NOTE_CASES) + len(MEMBER_CASES) + len(SUITE_RESULT_CASES) + len(FILE_READ_CASES)
        + len(IMPORT_CASES) + len(DYNAMIC_LOAD_CASES)
        + len(PRELOAD_CASES) + INLINE_CASE_COUNT + module_case_count() + wiring_case_count()
        + act_case_count() + body_case_count() + component_case_count()
        + body_access_case_count() + entry_case_count() + len(LOGGER_CASES)
        + len(CONFIG_IMPORT_CASES) + len(CONFIG_MEMBER_CASES) + len(CONFIG_WRITE_CASES)
        + len(CONFIG_FIELD_CASES) + len(CONFIG_FACADE_CASES)
        + REEXPORT_CASE_COUNT + GAME_ACCESS_CASE_COUNT))
    return 0

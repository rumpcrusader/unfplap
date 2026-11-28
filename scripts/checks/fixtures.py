"""Fixture checks for the static gate's rules.

The real tree is checked by ``architecture.py --check``; these fixtures pin the two directions of
the anatomy and game boundaries, the re-export scan, the facade note rules and the doc naming rules
with synthetic fixtures, so the gate fails when a rule silently disappears.
"""
from __future__ import annotations

import tempfile
from pathlib import Path

from .config import (
    import_failures,
    member_failures,
    nested_facade_failures,
    process_facade_field_failures,
    write_failures,
)
from .context import ROOT
from .docs import (
    check_docs,
    member_note_failures,
    type_note_failures,
)
from .failure import Failure
from .graph import is_allowed, scan_reexports
from .preloads import check_game_layer, preload_block_problems
from .scope import (
    attach_failures,
    construction_failures,
    cross_scope_failures,
    declaration_failures,
    entry_name_failures,
    facade_name_failures,
    fixed_name_failures,
    group_failures,
    node_base_failures,
    static_state_failures,
    world_alias_failures,
)
from .tests_rules import suite_result_failures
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
    ("anatomy/controller.gd", "shared/act_state.gd"),
    ("anatomy/controller.gd", "config/api.gd"),
    ("anatomy/rig.gd", "world/api.gd"),
    ("anatomy/rig.gd", "shared/dock_fit.gd"),
    ("anatomy/rig.gd", "shared/act_state.gd"),
    ("anatomy/rig.gd", "anatomy/controller.gd"),
    ("anatomy/api.gd", "eligibility/api.gd"),
    ("ponies/api.gd", "anatomy/api.gd"),
    ("eligibility/api.gd", "eligibility/policy.gd"),
    ("eligibility/api.gd", "shared/participation.gd"),
    ("eligibility/api.gd", "config/api.gd"),
    ("eligibility/scene.gd", "world/api.gd"),
    ("act_gate/api.gd", "eligibility/api.gd"),
    ("config/api.gd", "config/game.gd"),
    ("config/ui/page.gd", "config/game.gd"),
    ("config/game.gd", "res://world/ui/menu_style.gd"),
    ("debug/ui.gd", "debug/game.gd"),
    ("hud/api.gd", "hud/game.gd"),
    ("world/views/pony.gd", "world/game.gd"),
    ("act/tick.gd", "config/api.gd"),
)
FORBIDDEN = (
    ("anatomy/controller.gd", "ponies/api.gd"),
    ("anatomy/controller.gd", "eligibility/api.gd"),
    ("anatomy/controller.gd", "res://world/life/player_form.gd"),
    ("anatomy/rig.gd", "world/game.gd"),
    ("anatomy/controller.gd", "world/game.gd"),
    ("anatomy/rig.gd", "ponies/api.gd"),
    ("anatomy/x.gd", "config/game.gd"),
    ("shared/x.gd", "world/game.gd"),
    ("shared/act_face.gd", "res://world/characters/hybrid_mare/face_poses.gd"),
    ("debug/x.gd", "world/game.gd"),
    ("ponies/api.gd", "anatomy/controller.gd"),
    ("ponies/api.gd", "anatomy/rig.gd"),
    ("eligibility/api.gd", "estrus/api.gd"),
    ("eligibility/api.gd", "anatomy/api.gd"),
    ("eligibility/api.gd", "world/game.gd"),
    ("eligibility/scene.gd", "estrus/api.gd"),
    ("act_gate/api.gd", "anatomy/api.gd"),
    ("act_gate/api.gd", "estrus/api.gd"),
    ("config/api.gd", "summary/api.gd"),
    ("config/api.gd", "world/game.gd"),
    ("world/api.gd", "config/api.gd"),
    ("config/api.gd", "act/tick.gd"),
    ("act/start.gd", "res://world/life/player_form.gd"),
)
GAME_ALLOWED = (
    ("world/game.gd", "res://world/life/player_form.gd"),
    ("debug/game.gd", "res://world/ui/menu_style.gd"),
)
# Real cross-module preload-const reach-throughs, one per known site. The last one
# (`initiation/api.gd` reading the negotiation's adapter const) went with that field.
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
SCOPE_DECL_CASES = (
    ("scope declaration valid", "extends Node\n## Scope: world\n## A purpose.\n", "alpha", None),
    ("scope declaration missing field", "extends Node\n## A purpose.\n", "alpha",
     "missing the ## Scope: field"),
    ("scope declaration bad scope", "extends Node\n## Scope: other\n## A purpose.\n", "alpha",
     "expected one of process|world|pony"),
    ("scope declaration extra field", "extends Node\n## Scope: world\n## Import: shared/x.gd\n",
     "alpha", "unknown field ## Import:"),
    ("scope declaration non-facade", "extends Node\n## Scope: world\n", None,
     "non-facade carries a declaration field"),
    ("scope declaration prose", "extends RefCounted\n## Pure: reads only what it is given.\n",
     None, None),
)
SCOPE_BASE_CASES = (
    ("scope base world service", "alpha/api.gd", "world", ["shared/service.gd", "Node"], None),
    ("scope base world canvas", "alpha/api.gd", "world", ["CanvasLayer"], None),
    ("scope base pony node", "alpha/api.gd", "pony", ["Node"], None),
    ("scope base process refcounted", "alpha/api.gd", "process", ["RefCounted"], None),
    ("scope base world refcounted", "alpha/api.gd", "world", ["RefCounted"],
     "must extend Node"),
    ("scope base static world", "world/api.gd", "world", ["RefCounted"], None),
)
FACADE_NAME_CASES = (
    ("facade name api", "alpha/api.gd", None),
    ("facade name service", "alpha/service.gd", "the facade name is api.gd"),
    ("facade name base", "shared/service.gd", None),
)
STATIC_CASES = (
    ("world static var", "alpha/api.gd", "world",
     "static var anatomy: Node = null\n", "declares `static var anatomy`"),
    ("pony static var", "alpha/api.gd", "pony",
     "static var peer: Node = null\n", "declares `static var peer`"),
    ("process static var", "alpha/api.gd", "process",
     "static var instance: Node = null\n", None),
    ("read facade static var", "world/api.gd", "world",
     "static var _game: Node = null\n", None),
    ("instance facade clean", "alpha/api.gd", "world",
     "var peer: Node = null\n", None),
)
WORLD_ALIAS_CASES = (
    ("read facade alias", "alpha/api.gd",
     'const WORLD := preload("res://mods/unfplap/world/api.gd")\n', None),
    ("wrong alias", "alpha/api.gd",
     'const WORLD := preload("res://mods/unfplap/ponies/api.gd")\n',
     "is the one static read facade"),
    ("string const", "alpha/api.gd", 'const WORLD := "world"\n', None),
)
CONSTRUCTION_CASES = (
    ("construction in world root", "main.gd",
     'const ALPHA := preload("res://mods/unfplap/alpha/api.gd")\n'
     "func _build_world() -> void:\n\talpha = ALPHA.new()\n",
     {"alpha/api.gd": "world"}, None),
    ("construction outside its root", "hud/api.gd",
     'const ALPHA := preload("res://mods/unfplap/alpha/api.gd")\n'
     "func _ready() -> void:\n\talpha = ALPHA.new()\n",
     {"alpha/api.gd": "world"}, "only main.gd constructs a world service"),
    ("cross-scope construction", "world/x.gd",
     'const ALPHA := preload("res://mods/unfplap/alpha/api.gd")\n'
     "func _ready() -> void:\n\talpha = ALPHA.new()\n",
     {"alpha/api.gd": "pony"}, "only runtime.gd constructs a pony service"),
    ("construction of an other helper", "hud/api.gd",
     'const RECORD := preload("res://mods/unfplap/world/handles.gd")\n'
     "func _ready() -> void:\n\tvar record := RECORD.new()\n",
     {"alpha/api.gd": "world"}, None),
)
ATTACH_CASES = (
    ("attach valid", "main.gd",
     'const ALPHA := preload("res://mods/unfplap/alpha/api.gd")\n'
     "func _build_world() -> void:\n\talpha = ALPHA.new()\n"
     '\t_attach(alpha, "UnfplapAlpha")\n', {"ALPHA": "alpha"}, None),
    ("attach missing", "main.gd",
     'const ALPHA := preload("res://mods/unfplap/alpha/api.gd")\n'
     "func _build_world() -> void:\n\talpha = ALPHA.new()\n",
     {"ALPHA": "alpha"}, "does not attach the alpha service"),
    ("attach outside its root", "main.gd",
     'const ALPHA := preload("res://mods/unfplap/alpha/api.gd")\n'
     "func _build_world() -> void:\n\talpha = ALPHA.new()\n"
     '\t_attach(alpha, "UnfplapAlpha")\n'
     "func _ready() -> void:\n\t_attach(alpha, \"UnfplapAlpha\")\n",
     {"ALPHA": "alpha"}, "attaches a service in _ready()"),
    ("attach missing construction", "main.gd",
     'const ALPHA := preload("res://mods/unfplap/alpha/api.gd")\n'
     "func _build_world() -> void:\n\tpass\n",
     {"ALPHA": "alpha"}, "does not construct the alpha facade"),
)
ENTRY_NAME_CASES = (
    ("entry keeps its name", "func _ready() -> void:\n\tservice.name = \"UnfplapX\"\n", None),
    ("entry renames itself", "func _ready() -> void:\n\tself.name = \"UnfplapEntry\"\n",
     "renames the entry"),
)
FIXED_NAME_CASES = (
    ("fixed child names",
     'runtime.name = "UnfplapRuntime"\n_add_node(API.new(), "UnfplapApi")\n', None),
    ("fixed child name missing", 'runtime.name = "UnfplapRuntime"\n',
     "UnfplapApi is never assigned"),
)
GROUP_CASES = (
    ("group in the helper", 'const GROUP := "unfplap_world"\n'
     "func _attach(service: Node) -> void:\n\tservice.add_to_group(GROUP)\n",
     "unfplap_world", "_attach", None),
    ("group outside the helper", 'const GROUP := "unfplap_world"\n'
     "func _ready() -> void:\n\tadd_to_group(GROUP)\n",
     "unfplap_world", "_attach", "adds the unfplap_world scope group in _ready()"),
    ("group never added", "func _attach(service: Node) -> void:\n\tpass\n",
     "unfplap_world", "_attach", "never adds the unfplap_world scope group"),
)
CROSS_CASES = (
    ("cross-scope pony to world facade", "camera/api.gd",
     {"camera/api.gd": "pony", "world/api.gd": "world"},
     'const WORLD := preload("res://mods/unfplap/world/api.gd")\n',
     {"world/api.gd": "world"}, None),
    ("cross-scope public record", "offer/api.gd",
     {"offer/api.gd": "world", "world/handles.gd": "world"},
     'const HANDLES := preload("res://mods/unfplap/world/handles.gd")\n',
     {}, None),
    ("cross-scope private preload", "offer/api.gd",
     {"offer/api.gd": "world", "poses/skeleton_pose.gd": "pony"},
     'const POSE := preload("res://mods/unfplap/poses/skeleton_pose.gd")\n',
     {}, "preloads the pony file poses/skeleton_pose.gd from the world scope"),
    ("cross-scope process private", "debug/x.gd",
     {"debug/x.gd": "process", "eligibility/policy.gd": "world"},
     'const POLICY := preload("res://mods/unfplap/eligibility/policy.gd")\n',
     {}, "preloads the world file eligibility/policy.gd from the process scope"),
)
# The doc naming rule: a service doc per directory, an allowlist for the project docs, no index.
DOC_CASES = (
    ("doc naming valid", ["alpha"], ["alpha"], ("api.md", "tests.md", "quality.md", "vr.md"),
     (), None),
    ("doc missing service doc", ["alpha"], ["alpha", "beta"], (), (),
     "missing service doc: docs/beta.md"),
    ("doc empty service doc", ["alpha"], ["alpha"], (), ("alpha",),
     "empty service doc: docs/alpha.md"),
    ("doc stray doc", ["alpha"], ["alpha"], ("stray.md",), (),
     "docs/stray.md is not a service doc"),
    ("doc no readme", ["alpha"], ["alpha"], ("README.md",), (),
     "docs/README.md must not exist"),
)
# The wiring fixtures share one synthetic world: `alpha/api.gd` is the only facade, `main.gd` its
# root. Each rule is driven in both directions so a gutted rule fails the self-test.
WIRE_FACADES = {"alpha/api.gd": "alpha"}
WIRE_SCOPES = {"alpha/api.gd": "world"}
WIRE_ROOTS = {"world": "main.gd", "pony": "runtime.gd"}
ALPHA_IMPORT = 'const ALPHA := preload("res://mods/unfplap/alpha/api.gd")\n'
WIRE_CALL_CASES = (
    ("wire in its root", "main.gd", "world",
     ALPHA_IMPORT + "var alpha: ALPHA\n"
     "func _build_world() -> void:\n\talpha = ALPHA.new()\n\talpha.wire()\n", None),
    ("wire outside its root", "hud/api.gd", "world",
     ALPHA_IMPORT + "var alpha: ALPHA\n"
     "func _ready() -> void:\n\talpha.wire()\n", "only main.gd wires a world service"),
    ("wire in the pony root", "runtime.gd", "pony",
     ALPHA_IMPORT + "var alpha: ALPHA\n"
     "func _compose() -> void:\n\talpha = ALPHA.new()\n\talpha.wire()\n", None),
    ("wire outside the pony root", "main.gd", "pony",
     ALPHA_IMPORT + "var alpha: ALPHA\n"
     "func _build_world() -> void:\n\talpha.wire()\n", "only runtime.gd wires a pony service"),
    ("wire on a local in its root", "main.gd", "world",
     ALPHA_IMPORT + "func _build_world() -> void:\n"
     "\tvar alpha: ALPHA = ALPHA.new()\n\talpha.wire()\n", None),
    ("wire on a local outside its root", "hud/api.gd", "world",
     ALPHA_IMPORT + "func _ready() -> void:\n"
     "\tvar alpha: ALPHA = ALPHA.new()\n\talpha.wire()\n", "only main.gd wires a world service"),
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
    ("root constructs and wires", "_build_world",
     ALPHA_IMPORT + "var alpha: ALPHA\nvar status: ALPHA\n"
     "func _build_world() -> void:\n\talpha = ALPHA.new()\n\talpha.wire()\n"
     "\t_attach(alpha, \"UnfplapAlpha\")\n\tstatus.status.connect(Callable(self, \"_on\"))\n", None),
    ("root runs behaviour", "_build_world",
     ALPHA_IMPORT + "var alpha: ALPHA\n"
     "func _build_world() -> void:\n\talpha.apply_settings()\n", "calls apply_settings()"),
    ("root reads a scene static", "_build_world",
     "func _build_world() -> void:\n\tLOG.debug(\"boot\")\n", "reads LOG in _build_world()"),
    ("pony root binds the record", "_compose",
     ALPHA_IMPORT + "func _compose() -> void:\n\t_act.bind(_host, _context)\n\t_attach(_pose)\n",
     None),
    ("peer extraction in a wire argument", "_build_world",
     ALPHA_IMPORT + "var alpha: ALPHA\nvar beta: ALPHA\n"
     "func _build_world() -> void:\n\talpha = ALPHA.new()\n"
     "\tbeta.wire(alpha.pantyhose())\n", None),
    ("peer extraction outside wire", "_build_world",
     ALPHA_IMPORT + "var alpha: ALPHA\n"
     "func _build_world() -> void:\n\talpha = ALPHA.new()\n"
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
)
# The two checks that build their cases in the function body: the doc naming rule's five and the
# game layer accessor's two.
INLINE_CASE_COUNT = 5 + 2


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
    for label, created, services, extra, empty, wanted in DOC_CASES:
        with tempfile.TemporaryDirectory() as tmp:
            docs = docs_fixture(Path(tmp), created, extra, empty)
            failure = Failure()
            check_docs(failure, docs=docs, services=services)
            failures += expect(label, failure.messages, wanted)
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
    return failures


def statics_cases() -> int:
    """Both directions for the class rule: no static state on a world or pony facade, and `WORLD`
    names only the read facade."""
    failures = 0
    for label, path, scope, text, wanted in STATIC_CASES:
        failures += expect(label, static_state_failures(path, scope, text), wanted)
    for label, path, text, wanted in WORLD_ALIAS_CASES:
        failures += expect(label, world_alias_failures(path, text), wanted)
    return failures


def scope_cases() -> int:
    """Both directions for every scope rule: a passing fixture and a failing message."""
    failures = 0
    for label, path, wanted in FACADE_NAME_CASES:
        failures += expect(label, facade_name_failures(path), wanted)
    for label, text, sid, wanted in SCOPE_DECL_CASES:
        failures += expect(label, declaration_failures("fixture.gd", text, sid), wanted)
    for label, path, scope, chain, wanted in SCOPE_BASE_CASES:
        failures += expect(label, node_base_failures(path, scope, chain), wanted)
    for label, path, text, scopes, wanted in CONSTRUCTION_CASES:
        failures += expect(label, construction_failures(path, text, scopes), wanted)
    for label, path, text, expected, wanted in ATTACH_CASES:
        failures += expect(
            label, attach_failures(path, text, expected, "_attach", "_build_world"), wanted)
    for label, text, wanted in ENTRY_NAME_CASES:
        failures += expect(label, entry_name_failures("main.gd", text), wanted)
    failures += statics_cases()
    for label, text, wanted in FIXED_NAME_CASES:
        failures += expect(label, fixed_name_failures("main.gd", text), wanted)
    for label, text, group, helper, wanted in GROUP_CASES:
        failures += expect(label, group_failures("main.gd", text, group, helper), wanted)
    for label, path, scope_map, text, facades, wanted in CROSS_CASES:
        failures += expect(
            label, cross_scope_failures(path, text, scope_map.get, facades), wanted)
    return failures


def wiring_cases() -> int:
    """Both directions for every wiring rule: the real tree's shape passes, a break is reported."""
    failures = 0
    for label, path, scope, text, wanted in WIRE_CALL_CASES:
        scopes = {"alpha/api.gd": scope}
        failures += expect(
            label, wire_call_failures(path, text, scopes, WIRE_ROOTS), wanted)
    for label, sites, definitions, wanted in WIRE_SITE_CASES:
        failures += expect(
            label, wire_sites_failures(sites, definitions, WIRE_SCOPES, WIRE_ROOTS), wanted)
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
    return failures


def wiring_case_count() -> int:
    return sum(len(cases) for cases in (
        WIRE_CALL_CASES,
        WIRE_SITE_CASES,
        PEER_PARAM_CASES,
        INJECTION_CASES,
        ROOT_PURITY_CASES,
        WIRE_PURITY_CASES,
        PEER_FIELD_CASES,
    ))


def scope_case_count() -> int:
    return sum(len(cases) for cases in (
        SCOPE_DECL_CASES,
        SCOPE_BASE_CASES,
        FACADE_NAME_CASES,
        STATIC_CASES,
        WORLD_ALIAS_CASES,
        CONSTRUCTION_CASES,
        ATTACH_CASES,
        ENTRY_NAME_CASES,
        FIXED_NAME_CASES,
        GROUP_CASES,
        CROSS_CASES,
    ))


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
    ("process public field", "alpha/api.gd", "process", "var target: Node = null\n", 1),
    ("process private field", "alpha/api.gd", "process", "var _target: Node = null\n", 0),
    ("world public field", "alpha/api.gd", "world", "var target: Node = null\n", 0),
    ("config public field", "config/api.gd", "process", "var pace: float = 0.0\n", 0),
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
    for label, path, scope, text, wanted in CONFIG_FIELD_CASES:
        failures += expect_count(label, process_facade_field_failures(path, scope, text), wanted)
    for label, path, wanted in CONFIG_FACADE_CASES:
        failures += expect_count(label, nested_facade_failures(path), wanted)
    return failures


def game_layer_cases() -> int:
    """A game.gd lives only in a whitelisted service directory."""
    failures = 0
    failure = Failure()
    check_game_layer(failure, [ROOT / "hud" / "game.gd", ROOT / "world" / "game.gd"])
    failures += expect("game layer accessors", failure.messages, None)
    failure = Failure()
    check_game_layer(failure, [ROOT / "camera" / "game.gd"])
    failures += expect("game layer stray accessor", failure.messages,
                       "game.gd belongs to a game-layer service")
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
    failures += doc_cases()
    failures += rule_cases()
    failures += preload_cases()
    failures += game_layer_cases()
    failures += scope_cases()
    failures += wiring_cases()
    failures += config_cases()
    if failures:
        print("ARCH_RULES_FAIL %d" % failures)
        return 1
    print("ARCH_RULES_PASS %d" % (
        len(ALLOWED) + len(FORBIDDEN) + len(GAME_ALLOWED) + len(REEXPORTS)
        + len(NOTE_CASES) + len(MEMBER_CASES) + len(SUITE_RESULT_CASES) + len(PRELOAD_CASES)
        + INLINE_CASE_COUNT + scope_case_count() + wiring_case_count()
        + len(CONFIG_IMPORT_CASES) + len(CONFIG_MEMBER_CASES) + len(CONFIG_WRITE_CASES)
        + len(CONFIG_FIELD_CASES) + len(CONFIG_FACADE_CASES)))
    return 0

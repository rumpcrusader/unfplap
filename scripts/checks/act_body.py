"""The act body's structural invariants: one handle, one session, one physical sub-view.

Each rule is a pure function over a file's text so ``fixtures.py`` can drive both directions; the
tree wrapper only feeds the real tree into them.
"""
from __future__ import annotations

import posixpath
import re

from .context import ACT_ROOT, ROOT, all_sources, component_ids, read_text
from .failure import Failure, rel
from .imports import MOD_PREFIX, is_game_import, preload_aliases, resolve_import
from .text import enclosing_function, function_body, function_offsets, line_of, mask_comments
from .typing import weak_signature

BODY_ROOT = "act/body/"
BODY_HANDLE = "body/handle.gd"
BODY_PHYSICAL = "body/physical.gd"
BODY_PLAYER = "body/player_body.gd"
BODY_SESSION = "act/body/session.gd"
BODY_OPS = "act/body/ops.gd"
BODY_ACTIONS = "act/body/actions.gd"
BODY_TYPES = "act/body/types.gd"
POSE_SESSION = "act/pose/session.gd"
BODY_SURFACE = (
    BODY_HANDLE,
    BODY_PHYSICAL,
    BODY_PLAYER,
    BODY_SESSION,
    BODY_OPS,
    BODY_TYPES,
)
BODY_PHYSICAL_READERS = (
    "act/hands/",
    "act/hold.gd",
    "act/camera/view.gd",
    "act/vr.gd",
)

# The session-owned units. Player-bound internals belong to the pose facade/engine graph; their
# manifest is the review boundary, not a construction claim.
BODY_BOUND_UNITS = (
    "act/pose/session.gd",
    "act/camera/camera.gd",
    "act/hands/hands.gd",
    "act/body/face.gd",
    "act/body/reactions.gd",
    "act/body/kiss.gd",
    "act/body/wings.gd",
    "act/anatomy_stage.gd",
    "act/hold.gd",
    "act/stool.gd",
    "act/integrations.gd",
    "act/pose/placement.gd",
    "audio/api.gd",
)
PLAYER_BOUND_UNITS = (
    "act/pose/act_body_host.gd",
    "act/pose/standing_anon.gd",
    "act/pose/missionary_anon.gd",
    "act/pose/anon_hip_thrust.gd",
    "act/pose/anon_thrust.gd",
    "act/pose/chest_back.gd",
)

BODY_RECEIVER_VERBS = {
    "ctx.pose": (
        "bind_body", "unmount_body", "rebuild", "snapshot_bones", "restore_bones",
        "set_start", "request", "apply_live_settings", "pose_changed", "release_pose",
        "rebind_contacts",
    ),
    "ctx.camera": (
        "enter", "begin_act", "finish_act", "exit", "reset_visual_for_form",
        "reset_lean_state", "reset_facing", "pose_changed", "suspend_act", "restore_shot",
    ),
    "ctx.hands": ("enter", "exit", "reset", "pose_changed"),
    "ctx.anatomy_stage": ("pose", "clear_handle", "refresh_body_form", "release"),
    "ctx.hold": ("rebind", "release_body"),
    "ctx.stool": ("rebind", "release"),
    "ctx.integrations": ("begin", "reset"),
    "ctx.placement": ("place", "release"),
}
BODY_ANATOMY_CALLS = ("enter_act", "exit_act", "present", "reset_pelvis")
# The scene-lease calls are body-claim/scene policy owned by the Act and the swap boundary, not a
# second rebind path.
HOLD_SCENE_LEASE = ("claim_nav", "pause_face_turn", "release_nav", "restore_face_turn")

# The fixed step's one order: the body step and its report, the input setters, the handover, the
# optional VR step and input poll, the anatomy command, the state update and the anatomy step.
TICK_ORDER = (
    ("_sync_frame", "_sync_frame"),
    ("_emit_progress", "_emit_progress"),
    (".set_phase(", "input.set_phase"),
    (".set_climaxes(", "input.set_climaxes"),
    (".set_suspended(", "input.set_suspended"),
    ("_take_handover", "_take_handover"),
    ("_vr_step", "_vr_step"),
    (".poll(", "poll"),
    (".look_input(", "look_input"),
    ("_anatomy_command", "_anatomy_command"),
    ("_state.update(", "_state.update"),
    ("_anatomy_step", "_anatomy_step"),
)

BODY_RAW_WORLD = (
    "World.pony(", "World.face(", "World.flank(", "World.wings(",
    "World.navigator(", "World.player_rig(", "World.player_body(",
    "World.player_is_pony(",
    "World.anon(", "World.camera(", "World.set_velocity(",
    "World.release_rest(",
)
BODY_RAW_WORLD_NAMES = tuple(
    needle.split(".")[1].removesuffix("(") for needle in BODY_RAW_WORLD)
NODE_CONSTRUCTION = "PlayerBody.new(World.player_rig(), World.player_body())"

BODY_DEBUG_PREFIX = "debug_"
BODY_DEBUG_VERBS = ("debug_face_rows", "debug_face_force", "debug_face_sync_settings")
BODY_FORBIDDEN_ACT = (
    "ctx.done", "ctx.verdict", "ctx.readiness", "ctx.consent", "ctx.dialogue",
    "ctx.hud", "ctx.input", "ctx.history", "ctx._state",
    "_act_lock.release(", "commit_summary(", "Finish.new(", "Start.new(",
    "Progress.new(", "Afterglow.new(",
)
BODY_IMPL_NAMES = ("prepare", "suspend", "resume", "refresh", "release_parts", "release_end")
BODY_LIFECYCLE_NAMES = (
    "prepare_act", "enter_act", "begin_exit", "suspend_for_swap", "resume_after_swap",
    "refresh_form", "exit_parts", "exit_end",
)
BODY_REMOVED_NAMES = ("_rebind", "_adopt_swap_body", "release_contacts")
BODY_PHYSICAL_METHODS = (
    "flank", "flank_node", "touch", "excitement", "touch_body", "secondary",
    "cuddle_session", "cuddle_active", "clear_cuddle",
)
BODY_NORMALIZED = (
    "act/body/actions.gd",
    "act/body/face.gd",
    "act/body/kiss.gd",
    "act/body/kiss_legs.gd",
    "act/body/mood_face.gd",
    "act/body/ops.gd",
    "act/body/reactions.gd",
    "act/body/reactions_context.gd",
    "act/body/session.gd",
    "act/body/types.gd",
    "act/body/wings.gd",
    "body/handle.gd",
    "body/physical.gd",
    "body/player_body.gd",
)
FIXED_PRELOAD_ALIASES = {"T", "PERF", "C", "L"}
BODY_ALLOWED_C = 'static var C := preload("res://mods/unfplap/config/api.gd").CFG'
BODY_ALLOWED_L = 'static var L := preload("res://mods/unfplap/shared/log.gd").L('
PRESENTATION_FIELDS = re.compile(
    r"(?:\bctx|_ctx\(\))\.(face|reactions|kiss|wings|audio)(?!\w)")
PRELOAD_LITERAL = re.compile(r'preload\s*\(\s*["\']([^"\']+)["\']')
DECLARATION = re.compile(
    r"^(?:const|static var)\s+([A-Za-z_]\w*)[^\n]*preload\s*\(", re.MULTILINE)


def _in_component(path: str) -> bool:
    return any(path.startswith(cid + "/") for cid in component_ids())


def _alias_targets(path: str, text: str) -> dict[str, str]:
    return {
        alias: resolve_import(path, literal)
        for alias, literal in preload_aliases(text).items()
    }


def _mentions(call: str, text: str) -> list[int]:
    prefix = r"(?<![A-Za-z0-9_])" if call[:1].isalnum() or call[:1] == "_" else ""
    suffix = r"(?![A-Za-z0-9_])" if call[-1:].isalnum() or call[-1:] == "_" else ""
    return [match.start() for match in re.finditer(
        "%s%s%s" % (prefix, re.escape(call), suffix), text)]


def _public_functions(text: str) -> list[tuple[int, str, str]]:
    lines = text.splitlines()
    out: list[tuple[int, str, str]] = []
    index = 0
    while index < len(lines):
        line = lines[index]
        match = re.match(r"^(static )?func ([A-Za-z0-9_]+)\(", line)
        if not match or match.group(2).startswith("_"):
            index += 1
            continue
        signature = line.rstrip()
        while not signature.rstrip().endswith(":") and index + 1 < len(lines):
            index += 1
            signature += " " + lines[index].strip()
        out.append((index + 1, match.group(2), signature.strip()))
        index += 1
    return out


def context_handle_failures(text: str) -> list[str]:
    """Context.mare and Context.player are stable handles, never raw body nodes."""
    out: list[str] = []
    if not re.search(r"^\s*var mare\s*:\s*Body\b", text, re.MULTILINE):
        out.append("Context.mare must be a Body handle")
    if not re.search(r"^\s*var player\s*:\s*PlayerBody\b", text, re.MULTILINE):
        out.append("Context.player must be a PlayerBody")
    if not re.search(r"^\s*var body_session\s*:\s*BodySession\b", text, re.MULTILINE):
        out.append("Context.body_session must be a BodySession")
    for field in ("mare", "player"):
        if re.search(r"^\s*var %s\s*:\s*(?:Node3D|Node)\b" % field, text, re.MULTILINE):
            out.append("Context.%s must not be a raw body node" % field)
    return out


def handle_writer_failures(path: str, text: str) -> list[str]:
    """Only the body package writes the handle; only the act node constructs it."""
    out: list[str] = []
    code = mask_comments(text)
    for name in ("_bind", "_set_form", "_clear"):
        if path not in (BODY_HANDLE, BODY_PLAYER) \
                and re.search(r"^func %s\(" % name, code, re.MULTILINE):
            out.append("%s defines %s(); only the body package retargets the handle" % (
                path, name))
    if path not in (BODY_HANDLE, BODY_PLAYER, BODY_ACTIONS, BODY_SESSION) \
            and not path.startswith("tests/"):
        for name in ("_bind", "_set_form", "_clear", "_bind_player"):
            for at in _mentions(".%s(" % name, code):
                out.append("%s:%d calls .%s(); only the body package retargets the handle" % (
                    path, line_of(code, at), name))
    if path != "act/node.gd" and not path.startswith("tests/"):
        for name in ("Body", "PlayerBody"):
            for at in _mentions("%s.new(" % name, code):
                out.append("%s:%d constructs %s.new(); only act/node.gd constructs the handle"
                           % (path, line_of(code, at), name))
    return out


def _own_file(receiver: str) -> str:
    return {
        "ctx.pose": "act/pose/session.gd",
        "ctx.camera": "act/camera/camera.gd",
        "ctx.hands": "act/hands/hands.gd",
        "ctx.anatomy_stage": "act/anatomy_stage.gd",
        "ctx.hold": "act/hold.gd",
        "ctx.stool": "act/stool.gd",
        "ctx.integrations": "act/integrations.gd",
        "ctx.placement": "act/pose/placement.gd",
    }.get(receiver, "")


def lifecycle_call_failures(path: str, text: str) -> list[str]:
    """Only BodyActions and a part's own file run a body-bound lifecycle call."""
    out: list[str] = []
    code = mask_comments(text).replace("_ctx().", "ctx.")
    offsets = function_offsets(code)
    for receiver, verbs in BODY_RECEIVER_VERBS.items():
        pattern = re.compile(r"\b%s\.(%s)\s*\(" % (
            re.escape(receiver), "|".join(re.escape(verb) for verb in verbs)))
        for match in pattern.finditer(code):
            verb = match.group(1)
            if path in (BODY_ACTIONS, _own_file(receiver)) or path.startswith("tests/"):
                continue
            if receiver == "ctx.hold" and verb in HOLD_SCENE_LEASE:
                continue
            if path == "act/states/finish.gd" and verb in ("release_pose", "restore_bones") \
                    and enclosing_function(offsets, match.start()) == "flush":
                continue
            out.append("%s:%d calls %s.%s(); only act/body/actions.gd may drive a body part" % (
                path, line_of(code, match.start()), receiver, verb))
    for match in re.finditer(
            r"\bctx\.(?:mare|player)\.anatomy\(\)\.(\w+)\s*\(", code):
        if match.group(1) not in BODY_ANATOMY_CALLS:
            out.append("%s:%d calls a chained anatomy verb; bind the handle first" % (
                path, line_of(code, match.start())))
    return out


def swap_seam_failures(path: str, text: str) -> list[str]:
    """One body retarget path: no legacy swap class, no duplicate lifecycle definition."""
    out: list[str] = []
    code = mask_comments(text)
    for name in ("Swap", "Hooks"):
        if name == "Hooks" and path == "act/handover/types.gd":
            continue
        if re.search(r"^class %s\b" % name, code, re.MULTILINE):
            out.append("%s declares class %s; one body retarget path" % (path, name))
    for name in BODY_REMOVED_NAMES:
        if re.search(r"^func %s\(" % name, code, re.MULTILINE):
            out.append("%s defines %s(); one body retarget path" % (path, name))
    for match in re.finditer(r"^func resume_body\(([^)]*)\)", code, re.MULTILINE):
        params = match.group(1)
        if "Context" not in params:
            out.append("%s:%d defines a body-shaped resume_body(); the state hook takes a Context"
                       % (path, line_of(code, match.start())))
    if path.startswith(BODY_ROOT):
        for name in BODY_IMPL_NAMES:
            if path in (BODY_OPS, BODY_ACTIONS):
                continue
            if re.search(r"^func %s\(" % name, code, re.MULTILINE):
                out.append("%s defines %s(); only act/body/ops.gd and actions.gd own it" % (
                    path, name))
    for name in BODY_LIFECYCLE_NAMES:
        if path == BODY_SESSION:
            continue
        if re.search(r"^func %s\(" % name, code, re.MULTILINE):
            out.append("%s defines %s(); only act/body/session.gd owns the lifecycle" % (
                path, name))
    return out


def resume_definition_failures(path: str, text: str) -> list[str]:
    """Outside the body package `resume` exists once, in the handover policy."""
    if path.startswith(BODY_ROOT) or path.startswith("tests/") or path.startswith("tools/"):
        return []
    if not re.search(r"^func resume\(", mask_comments(text), re.MULTILINE):
        return []
    if path == "act/handover.gd":
        return []
    return ["%s defines resume(); act/handover.gd is the one Act resume" % path]


def world_aliases(path: str, text: str) -> set[str]:
    aliases = {"World", "WORLD"}
    for alias, target in _alias_targets(path, text).items():
        if target == "world/api.gd":
            aliases.add(alias)
    return aliases


def raw_world_failures(path: str, text: str, aliases: set[str] | None = None) -> list[str]:
    """No raw World body accessor outside the body package; the node construction is the one
    exact exception."""
    if path.startswith(BODY_ROOT) or _in_component(path) or path.startswith("tests/"):
        return []
    code = mask_comments(text)
    names = world_aliases(path, text) if aliases is None else aliases
    if path == "act/node.gd":
        code = code.replace(NODE_CONSTRUCTION, "", 1)
    out: list[str] = []
    for alias in sorted(names):
        for accessor in BODY_RAW_WORLD_NAMES:
            needle = "%s.%s(" % (alias, accessor)
            for at in _mentions(needle, code):
                out.append("%s:%d uses %s; the body handle owns the world views" % (
                    path, line_of(code, at), needle))
    return out


def tick_order_failures(path: str, text: str) -> list[str]:
    """act/node.gd runs its fixed step in one order, so a later edit cannot move a step silently."""
    if path != "act/node.gd":
        return []
    body = function_body(mask_comments(text), "_physics_process")
    if not body:
        return ["act/node.gd has no _physics_process; the fixed step order is unowned"]
    cursor = 0
    for needle, label in TICK_ORDER:
        at = body.find(needle, cursor)
        if at < 0:
            return ["act/node.gd:_physics_process is missing %s or runs it out of order" % label]
        cursor = at + len(needle)
    return []



def array_const(text: str, name: str) -> list[str] | None:
    match = re.search(r"^const %s\s*:\s*Array\[String\]\s*=\s*\[(.*?)\]" % re.escape(name),
                      text, re.MULTILINE | re.DOTALL)
    if not match:
        return None
    return re.findall(r'"([^"]+)"', match.group(1))


def manifest_failures(path: str, text: str, name: str, expected: tuple[str, ...],
                      exists) -> list[str]:
    """A body manifest names exactly the gate's units and every unit exists."""
    out: list[str] = []
    found = array_const(text, name)
    if found is None:
        return ["%s has no const %s" % (path, name)]
    found_set = set(found)
    expected_set = set(expected)
    for unit in sorted(expected_set - found_set):
        out.append("%s is not in the %s registry" % (unit, name))
    for unit in sorted(found_set - expected_set):
        out.append("%s registry has an unowned unit: %s" % (name, unit))
    for unit in found:
        if not exists(unit):
            out.append("%s registry names a missing file: %s" % (name, unit))
    return out


def body_construction_failures(path: str, text: str) -> list[str]:
    """The act node is the one constructor of the session and its actions."""
    if path == "act/node.gd" or path.startswith("tests/") or path.startswith("tools/"):
        return []
    out: list[str] = []
    targets = _alias_targets(path, text)
    reported: set[str] = set()
    for alias, target in targets.items():
        if target not in (BODY_SESSION, BODY_ACTIONS):
            continue
        if re.search(r"\b%s\.new\s*\(" % re.escape(alias), text):
            reported.add(target)
            out.append("%s constructs %s; only act/node.gd constructs the session" % (
                path, target))
    for name, target in (("BodySession", BODY_SESSION), ("BODY_SESSION", BODY_SESSION),
                         ("BodyActions", BODY_ACTIONS), ("BODY_ACTIONS", BODY_ACTIONS)):
        if target in reported:
            continue
        if re.search(r"\b%s\.new\s*\(" % name, text):
            out.append("%s constructs %s; only act/node.gd constructs the session" % (
                path, target))
    return out


def engine_callback_failures(path: str, text: str) -> list[str]:
    """No body-package module owns an engine frame; the wing node's own switch is the exception."""
    from .act import ENGINE_FRAME_ALLOWED, PART_CALLBACKS, PART_PROCESS_CALLS
    if path in ENGINE_FRAME_ALLOWED:
        return []
    out = [
        "%s uses the engine callback %s; the body session is not a frame owner" % (
            path, token.removesuffix("(").strip())
        for token in PART_CALLBACKS
        if token in text
    ]
    out.extend(
        "%s switches an engine frame (%s); the body session is not a frame owner" % (
            path, token)
        for token in PART_PROCESS_CALLS
        if token in text
    )
    return out


def surface_failures(name: str, text: str) -> list[str]:
    """Every public body function carries a return type and typed parameters."""
    return [
        "public body surface has a weak signature: %s.%s" % (name, function)
        for _line, function, signature in _public_functions(text)
        if weak_signature(signature)
    ]


def preload_alias_failures(path: str, text: str) -> list[str]:
    """Every preload const in the body package is PascalCase; the static handles are fixed."""
    out: list[str] = []
    for match in DECLARATION.finditer(mask_comments(text)):
        name = match.group(1)
        if name in FIXED_PRELOAD_ALIASES:
            continue
        if not re.fullmatch(r"[A-Z][A-Za-z0-9]*", name):
            out.append("%s:%d body imports are PascalCase: %s" % (
                path, line_of(text, match.start()), name))
    return out


MOD_PATH = MOD_PREFIX.removeprefix("res://").rstrip("/")


def import_target(path: str, literal: str) -> str:
    """A preload literal resolved as a res:// path, so a `..` escape out of the mod is visible."""
    if literal.startswith(("res://", "user://")):
        return literal
    joined = posixpath.normpath(posixpath.join(posixpath.dirname(path), literal))
    rooted = posixpath.normpath(posixpath.join("res:/" + MOD_PATH, joined))
    return "res://" + rooted[len("res:/"):] if rooted.startswith("res:/") else rooted


def relative_preload_failures(path: str, text: str,
                              normalized: tuple[str, ...] = BODY_NORMALIZED) -> list[str]:
    """A normalized body module preloads mod scripts relative to itself and a base-game resource by
    its full path, never by a `..` escape out of the mod."""
    if path not in normalized:
        return []
    out: list[str] = []
    code = mask_comments(text)
    for match in PRELOAD_LITERAL.finditer(code):
        literal = match.group(1)
        if not literal.endswith(".gd"):
            continue
        target = import_target(path, literal)
        if is_game_import(target):
            if not literal.startswith(("res://world/", "res://player/")):
                out.append("%s:%d game resources use their full path: %s" % (
                    path, line_of(code, match.start()), literal))
            continue
        if not literal.startswith("res://"):
            continue
        line_start = code.rfind("\n", 0, match.start()) + 1
        line_end = code.find("\n", match.start())
        if line_end < 0:
            line_end = len(code)
        line = code[line_start:line_end]
        if BODY_ALLOWED_C in line or BODY_ALLOWED_L in line:
            continue
        out.append("%s:%d touched body modules use relative preloads: %s" % (
            path, line_of(code, match.start()), literal))
    return out


def forbidden_act_failures(path: str, text: str) -> list[str]:
    """The body package cannot read Act story state or own the one lock release."""
    if not path.startswith(BODY_ROOT):
        return []
    code = mask_comments(text)
    out: list[str] = []
    for token in BODY_FORBIDDEN_ACT:
        for at in _mentions(token, code):
            if path == BODY_ACTIONS and token == "ctx.consent":
                tail = code[at + len(token):]
                if tail.startswith(".set_live("):
                    continue
                if re.match(r"\s*(?:!=|==)\s*null\b", tail):
                    continue
            if token == "_act_lock.release(":
                out.append("%s:%d calls _act_lock.release(); the Act owns the one lock release"
                           % (path, line_of(code, at)))
            else:
                out.append("%s:%d reads %s; the body package has no story state"
                           % (path, line_of(code, at), token))
    return out


def presentation_field_failures(path: str, text: str) -> list[str]:
    """The presentation parts are reached through the body session, never a context field."""
    if path.startswith(BODY_ROOT) or path.startswith("tests/"):
        return []
    out: list[str] = []
    for match in PRESENTATION_FIELDS.finditer(mask_comments(text)):
        if match.group(0).startswith("_ctx()"):
            out.append("%s:%d reads %s; resolve _ctx() in the presentation field gate" % (
                path, line_of(text, match.start()), match.group(0)))
        else:
            out.append("%s:%d reads %s; the body presentation is owned by the body session" % (
                path, line_of(text, match.start()), match.group(0)))
    return out


def debug_manifest_failures(text: str,
                            manifest: tuple[str, ...] = BODY_DEBUG_VERBS) -> list[str]:
    """The session's public debug surface is exactly the manifest, under the debug_ prefix."""
    out: list[str] = []
    names = {name for _line, name, _signature in _public_functions(text)}
    found = {name for name in names if name.startswith(BODY_DEBUG_PREFIX)}
    expected = set(manifest)
    stripped = {name.removeprefix(BODY_DEBUG_PREFIX) for name in expected}
    for name in sorted(found - expected):
        out.append("debug-only body surface must be debug_*: unexpected %s" % name)
    for name in sorted(expected - found):
        out.append("BODY_DEBUG_VERBS names a missing session member: %s" % name)
    for name in sorted(names & stripped):
        out.append("debug-only body surface must be debug_*: %s" % name)
    return out


def production_debug_failures(path: str, text: str,
                              manifest: tuple[str, ...] = BODY_DEBUG_VERBS) -> list[str]:
    """A production file calls the session's debug verbs only under the debug_ prefix."""
    if path.startswith(BODY_ROOT) or path.startswith("tests/") or path == "debug/executor.gd":
        return []
    stripped = {name.removeprefix(BODY_DEBUG_PREFIX) for name in manifest}
    out: list[str] = []
    code = mask_comments(text)
    for match in re.finditer(r"(?:\bctx|_ctx\(\))\.body_session\.(\w+)\s*\(", code):
        verb = match.group(1)
        if verb.startswith(BODY_DEBUG_PREFIX) or verb in stripped:
            out.append("%s:%d calls body_session.%s(); debug-only body surface must be debug_*"
                       % (path, line_of(code, match.start()), verb))
    return out


def physical_construction_failures(path: str, text: str) -> list[str]:
    """Only the Body handle creates its one physical sub-view."""
    if path == BODY_HANDLE or path.startswith("tests/") or path.startswith("tools/"):
        return []
    out: list[str] = []
    for alias, target in _alias_targets(path, text).items():
        if target == BODY_PHYSICAL and re.search(
                r"\b%s\.new\s*\(" % re.escape(alias), text):
            out.append("%s constructs its own physical view; Body.physical() owns the one instance"
                       % path)
    if re.search(r"\bBodyPhysical\.new\s*\(", text):
        out.append("%s constructs its own physical view; Body.physical() owns the one instance"
                   % path)
    return out


def physical_reader_failures(path: str, text: str) -> list[str]:
    """Only the physical consumers read Body.physical()."""
    if path.startswith(BODY_ROOT) or _in_component(path) \
            or path.startswith("tests/") or path.startswith("tools/"):
        return []
    if any(path == allowed or path.startswith(allowed) for allowed in BODY_PHYSICAL_READERS):
        return []
    if re.search(r"\.physical\s*\(", mask_comments(text)):
        return ["%s reads Body.physical(); only the physical consumers read BodyPhysical" % path]
    return []


def physical_method_failures(path: str, text: str) -> list[str]:
    """Body has no direct physical part accessors."""
    if path != BODY_HANDLE:
        return []
    code = mask_comments(text)
    return [
        "%s defines %s(); physical parts live on BodyPhysical" % (path, name)
        for name in BODY_PHYSICAL_METHODS
        if re.search(r"^func %s\(" % name, code, re.MULTILINE)
    ]


def physical_instance_failures(text: str) -> list[str]:
    """The handle creates exactly one physical sub-view in _init and returns it unchanged."""
    code = mask_comments(text)
    out: list[str] = []
    if code.count("BodyPhysical.new(self)") != 1:
        out.append("Body must create exactly one BodyPhysical in _init")
    if not re.search(r"^func physical\(\)\s*->\s*BodyPhysical:", code, re.MULTILINE):
        out.append("Body.physical() must return the one BodyPhysical")
    return out


def _walk_act() -> list[tuple[str, str]]:
    return [
        (rel(path), read_text(str(path)))
        for path in sorted((ROOT / ACT_ROOT).rglob("*.gd"))
    ]


def check_act_body(failure: Failure) -> None:
    """The body package's hard rules: handles, session, manifests, imports and physical view."""
    context_path = ROOT / "act" / "types.gd"
    context_text = read_text(str(context_path)) if context_path.is_file() else ""
    if not context_text:
        failure.add("missing act/types.gd: it carries the Context handles")
    else:
        failure.extend(context_handle_failures(context_text))

    for path in sorted((ROOT / ACT_ROOT).rglob("*.gd")):
        name = rel(path)
        text = read_text(str(path))
        failure.extend(handle_writer_failures(name, text))
        failure.extend(lifecycle_call_failures(name, text))
        failure.extend(swap_seam_failures(name, text))
        failure.extend(resume_definition_failures(name, text))
        failure.extend(raw_world_failures(name, text))
        failure.extend(forbidden_act_failures(name, text))
        failure.extend(presentation_field_failures(name, text))
        failure.extend(production_debug_failures(name, text))
        failure.extend(tick_order_failures(name, text))
        if name.startswith(BODY_ROOT):
            failure.extend(engine_callback_failures(name, text))

    # The component files carry the handle and its physical view; the body rules follow them out
    # of the act tree so a move cannot drop the one-writer and one-retarget checks.
    for cid in component_ids():
        for path in sorted((ROOT / cid).rglob("*.gd")):
            name = rel(path)
            text = read_text(str(path))
            failure.extend(handle_writer_failures(name, text))
            failure.extend(swap_seam_failures(name, text))

    actions_path = ROOT / BODY_ACTIONS
    session_path = ROOT / BODY_SESSION
    pose_path = ROOT / POSE_SESSION
    actions_text = read_text(str(actions_path)) if actions_path.is_file() else ""
    session_text = read_text(str(session_path)) if session_path.is_file() else ""
    pose_text = read_text(str(pose_path)) if pose_path.is_file() else ""
    if not actions_text:
        failure.add("missing act/body/actions.gd: it is the one ordered body implementation")
    else:
        failure.extend(manifest_failures(
            BODY_ACTIONS, actions_text, "BODY_PARTS", BODY_BOUND_UNITS,
            lambda unit: (ROOT / unit).is_file()))
    if not session_text:
        failure.add("missing act/body/session.gd: it is the act's one body surface")
    else:
        failure.extend(debug_manifest_failures(session_text))
    if not pose_text:
        failure.add("missing act/pose/session.gd: it is the pose facade")
    else:
        failure.extend(manifest_failures(
            POSE_SESSION, pose_text, "PLAYER_PARTS", PLAYER_BOUND_UNITS,
            lambda unit: (ROOT / unit).is_file()))

    for name in BODY_SURFACE:
        path = ROOT / name
        if not path.is_file():
            failure.add("missing body surface file: %s" % name)
            continue
        text = read_text(str(path))
        failure.extend(surface_failures(name, text))

    # The alias and relative-preload rules cover every normalized body module, not only the
    # surface files, so a moved module cannot keep a res:// import.
    for name in BODY_NORMALIZED:
        path = ROOT / name
        if not path.is_file():
            if name not in BODY_SURFACE:
                failure.add("missing body module: %s" % name)
            continue
        text = read_text(str(path))
        failure.extend(preload_alias_failures(name, text))
        failure.extend(relative_preload_failures(name, text))

    handle_path = ROOT / BODY_HANDLE
    if handle_path.is_file():
        handle_text = read_text(str(handle_path))
        failure.extend(physical_method_failures(BODY_HANDLE, handle_text))
        failure.extend(physical_instance_failures(handle_text))

    # The session is constructed once and the physical sub-view is the handle's alone.
    for path in all_sources():
        name = rel(path)
        if name.startswith(("tests/", "tools/")):
            continue
        text = read_text(str(path))
        failure.extend(body_construction_failures(name, text))
        failure.extend(physical_construction_failures(name, text))
        failure.extend(physical_reader_failures(name, text))

    # R4's resume count is a whole-shipped-tree rule over act files.
    resume_sites = [
        name for name, text in _walk_act()
        if not name.startswith(BODY_ROOT)
        and re.search(r"^func resume\(", mask_comments(text), re.MULTILINE)
    ]
    if resume_sites != ["act/handover.gd"]:
        failure.add("act resume definitions are %s; act/handover.gd is the one Act resume"
                    % ", ".join(resume_sites))
    body_change_api = ROOT / "body_change" / "api.gd"
    if body_change_api.is_file() and ".resume(" in read_text(str(body_change_api)):
        failure.add("body_change/api.gd must not resume an act")

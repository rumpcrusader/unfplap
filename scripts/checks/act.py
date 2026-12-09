"""The act's structural invariants: one state, one transition, the start gate and the one teardown.

Each rule is a pure function over a file's text so ``fixtures.py`` can drive both directions; the
``check_*`` wrapper only feeds the real tree into them.
"""
from __future__ import annotations

import re

from .context import ACT_ROOT, ROOT, read_text, shipped_sources
from .failure import Failure, rel
from .text import (
    enclosing_function,
    function_body,
    function_offsets,
    line_of,
)

ACT_NODE = "act/node.gd"
POSE_ROOT = "act/pose/"
POSE_FACADE = "act/pose/session.gd"
# The pose session's whole surface. The Act requests a pose and reads when it settles; the phase
# enum never leaves `act/pose/`.
POSE_SURFACE = ("request", "exit", "update", "present", "steady", "idle", "view")
POSE_PHASE_TOKENS = (
    "PT.Phase",
    "Phase.NONE",
    "Phase.ENTERING",
    "Phase.STEADY",
    "Phase.TRANSITIONING",
    "Phase.EXITING",
)
# A part is driven by its owner through explicit calls; only the Act node owns engine frames.
PART_CALLBACKS = (
    "func _process(",
    "func _physics_process(",
    "func _input(",
    "func _unhandled_input(",
)
PART_PROCESS_CALLS = ("set_process(", "set_physics_process(")
# Parts normally expose explicit calls. These exact paths switch an engine frame on a game-owned
# node (the kisser, Anon's avatar, the wing node, the tuck helper), where the switch is the act's
# way to take and give back that node's own update; they are not a second act frame.
ENGINE_FRAME_ALLOWED = {
    "act/hold.gd": "pauses the game kisser's own process",
    "act/pose/missionary_anon.gd": "parks Anon's avatar process while the authored body drives it",
    "act/aftercare/tail_tuck.gd": "the tuck helper owns its short engine-driven fold",
    "act/body/wings.gd": "the body wing view parks the game wing node during the afterglow fold",
}
# The one teardown order: grade and commit, start the pose exit, release the parts, set done. The
# grade lives in the helper so the flush route shares it; the helper commits after it grades.
FINISH_ENTER_ORDER = ("_grade_and_commit(ctx)", "ctx.pose.exit(")
FINISH_GRADE_ORDER = ("grade(", "commit_summary(")
FINISH_DONE = "ctx.done = true"
# The only functions that may assign `_state`: the first state and the one transition.
STATE_WRITERS = ("_transition", "_ready", "_init")
STATE_ASSIGN = re.compile(r"^\s*_state\s*=(?!=)", re.MULTILINE)
START_GATE = "can_start("
START_ABORT = "FinishReason.ABORTED"


def state_failures(text: str) -> list[str]:
    """One Act state, one update per physics step, one transition, and a render-time present."""
    out: list[str] = []
    if len(re.findall(r"^var _state:\s*\w[\w.]*", text, re.MULTILINE)) != 1:
        out.append("act/node.gd must declare exactly one typed `_state` field")
    physics = function_body(text, "_physics_process")
    if physics.count("_state.update(") != 1:
        out.append("act/node.gd:_physics_process() must update the state exactly once")
    if physics.count("_transition(") != 1:
        out.append("act/node.gd:_physics_process() must make exactly one transition per step")
    transition = function_body(text, "_transition")
    if "_state = next" not in transition:
        out.append("act/node.gd:_transition() must be the one state assignment")
    offsets = function_offsets(text)
    for match in STATE_ASSIGN.finditer(text):
        owner = enclosing_function(offsets, match.start())
        if owner not in STATE_WRITERS:
            out.append(
                "act/node.gd:%d assigns `_state` in %s(); _transition() is the one writer" % (
                    line_of(text, match.start()), owner))
    present = function_body(text, "_process")
    if "_state.present(" not in present:
        out.append("act/node.gd:_process() must call the state's present")
    if "process_priority" not in text:
        out.append("act/node.gd must set process_priority after the game's own writers")
    return out


def start_gate_failures(text: str) -> list[str]:
    """Start runs the last checks; the failed check returns Finish(ABORTED) before anything runs."""
    out: list[str] = []
    enter = function_body(text, "enter")
    if START_GATE not in enter:
        out.append("act/states/start.gd:enter() must run the last checks")
    update = function_body(text, "update")
    if START_ABORT not in update:
        out.append("act/states/start.gd:update() must enter Finish(ABORTED) when a check fails")
    return out


def finish_order_failures(text: str) -> list[str]:
    """Finish grades, commits, starts the pose exit, releases the parts and only then sets done."""
    out: list[str] = []
    enter = function_body(text, "enter")
    cursor = 0
    for step in FINISH_ENTER_ORDER:
        at = enter.find(step, cursor)
        if at < 0:
            out.append("act/states/finish.gd:enter() must keep %s at its position" % step)
            break
        cursor = at + len(step)
    grade = function_body(text, "_grade_and_commit")
    if "ABORTED" not in grade:
        out.append("act/states/finish.gd:_grade_and_commit() must skip history for an aborted act")
    grade_at = grade.find(FINISH_GRADE_ORDER[0])
    commit_at = grade.find(FINISH_GRADE_ORDER[1])
    if grade_at < 0 or commit_at < 0 or commit_at < grade_at:
        out.append("act/states/finish.gd:_grade_and_commit() must grade before it commits")
    update = function_body(text, "update")
    if "ctx.pose.idle(" not in update:
        out.append("act/states/finish.gd:update() must wait for the pose to reach idle")
    bodies = (update, function_body(text, "flush"))
    if not any(FINISH_DONE in body for body in bodies):
        out.append("act/states/finish.gd must set ctx.done once the act is finished")
        return out
    for body in bodies:
        done_at = body.find(FINISH_DONE)
        if done_at < 0:
            continue
        release_at = body.find("_release(")
        if release_at < 0 or release_at > done_at:
            out.append("act/states/finish.gd must release the parts before done")
            break
    return out


def lock_release_failures(node_text: str, finish_text: str) -> list[str]:
    """`_exit_tree` is the one lock release and Finish never releases it."""
    out: list[str] = []
    exit_tree = function_body(node_text, "_exit_tree")
    if "_act_lock.release(self)" not in exit_tree:
        out.append("act/node.gd:_exit_tree() must release the act lock")
    if re.search(r"_act_lock\.release\(", finish_text):
        out.append("act/states/finish.gd must not release the act lock; _exit_tree owns it")
    return out


def pose_facade_failures(text: str) -> list[str]:
    """The pose session is the Act's only surface: request, exit, update, present, steady, idle,
    view."""
    return [
        "act/pose/session.gd is missing %s()" % name
        for name in POSE_SURFACE
        if not re.search(r"^func %s\(" % re.escape(name), text, re.MULTILINE)
    ]


def phase_leak_failures(path: str, text: str) -> list[str]:
    """The pose phase is `act/pose/`'s own; the Act never sees it."""
    if path.startswith(POSE_ROOT):
        return []
    return [
        "%s names the pose phase (%s); only act/pose/ reads it" % (path, token)
        for token in POSE_PHASE_TOKENS
        if token in text
    ]


def part_callback_failures(path: str, text: str) -> list[str]:
    """No engine frame or engine frame switch inside an act part; parts expose explicit calls."""
    if path == ACT_NODE or path in ENGINE_FRAME_ALLOWED:
        return []
    out = [
        "%s uses the engine callback %s; a part exposes explicit update()/present() calls" % (
            path, token.removesuffix("(").strip())
        for token in PART_CALLBACKS
        if token in text
    ]
    out.extend(
        "%s switches an engine frame (%s); a part exposes explicit calls" % (path, token)
        for token in PART_PROCESS_CALLS
        if token in text
    )
    return out


def check_act(failure: Failure) -> None:
    node_path = ROOT / ACT_NODE
    node_text = read_text(str(node_path)) if node_path.is_file() else ""
    if not node_text:
        failure.add("missing act/node.gd: it owns the one state and the one lock release")
    start_path = ROOT / "act" / "states" / "start.gd"
    start_text = read_text(str(start_path)) if start_path.is_file() else ""
    if not start_text:
        failure.add("missing act/states/start.gd: it owns the last checks")
    finish_path = ROOT / "act" / "states" / "finish.gd"
    finish_text = read_text(str(finish_path)) if finish_path.is_file() else ""
    if not finish_text:
        failure.add("missing act/states/finish.gd: it owns the one teardown")
    pose_path = ROOT / POSE_FACADE
    pose_text = read_text(str(pose_path)) if pose_path.is_file() else ""
    if not pose_text:
        failure.add("missing act/pose/session.gd: it is the pose facade")

    failure.extend(state_failures(node_text))
    failure.extend(start_gate_failures(start_text))
    failure.extend(finish_order_failures(finish_text))
    failure.extend(lock_release_failures(node_text, finish_text))
    failure.extend(pose_facade_failures(pose_text))

    # The pose phase stays in its directory; an act part has no engine frame of its own.
    for path in sorted((ROOT / ACT_ROOT).rglob("*.gd")):
        name = rel(path)
        text = read_text(str(path))
        failure.extend(phase_leak_failures(name, text))
        failure.extend(part_callback_failures(name, text))

    # The one teardown's writes have one owner each: only Finish commits history and sets done.
    for path in shipped_sources():
        name = rel(path)
        text = read_text(str(path))
        if name != "act/states/finish.gd":
            for needle in ("ctx.history.commit_summary(", "ctx.done = true"):
                if needle in text:
                    failure.add("%s writes %s; Finish is the one teardown" % (name, needle))
        if name != ACT_NODE and re.search(r"^\s*_act_lock\.release\(", text, re.MULTILINE):
            failure.add("%s releases the act lock; act/node.gd:_exit_tree() is the one release"
                        % name)

    # The body package's own rules; imported here so the rules module does not cycle back.
    from .act_body import check_act_body

    check_act_body(failure)

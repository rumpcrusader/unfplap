"""The Body transition, the provider policy and the one form apply path."""
from __future__ import annotations

import re

from .context import ROOT, read_text, shipped_sources
from .failure import Failure, rel
from .text import function_body

# The Body transition verbs. The service is the only shipped caller: a provider reports, the
# service drives the one transition, and every consumer reads the handle.
BODY_TRANSITION = ("begin_transform", "commit_transform", "abort_transform")


def check_body(failure: Failure) -> None:
    body_path = ROOT / "body" / "body.gd"
    body = read_text(str(body_path))
    service = read_text(str(ROOT / "body_change" / "api.gd"))
    node = read_text(str(ROOT / "act" / "node.gd"))
    shape_talk = read_text(str(ROOT / "act" / "shape_talk.gd"))

    # One form apply path, in the component. The service may ask for a transition; it may not
    # keep a second form store or dispatch body-bound bindings.
    for needle in ("func apply_form(", "func _apply_form_now(", "func begin_transform(",
                   "func commit_transform(", "func abort_transform("):
        if body.count(needle) != 1:
            failure.add("body/body.gd must define one %s" % needle)
    for needle in ("_forms", "_revisions", "_bound", "_bindings", "register_binding",
                   "bind_body(", "refresh_body(", "unbind_body(", "form_for("):
        if needle in service:
            failure.add("body_change/api.gd must not own the form store or bindings (%s)" %
                        needle)

    # Only the service drives a transition. A second writer would bypass the component's events.
    for name in BODY_TRANSITION:
        callers = [rel(path) for path in shipped_sources()
                   if (".%s(" % name) in read_text(str(path))]
        if callers != ["body_change/api.gd"]:
            failure.add(".%s( must only be called by body_change/api.gd (found %s)" % (
                name, ", ".join(callers) or "none"))

    # The shape offer/reveal policy belongs to the act's shape conversation; the service only
    # supplies the policy.
    for needle in (".should_offer(", ".offer_prompt()"):
        if needle not in function_body(shape_talk, "offer_tick"):
            failure.add("act/shape_talk.gd offer_tick() must ask the typed policy for %s" % needle)
    if ".on_reveal(" not in function_body(shape_talk, "_commit_form_reveal"):
        failure.add("_commit_form_reveal() must execute the typed policy's on_reveal()")
    if ".on_offer_accepted(" not in function_body(shape_talk, "_apply_offer_accepted"):
        failure.add("_apply_offer_accepted() must execute the typed policy's on_offer_accepted()")

    # The body step is the act's, not the service's.
    if "_take_body_change" not in node:
        failure.add("act/node.gd must run the body step through _take_body_change()")
    if ".resume(" in service:
        failure.add("body_change/api.gd must not resume an act; the act applies its own events")

    # A provider policy value never lives in the act itself.
    for name in ("FORM_OFFER_PROMPT", "FORM_REVEAL_HEAT", "FORM_REVEAL_PEAK_SCORE"):
        if re.search(r"\b%s\b" % name, shape_talk):
            failure.add("the act shape talk must not own the provider policy value %s" % name)

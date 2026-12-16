"""The Body transition's one caller: the service that owns the form change drives it."""
from __future__ import annotations

from .context import read_text, shipped_sources
from .failure import Failure, rel

# The Body transition verbs. The service is the only shipped caller: a provider reports, the
# service drives the one transition, and every consumer reads the handle.
BODY_TRANSITION = ("begin_transform", "commit_transform", "abort_transform")


def check_body(failure: Failure) -> None:
    # Only the service drives a transition. A second writer would bypass the component's events.
    for name in BODY_TRANSITION:
        callers = [rel(path) for path in shipped_sources()
                   if (".%s(" % name) in read_text(str(path))]
        if callers != ["body_change/api.gd"]:
            failure.add(".%s( must only be called by body_change/api.gd (found %s)" % (
                name, ", ".join(callers) or "none"))

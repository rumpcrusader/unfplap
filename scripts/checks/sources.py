"""The source-tree invariants that are not an act, body, release or entry rule."""
from __future__ import annotations

import re

from .body import check_body
from .context import ROOT, read_text, shipped_sources
from .failure import Failure, rel
from .release import check_release

# The base mechanism never names the installed provider's characters or its mesh marker. The
# provider and its policy are the only source files that may; the base roster catalog names a
# base-game mare and is game data, not integration vocabulary.
CHANGELINGS_VOCAB = re.compile(
    r"chrysalis|shoeshine|queen_chrysalis|chrysalis_own", re.IGNORECASE)
CHANGELINGS_SOURCE = "integrations/changelings"


def check_sources(failure: Failure) -> None:
    check_body(failure)

    # The base mechanism never names the installed provider's characters or its mesh marker.
    for path in shipped_sources():
        name = rel(path)
        if name.startswith(CHANGELINGS_SOURCE):
            continue
        match = CHANGELINGS_VOCAB.search(read_text(str(path)))
        if match:
            failure.add("%s names changelings vocabulary outside its provider: %s" % (
                name, match.group(0)))

    check_release(failure)

    # One config instance, one internal catalogue and no root composition shim.
    settings = read_text(str(ROOT / "config" / "api.gd"))
    if "static var CFG := new()" not in settings:
        failure.add("config/api.gd must expose the one Config instance")

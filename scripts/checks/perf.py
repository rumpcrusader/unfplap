"""Every shipped per-frame callback opens a profiler chunk."""
from __future__ import annotations

import re

from .context import read_text, shipped_sources
from .failure import Failure, rel

CALLBACK = re.compile(r"^func\s+(_process|_physics_process)\s*\(", re.MULTILINE)
NEXT_FUNC = re.compile(r"^func\s+", re.MULTILINE)
BEGIN = re.compile(r'PERF\.begin\(\s*"([^"]+)"\s*\)')
END = re.compile(r'PERF\.end\(\s*"([^"]+)"\s*\)')
# The entry opens the profiler's frame around its own process, so it has no begin/end pair.
ENTRY = "main.gd"


def perf_coverage_failures(name: str, text: str) -> list[str]:
    """Methods without a matching pair, and pairs that do not close in the same method."""
    if name == ENTRY:
        return []
    # A commented-out pair is not coverage; newlines keep the reported line numbers exact.
    code = "\n".join(line.split("#", 1)[0] for line in text.splitlines())
    out: list[str] = []
    for match in CALLBACK.finditer(code):
        following = NEXT_FUNC.search(code, match.end())
        body = code[match.end():following.start() if following else len(code)]
        begins = BEGIN.findall(body)
        ends = END.findall(body)
        line = code.count("\n", 0, match.start()) + 1
        method = match.group(1)
        if not begins:
            out.append("%s:%d %s opens no perf chunk" % (name, line, method))
            continue
        for key in begins:
            if key not in ends:
                out.append("%s:%d %s opens %s and never closes it" % (
                    name, line, method, key))
        for key in ends:
            if key not in begins:
                out.append("%s:%d %s closes %s without opening it" % (
                    name, line, method, key))
    return out


def check_perf_coverage(failure: Failure) -> None:
    """A shipped process callback that is not in a chunk is invisible to the panel and the report."""
    for path in shipped_sources():
        failure.extend(perf_coverage_failures(rel(path), read_text(str(path))))

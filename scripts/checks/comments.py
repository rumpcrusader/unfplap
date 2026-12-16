"""Comment rules: private names and broken doc pointers.

Blocks are runs of line-leading comments, so a failure is reported once per block. The tree walk
and the read cache come from the shared context; the command line stays in ``scripts/comments.py``.
"""
from __future__ import annotations

import json
import re
from dataclasses import dataclass
from pathlib import Path

from .context import ROOT, read_text, shipped_sources
from .failure import rel

ENGINE_VIRTUALS = frozenset(
    {
        "_ready",
        "_init",
        "_enter_tree",
        "_exit_tree",
        "_process",
        "_physics_process",
        "_input",
        "_unhandled_input",
        "_unhandled_key_input",
        "_shortcut_input",
        "_draw",
        "_notification",
        "_to_string",
    }
)
SKIP_PREFIXES = ("tests/", "tools/")

COMMENT_RE = re.compile(r"^\s*#")
BODY_RE = re.compile(r"^\s*#+ ?")
POINTER_RE = re.compile(r"`(docs/[A-Za-z0-9_./-]+\.md)`")
PRIVATE_SPAN_RE = re.compile(r"`(_[a-z][a-z0-9_]*(?:\(\))?)`")


@dataclass(frozen=True)
class Finding:
    path: str
    line: int
    rule: str
    text: str


@dataclass(frozen=True)
class Block:
    line: int
    first: str
    lines: list[str]


def is_scanned(path: str) -> bool:
    return path.endswith(".gd") and not path.startswith(SKIP_PREFIXES)


def read_source(path: Path) -> str:
    try:
        return read_text(str(path))
    except (OSError, UnicodeDecodeError):
        return ""


def load_docs(root: Path = ROOT) -> dict[str, str]:
    paths = sorted((root / "docs").glob("*.md"))
    paths.append(root / "ARCHITECTURE.md")
    return {
        path.relative_to(root).as_posix(): read_source(path)
        for path in paths
        if path.is_file()
    }


def is_comment(line: str) -> bool:
    return COMMENT_RE.match(line) is not None


def comment_body(line: str) -> str:
    return BODY_RE.sub("", line)


def comment_blocks(text: str) -> list[Block]:
    lines = text.splitlines()
    blocks: list[Block] = []
    index = 0
    while index < len(lines):
        if not is_comment(lines[index]):
            index += 1
            continue
        end = index
        while end < len(lines) and is_comment(lines[end]):
            end += 1
        raw = lines[index:end]
        blocks.append(
            Block(index + 1, raw[0].strip(), [comment_body(line) for line in raw])
        )
        index = end
    return blocks


def private_name_in(block: Block) -> bool:
    for line in block.lines:
        for match in PRIVATE_SPAN_RE.finditer(line):
            name = match.group(1).removesuffix("()")
            if name not in ENGINE_VIRTUALS:
                return True
    return False


def pointer_broken(block: Block, docs: dict[str, str]) -> bool:
    """A `docs/...md` pointer must name a doc that exists. A heading in the same span is prose."""
    text = "\n".join(block.lines)
    pointers = POINTER_RE.findall(text)
    return any(relative not in docs for relative in pointers)


def block_rules(block: Block, docs: dict[str, str]) -> list[str]:
    rules: list[str] = []
    if private_name_in(block):
        rules.append("R4")
    if pointer_broken(block, docs):
        rules.append("R5")
    return rules


def scan_text(text: str, path: str, docs: dict[str, str]) -> list[Finding]:
    return [
        Finding(path, block.line, rule, block.first[:80])
        for block in comment_blocks(text)
        for rule in block_rules(block, docs)
    ]


def scanned_paths() -> list[str]:
    """The shipped scripts the gate reads, from the one shared walk."""
    return sorted(rel(path) for path in shipped_sources() if is_scanned(rel(path)))


def scan_paths(paths: list[str], docs: dict[str, str]) -> list[Finding]:
    findings = [
        finding
        for path in paths
        for finding in scan_text(read_source(ROOT / path), path, docs)
    ]
    findings.sort(key=lambda finding: (finding.path, finding.line, finding.rule))
    return findings


def named_comment(name: str) -> str:
    return f"extends Node\n# mention `{name}` in prose\n"


def pointer_comment(text: str) -> str:
    return f"extends Node\n# {text}\n"


TEST_DOC = """# Face

## Some Heading

The act schedules every pony action through the shared act facts dictionary before the camera tick.
"""


def self_test() -> int:
    docs = {
        "docs/face.md": TEST_DOC,
        "docs/extra.md": "# Extra\n\n## Other Section\n\nUnrelated material.\n",
    }
    cases: list[tuple[str, str, str, set[str]]] = [
        ("R4", "private name fires", named_comment("_private"), {"R4"}),
        ("R4", "engine virtual passes", named_comment("_ready"), set()),
        ("R4", "virtual with call passes", named_comment("_ready()"), set()),
        ("R4", "public name passes", named_comment("public_name"), set()),
        ("R4", "bare underscore passes", named_comment("_"), set()),
        ("R5", "missing doc fires", pointer_comment("see `docs/missing.md` for more"), {"R5"}),
        ("R5", "existing doc passes", pointer_comment("see `docs/face.md` for more"), set()),
        (
            "R5",
            "heading-shaped span is prose",
            pointer_comment("see `docs/face.md` `## No Such Heading`"),
            set(),
        ),
        (
            "R5",
            "one missing doc among several fires",
            pointer_comment("see `docs/face.md` and `docs/missing.md`"),
            {"R5"},
        ),
        (
            "R4",
            "indented CRLF private name fires",
            "extends Node\r\n    # mention `_private` in prose\r\n",
            {"R4"},
        ),
    ]
    failures = 0
    for rule, label, text, expected in cases:
        actual = {finding.rule for finding in scan_text(text, "fixture.gd", docs)}
        if actual == expected:
            print(f"ok   {rule} {label}")
            continue
        failures += 1
        print(f"FAIL {rule} {label}: expected {sorted(expected)} got {sorted(actual)}")
    filter_cases = (
        ("tests/test_x.gd", False),
        ("tools/gen_x.gd", False),
        ("scripts/app.gd", True),
        ("tests_extra/app.gd", True),
        ("scripts/comments.py", False),
    )
    for path, expected in filter_cases:
        if is_scanned(path) == expected:
            print(f"ok   FILTER {path} -> {expected}")
            continue
        failures += 1
        print(f"FAIL FILTER {path}: expected {expected}")
    if failures:
        print(f"SELF_TEST_FAIL {failures}")
        return 1
    print(f"SELF_TEST_PASS {len(cases) + len(filter_cases)}")
    return 0


def audit(paths: int, findings: list[Finding]) -> None:
    counts = {f"R{index}": 0 for index in (4, 5)}
    for finding in findings:
        counts[finding.rule] += 1
    payload = {
        "files": paths,
        "counts": counts,
        "findings": [
            {"path": finding.path, "line": finding.line, "rule": finding.rule}
            for finding in findings
        ],
    }
    print(json.dumps(payload, indent=2))

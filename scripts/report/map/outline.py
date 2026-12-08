"""A small, failure-tolerant GDScript outline parser for the diagram tool.

This is deliberately not Godot's compiler. It reads the declarations a class diagram needs: the
base class, methods, fields, constants, signals, enums and nested classes. It understands the
shape the mod actually uses (tabs, annotations, multiline signatures) and reports a warning for a
line it cannot place instead of failing the file.
"""
from __future__ import annotations

import re

DECL = re.compile(r"^(static\s+)?(func|var|const|signal|enum|class)\b")
IDENT = re.compile(r"[A-Za-z_][A-Za-z0-9_]*")


def indent_of(line: str) -> int:
    """Indentation in levels. Tabs are one level; four spaces are one level."""
    tabs = 0
    spaces = 0
    for char in line:
        if char == "\t":
            tabs += 1
        elif char == " ":
            spaces += 1
        else:
            break
    return tabs + spaces // 4


def strip_comment(line: str) -> str:
    """The line before an unquoted `#`, preserving string literals."""
    quote = ""
    index = 0
    while index < len(line):
        char = line[index]
        if quote:
            if char == "\\":
                index += 2
                continue
            if char == quote:
                quote = ""
        elif char in ("\"", "'"):
            quote = char
        elif char == "#":
            return line[:index]
        index += 1
    return line


def _scan_quotes(text: str):
    """Yield (index, char, in_string) with quote escapes skipped."""
    quote = ""
    index = 0
    while index < len(text):
        char = text[index]
        if quote:
            if char == "\\":
                index += 2
                continue
            if char == quote:
                quote = ""
            yield index, char, True
        elif char in ("\"", "'"):
            quote = char
            yield index, char, True
        else:
            yield index, char, False
        index += 1


def _split_top_level(text: str, separator: str) -> list[str]:
    parts: list[str] = []
    start = 0
    depth = 0
    for index, char, quoted in _scan_quotes(text):
        if quoted:
            continue
        if char in "([{":
            depth += 1
        elif char in ")]}":
            depth = max(0, depth - 1)
        elif char == separator and depth == 0:
            parts.append(text[start:index].strip())
            start = index + 1
    tail = text[start:].strip()
    if tail:
        parts.append(tail)
    return parts


def _matching_close(text: str, open_index: int) -> int:
    """Index of the close bracket matching `text[open_index]`, or -1."""
    pairs = {"(": ")", "[": "]", "{": "}"}
    opening = text[open_index]
    closing = pairs.get(opening)
    if closing is None:
        return -1
    depth = 0
    for index, char, quoted in _scan_quotes(text):
        if quoted:
            continue
        if char == opening:
            depth += 1
        elif char == closing:
            depth -= 1
            if depth == 0:
                return index
    return -1


def _type_before(text: str, start: int) -> tuple[str, int]:
    """Read a type expression starting at `start`; stop at a top-level `=` or `:`."""
    depth = 0
    index = start
    while index < len(text):
        char = text[index]
        if char in "([{":
            depth += 1
        elif char in ")]}":
            depth = max(0, depth - 1)
        elif depth == 0 and char in "=:":
            break
        index += 1
    return text[start:index].strip(), index


def _preview(value: str, limit: int = 44) -> str:
    value = " ".join(value.split())
    if len(value) <= limit:
        return value
    return value[: limit - 1] + "…"


def _join_doc(lines: list[str]) -> str:
    return " ".join(part.strip() for part in lines if part.strip())


class Parser:
    def __init__(self, text: str):
        self.lines = text.splitlines()
        self.count = len(self.lines)
        self.warnings: list[str] = []

    def parse(self) -> dict:
        top = {"extends": "", "base": "", "class_name": "", "members": [], "warnings": self.warnings}
        index = 0
        while index < self.count:
            raw = self.lines[index]
            if raw.strip().startswith("##"):
                break
            code = strip_comment(raw).strip()
            if not code:
                index += 1
                continue
            if code.startswith("@"):
                annotations, rest = self._leading_annotations(code)
                if rest:
                    break
                head = annotations[0].split("(", 1)[0] if annotations else ""
                if head in ("@tool", "@icon", "@abstract", "@warning_ignore"):
                    index += 1
                    continue
                break
            if code.startswith("extends"):
                rest = code[len("extends"):].strip()
                top["extends"] = rest
                top["base"] = self._base_label(rest)
                index += 1
                continue
            if code.startswith("class_name"):
                top["class_name"] = code[len("class_name"):].strip()
                index += 1
                continue
            break
        self._parse_body(index, 0, top["members"])
        return top

    @staticmethod
    def _base_label(base: str) -> str:
        base = base.strip().strip("\"'")
        if not base:
            return ""
        if "/" in base:
            return base.rstrip("/").split("/")[-1].removesuffix(".gd")
        return base

    @staticmethod
    def _leading_annotations(text: str) -> tuple[list[str], str]:
        """Split `@a @b(...) var x` into annotations and the declaration that follows."""
        annotations: list[str] = []
        index = 0
        while index < len(text) and text[index] == "@":
            start = index
            index += 1
            while index < len(text) and (text[index].isalnum() or text[index] == "_"):
                index += 1
            if index < len(text) and text[index] == "(":
                close = _matching_close(text, index)
                if close < 0:
                    return [text[start:].strip()], ""
                index = close + 1
            annotations.append(text[start:index].strip())
            while index < len(text) and text[index].isspace():
                index += 1
        return annotations, text[index:].strip()

    def _gather_annotation(self, index: int) -> tuple[str, int]:
        pieces: list[str] = []
        depth = 0
        cursor = index
        while cursor < self.count:
            code = strip_comment(self.lines[cursor]).strip()
            pieces.append(code)
            for _pos, char, quoted in _scan_quotes(code):
                if quoted:
                    continue
                if char in "([{":
                    depth += 1
                elif char in ")]}":
                    depth = max(0, depth - 1)
            cursor += 1
            if depth == 0:
                break
        return " ".join(pieces), cursor

    def _parse_body(self, index: int, indent: int, out: list[dict]) -> int:
        pending_doc: list[str] = []
        pending_ann: list[str] = []
        cursor = index
        while cursor < self.count:
            raw = self.lines[cursor]
            raw_stripped = raw.strip()
            if raw_stripped.startswith("##"):
                level = indent_of(raw)
                if level < indent:
                    break
                if level > indent:
                    cursor += 1
                    continue
                pending_doc.append(raw_stripped[2:].strip())
                cursor += 1
                continue
            code = strip_comment(raw)
            stripped = code.strip()
            if not stripped:
                pending_doc = []
                pending_ann = []
                cursor += 1
                continue
            level = indent_of(raw)
            if level < indent:
                break
            if level > indent:
                cursor += 1
                continue
            if stripped.startswith("#"):
                pending_doc = []
                pending_ann = []
                cursor += 1
                continue
            if stripped.startswith("@"):
                annotations, rest = self._leading_annotations(stripped)
                if rest and DECL.match(rest):
                    pending_ann.extend(annotations)
                    stripped = rest
                elif rest:
                    self.warnings.append("line %d: annotation with unreadable declaration" % (cursor + 1))
                    cursor += 1
                    continue
                else:
                    if annotations and annotations[-1].count("(") != annotations[-1].count(")"):
                        annotation, cursor = self._gather_annotation(cursor)
                        pending_ann.append(annotation)
                    else:
                        pending_ann.extend(annotations)
                        cursor += 1
                    continue

            doc = _join_doc(pending_doc)
            anns = list(pending_ann)
            match = DECL.match(stripped)
            if match is None:
                cursor += 1
                continue
            static = bool(match.group(1))
            keyword = match.group(2)

            start = cursor
            if keyword == "class":
                member, cursor = self._parse_class(cursor, indent, stripped)
                if member is not None:
                    self._finish(member, start + 1, doc, anns)
                    out.append(member)
                pending_doc = []
                pending_ann = []
                continue
            if keyword == "func":
                member, cursor = self._parse_func(cursor, indent, stripped, static)
                if member is not None:
                    self._finish(member, start + 1, doc, anns)
                    out.append(member)
                pending_doc = []
                pending_ann = []
                continue
            if keyword == "var":
                member = self._parse_var(stripped, static)
                self._finish(member, start + 1, doc, anns)
                out.append(member)
                cursor = self._skip_body(cursor, indent)
                pending_doc = []
                pending_ann = []
                continue
            if keyword == "const":
                member = self._parse_const(stripped)
                self._finish(member, start + 1, doc, anns)
                out.append(member)
                cursor = self._skip_body(cursor, indent)
                pending_doc = []
                pending_ann = []
                continue
            if keyword == "signal":
                text, cursor = self._gather_parens(cursor)
                member = self._parse_signal(text)
                self._finish(member, start + 1, doc, anns)
                out.append(member)
                pending_doc = []
                pending_ann = []
                continue
            if keyword == "enum":
                text, cursor = self._gather_braces(cursor)
                member = self._parse_enum(text)
                self._finish(member, start + 1, doc, anns)
                out.append(member)
                pending_doc = []
                pending_ann = []
                continue
            cursor += 1
        return cursor

    def _finish(self, member: dict, line_index: int, doc: str, annotations: list[str]) -> None:
        if not member.get("line"):
            member["line"] = line_index
        member["doc"] = doc
        member["ann"] = annotations
        joined = " ".join(annotations)
        member["exp"] = "@export" in joined
        member["onready"] = "@onready" in joined
        member["rpc"] = "@rpc" in joined

    def _skip_body(self, index: int, indent: int) -> int:
        cursor = index + 1
        while cursor < self.count:
            raw = self.lines[cursor]
            if raw.strip().startswith("##") and indent_of(raw) <= indent:
                break
            if not strip_comment(raw).strip():
                cursor += 1
                continue
            if indent_of(raw) <= indent:
                break
            cursor += 1
        return cursor

    def _parse_class(self, index: int, indent: int, first: str) -> tuple[dict | None, int]:
        match = re.match(r"^class\s+([A-Za-z_]\w*)\s*(?:extends\s+(.+?))?\s*:\s*$", first)
        if match is None:
            self.warnings.append("line %d: unreadable class declaration" % (index + 1))
            return None, index + 1
        name = match.group(1)
        base = (match.group(2) or "").strip()
        members: list[dict] = []
        cursor = self._parse_body(index + 1, indent + 1, members)
        member = {
            "k": "class",
            "n": name,
            "line": index + 1,
            "base": self._base_label(base),
            "base_raw": base,
            "members": members,
            "sig": "class %s%s" % (name, (" extends " + base) if base else ""),
        }
        return member, cursor

    def _gather_signature(self, index: int, indent: int) -> tuple[str, int]:
        pieces: list[str] = []
        cursor = index
        while cursor < self.count and indent_of(self.lines[cursor]) >= indent:
            piece = strip_comment(self.lines[cursor]).strip()
            if piece:
                pieces.append(piece)
            cursor += 1
            text = " ".join(pieces)
            if self._signature_complete(text):
                break
        return " ".join(pieces), cursor

    @staticmethod
    def _signature_complete(text: str) -> bool:
        open_index = text.find("(")
        if open_index < 0:
            return False
        close_index = _matching_close(text, open_index)
        if close_index < 0:
            return False
        return ":" in text[close_index + 1:]

    def _parse_func(self, index: int, indent: int, first: str, static: bool) -> tuple[dict | None, int]:
        text, cursor = self._gather_signature(index, indent)
        match = re.match(r"^(?:static\s+)?func\s+([A-Za-z_]\w*)\s*\(", text)
        if match is None:
            self.warnings.append("line %d: unreadable func declaration" % (index + 1))
            return None, self._skip_body(index, indent)
        name = match.group(1)
        open_index = text.find("(")
        close_index = _matching_close(text, open_index)
        if close_index < 0:
            self.warnings.append("line %d: unbalanced func arguments" % (index + 1))
            return None, self._skip_body(index, indent)
        args_text = text[open_index + 1:close_index]
        tail = text[close_index + 1:]
        returns = ""
        arrow = tail.find("->")
        if arrow >= 0:
            returns = tail[arrow + 2:].split(":", 1)[0].strip()
        args = []
        for part in _split_top_level(args_text, ","):
            part = part.strip()
            if not part:
                continue
            left = part.split("=", 1)[0].strip()
            arg_name = left.split(":", 1)[0].strip()
            arg_type = left.split(":", 1)[1].strip() if ":" in left else ""
            args.append({"n": arg_name, "t": arg_type})
        return {
            "k": "func",
            "n": name,
            "line": index + 1,
            "args": args,
            "ret": returns,
            "sig": "%s(%s)%s" % (name, args_text.strip(), (" -> " + returns) if returns else ""),
            "priv": name.startswith("_"),
            "static": static,
        }, self._skip_body(index, indent)

    def _parse_var(self, first: str, static: bool) -> dict:
        match = re.match(r"^(?:static\s+)?var\s+([A-Za-z_]\w*)(.*)$", first)
        if match is None:
            self.warnings.append("unreadable var declaration")
            return {"k": "var", "n": first, "line": 0, "sig": first, "priv": False}
        name = match.group(1)
        rest = match.group(2).strip()
        typed = ""
        if rest.startswith(":"):
            typed, _end = _type_before(rest, 1)
        sig = name + ((": " + typed) if typed else "")
        return {
            "k": "var",
            "n": name,
            "line": 0,
            "type": typed,
            "sig": sig,
            "priv": name.startswith("_"),
            "static": static,
        }

    def _parse_const(self, first: str) -> dict:
        match = re.match(r"^const\s+([A-Za-z_]\w*)(.*)$", first)
        if match is None:
            self.warnings.append("unreadable const declaration")
            return {"k": "const", "n": first, "line": 0, "sig": first}
        name = match.group(1)
        rest = match.group(2).strip()
        typed = ""
        value = ""
        if rest.startswith(":"):
            typed, end = _type_before(rest, 1)
            rest = rest[end:].strip()
        if rest.startswith(":="):
            value = rest[2:].strip()
        elif rest.startswith("="):
            value = rest[1:].strip()
        if typed:
            sig = "%s: %s" % (name, typed)
        elif value:
            sig = "%s = %s" % (name, _preview(value))
        else:
            sig = name
        return {
            "k": "const",
            "n": name,
            "line": 0,
            "type": typed,
            "value": _preview(value, 80),
            "sig": sig,
        }

    def _gather_parens(self, index: int) -> tuple[str, int]:
        pieces: list[str] = []
        cursor = index
        depth = 0
        opened = False
        while cursor < self.count:
            piece = strip_comment(self.lines[cursor]).strip()
            pieces.append(piece)
            for _pos, char, quoted in _scan_quotes(piece):
                if quoted:
                    continue
                if char == "(":
                    depth += 1
                    opened = True
                elif char == ")":
                    depth = max(0, depth - 1)
            cursor += 1
            if not opened:
                break
            if depth == 0:
                break
        return " ".join(pieces), cursor

    def _parse_signal(self, text: str) -> dict:
        match = re.match(r"^signal\s+([A-Za-z_]\w*)\s*(.*)$", text, re.DOTALL)
        if match is None:
            self.warnings.append("unreadable signal declaration")
            return {"k": "signal", "n": text, "line": 0, "sig": text}
        name = match.group(1)
        rest = match.group(2).strip()
        args = []
        if rest.startswith("("):
            close = _matching_close(rest, 0)
            args_text = rest[1:close] if close > 0 else rest[1:]
            for part in _split_top_level(args_text, ","):
                left = part.split("=", 1)[0].strip()
                arg_name = left.split(":", 1)[0].strip()
                arg_type = left.split(":", 1)[1].strip() if ":" in left else ""
                if arg_name:
                    args.append({"n": arg_name, "t": arg_type})
        return {
            "k": "signal",
            "n": name,
            "line": 0,
            "args": args,
            "sig": "signal %s%s" % (name, rest),
        }

    def _gather_braces(self, index: int) -> tuple[str, int]:
        pieces: list[str] = []
        cursor = index
        depth = 0
        while cursor < self.count:
            piece = strip_comment(self.lines[cursor]).strip()
            pieces.append(piece)
            for _pos, char, quoted in _scan_quotes(piece):
                if quoted:
                    continue
                if char == "{":
                    depth += 1
                elif char == "}":
                    depth = max(0, depth - 1)
            cursor += 1
            if depth == 0 and "{" in " ".join(pieces):
                break
        return " ".join(pieces), cursor

    def _parse_enum(self, text: str) -> dict:
        match = re.match(r"^enum\s*([A-Za-z_]\w*)?\s*\{(.*)\}\s*$", text, re.DOTALL)
        if match is None:
            self.warnings.append("unreadable enum declaration")
            return {"k": "enum", "n": text, "line": 0, "sig": text}
        name = match.group(1) or ""
        values = []
        for part in _split_top_level(match.group(2), ","):
            value = part.split("=", 1)[0].strip()
            if value:
                values.append(value)
        display = "enum %s{%s}" % ((name + " ") if name else "", " ".join(values))
        return {
            "k": "enum",
            "n": name or "<enum>",
            "line": 0,
            "values": values,
            "sig": display,
        }


def parse_outline(text: str) -> dict:
    return Parser(text).parse()

"""Git history, text measurement and the HEAD file map behind the growth and map views.

Measurement rules follow `scripts/pack_report.py`: blank lines and comments are not code. The
history rows are kept as an ordered list zipped against `git rev-list HEAD`, so a restart resumes
at the first commit whose hash differs and only recomputes the tail. The per-blob measurements
travel with the cache; a cache that is missing a blob (a rewritten prefix) measures it on demand
instead of failing.
"""

from __future__ import annotations

import json
import os
import re
import subprocess
import sys
import threading
import time
from pathlib import Path

SCRIPTS = Path(__file__).resolve().parent.parent
if str(SCRIPTS) not in sys.path:
	sys.path.insert(0, str(SCRIPTS))

from pack_report import count_lines  # noqa: E402  (resolved after the path insert)

CACHE_SCHEMA = 1
## Text files only: binary media is not measured.
COUNTABLE = {
	".gd": "gd", ".gdshader": "slash", ".gdshaderinc": "slash", ".json": "slash",
	".md": "md", ".py": "hash", ".sh": "hash", ".yml": "hash", ".yaml": "hash",
	".txt": "hash",
}
TOOLING_DIRS = ("tools/", "scripts/", ".opencode/", ".github/", "sources/", "dist/")
CATEGORIES = ("shipped", "tests", "docs", "tooling")
DECLARATION = re.compile(r"^\s*(?:@|class_name\b|extends\b|class\b|enum\b|signal\b)")
FACADE_NAMES = ("api.gd", "service.gd", "node.gd")
MODULE_TABLE = Path("architecture") / "modules.json"


def classify(path: str) -> str:
	"""The band a text file belongs to; derived from the path alone."""
	if path.startswith("tests/"):
		return "tests"
	if path.startswith(TOOLING_DIRS):
		return "tooling"
	if path.startswith("docs/") or path.endswith(".md"):
		return "docs"
	return "shipped"


def gd_kinds(text: str) -> tuple:
	"""(comments+blanks, preloads, declarations, bodies) for one GDScript file."""
	comments = preloads = declarations = bodies = 0
	triple = quote = None
	for line in text.splitlines():
		cut = len(line)
		index = 0
		escaped = False
		while index < len(line):
			if triple:
				if triple in line[index:]:
					triple = None
				index = len(line)
				continue
			char = line[index]
			if quote:
				if escaped:
					escaped = False
				elif char == "\\":
					escaped = True
				elif char == quote:
					quote = None
				index += 1
				continue
			token = next((m for m in ('"""', "'''") if line.startswith(m, index)), None)
			if token is not None:
				triple = token
				index += len(token)
				continue
			if char in "\"'":
				quote = char
				index += 1
				continue
			if char == "#":
				cut = index
				break
			index += 1
		code = line[:cut]
		if not line.strip() or not code.strip():
			comments += 1
		elif "preload(" in code:
			preloads += 1
		elif DECLARATION.match(code):
			declarations += 1
		else:
			bodies += 1
	return comments, preloads, declarations, bodies


def git(repo: Path, *args: str) -> str:
	"""Run one git command in `repo` and return its stdout."""
	return subprocess.run(["git", "-C", str(repo), *args],
	                      capture_output=True, text=True, check=True).stdout


def measure(text: str, style: str) -> tuple:
	if style == "gd":
		return gd_kinds(text)
	if style == "md":
		stats = count_lines(text, "hash")
		return (stats["raw"] - stats["blank"],)
	return (count_lines(text, style)["code"],)


def code_lines(path: str, measured: tuple) -> int:
	"""The code-line count of one measured file; a `.gd` file counts its code kinds only."""
	if Path(path).suffix.lower() == ".gd":
		return measured[1] + measured[2] + measured[3]
	return measured[0]


def measure_blobs(repo: Path, wanted: dict[str, str]) -> dict[str, tuple]:
	"""Measure every sha in `wanted` (sha -> style) through one `git cat-file --batch`."""
	if not wanted:
		return {}
	out: dict[str, tuple] = {}
	proc = subprocess.Popen(["git", "-C", str(repo), "cat-file", "--batch"],
	                        stdin=subprocess.PIPE, stdout=subprocess.PIPE)
	assert proc.stdin and proc.stdout
	for sha, style in wanted.items():
		proc.stdin.write((sha + "\n").encode())
		proc.stdin.flush()
		header = proc.stdout.readline().split()
		if len(header) < 3:
			continue
		size = int(header[2])
		data = proc.stdout.read(size)
		proc.stdout.read(1)
		out[sha] = measure(data.decode("utf-8", "replace"), style)
	proc.stdin.close()
	proc.wait()
	return out


def head_sizes(repo: Path) -> dict[str, int]:
	"""Path -> code lines for every countable file at HEAD; no history walk."""
	wanted: dict[str, str] = {}
	for entry in git(repo, "ls-tree", "-r", "HEAD").splitlines():
		meta, path = entry.split("\t", 1)
		style = COUNTABLE.get(Path(path).suffix.lower())
		if style:
			wanted[meta.split()[2]] = style
	measured = measure_blobs(repo, wanted)
	sizes: dict[str, int] = {}
	for entry in git(repo, "ls-tree", "-r", "HEAD").splitlines():
		meta, path = entry.split("\t", 1)
		blob = meta.split()[2]
		if blob in measured:
			sizes[path] = code_lines(path, measured[blob])
	return sizes


class Growth:
	"""Ordered per-commit rows, aligned to `git rev-list HEAD` by commit hash."""

	def __init__(self, repo: Path, cache: Path | None = None):
		self.repo = Path(repo)
		self.cache_path = Path(cache) if cache is not None else None
		self.lock = threading.Lock()
		self.rows: list[list] = []
		self.commits: list[str] = []
		self.files: dict[str, int] = {}
		self.counts: dict[str, tuple] = {}
		self.head = ""
		self.asof = ""
		self._head_rows_cache: tuple[str, list] | None = None
		self._load_cache()

	# -- cache -------------------------------------------------------------------------------
	def _load_cache(self) -> None:
		if self.cache_path is None or not self.cache_path.is_file():
			return
		try:
			document = json.loads(self.cache_path.read_text(encoding="utf-8"))
		except (OSError, ValueError):
			return
		if document.get("schema") != CACHE_SCHEMA or document.get("repo") != str(self.repo):
			return
		try:
			self.rows = [list(row) for row in document["rows"]]
			self.commits = [str(item) for item in document["commits"]]
			self.files = {str(key): int(value) for key, value in document["files"].items()}
			self.counts = {str(key): tuple(value) for key, value in document["counts"].items()}
			self.head = str(document.get("head", ""))
			self.asof = str(document.get("asof", ""))
		except (KeyError, TypeError, ValueError):
			self.rows, self.commits, self.files, self.counts = [], [], {}, {}
			self.head, self.asof = "", ""
			return
		print("cache: %s commits, %s blobs (%s)" % (
			format(len(self.rows), ","), format(len(self.counts), ","),
			self.cache_path.name), flush=True)

	def _save_cache(self) -> None:
		if self.cache_path is None:
			return
		try:
			self.cache_path.parent.mkdir(parents=True, exist_ok=True)
			tmp = self.cache_path.with_suffix(".tmp")
			tmp.write_text(json.dumps({
				"schema": CACHE_SCHEMA,
				"repo": str(self.repo),
				"commits": self.commits,
				"rows": self.rows,
				"files": self.files,
				"counts": {key: list(value) for key, value in self.counts.items()},
				"head": self.head,
				"asof": self.asof,
			}, separators=(",", ":")), encoding="utf-8")
			os.replace(tmp, self.cache_path)
		except OSError as error:
			print("cache not written: %s" % error, flush=True)

	# -- measurement -------------------------------------------------------------------------
	def git(self, *args: str) -> str:
		return git(self.repo, *args)

	def collect(self, revspec: str) -> int:
		"""Measure every countable blob in `revspec` that has no measurement yet."""
		wanted: dict[str, str] = {}
		for line in self.git("rev-list", "--objects", revspec).splitlines():
			sha, _, path = line.partition(" ")
			style = COUNTABLE.get(Path(path).suffix.lower())
			if style and sha not in self.counts:
				wanted[sha] = style
		measured = measure_blobs(self.repo, wanted)
		self.counts.update(measured)
		return len(measured)

	def _blob(self, sha: str, style: str) -> tuple:
		"""One blob's measurement, for a cache that does not carry it."""
		if sha not in self.counts:
			self.counts.update(measure_blobs(self.repo, {sha: style}))
		return self.counts.get(sha, (0,))

	def tree_map(self, sha: str) -> dict[str, int]:
		"""Path -> code lines for the countable files of one commit."""
		files = {}
		for entry in self.git("ls-tree", "-r", sha).splitlines():
			meta, path = entry.split("\t", 1)
			style = COUNTABLE.get(Path(path).suffix.lower())
			if not style:
				continue
			files[path] = code_lines(path, self._blob(meta.split()[2], style))
		return files

	def row(self, sha: str, date: str, subject: str) -> list:
		"""`[hash, date, subject, 4 totals, 8 deltas, 4 shipped-.gd kinds]`."""
		totals = dict.fromkeys(CATEGORIES, 0)
		added = dict.fromkeys(CATEGORIES, 0)
		removed = dict.fromkeys(CATEGORIES, 0)
		kinds = [0, 0, 0, 0]
		files = {}
		for entry in self.git("ls-tree", "-r", sha).splitlines():
			meta, path = entry.split("\t", 1)
			style = COUNTABLE.get(Path(path).suffix.lower())
			if not style:
				continue
			measured = self._blob(meta.split()[2], style)
			band = classify(path)
			lines = code_lines(path, measured)
			files[path] = lines
			totals[band] += lines
			if style == "gd" and band == "shipped":
				kinds[0] += measured[0]
				kinds[1] += measured[2]
				kinds[2] += measured[3]
				kinds[3] += measured[1]
		for path in files.keys() | self.files.keys():
			delta = files.get(path, 0) - self.files.get(path, 0)
			if delta > 0:
				added[classify(path)] += delta
			elif delta < 0:
				removed[classify(path)] -= delta
		self.files = files
		return [sha[:8], date, subject] + [totals[c] for c in CATEGORIES] + [
			added["shipped"], removed["shipped"], added["tests"], removed["tests"],
			added["docs"], removed["docs"], added["tooling"], removed["tooling"]] + kinds

	def refresh(self) -> int:
		"""Align the rows to HEAD and return how many commits were (re)computed."""
		with self.lock:
			hashes = self.git("rev-list", "--reverse", "HEAD").split()
			head = hashes[-1] if hashes else ""
			if hashes and hashes == self.commits:
				self.head = head
				self.asof = "%s · %s commits · loaded %s" % (
					head[:8], format(len(self.rows), ","), time.strftime("%H:%M:%S"))
				return 0
			keep = 0
			limit = min(len(hashes), len(self.commits))
			while keep < limit and hashes[keep] == self.commits[keep]:
				keep += 1
			if keep < len(self.commits):
				print("history differs at commit %d; recomputing the tail" % (keep + 1),
				      flush=True)
				del self.commits[keep:]
				del self.rows[keep:]
				self.files = self.tree_map(hashes[keep - 1]) if keep else {}
			spec = "HEAD" if keep == 0 else "%s..HEAD" % hashes[keep - 1]
			blobs = self.collect(spec)
			for line in self.git("log", "--reverse", "--format=%H|%ad|%s", "--date=short",
			                     spec).splitlines():
				sha, date, subject = line.split("|", 2)
				self.rows.append(self.row(sha, date, subject))
				self.commits.append(sha)
			self.head = head
			self.asof = "%s · %s commits · loaded %s" % (
				head[:8], format(len(self.rows), ","), time.strftime("%H:%M:%S"))
			if blobs or keep < len(hashes):
				print("+%d commits, %d blobs measured" % (len(hashes) - keep, blobs), flush=True)
			self._head_rows_cache = None
			self._save_cache()
			return len(hashes) - keep

	# -- HEAD views --------------------------------------------------------------------------
	def head_rows(self) -> list[tuple[str, int, tuple, str]]:
		"""`(path, lines, measurement, band)` for every countable file at HEAD."""
		with self.lock:
			return self._head_rows_locked()

	def _head_rows_locked(self) -> list[tuple[str, int, tuple, str]]:
		if self._head_rows_cache is not None and self._head_rows_cache[0] == self.head:
			return self._head_rows_cache[1]
		rows: list[tuple[str, int, tuple, str]] = []
		for entry in self.git("ls-tree", "-r", self.head).splitlines():
			meta, path = entry.split("\t", 1)
			style = COUNTABLE.get(Path(path).suffix.lower())
			if not style:
				continue
			measured = self._blob(meta.split()[2], style)
			rows.append((path, code_lines(path, measured), measured, classify(path)))
		self._head_rows_cache = (self.head, rows)
		return rows

	def head_files(self) -> dict[str, int]:
		"""Path -> code lines at the aligned HEAD commit."""
		return {path: lines for path, lines, _measured, _band in self.head_rows()}

	def facades(self) -> list[list]:
		"""`[name, lines, kind, path]`: facades and registered components at HEAD.

		`path` is the largest file of the group: the class-map link target for that bar.
		"""
		by_path = {path: lines for path, lines, _measured, _band in self.head_rows()}
		groups: dict[str, dict[str, int]] = {}
		for path, lines in by_path.items():
			if Path(path).name in FACADE_NAMES:
				name = path.rsplit("/", 1)[0] if "/" in path else path
				groups.setdefault(name, {})[path] = lines
		out = []
		for name, files in groups.items():
			path = max(files, key=lambda item: files[item])
			out.append([name, sum(files.values()), "service", path])
		registry = self.repo / MODULE_TABLE
		if registry.is_file():
			try:
				modules = json.loads(registry.read_text(encoding="utf-8"))
			except (OSError, ValueError):
				modules = {}
			for module in modules.get("modules", []):
				if module.get("kind") != "component":
					continue
				ident = str(module.get("id", ""))
				public = [str(item) for item in module.get("public", [])]
				if not ident or not public:
					continue
				files = {path: by_path.get(path, 0) for path in public}
				path = max(files, key=lambda item: files[item])
				out.append([ident, sum(files.values()), "component", path])
		out.sort(key=lambda row: -row[1])
		return out

	def directories(self) -> list[list]:
		"""`[directory, shipped code lines]` at the first two levels; a parent totals its children."""
		buckets: dict[str, int] = {}
		for path, lines, _measured, band in self.head_rows():
			if band != "shipped":
				continue
			parts = path.split("/")
			if len(parts) == 1:
				keys = ("(root)",)
			elif len(parts) == 2:
				keys = (parts[0],)
			else:
				keys = (parts[0], parts[0] + "/" + parts[1])
			for key in keys:
				buckets[key] = buckets.get(key, 0) + lines
		return sorted([[key, value] for key, value in buckets.items()], key=lambda row: -row[1])

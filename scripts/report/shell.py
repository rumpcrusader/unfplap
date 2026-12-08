"""The shared page frame: one dark palette, one header, one nav for the three report views.

`render` is used by the server (absolute asset URLs) and by the static dump (relative URLs), so a
page never grows its own shell. A view contributes its body markup, its chart styles and its
script; the frame owns the top bar, the repo line and the data block.
"""

from __future__ import annotations

import json
from html import escape

VIEWS = (("map", "map"), ("perf", "perf"), ("growth", "growth"))

CSS = r"""
:root{
  --bg:#0d0f14;--bg2:#11141b;--panel:#151923;--panel2:#191e2a;--line:#252b38;--line2:#333b4d;
  --text:#d7dce8;--muted:#8b93a7;--faint:#626b7e;--accent:#79b8ff;
  --c-shipped:#4c8dff;--c-tests:#e07a3f;--c-docs:#2fb3a3;--c-tooling:#7b8496;
  --c-comments:#8b93a7;--c-decls:#b58cff;--c-bodies:#4c8dff;--c-preloads:#63c9d9;
  --up:#61c878;--down:#e06c75;--warn:#e0b060;
  --mono:ui-monospace,"SFMono-Regular",Menlo,Consolas,"Liberation Mono",monospace;
  --sans:Inter,ui-sans-serif,system-ui,-apple-system,"Segoe UI",sans-serif;
}
*{box-sizing:border-box}
html,body{margin:0;background:var(--bg);color:var(--text);
  font:14px/1.5 var(--sans);-webkit-font-smoothing:antialiased}
a{color:inherit}
.topbar{display:flex;align-items:center;gap:14px;min-height:46px;padding:0 16px;
  background:var(--bg2);border-bottom:1px solid var(--line);position:sticky;top:0;z-index:20}
.topbar .brand{font-weight:650;white-space:nowrap;letter-spacing:.01em}
.topbar .brand a{text-decoration:none}
.topbar .brand span{color:var(--faint);font-weight:400}
.topbar nav{display:flex;gap:2px;padding:2px;background:#0b0d12;border:1px solid var(--line);
  border-radius:6px}
.topbar nav a{color:var(--muted);text-decoration:none;padding:3px 10px;font-size:11.5px;
  border-radius:4px}
.topbar nav a:hover{color:var(--text);background:var(--panel2)}
.topbar nav a.on{background:var(--panel2);color:var(--text);
  box-shadow:0 0 0 1px var(--line2) inset}
.topbar .repo{margin-left:auto;color:var(--faint);font-family:var(--mono);font-size:10.5px;
  white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
.topbar .repo .sep{margin:0 6px;color:var(--line2)}
main.page{max-width:1420px;margin:0 auto;padding:22px 20px 56px}
h1{font-size:24px;font-weight:650;letter-spacing:-.02em;margin:0 0 4px}
h2{font-size:15px;font-weight:600;margin:0 0 2px}
h3{font-size:14px;font-weight:600;margin:0 0 8px}
.card{background:var(--panel);border:1px solid var(--line);border-radius:10px;padding:14px}
.panel{background:var(--panel);border:1px solid var(--line);border-radius:12px;
  padding:16px 16px 10px;margin-bottom:16px}
.stats{display:grid;grid-template-columns:repeat(auto-fit,minmax(150px,1fr));gap:10px;
  margin:0 0 16px}
.stat{background:var(--panel);border:1px solid var(--line);border-radius:10px;padding:12px 14px}
.stat .k{color:var(--muted);font-size:11px;text-transform:uppercase;letter-spacing:.06em}
.stat .v{font-size:21px;font-weight:640;letter-spacing:-.02em;margin-top:2px;
  font-variant-numeric:tabular-nums}
.sub{color:var(--muted);font-weight:400;font-size:12px;margin-left:6px}
.hint{color:var(--muted);font-size:12px}
.mono{font-family:var(--mono)}
.pos{color:var(--up)}
.neg{color:var(--down)}
.warn{color:var(--warn)}
.bad{color:var(--down)}
.good{color:var(--up)}
footer{color:var(--faint);font-size:12px;margin-top:20px}
footer .sep{margin:0 6px;color:var(--line2)}
.tablewrap{overflow-x:auto;margin-top:6px}
table.data{border-collapse:collapse;width:100%;font-size:12.5px;
  font-variant-numeric:tabular-nums}
table.data th{text-align:right;font-weight:600;color:var(--muted);font-size:11px;
  text-transform:uppercase;letter-spacing:.05em;padding:6px 12px;
  border-bottom:1px solid var(--line);white-space:nowrap;position:sticky;top:0;
  background:var(--panel)}
table.data th:first-child{text-align:left}
table.data td{padding:5px 12px;text-align:right;border-bottom:1px solid #1d222e;
  white-space:nowrap;vertical-align:top}
table.data td:first-child{text-align:left;color:var(--muted)}
table.data tr:last-child td{border-bottom:none}
table.data tbody tr:first-child td{font-weight:600}
.cell{display:inline-block;text-align:right}
.cell .v{display:block;line-height:1.3}
.cell .d{display:block;font-size:11px;line-height:1.35;font-weight:400;color:var(--muted)}
@media(max-width:820px){
  .topbar{flex-wrap:wrap;padding:8px 12px}
  .topbar .repo{display:none}
  main.page{padding:16px 12px 40px}
}
"""


def _nav(current: str, prefix: str, hrefs: dict[str, str] | None) -> str:
	links = []
	for ident, label in VIEWS:
		href = (hrefs or {}).get(ident) or (prefix + ident)
		classes = ' class="on"' if ident == current else ""
		links.append('<a href="%s"%s>%s</a>' % (escape(href), classes, escape(label)))
	return "<nav>%s</nav>" % "".join(links)


def render(
	*,
	view: str,
	title: str,
	body: str,
	data: dict | None = None,
	script: str = "",
	css: str = "",
	prefix: str = "/",
	repo_line: str = "",
	hrefs: dict[str, str] | None = None,
) -> str:
	"""One page: top bar, nav, body, optional JSON data block and script."""
	payload = ""
	if data is not None:
		raw = json.dumps(data, separators=(",", ":"), ensure_ascii=False)
		payload = ('<script type="application/json" id="report-data">%s</script>'
		           % raw.replace("</", "<\\/"))
	script_tag = ('<script src="%s"></script>' % escape(script)) if script else ""
	repo = ""
	if repo_line:
		repo = '<div class="repo">%s</div>' % repo_line
	return (
		'<!doctype html>\n<html lang="en">\n<head>\n'
		'<meta charset="utf-8">\n'
		'<meta name="viewport" content="width=device-width,initial-scale=1">\n'
		'<meta name="color-scheme" content="dark">\n'
		'<title>%s</title>\n<style>%s%s</style>\n</head>\n'
		'<body data-view="%s">\n'
		'<header class="topbar">'
		'<div class="brand"><a href="%s">unfplap <span>/ report</span></a></div>'
		'%s%s</header>\n'
		'<main class="page">\n%s\n</main>\n'
		'%s\n%s\n</body>\n</html>\n'
	) % (
		escape(title), CSS, css, escape(view),
		escape((hrefs or {}).get(VIEWS[0][0]) or (prefix + VIEWS[0][0])),
		_nav(view, prefix, hrefs), repo, body, payload, script_tag,
	)


def repo_line(root, info: dict) -> str:
	"""The branch/HEAD/as-of line, pre-escaped pieces included."""
	parts = []
	branch = str(info.get("branch", ""))
	head = str(info.get("head", ""))
	asof = str(info.get("asof", ""))
	root_name = getattr(root, "name", str(root))
	parts.append(escape(root_name))
	if branch:
		parts.append(escape(branch))
	if head and not asof.startswith(head):
		parts.append('<span class="mono">%s</span>' % escape(head))
	if asof:
		parts.append(escape(asof))
	return '<span class="sep">·</span>'.join(parts)

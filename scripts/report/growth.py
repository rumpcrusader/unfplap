"""The growth view: shipped/test/docs/tooling lines over the repo's commits, the shipped `.gd`
split, facade and directory sizes, and the per-day table.

The measurement lives in `repo.Growth`. This module owns the page body, the payload it hands the
client and the link targets that connect a bar to the class map.
"""

from __future__ import annotations

import urllib.parse

from repo import Growth

CSS = r"""
.panel figure{margin:0;position:relative}
.panel svg{display:block;width:100%;height:auto;overflow:visible}
.tip{position:absolute;pointer-events:none;background:var(--panel2);border:1px solid var(--line2);
  border-radius:10px;padding:9px 11px;font-size:12.5px;
  box-shadow:0 12px 30px rgba(0,0,0,.45);min-width:210px;max-width:340px;opacity:0;
  transition:opacity .1s;z-index:5}
.tip.on{opacity:1}
.tip .t1{font-weight:600;font-variant-numeric:tabular-nums}
.tip .t2{color:var(--muted);margin:1px 0 6px;font-size:11.5px;font-family:var(--mono)}
.tip .t3{margin:0 0 7px;font-size:12px;line-height:1.35}
.tip table{border-collapse:collapse;width:100%}
.tip td{padding:1px 0;font-variant-numeric:tabular-nums}
.tip td:last-child{text-align:right;font-weight:600}
.tip tr.total td{padding-top:5px;border-top:1px solid var(--line)}
.tip .sw-cell{width:14px}
.sw{width:9px;height:9px;border-radius:2px;display:inline-block}
svg .bar-row{cursor:pointer}
svg .bar-row:hover text{fill:var(--accent)}
"""

BODY = r"""
<section class="stats" id="stats"></section>

<section class="panel">
  <h2>Lines per commit</h2>
  <figure><div id="chart-main" class="chart-scroll"></div><div class="tip" id="tip-main"></div></figure>
</section>

<section class="panel">
  <h2>Shipped .gd per commit
    <span class="sub">comments, declarations, bodies, preloads</span></h2>
  <figure><div id="chart-gd" class="chart-scroll"></div><div class="tip" id="tip-gd"></div></figure>
</section>

<section class="panel">
  <h2>Facade and component sizes
    <span class="sub">api.gd / service.gd / node.gd and the component registry, at HEAD</span></h2>
  <div class="chart-scroll"><svg id="chart-facades"></svg></div>
</section>

<section class="panel">
  <h2>Shipped lines by directory
    <span class="sub">top two levels at HEAD, a parent includes its subdirectories</span></h2>
  <div class="chart-scroll"><svg id="chart-dirs"></svg></div>
</section>

<section class="panel">
  <h2>Per day <span class="sub">newest first</span></h2>
  <div class="tablewrap">
    <table class="data" id="daytable">
      <thead><tr>
        <th>Date</th><th>Commits</th><th>Shipped</th><th>Tests</th><th>Docs</th>
        <th>Total</th><th>Shipped %</th><th>Net</th>
      </tr></thead>
      <tbody></tbody>
    </table>
  </div>
</section>

<footer>Shipped is every text file that is not tests, docs or tooling. Code lines exclude blank
  lines and comments; documentation counts every non-blank line. Bars link to the class map.
  <span class="sep">·</span><span id="asof"></span></footer>
"""


def payload(tracker: Growth, prefix: str = "/", map_base: str = "") -> dict:
	"""The page's data: rows, facade bars and directory bars, with map links."""
	map_base = map_base or (prefix + "map")
	facades = []
	for name, lines, kind, path in tracker.facades():
		href = "%s?select=%s" % (map_base, urllib.parse.quote(path)) if path else ""
		facades.append([name, lines, href, kind])
	directories = [[name, lines, "%s#section=%s" % (map_base, urllib.parse.quote(name))]
	               for name, lines in tracker.directories()]
	return {
		"rows": tracker.rows,
		"facades": facades,
		"dirs": directories,
		"asof": tracker.asof,
	}


def render(tracker: Growth, prefix: str = "/", map_base: str = "") -> tuple[dict, str]:
	"""`(payload, body)`: the data block and markup; the shell adds the frame."""
	return payload(tracker, prefix, map_base), BODY

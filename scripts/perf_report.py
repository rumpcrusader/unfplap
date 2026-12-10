#!/usr/bin/env python3
"""Build the perf report from one lab run (the historical entry point of the report tool).

The view, the standalone page and the Markdown summary live in `scripts/report/perf.py`, shared
with `/perf` on the report server. This wrapper keeps `lab-perf.sh` and old command lines working.

Usage:
    scripts/perf_report.py RUN.json [--out-dir dist/perf] [--baseline auto|FILE]
        [--other-share FRACTION] [--title TEXT]
"""

import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
for _entry in (str(HERE), str(HERE / "report")):
	if _entry not in sys.path:
		sys.path.insert(0, _entry)

from perf import main  # noqa: E402

if __name__ == "__main__":
	raise SystemExit(main())

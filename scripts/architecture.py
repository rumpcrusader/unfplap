#!/usr/bin/env python3
"""The static architecture gate's front door.

The rules live in ``checks/``; this module keeps the command line.

Usage:
    scripts/architecture.py [--check]
    scripts/architecture.py --self-test
    scripts/architecture.py --graph
    scripts/architecture.py --list-suites
    scripts/architecture.py --audit-surface
    scripts/architecture.py --audit-body-access
    scripts/architecture.py --write-body-access
    scripts/architecture.py --write-exceptions
    scripts/architecture.py --write-debt
    scripts/architecture.py --write-duck-typing
    scripts/architecture.py --group GROUP
"""
from __future__ import annotations

import sys

from checks.cli import main

if __name__ == "__main__":
    sys.exit(main())

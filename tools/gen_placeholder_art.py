#!/usr/bin/env python3
"""Generate The Last Stand–inspired placeholder sprites and tilesets.

Thin entry point; implementation lives in gen_art.py so screenshot fallbacks
(`night_bg`, `scavenge_map`, …) stay importable from the test runner.
"""
from __future__ import annotations

import os
import runpy

if __name__ == "__main__":
    runpy.run_path(os.path.join(os.path.dirname(__file__), "gen_art.py"), run_name="__main__")

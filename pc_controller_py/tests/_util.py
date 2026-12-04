"""Helpers shared by the ported checks: check() records PASS / FAIL lines like the MATLAB tests; wait_for polls."""
from __future__ import annotations

import os
import sys
import time

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(os.path.dirname(HERE), "src"))

SLACK = 4.0


class Checks:
    def __init__(self, name: str):
        self.name = name
        self.lines: list[str] = []
        self.fails = 0

    def __call__(self, cond, what: str) -> bool:
        ok = bool(cond)
        self.lines.append(("PASS  " if ok else "FAIL  ") + what)
        if not ok:
            self.fails += 1
        print(self.lines[-1], flush=True)
        return ok

    def write(self):
        p = os.path.join(HERE, "results_%s.txt" % self.name)
        with open(p, "w", encoding="utf-8") as f:
            f.write("\n".join(self.lines + ["%d checks, %d failed" % (len(self.lines), self.fails)]) + "\n")


def wait_for(f, tmax: float, slack: float = SLACK) -> bool:
    t = time.monotonic()
    while time.monotonic() - t < tmax + slack:
        try:
            if f():
                return True
        except (KeyError, IndexError, ValueError):
            pass
        time.sleep(0.05)
    return False


def assert_group(chk: Checks, start: int):
    """pytest: fail this test if any check since index start failed."""
    bad = [ln for ln in chk.lines[start:] if ln.startswith("FAIL")]
    chk.write()
    assert not bad, "\n".join(bad)

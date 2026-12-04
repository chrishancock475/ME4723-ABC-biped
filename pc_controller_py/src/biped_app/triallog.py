"""One row per robot trial, written by the person who watched it (TrialLogTab.m).

The outcome is PICKED by the operator, the "a hand touched it" box is part of every row, and the count is always
"n of m", never "it works". File: <log folder>/trial_log.csv, appended to, never rewritten (same format as MATLAB).
"""
from __future__ import annotations

import datetime as _dt
import os
import re

OUTCOMES = ["Stood / held for the planned time", "Completed the step and stayed up", "Fell forward", "Fell backward",
            "Fell sideways", "Caught by hand before it fell", "Stopped by the operator (no result)"]
GOOD = [True, True, False, False, False, False, False]
NO_RESULT = "Stopped by the operator (no result)"
COLS = ["time", "test", "prediction", "outcome", "touched", "video", "firmware", "battery_V", "pitch_deg", "roll_deg",
        "settings", "notes"]
FILE = "trial_log.csv"
_FIELD = re.compile(r'"((?:[^"]|"")*)"')


def quote(x) -> str:
    """One CSV field: always in quotes, quotes doubled, line breaks to spaces."""
    return '"' + str(x).replace('"', '""').replace("\n", " ").replace("\r", " ") + '"'


def read_file(path: str) -> list[list[str]]:
    if not os.path.isfile(path):
        return []
    with open(path, encoding="utf-8", errors="replace") as f:
        L = [ln for ln in f.read().splitlines() if ln.strip()]
    R = []
    for ln in L[1:]:
        tok = _FIELD.findall(ln)
        if len(tok) == 12:
            R.append([t.replace('""', '"') for t in tok])
    return R


def tally(R: list[list[str]], test: str):
    """The count for one test (rows whose "test" text is the same): (text, n, good, touched)."""
    txt, n, good, touched = "no trials of this test yet", 0, 0, 0
    if not R:
        return txt, n, good, touched
    key = str(test).strip().lower()
    r = [row for row in R if row[1].strip().lower() == key]
    none = [row for row in r if row[3] == NO_RESULT]
    r = [row for row in r if row[3] != NO_RESULT]
    n = len(r)
    if n == 0:
        if none:
            txt = "only stopped runs of this test so far (no result)"
        return txt, n, good, touched
    good_set = {o for o, g in zip(OUTCOMES, GOOD) if g}
    good = sum(1 for row in r if row[3] in good_set and row[4] != "yes")
    touched = sum(1 for row in r if row[4] == "yes")
    parts = ["%s: %d" % (o.lower(), sum(1 for row in r if row[3] == o)) for o in OUTCOMES[:-1]
             if any(row[3] == o for row in r)]
    txt = "This test: %d of %d trials succeeded hands-off.  %s." % (good, n, "; ".join(parts))
    if touched:
        txt += "  %d with a hand on the robot: those do not count as a success." % touched
    if n < 5:
        txt += "  Fewer than 5 trials: too few to claim anything."
    return txt, n, good, touched


class TrialLog:
    def __init__(self, app):
        self.app = app
        self.file = os.path.join(str(app.log_dir), FILE)
        try:
            self.rows = read_file(self.file)
        except OSError:
            self.rows = []

    def settings(self) -> str:
        """The control constants changed from this app since it started, as "name=value; ..." (sorted, as MATLAB)."""
        return "; ".join("%s=%s" % (k, "%g" % v) for k, v in sorted(self.app.pset_sent.items()))

    def add(self, test, pred, outcome, touched, video, notes) -> list[str]:
        if outcome not in OUTCOMES:
            raise ValueError("pick the outcome from the list")
        if not str(test).strip():
            raise ValueError("say what is being tested")
        a = self.app
        fw = "not read"
        f = a.fw_version.split()
        if len(f) >= 4:
            fw = " ".join(f[1:4])
        row = [_dt.datetime.now().strftime("%Y-%m-%d %H:%M:%S"), str(test).strip(), str(pred).strip(), outcome,
               "yes" if touched else "no", str(video).strip(), fw, "%.2f" % a.batt, "%.1f" % a.pitch, "%.1f" % a.roll,
               self.settings(), str(notes).strip()]
        row = [x.replace("nan", "NaN") if x in ("nan",) else x for x in row]
        os.makedirs(os.path.dirname(self.file), exist_ok=True)
        new = not os.path.isfile(self.file)
        with open(self.file, "a", encoding="utf-8", newline="") as fh:
            if new:
                fh.write(",".join(COLS) + "\n")
            fh.write(",".join(quote(x) for x in row) + "\n")
        self.rows.append(row)
        return row

    def auto_text(self) -> str:
        s = self.settings() or "none"
        return "Added by the app: time, program on the robot, battery, tilt, and the constants changed here this session (" + s + ")"

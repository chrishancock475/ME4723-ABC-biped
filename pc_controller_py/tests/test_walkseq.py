"""Port of pc_controller/tests/test_walkseq.m: reading a sequence, running it, the run's files, where a failure is
reported, the repeat option and a run asked for through the request file, against the simulated robot.
Results -> tests/results_walkseq.txt."""
from __future__ import annotations

import os
import shutil
import tempfile
import time

from _util import HERE, Checks, assert_group, wait_for

from biped_app import paths, walkseq
from biped_app.core import build
from biped_app.simlink import SimLink

chk = Checks("walkseq")
S: dict = {}
LOG_DIR = os.path.join(HERE, "logs_test", "walkseq")


def _app():
    if "app" not in S:
        if os.path.isdir(LOG_DIR):
            shutil.rmtree(LOG_DIR)
        sim = SimLink()
        app = build(sim, LOG_DIR, seq_dir=tempfile.mkdtemp(prefix="biped_seq_"), beep=lambda: None)
        app.connect()
        wait_for(lambda: app.robot_state != "-", 3, 0)
        S["sim"], S["app"] = sim, app
    return S["app"], S["sim"]


def test_parse():
    n0 = len(chk.lines)
    o, e = walkseq.parse(open(os.path.join(paths.seq_dir(), "two_step.txt"), encoding="utf-8").read())
    chk(not e and len(o) > 50, "W1 the shipped two-step sequence reads without mistakes (%d commands)" % len(o))
    o2, e2 = walkseq.parse(open(os.path.join(paths.seq_dir(), "right_leg_hold.txt"), encoding="utf-8").read())
    chk(not e2 and len(o2) > 40, "W1b the shipped right-leg hold reads without mistakes (%d commands)" % len(o2))
    _, e = walkseq.parse("wait\nrepeat 2\nw\nwait_state STANDING\n")
    chk(len(e) == 3, "W2 mistakes are found with their line numbers (%d: %s)" % (len(e), " | ".join(e)))
    o, e = walkseq.parse("on_lift 3 pset p_trim 0.5 ; pset p_trim 0  # comment\npset k_scale 0.75")
    chk(not e and len(o[0].args) == 3 and o[0].args[2] == "pset p_trim 0" and o[1].verb == "send",
        "W3 trigger commands and plain robot commands are told apart")
    chk(walkseq.fall_way([(0, 1, 0), (1, 5, 14), (2, 40, 20)]).startswith("sideways") and
        walkseq.fall_way([(0, 1, 0), (1, -13, 2)]).startswith("backward"), "W4 the fall direction is the first of pitch / roll past 12 deg")
    assert_group(chk, n0)


def test_run_completes():
    n0 = len(chk.lines)
    app, sim = _app()
    w = app.seq
    seq = "\n".join(["stage start", "reboot", "pset k_scale 0.75", "wait_still 1 0.8 20 4", "g", "stage stand", "u",
                     "ramp p_trim 1 0.4 4", "autotrim 0.5", "contact -20.5 qsum=6.16 settle=0.3", "stage step",
                     "after_walk 0.3 pset p_trim -2", "on_lift 3 pset p_trim 0 ; pset k_knee 1", "w", "wait 1.5", "s",
                     "wait_state STANDING 8", "f", "wait 0.5", "stage end", "l", "wait 0.5", "recorder"])
    with app.lock:
        started = w.start(seq, 1)
    chk(started, "W5 a sequence starts on the connected robot")
    ok = wait_for(lambda: not w.running, 90, 0)
    chk(ok and w.result.startswith("completed"), "W6 the run completes: " + w.result)
    d = w.run_dir
    L = open(os.path.join(d, "run_log.txt"), encoding="utf-8").read() if os.path.isfile(os.path.join(d, "run_log.txt")) else ""
    chk(all(os.path.isfile(os.path.join(d, f)) for f in ["sequence.txt", "run_log.txt", "telemetry.csv", "summary.txt"]),
        "W7 the run folder holds the sequence, the log, the telemetry and the summary")
    chk("after_walk 0.3 fired" in L and "on_lift 3 fired" in L and "> pset p_trim -2" in L and "> pset k_knee 1" in L,
        "W8 both triggers fired after the w and sent their commands")
    chk(abs(sim.param("fade") - 0.5) < 1e-9 and "contact while standing" in L and "auto-trim: knee trim" in L,
        "W9 the contact loop and the auto-trim ran and logged their readings")
    import csv
    with open(os.path.join(d, "telemetry.csv"), encoding="utf-8") as f:
        T = list(csv.DictReader(f))
    chk(len(T) > 50 and any(r["stage"] == "step" for r in T) and any(r["state"] == "WALKING" for r in T),
        "W10 the telemetry has the stage and the state on every line (%d lines)" % len(T))
    chk(os.path.isfile(os.path.join(d, "recorder.csv")), "W11 the recorder command saved the flight recording into the run folder")
    assert_group(chk, n0)


def test_fall_and_refusal_and_repeat():
    n0 = len(chk.lines)
    app, sim = _app()
    w = app.seq
    seq2 = "\n".join(["stage stand", "u", "wait 0.5", "stage step 2: lift and carry", "w", "wait 6", "s"])
    with app.lock:
        w.start(seq2, 3)
    wait_for(lambda: "line 6" in w.status_text, 15, 0)
    time.sleep(0.5)
    sim.fall()
    ok = wait_for(lambda: not w.running, 60, 0)
    chk(ok and w.result.startswith("FAILED") and "line 6" in w.result and "step 2: lift and carry" in w.result and "after the last w" in w.result,
        "W12 a fall ends the run and names the line, the stage and the time since w: " + w.result)
    chk(w.done == 1 and w.good == 0, "W13 a failed run ends the repeats (1 run done of 3 asked)")
    Sm = open(os.path.join(w.run_dir, "summary.txt"), encoding="utf-8").read()
    chk("FAILED" in Sm and "the last 3 s" in Sm and os.path.isfile(os.path.join(w.run_dir, "recorder.csv")),
        "W14 the summary has the tilt of the last 3 s and the flight recorder was fetched after the fall")
    app.send("r"); wait_for(lambda: app.robot_state == "LOCKED", 5, 0)
    with app.lock:
        w.start("w", 1)
    wait_for(lambda: not w.running, 30, 0)
    chk(w.result.startswith("FAILED") and "refused" in w.result and "line 1" in w.result, "W15 a command the robot refuses fails the run at that line: " + w.result)
    with app.lock:
        w.start("\n".join(["u", "wait 0.3", "repeat 2", "pset k_knee 1", "end", "l", "wait 0.6"]), 2)
    ok = wait_for(lambda: not w.running and w.done == 2, 40, 0)
    chk(ok and w.good == 2, "W16 Repeat runs the whole sequence again after a completed run (%d of %d completed)" % (w.good, w.done))
    assert_group(chk, n0)


def test_request_file():
    n0 = len(chk.lines)
    app, sim = _app()
    w = app.seq
    req = os.path.join(LOG_DIR, "walkseq_request.txt")
    w.editor_text = "u\nwait 0.3\nl\nwait 0.6"
    with open(req, "w", encoding="utf-8") as f:
        f.write("runs=1\n")
    ok1 = wait_for(lambda: w.running, 5, 0)
    ok = ok1 and wait_for(lambda: not w.running, 30, 0)
    stf = os.path.join(LOG_DIR, "walkseq_status.txt")       # written just after the run ends
    wait_for(lambda: "completed" in open(stf, encoding="utf-8").read(), 2, 0)
    st = open(stf, encoding="utf-8").read()
    chk(ok and w.result.startswith("completed") and not os.path.isfile(req) and "completed" in st,
        "W17 a request file starts a run and the status file reports it")
    ok, status, lines = walkseq.check_text("wait 1\nfoo bar")
    chk(ok and "2 commands" in status, "W18 Check reads a sequence without running it: " + status)
    app.close()
    assert_group(chk, n0)

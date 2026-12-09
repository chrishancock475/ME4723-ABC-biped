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
                     "after_walk 0.3 pset p_trim -2", "on_lift 3 pset p_trim 0 ; pset k_knee 1", "wc", "wait 1.5", "s",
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
    seq2 = "\n".join(["stage stand", "u", "wait 0.5", "stage step 2: lift and carry", "wc", "wait 6", "s"])
    with app.lock:
        w.start(seq2, 3)
    wait_for(lambda: "line 6" in w.status_text, 15, 0)
    time.sleep(0.5)
    sim.fall()
    ok = wait_for(lambda: not w.running, 60, 0)
    chk(ok and w.result.startswith("FAILED") and "line 6" in w.result and "step 2: lift and carry" in w.result and "after the last w" in w.result,
        "W12 a fall ends the run and names the line, the stage and the time since w: " + w.result)
    chk(w.done == 1 and w.good == 0, "W13 a failed run ends the repeats (1 run done of 3 asked)")
    wait_for(lambda: os.path.isfile(os.path.join(w.run_dir, "summary.txt")), 3, 0)   # (written just after running drops)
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


def test_reboot_waits_for_ev_up():
    """W16b (2026-12-04 09:04, first run from the MATLAB app on the robot): after reboot Windows kept the old link and the
    old LOCKED for about 10 s; the op must wait for the robot's own "ev up <s>" (asking with i every 3 s), not the link."""
    n0 = len(chk.lines)
    app, sim = _app()
    w = app.seq
    real_send = sim.send
    sent = []

    def stale_send(line):           # the reboot is answered but nothing restarts: the link and LOCKED stay as they were
        sent.append(line)
        if line.strip() == "reboot":
            with sim._lock:
                sim._reply(True, "reboot")
            return
        real_send(line)

    sim.send = stale_send
    try:
        with app.lock:
            started = w.start("reboot\nwait 0.1", 1)
        time.sleep(13.5)
        chk(started and w.running and sent.count("i") >= 2,
            "W16b a link that still says LOCKED after reboot is not taken for 'back'; i is asked every 3 s (%d i)" % sent.count("i"))
        with sim._lock:
            sim._emit("ev up 2.5 software")
        ok = wait_for(lambda: not w.running, 10, 0)
        L = open(os.path.join(w.run_dir, "run_log.txt"), encoding="utf-8").read()
        chk(ok and w.result.startswith("completed") and "the robot is back (up for 2.5 s)" in L,
            "W16c the robot's own 'ev up 2.5' ends the wait: " + w.result)
    finally:
        sim.send = real_send
    assert_group(chk, n0)


def test_gyro_refused_is_asked_again():
    """W18, W19 (2026-12-04 09:08 on the robot: a hand moved it during the start-up g and the whole run ended there):
    "err g moving" is asked again 3 s later, up to 4 tries in all; the 4th refusal fails the run."""
    n0 = len(chk.lines)
    app, sim = _app()
    w = app.seq
    app.send("r")
    wait_for(lambda: app.robot_state == "LOCKED", 5, 0)
    sim.gyro_moved = 2
    with app.lock:
        w.start("g\nwait 0.2", 1)
    ok = wait_for(lambda: not w.running, 40, 0)
    L = open(os.path.join(w.run_dir, "run_log.txt"), encoding="utf-8").read()
    chk(ok and w.result.startswith("completed") and L.count("> g") == 3 and "try 3 of 4" in L,
        "W18 a gyro calibration refused twice (robot moved) is asked again and the run goes on: " + w.result)
    sim.gyro_moved = 4
    with app.lock:
        w.start("g", 1)
    wait_for(lambda: not w.running, 60, 0)
    sim.gyro_moved = 0
    chk(w.result.startswith("FAILED") and "err g moving" in w.result, "W19 after four refusals the run fails at the g: " + w.result)
    assert_group(chk, n0)


def test_step_sequencer():
    """W20-W23 (2026-12-04): the firmware's step sequencer (w N) and wait_event."""
    n0 = len(chk.lines)
    app, sim = _app()
    w = app.seq
    bad = []
    for f in ["phase0_hold_right_held.txt", "phase0_hold_left_held.txt", "phase2_stop_and_go.txt"]:
        _, e = walkseq.parse(open(os.path.join(paths.seq_dir(), f), encoding="utf-8").read())
        if e:
            bad.append(f + ": " + e[0])
    chk(not bad, "W20 the plan's sequences read without mistakes" + "".join(" | " + b for b in bad))
    with app.lock:
        w.start(chr(10).join(["u", "wait 0.3", "w 3", "wait_event ev seq done 40", "l", "wait 0.5"]), 1)
    ok = wait_for(lambda: not w.running, 60, 0)
    L = open(os.path.join(w.run_dir, "run_log.txt"), encoding="utf-8").read()
    chk(ok and w.result.startswith("completed") and L.count("ev seq step") == 3 and "seen: ev seq done 3" in L,
        "W21 w 3 runs three steps and wait_event sees the sequence end: " + w.result)
    app.send("r")
    wait_for(lambda: app.robot_state in ("LOCKED", "HOLD"), 5, 0)
    sim.seq_fail_settle = 2
    with app.lock:
        w.start(chr(10).join(["u", "wait 0.3", "w 4", "wait_event ev seq done 40", "l"]), 1)
    wait_for(lambda: not w.running, 60, 0)
    sim.seq_fail_settle = 0
    chk(w.result.startswith("FAILED") and "did not settle" in w.result and "after 1 step(s)" in w.result and "after the last w" in w.result,
        "W22 a sequence that does not settle fails the run, with the steps done and the time since its last step: " + w.result)
    app.send("l")
    time.sleep(0.3)
    with app.lock:
        w.start(chr(10).join(["u", "wait 0.3", "wait_event ev never 1"]), 1)
    wait_for(lambda: not w.running, 20, 0)
    chk(w.result.startswith("FAILED") and "no 'ev never'" in w.result, "W23 wait_event fails the run when the line does not come: " + w.result)
    assert_group(chk, n0)


def test_stand_side():
    """W24-W27 (2026-12-05): the robot's default stand side read with i ("start R|L now R|L"), shown in the top bar, and
    Left / Right leg straight follow the stand the robot is in."""
    n0 = len(chk.lines)
    app, sim = _app()
    app.send("l")
    time.sleep(0.3)
    app.send("i")
    wait_for(lambda: app.start_side == "R", 5, 0)
    time.sleep(0.3)
    chk(app.start_side == "R" and app.stand_side == "R" and "right foot ahead" in app.batt_text(),
        "W24 the app reads the default stand side from the status line and shows it: " + app.batt_text())
    app.send("pset start_r 0")
    time.sleep(0.3)
    app.send("i")
    wait_for(lambda: app.start_side == "L", 5, 0)
    time.sleep(0.3)
    chk(app.start_side == "L" and "left foot ahead" in app.batt_text(), "W25 after start_r 0 the app shows left foot ahead: " + app.batt_text())
    app.send("l")
    time.sleep(0.3)
    app.leg_straight("L")
    okl = wait_for(lambda: sim.cal_q == [0, 0, -15, 0], 6, 0)
    app.leg_straight("R")
    okr = wait_for(lambda: sim.cal_q == [15, 0, 0, 0], 6, 0)
    chk(okl and okr, "W26 left foot ahead: left leg straight with the right thigh back, right leg straight with the left thigh forward (%s)" % sim.cal_q)
    app.send("pset start_r 1")
    time.sleep(0.3)
    app.leg_straight("L")
    okl = wait_for(lambda: sim.cal_q == [0, 0, 15, 0], 6, 0)
    app.leg_straight("R")
    okr = wait_for(lambda: sim.cal_q == [-15, 0, 0, 0], 6, 0)
    chk(okl and okr and app.stand_side == "R",
        "W27 right foot ahead: left leg straight with the right thigh forward, right leg straight with the left thigh back (%s)" % sim.cal_q)
    app.send("l")
    time.sleep(0.3)
    assert_group(chk, n0)


def _run_log(w) -> str:
    try:
        with open(os.path.join(w.run_dir, "run_log.txt"), encoding="utf-8") as f:
            return f.read()
    except OSError:
        return ""


def test_walk_button():
    """W28-W30 (2026-12-05): the Drive tab's Walk runs sequences/walk_button.txt (settings, settle, plain w = steps
    until s); Stop ends the walk after the step under way and leaves the robot standing, unlocked."""
    import re
    n0 = len(chk.lines)
    app, sim = _app()
    w = app.seq
    app.send("h"); time.sleep(0.6); app.send("l"); time.sleep(0.4); app.send("u")
    wait_for(lambda: app.robot_state == "STANDING", 6, 0)
    app.walk()
    ok_w = w.running
    ok_s2 = wait_for(lambda: "ev seq step 2" in _run_log(w), 60, 0)
    app.stop_walk()
    ok_e = wait_for(lambda: not w.running, 40, 0)
    lw = _run_log(w)
    chk(ok_w and ok_s2 and ok_e and w.result.startswith("completed") and lw.count("ev seq done") >= 1 and not app.locked
        and "> pset phi_fin 0.5" in lw,
        "W28 Walk on the Drive tab sends the walk settings and steps until Stop; Stop ends it after the step, standing and unlocked: " + w.result)
    app.walk(); time.sleep(1.5); app.stop_walk(); time.sleep(0.5)
    chk(not w.running and w.result.startswith("stopped") and not app.locked and not re.search(r"> w\s", _run_log(w)),
        "W29 Stop before the walk has begun ends Walk's sequence without a w and without locking: " + w.result)
    app.walk(); time.sleep(0.3); r1 = w.run_dir; app.walk(); time.sleep(0.3)
    chk(w.running and w.run_dir == r1, "W30 a second Walk while its sequence runs does not start another run")
    app.stop_walk(); time.sleep(0.5); app.send("l"); time.sleep(0.4)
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
    chk(ok and "2 commands" in status, "WP1 (Python only) Check reads a sequence without running it: " + status)
    app.close()
    assert_group(chk, n0)

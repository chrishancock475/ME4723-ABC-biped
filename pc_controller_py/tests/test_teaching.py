"""Port of pc_controller/tests/test_teaching.m: Robot view (kinematics, foot tabs and margins, gait plan playback,
sandbox), Recorder (fetch, decode, re-asks, frequencies, files) and Trial log, against the simulated robot.
Results -> tests/results_teaching.txt."""
from __future__ import annotations

import glob
import math
import os
import re
import shutil
import subprocess
import sys
import tempfile
import time

from _util import Checks, assert_group, wait_for

from biped_app import paths, recorder, robotview, triallog
from biped_app.core import build
from biped_app.simlink import SimLink

chk = Checks("teaching")
S: dict = {}
LOG_DIR = os.path.join(tempfile.gettempdir(), "biped_teach_test_py")
REPO = paths.repo_root()


def _app():
    if "app" not in S:
        if os.path.isdir(LOG_DIR):
            shutil.rmtree(LOG_DIR)
        sim = SimLink()
        app = build(sim, LOG_DIR, seq_dir=tempfile.mkdtemp(prefix="biped_seq_"))
        app.connect()
        wait_for(lambda: app.robot_state == "LOCKED", 3)
        S["sim"], S["app"] = sim, app
    return S["app"], S["sim"]


def test_kinematics():
    n0 = len(chk.lines)
    P = robotview.load_plan(os.path.join(REPO, "analysis", "results_bal_Bd48", "viewer_data.json"))
    S["P"] = P
    chk(len(P["t"]) == 640 and abs(P["Tc"] - 6.96) < 0.01 and abs(P["step"] - 48) < 1e-6,
        "V1 gait plan Bd48 read: %d rows, cycle %.2f s, step %.0f mm" % (len(P["t"]), P["Tc"], P["step"]))
    supp = P["supp"]
    iL = next(i for i in range(len(supp) - 1) if supp[i] == 0 and supp[i + 1] == 1)
    S["iL"] = iL
    cL = [robotview.solve(P["pitch"][i], 0, P["q"][i])["contact"][0] for i in range(len(P["t"]))]
    lo = min(cL[i] for i in range(len(supp)) if supp[i] == 1)
    chk(abs(lo - (-20.4)) < 0.3, "V2 plan, on the left foot: the contact goes back to %+.1f mm (the planner's summary: -20.4)" % lo)
    chk(abs((lo + 22.9) - 2.4) < 0.3, "V3 smallest margin to the rear end of the tab %.1f mm (summary: 2.4)" % (lo + 22.9))
    iT = next(i for i in range(len(supp) - 1) if supp[i] == 1 and supp[i + 1] == 0)
    s = robotview.solve(P["pitch"][iT], 0, P["q"][iT])
    chk(abs(s["contact"][0] - 25.5) < 1.0, "V4 plan touch-down: the standing foot's contact is %+.1f mm (summary: +25.5)" % s["contact"][0])
    qh, qk, ok = robotview.ik(0, -100 * math.sqrt(3))
    chk(ok and abs(qh - 30) < 1e-6 and abs(qk + 60) < 1e-6, "V5 inverse kinematics (0, -173.2) -> hip %+.1f, knee %+.1f deg" % (qh, qk))
    s = robotview.solve(0, 0, [qh, qk, qh, qk])
    chk(math.hypot(s["foot"][0][0], s["foot"][0][1] + 100 * math.sqrt(3)) < 1e-6, "V6 forward kinematics gives the same point back")
    chk(not robotview.ik(0, -205)[2], "V7 a point 205 mm away is reported out of reach")
    s = robotview.solve(2, 0, [7.5, 0, -7.5, 0])
    chk(abs(s["contact"][0] - (-200 * (7.5 - 2) * math.pi / 180 - 1.68)) < 0.01,
        "V8 contact = -200 mm x (hip + knee - pitch) - 1.68 mm: %.2f mm" % s["contact"][0])
    assert_group(chk, n0)


def test_robot_view_tab():
    n0 = len(chk.lines)
    app, sim = _app()
    P, iL = S["P"], S["iL"]
    v = robotview.ViewState(app)
    S["v"] = v
    app.view_open = lambda: v.is_live()            # the tab is shown
    ok = wait_for(lambda: not any(math.isnan(x) for x in app.joint_q) and (v.update_live() or v.last is not None), 5)
    chk(ok, "V9 live: the robot's joint angles arrive and the picture is drawn")
    chk("margin" in v.last and "tab" in v.text, "V10 live: the text gives the contact's margin to the foot tab")
    v.set_mode("plan")
    chk(v.plan is not None and v.plan["name"] == "results_bal_Bd48" and "GAIT PLAN" in v.text, "V11 Gait plan: the default plan (Bd48) loads by itself")
    v.set_plan_time(P["t"][iL + 40])
    m1 = v.last
    chk(sum(m1["on"]) == 1 and m1["on"][0] and m1["margin"][0] > 0, "V12 Gait plan in the lift: on the left foot only, %.1f mm inside its tab" % m1["margin"][0])
    rear1 = m1["rear"][0]
    v.set_tab((-26.9, 14.7))
    chk(abs((v.last["rear"][0] - rear1) - 4) < 1e-9, "V13 shins with the tab 4 mm to the heel: rear margin %.1f -> %.1f mm" % (rear1, v.last["rear"][0]))
    v.set_tab((-22.9, 18.7))
    t1 = v.plan_t
    v.play()
    for _ in range(20):
        v.on_play_tick(); time.sleep(0.06)
    tq = v.plan_t
    v.pause(); time.sleep(0.3); v.on_play_tick()
    chk(tq != t1 and v.plan_t == tq and not v.playing, "V14 Play moves the plan on (%.2f -> %.2f s) and Pause holds it" % (t1, tq))
    txt = v.text
    time.sleep(1.0)
    v.update_live()
    chk(txt == v.text, "V15 while a plan is shown the live robot does not overwrite the picture")
    tx0 = open(app.log_file, encoding="utf-8").read()
    v.set_mode("sandbox")
    v.set_sandbox(0, 0, [30, -80, -5, 0])
    chk(v.last["on"][1] and not v.last["on"][0] and v.last["clear"][0] > 5, "V16 Sandbox: left leg folded -> left foot %.0f mm up, right foot on the ground" % v.last["clear"][0])
    v.ik_x, v.ik_y = 30, -170
    ok = v.sandbox_ik(1)
    chk(ok and math.hypot(v.last["foot"][0][0] - 30, v.last["foot"][0][1] + 170) < 0.2,
        "V17 Sandbox inverse kinematics: left foot put at (%.1f, %.1f) mm" % tuple(v.last["foot"][0]))
    v.ik_x, v.ik_y = 150, -150
    chk(not v.sandbox_ik(1), "V18 Sandbox: a point out of reach is refused")
    time.sleep(0.6)
    tx1 = open(app.log_file, encoding="utf-8").read()
    moved = re.findall(r',tx,"(?!k"|tq")[^"]*"', tx1[len(tx0):])
    chk(not moved, "V19 plan and sandbox sent no command to the robot (only keep-alives)")
    v.set_mode("live")
    chk(wait_for(lambda: (v.update_live() or True) and ("live from the robot" in v.text or "rest pose" in v.text), 4),
        "V20 back to Live: the robot's own pose is drawn again")
    chk(app.buttons()["EstopTop"], "V21 E-STOP stays in the top bar over every tab (top-bar button enabled)")
    assert_group(chk, n0)


def test_recorder():
    n0 = len(chk.lines)
    app, sim = _app()
    r = app.rec
    ln = recorder.encode_sample(37, 1, 2, 1, 70000, -3.21, 45.6, 1.5, [1, -2, 3, -4], [0.1, -0.2, 0.3, -0.4], 0.5, 0.25)
    T = recorder.decode([ln, recorder.encode_sample(38, 1, 2, 1, 70010, 0, 0, 0, [0] * 4, [0] * 4, 1, 0)])
    chk(len(ln) == 39 and T["pitch_deg"][0] == -3.21 and T["rate_dps"][0] == 45.6 and T["qRk"][0] == -4 and T["duRh"][0] == 0.3 and
        T["state"][0] == "RUN" and T["gait"][0] == "walking" and T["locked"][0] == 1 and T["gain"][0] == 0.5 and T["phase"][0] == 0.25
        and abs(T["t_s"][1] - 0.01) < 1e-12, "R1 a sample line decodes to the values that were encoded")
    code = ("import sys; sys.path.insert(0, r'%s'); import bb_fetch; s = bb_fetch.decode_line('%s'); "
            "print(s['i'], s['pitch_deg'], s['rate_dps'], s['q'][3], s['du'][2], s['state'], s['gait'], s['gain'])" % (paths.tests_dir(), ln))
    p = subprocess.run([sys.executable, "-c", code], capture_output=True, text=True)
    out = p.stdout.strip()
    chk(p.returncode == 0 and out == "37 -3.21 45.6 -4.0 0.3 RUN walking 0.5", "R2 tests/bb_fetch.py reads the same line the same way: " + out)
    tt = [i * 0.01 for i in range(256)]
    f, a = recorder.spectrum(tt, [3 * math.sin(2 * math.pi * 5.45 * x) + 0.5 * x + 2 for x in tt])
    i = int(a.argmax())
    chk(abs(f[i] - 5.45) < 0.1 and abs(a[i] - 3) < 0.2, "R3 spectrum of a 3 deg, 5.45 Hz sine: peak %.2f Hz, %.2f deg" % (f[i], a[i]))
    app.send("u"); wait_for(lambda: app.robot_state == "STANDING" and not app.locked, 2)
    with app.lock:
        refused = not r.fetch()
    chk(refused and "LOCKED" in r.status_text, "R4 unlocked robot: the app does not ask for the recording")
    app.rest(); wait_for(lambda: app.locked, 3)
    sim.bb_drop = list(range(40, 60)) + [200]
    with app.lock:
        started = r.fetch()
    chk(started and wait_for(lambda: not r.busy, 25), "R5 locked: the download runs and ends")
    chk(recorder.rows(r.data) == 256 and not r.missing, "R6 all 256 samples arrived although 21 were lost in the first pass (%d rows, %d missing)" % (recorder.rows(r.data), len(r.missing)))
    chk(abs(r.peak_hz - 5.45) < 0.25, "R7 the tilt rate's strongest frequency is found: %.2f Hz (the simulated shake is 5.45 Hz)" % r.peak_hz)
    bbf = glob.glob(os.path.join(LOG_DIR, "bb_*.csv"))
    chk(len(bbf) == 1, "R8 the fetched recording is saved next to the session log")
    if bbf:
        head = open(bbf[0], encoding="utf-8").readline().strip().split(",")
        A = recorder.open_file(bbf[0])
        chk(head == recorder.COLS and recorder.rows(A) == 256, "R9 the file has the columns of tests/bb_fetch.py")
        r.open_file(bbf[0])
        chk(recorder.rows(r.data) == 256 and abs(r.peak_hz - 5.45) < 0.25, "R10 the saved file opens again with the same result")
    real = os.path.join(paths.tests_dir(), "logs_cam", "first_walk_20261202_135105_bb.csv")
    if os.path.isfile(real):
        r.open_file(real)
        chk(recorder.rows(r.data) > 100 and not math.isnan(r.peak_hz),
            "R11 a recording from the real robot opens (%d samples; strongest frequency %.2f Hz)" % (recorder.rows(r.data), r.peak_hz))
    chk(wait_for(lambda: app.robot_state != "-" and not math.isnan(app.pitch), 2) and app.connected, "R12 the link and the telemetry carry on after the download")
    assert_group(chk, n0)


def test_trial_log():
    n0 = len(chk.lines)
    app, sim = _app()
    L = app.trials
    app.send("pset fade 0.15"); wait_for(lambda: app.last_reply == "ok pset", 3)
    chk(L.settings() == "fade=0.15", "L1 a constant changed in the app is noted for the log: " + L.settings())
    O = triallog.OUTCOMES
    L.add("stand 10 s", "tilt within 2 deg", O[0], False, "a.mp4", "")
    L.add("stand 10 s", "tilt within 2 deg", O[0], True, "b.mp4", 'steadied, "lightly"')
    L.add("stand 10 s", "tilt within 2 deg", O[2], False, "c.mp4", "")
    L.add("stand 10 s", "", triallog.NO_RESULT, False, "", "")
    L.add("other test", "", O[1], False, "", "")
    txt, n, good, touched = triallog.tally(L.rows, "Stand 10 s")
    chk(n == 3 and good == 1 and touched == 1, "L2 tally: " + txt)
    R = triallog.read_file(L.file)
    chk(R == L.rows and R[1][11] == 'steadied, "lightly"' and R[0][10] == "fade=0.15" and R[0][7] == "3.95",
        "L3 the file reads back as written (5 rows, quotes kept, battery and settings filled in)")
    try:
        L.add("x", "", "It worked", False, "", "")
        refused = False
    except ValueError:
        refused = True
    chk(refused and len(L.rows) == 5, "L4 an outcome that is not on the list is refused")
    chk(len(L.rows) == 5 and "1 of 3" in triallog.tally(L.rows, "stand 10 s")[0], "L5 the tab's rows and count: " + txt)
    sim2 = SimLink()
    app2 = build(sim2, LOG_DIR, seq_dir=tempfile.mkdtemp(prefix="biped_seq_"))
    chk(len(app2.trials.rows) == 5, "L6 the log is still there when the app is opened again")
    app2.close()
    app.close()
    assert_group(chk, n0)

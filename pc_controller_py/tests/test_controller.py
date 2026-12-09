"""Port of pc_controller/tests/test_controller.m: the acceptance checks (SPEC.md section 9), Tuning, wiring, Motors,
servo direction, Rest, Servo zeros, the Tests tab, the firmware update and the session log, against the simulated
robot. Run with pytest (in file order) or with tests/run_tests.py. Results -> tests/results_controller.txt."""
from __future__ import annotations

import os
import struct
import sys
import tempfile
import time

from _util import HERE, Checks, assert_group, wait_for

from biped_app import ota
from biped_app.core import build
from biped_app.params import param_info
from biped_app.simlink import SimLink

chk = Checks("controller")
S: dict = {}
LOG_DIR = os.path.join(HERE, "logs_test")


def _app():
    if "app" not in S:
        sim = SimLink()
        app = build(sim, LOG_DIR, seq_dir=tempfile.mkdtemp(prefix="biped_seq_"))
        S["sim"], S["app"] = sim, app
    return S["app"], S["sim"]


def test_drive_and_safety():
    n0 = len(chk.lines)
    app, sim = _app()
    # ---- how it looks (pc_controller/UI_DESIGN_SPEC.md); the E-STOP band and the window title: tests/test_ui.py
    chk(app.state_word() == "waiting for the robot" and app.state_colour(app.robot_state) == app.C_NEUTRAL and app.tilt_text() == "",
        "U1 before the first telemetry the state reads 'waiting for the robot' in the neutral colour, no tilt text (UI-ST-3)")
    app.connect()
    chk(wait_for(lambda: app.connected and app.robot_state == "LOCKED", 3), "1  connects and shows the robot LOCKED after power-up")
    b = app.buttons()
    chk(not b["Walk"] and not b["Home"] and b["Unlock"], "2a locked: Walk and Home greyed out, Unlock available")
    app.send("wc")
    chk(wait_for(lambda: app.last_reply == "err w locked", 1), "2b Walk while locked is refused by the robot: 'err w locked'")
    txt, refused = app.reply_words(app.last_reply)
    chk(refused and "err w locked" in txt and "refused: the robot is locked" in txt and app.last_reply == "err w locked",
        "U3 the refusal is shown in the caution colour with its reason in words (UI-SAF-12): " + txt)
    chk("simulated robot" in app.link_text(True) and app.link_colour() == app.C_NORMAL,
        "U4 the simulated robot is named in the link label (UI-SH-3; the window title: UI5): " + app.link_text(True))
    chk(app.state_word() == "LOCKED" and app.state_colour("LOCKED") == app.C_CAUTION, "U5 LOCKED is shown in the caution colour")
    app.send("u")
    chk(wait_for(lambda: app.robot_state == "STANDING" and not app.locked, 1.5), "3a Unlock -> STANDING, unlocked")
    b = app.buttons()
    chk(b["Walk"] and b["Home"] and not b["Unlock"], "3b unlocked: Walk / Home available, Unlock greyed")
    app.send("wc")
    chk(wait_for(lambda: app.robot_state == "WALKING", 2.5), "3c Walk -> STARTING then WALKING")
    chk(wait_for(lambda: app.last_reply == "ok w", 0.5), "3d Walk confirmed with 'ok w' (last reply: %s)" % app.last_reply)
    chk(not app.reply_words(app.last_reply)[1], "U6 an accepted command is shown in the normal text colour")
    app.send("s")
    chk(wait_for(lambda: app.robot_state == "STANDING", 4), "3e Stop -> finishes the step and STANDING")
    sim.set_at_home(False)
    app.send("home")
    saw = wait_for(lambda: app.robot_state == "HOMING", 2)
    chk(saw and wait_for(lambda: app.robot_state == "STANDING" and app.last_event == "home_done", 6), "3f Home -> HOMING, then STANDING with 'ev home_done'")
    app.send("home")
    chk(wait_for(lambda: app.last_event == "home_done" and app.robot_state == "STANDING", 1), "3g Home when already home: confirmed at once")
    app.send("back")
    chk(wait_for(lambda: app.last_reply == "err back not_available", 1) and not app.buttons()["Back"], "3h Back up is hidden and refused (stretch goal)")
    tE = time.monotonic()
    app.estop()
    ok = wait_for(lambda: app.robot_state == "LIMP" and app.locked, 1)
    chk(ok and time.monotonic() - tE < 0.5, "4a E-STOP -> LIMP and LOCKED (shown after %.2f s; the robot acts on receipt)" % (time.monotonic() - tE))
    b = app.buttons()
    chk(b["Reset"] and not b["Walk"], "4b after E-STOP only Reset / Stop / E-STOP are available")
    app.send("r")
    chk(wait_for(lambda: app.robot_state == "LOCKED", 1), "4c Reset -> LOCKED in the home pose")
    app.send("u"); wait_for(lambda: app.robot_state == "STANDING", 1.5)
    app.send("wc"); wait_for(lambda: app.robot_state == "WALKING", 2.5)
    sim.drop_link()
    chk(wait_for(lambda: not app.connected, 1) and sim.locked, "5a link lost while walking: app shows NOT CONNECTED, robot stops and locks")
    chk(wait_for(lambda: app.connected and app.robot_state == "LOCKED", 6), "5b app reconnects by itself and shows the robot LOCKED")
    sim2 = SimLink()
    S["sim2"] = sim2
    sim2.connect()
    sim2.send("u")
    chk(wait_for(lambda: not sim2.locked, 0.3), "5c (robot rule) unlocked by the PC")
    time.sleep(2.0); un2 = not sim2.locked; time.sleep(1.5)
    chk(un2 and sim2.locked, "5d (robot rule) no keep-alive for 3 s -> locks itself (still unlocked at 2.3 s, locked at 3.8 s)")
    sim2.close()
    app.send("u"); wait_for(lambda: not app.locked, 1.5); time.sleep(4.0)
    chk(not app.locked and not sim.locked, "5e the app's 1 s keep-alive keeps an idle unlocked robot unlocked for 4 s")
    sim.batt = 3.40; wait_for(lambda: app.batt < 3.5, 1); time.sleep(0.4)
    chk(app.batt_colour() == app.C_CAUTION and app.batt_warning() and app.batt_text().startswith("battery low: 3.40 V"),
        "8a battery 3.40 V shown as low: caution colour, bold, in words (%s)" % app.batt_text())
    sim.batt = 3.30; wait_for(lambda: app.batt < 3.35, 1); time.sleep(0.4)
    chk(app.batt_colour() == app.C_DANGER and "battery critical: 3.30 V, stop and charge" in app.batt_text(),
        "8c battery 3.30 V shown as critical: danger colour, in words (UI-ST-6)")
    sim.batt = 3.90; wait_for(lambda: app.batt > 3.5, 1); time.sleep(0.4)
    chk(app.batt_colour() == app.C_TEXT and app.batt_text().startswith("battery: 3.90 V"), "8b battery 3.90 V shown normally")
    sim.mute = True
    app.send("wc")
    chk(wait_for(lambda: app.last_reply.startswith("no reply"), 1.5), "no reply within 0.5 s is shown as 'no reply'")
    sim.mute = False
    app.send("wc"); wait_for(lambda: app.robot_state == "WALKING", 2.5)
    sim.fall()
    chk(wait_for(lambda: app.robot_state == "FALLEN" and app.locked and app.buttons()["Reset"], 1), "6  a fall shows FALLEN, LOCKED, Reset available")
    app.send("r")
    chk(wait_for(lambda: app.robot_state == "LOCKED", 1), "6b Reset after the fall -> LOCKED")
    assert_group(chk, n0)


def test_tuning():
    n0 = len(chk.lines)
    app, sim = _app()
    app.open_tuning()
    ok = wait_for(lambda: len(app.param_names) == 38 and app.params_status in ("saved", "unsaved") and len(app.tuning_rows()) == 38, 3)
    chk(ok, "T1 Tuning window reads every control constant from the robot (%d values, %d table rows, status '%s')" % (
        len(app.param_names), len(app.tuning_rows()), app.params_status))
    chk(abs(app.params["kp_h"] - (-0.100845)) < 1e-6, "T2 values arrive exactly (kp_h -0.100845)")
    app.send("l"); wait_for(lambda: app.locked, 1)
    app.edit_param("kp_h", -0.125); app.edit_param("fall_p", 50)
    chk("2 edit(s) not sent" in app.tuning_status() and app.edited, "T3 edits are marked 'not sent' until the robot confirms them")
    app.send_changes()
    chk(wait_for(lambda: not app.edited and app.params["kp_h"] == -0.125 and app.params["fall_p"] == 50, 3) and sim.param("kp_h") == -0.125,
        "T4 Send changes -> the robot takes both values and confirms them (edited left: %d, kp_h %g, fall_p %g, robot kp_h %g)" % (
            len(app.edited), app.params["kp_h"], app.params["fall_p"], sim.param("kp_h")))
    chk(app.params_status == "unsaved" and "CHANGED" in app.tuning_status(), "T5 shown as changed-but-not-saved")
    app.edit_param("fall_p", 500); app.send_changes()
    chk(wait_for(lambda: app.last_reply == "err pset out_of_range", 3) and sim.param("fall_p") == 50, "T6 out-of-range value refused by the robot, old value kept")
    app.send("u"); wait_for(lambda: not app.locked, 1.5)
    app.send("psave")
    chk(wait_for(lambda: app.last_reply == "err psave lock_first", 3), "T7 Save refused while unlocked ('lock first')")
    app.send("l"); wait_for(lambda: app.locked, 1)
    app.send("psave")
    chk(wait_for(lambda: app.last_reply == "ok psave", 3) and app.params_status == "saved", "T8 Save on robot while locked -> 'ok psave', shown as saved")
    sim.restart(); app.send("plist"); time.sleep(0.5)
    chk(wait_for(lambda: app.params["kp_h"] == -0.125 and app.params_status == "saved", 3), "T9 after a power cycle the robot starts with the saved values")
    app.send("pdef")
    chk(wait_for(lambda: app.params["kp_h"] == -0.100845 and app.params_status == "unsaved", 3), "T10 config.h values -> the robot's defaults, not saved")
    app.send("pload")
    chk(wait_for(lambda: app.params["kp_h"] == -0.125 and app.params_status == "saved", 3), "T11 Undo to saved -> back to the saved values")
    xf = os.path.join(tempfile.gettempdir(), "biped_config_test_py.txt")
    L = app.export_config(xf)
    txt = open(xf, encoding="utf-8").read()
    chk("const float PID_KP[2] = {-0.125f, 0.000486f};" in txt and "const float FALL_PITCH_DEG = 50f;" in txt and
        "const float SERVO_ZERO_US[4] = {1361, 2000, 1639, 1000};" in txt, "T12 Export writes the config.h lines (%d lines)" % len(L))
    app.tuning_cmd("cal")
    chk(wait_for(lambda: not app.last_reply.startswith("no reply"), 1) and any("> cal" in s for s in app.tune_log),
        "T13 calibration command box sends the command, no false 'no reply'")
    ro = [app.edit_param(n, 1500) for n in ("zero0", "rev_rk", "con_lh")]
    chk(ro == [False, False, False] and not app.edited and "read-only here" in app.last_reply,
        "T15 zero*, rev_* and con_* rows are read-only in the Tuning table, pointing to their own screen: %s" % app.last_reply)
    # wiring and centring
    app.send("h"); time.sleep(0.3); app.send("plist"); time.sleep(0.5)
    chk(wait_for(lambda: app.conn_pick == [1, 2, 3, 4], 3), "W1 wiring drop-downs show the robot's map (C1-C4)")
    app.apply_wiring([3, 2, 1, 4])
    chk(wait_for(lambda: sim.param("con_lh") == 3 and sim.param("con_rh") == 1 and app.conn_pick == [3, 2, 1, 4], 3),
        "W2 Apply wiring: left hip -> C3, right hip -> C1 on the robot, read back into the drop-downs")
    chk(wait_for(lambda: any("map: left hip C3" in s for s in app.tune_log), 2), "W3 the robot's new map is printed in the log")
    chk(not app.apply_wiring([1, 1, 2, 3]) and sim.param("con_lk") == 2, "W4 two joints on one connector: refused in the app, nothing sent")
    app.send("pset con_lh 2")
    chk(wait_for(lambda: app.last_reply == "err pset use_map_command", 3), "W5 pset of a connector is refused (map keeps the wiring valid)")
    app.send("u"); wait_for(lambda: not app.locked, 1.5)
    app.send("center")                          # Motors: Center all (Tuning's copy removed 2026-12-06)
    chk(wait_for(lambda: app.robot_state == "CAL" and app.locked and app.last_reply == "ok center", 3), "W6 Center servos -> CAL (servos at mid travel), robot locked")
    app.send("h")                               # Motors: Leave (Tuning's copy removed 2026-12-06)
    chk(wait_for(lambda: app.robot_state == "LOCKED", 2), "W7 Leave -> back to the standing pose, LOCKED")
    assert_group(chk, n0)


def test_motors_direction_rest():
    n0 = len(chk.lines)
    app, sim = _app()
    app.open_motors()
    chk(wait_for(lambda: app.motor_rows()["rows"][2]["conn"] == "C1", 3),
        "M1 Motors window opens with one row per joint showing its connector (right hip on C1)")
    app.home_motor(2)
    chk(wait_for(lambda: app.robot_state == "CAL" and app.last_reply == "ok center" and sim.powered == [False, False, True, False], 3) and
        wait_for(lambda: any("CENTER right hip on C1" in s for s in app.tune_log), 2),
        "M2 Center Right hip -> only that servo powered at mid travel (on its mapped connector C1), the others limp")
    app.home_motor(1)
    chk(wait_for(lambda: sim.powered == [False, True, True, False], 3), "M3 Center Left knee next -> right hip stays, left knee joins it")
    app.set_motor(0, 30)
    chk(wait_for(lambda: sim.powered[0] and sim.motor_deg[0] == 30 and app.last_reply == "ok sa", 3) and app.motor_shown(0) == 30 and
        app.motor_rows()["rows"][0]["state"] == "+30 deg", "M4 slider Left hip to +30 deg -> robot servo at +30, powered, shown in the row")
    for d in range(-10, -61, -5):
        app.set_motor(2, d); time.sleep(0.03)
    chk(wait_for(lambda: sim.motor_deg[2] == -60, 2) and sim.motor_deg[0] == 30, "M5 a fast slider drag ends at its last value (-60); other motors unchanged")
    app.set_motor(3, 200)
    chk(wait_for(lambda: sim.motor_deg[3] == 85, 2) and app.motor_shown(3) == 85, "M6 values past the travel are clamped to 85 deg")
    app.send("center elbow")
    chk(wait_for(lambda: app.last_reply == "err center usage", 3), "M7 center with an unknown joint is refused")
    app.home_motor(None)
    chk(wait_for(lambda: all(sim.powered) and all(x == 0 for x in sim.motor_deg), 3) and all(app.motor_shown(k) == 0 for k in range(4)),
        "M8 Center all -> every servo at mid travel, sliders at 0")
    app.leave_motors()
    chk(wait_for(lambda: app.robot_state == "LOCKED" and all(sim.powered), 2), "M9 Leave -> every servo powered in the standing pose, LOCKED")
    L = app.export_config()
    chk("const uint8_t JOINT_CONNECTOR[4] = {3, 2, 1, 4};" in L, "W8 Export includes the wiring (JOINT_CONNECTOR)")
    chk(wait_for(lambda: app.motor_rows()["rows"][3]["rev_enabled"] and not app.motor_rows()["rows"][3]["rev"], 3),
        "D1 Reversed boxes follow the robot's rev_* values (all off)")
    app.set_reversed(3, True)
    chk(wait_for(lambda: sim.param("rev_rk") == 1 and app.params["rev_rk"] == 1 and app.motor_rows()["rows"][3]["rev"], 3),
        "D2 tick Reversed (right knee) -> robot rev_rk = 1, box stays ticked")
    app.set_reversed(3, False)
    chk(wait_for(lambda: sim.param("rev_rk") == 0 and not app.motor_rows()["rows"][3]["rev"], 3), "D3 untick -> rev_rk = 0")
    app.send("psave")                           # Motors window: Save on robot
    chk(wait_for(lambda: app.last_reply == "ok psave", 3), "D4 Motors window Save on robot -> 'ok psave'")
    chk("rest" in app.param_names and "rp_t" in app.param_names and param_info("rp_lh"), "D5 rest-pose values listed and described in Tuning")
    app.send("u"); wait_for(lambda: app.robot_state == "STANDING", 2)
    chk(app.buttons()["Rest"], "R1 Rest is available while standing")
    app.rest()
    chk(wait_for(lambda: app.robot_state == "LOCKED" and app.locked and sim.state == "HOLD", 3), "R2 Rest -> balance off, rest pose, LOCKED")
    app.send("u")
    chk(wait_for(lambda: app.robot_state == "STANDING" and not app.locked, 3), "R3 Unlock after Rest -> standing (balancing) again")
    app.send("l"); wait_for(lambda: app.locked, 2)
    assert_group(chk, n0)


def test_servo_zeros():
    n0 = len(chk.lines)
    app, sim = _app()
    chk(app.buttons()["EstopTop"], "Z1 the E-STOP of the top bar is available (it is drawn above the tabs, on every tab)")
    app.open_zeros()
    chk(wait_for(lambda: app.zeros4() == [1361, 2000, 1639, 1000] and app.zero_rows()["rows"][0]["now"] == "1361 us", 4),
        "Z2 opening the Servo zeros screen reads the robot's four zeros (no Read button since 2026-12-06)")
    t_read = app._zero_read_t; app._zero_read_t = -1e9; app.open_zeros()
    chk(app._zero_read_t == -1e9, "Z2b opening it again with the zeros known reads nothing")
    app._zero_read_t = t_read
    chk(len(app.zero_cfg) == 4 and all(600 < x < 2400 for x in app.zero_cfg) and [abs(x) for x in app.servo_dir] == [1, 1, 1, 1],
        "Z3 zeros and servo directions read from the firmware's config.h (%s, dir %s)" % (app.zero_cfg, app.servo_dir))
    app.send("pset start_r 0")     # Z4-Z6 are the left-foot-ahead stand (test_walkseq W26-W27 cover both stands)
    time.sleep(0.3)
    app.leg_straight("L")
    chk(wait_for(lambda: sim.state == "CAL" and sim.cal_q == [0, 0, -15, 0] and app.robot_state == "CAL", 4),
        "Z4 Left leg straight -> calibration pose, left hip and knee at 0, right thigh 15 deg back")
    app.leg_straight("R")
    chk(wait_for(lambda: sim.cal_q == [15, 0, 0, 0], 4), "Z5 Right leg straight -> right hip and knee at 0, left thigh 15 deg forward")
    time.sleep(1.5)                # after the last queued q of Z5 (leg straight sends one command per 0.25 s)
    app.send("q 0 5")
    chk(wait_for(lambda: app.last_reply == "err q tabs", 2) and sim.cal_q == [15, 0, 0, 0], "Z6 (robot rule) hips closer than 15 deg are refused: 'err q tabs'")
    z0 = 1361
    d1 = app.joint_dir(0)
    app.nudge_zero(0, 1); app.nudge_zero(0, 1)
    r = lambda x: int(x + 0.5) if x >= 0 else -int(-x + 0.5)
    want = r(r(z0 + d1 * app.US_PER_DEG) + d1 * app.US_PER_DEG)
    chk(wait_for(lambda: sim.param("zero0") == want and app.params["zero0"] == want, 3),
        "Z7 two quick 'forward 1 deg' clicks add up (left hip zero %d -> %d us)" % (z0, want))
    app.nudge_zero(1, -0.2)                     # the left knee's 'back 0.2 deg' button
    chk(wait_for(lambda: sim.param("zero1") == r(2000 - app.joint_dir(1) * 0.2 * app.US_PER_DEG), 3),
        "Z8 the 'back 0.2 deg' button of the left knee changes its zero by 2 us the right way")
    app.set_zero(3, 5000)
    chk(wait_for(lambda: sim.param("zero3") == 2400, 3), "Z9 a typed zero is clamped to the servo's range (2400 us)")
    app.set_zero(3, 1000); wait_for(lambda: sim.param("zero3") == 1000 and app.params.get("zero3") == 1000, 3)   # (the app's copy too)
    zf = os.path.join(tempfile.gettempdir(), "biped_zeros_test_py.txt")
    if os.path.isfile(zf):
        os.remove(zf)
    ztxt = app.save_zeros_for_firmware(zf)
    zline = "const float SERVO_ZERO_US[4] = {%d, %d, 1639, 1000};" % (want, sim.param("zero1"))
    chk(os.path.isfile(zf) and zline in open(zf, encoding="utf-8").read() and "left hip" in ztxt and any(zline in s for s in app.zero_out)
        and "Upload the firmware" in app.clipboard_request, "Z10 Save for firmware writes the config.h line (%s) with the change per joint" % zline)
    app.zeros_to_config()
    chk(wait_for(lambda: [sim.param("zero%d" % k) for k in range(4)] == [round(x) for x in app.zero_cfg], 4),
        "Z11 Back to config.h -> the robot's zeros equal the firmware's")
    app.send("h")                               # Servo zeros tab: Rest pose
    chk(wait_for(lambda: app.robot_state == "LOCKED" and sim.state == "HOLD", 3), "Z12 Rest pose leaves the calibration pose, LOCKED")
    assert_group(chk, n0)


def test_tests_tab():
    n0 = len(chk.lines)
    app, sim = _app()
    from biped_app import paths
    T = app.tests
    chk(len(T) >= 12 and all(os.path.isfile(os.path.join(paths.tests_dir(), t.script)) for t in T),
        "X1 the Tests tab lists %d tests and every script exists" % len(T))
    chk(T[1].args == "joints" and "HOLD" in T[1].needs, "X2 a test has its set-up, what happens and its options")
    chk(not app.run_test(0) and not app.test_running and "real robot" in app.last_reply, "X3 with the simulated robot a test is refused ('needs the real robot')")
    app.quick("wig s")
    chk(wait_for(lambda: sim.settles == 1 and app.last_reply == "ok wig", 3), "X4 quick check 'Settle (standing)' sends wig s; the robot does the move")
    app.quick("wig auto 0")
    chk(wait_for(lambda: sim.shake_auto == 0, 3), "X5 quick check 'Auto settle off' -> level 0 on the robot")
    app.quick("wig auto 5"); wait_for(lambda: sim.shake_auto == 5, 3)
    py = [sys.executable, "-u", "-c"]
    okX = app.run_external("runner check", py + ["import time; print(123456, flush=True); time.sleep(2.5); print(654321)"])
    chk(okX and app.test_running and not app.connected, "X6 a running test: the app is disconnected, Run greyed out, Stop available")
    chk(wait_for(lambda: "123456" in app.test_output and app.test_running, 3), "X7 the test's output appears while it runs")
    chk(wait_for(lambda: not app.test_running and app.test_exit == 0 and "654321" in app.test_output and app.connected, 12) and
        any("654321" in s for s in app.test_output_lines()), "X8 when the test ends: exit code 0, full output shown, the app connected again")
    app.run_external("stop check", py + ["import time; print(111, flush=True); time.sleep(60)"])
    wait_for(lambda: "111" in app.test_output, 4)
    tS = time.monotonic()
    app.stop_test()
    chk(wait_for(lambda: not app.test_running and app.connected and sim.state == "LIMP", 10) and time.monotonic() - tS < 14 and
        "STOPPED" in app.test_status, "X9 Stop + E-STOP: the script is stopped, the app reconnects and the robot goes LIMP (%.1f s)" % (time.monotonic() - tS))
    app.send("r"); wait_for(lambda: app.robot_state == "LOCKED", 3)
    assert_group(chk, n0)


def _fake_program(n, sp, rv):
    b = bytearray(int(k ** 1.3) % 251 for k in range(n))
    b[0:8] = struct.pack("<II", sp, rv)
    return bytes(b)


def _ota_try(app, sim, data, begin, pieces=None):
    r = app.ota_cmd(begin, 2)
    if r != "ok ota":
        return r
    if pieces is None:
        pieces = [(data[o:o + 128], o) for o in range(0, len(data), 128)]
    for d, o in pieces:
        sim.write_data(struct.pack("<I", o) + d)
    return app.ota_cmd("ota end", 3)


def test_firmware_update():
    n0 = len(chk.lines)
    app, sim = _app()
    raw = _fake_program(110000, 0x20008000, 0x2000 + 0x1A5)
    binf = os.path.join(tempfile.gettempdir(), "biped_fw_ok_py.bin")
    open(binf, "wb").write(raw)
    app.send("ver")
    chk(wait_for(lambda: app.fw_version.startswith("ver biped_walker_pid 116996 12345678"), 2), "F1 ver: the robot reports its program (name, size, CRC, build)")
    app.send("u"); wait_for(lambda: not app.locked, 1.5)
    chk(app.ota_cmd("ota begin 100 1000 0 0", 2) == "err ota lock_first", "F2 an update is refused while the robot is unlocked")
    app.send("l"); wait_for(lambda: app.locked, 1)
    info = app.update_firmware(binf)
    fw = app.fw_version.split()
    chk(info["ok"] and sim.updates == 1 and sim.fw_size == 110000 and len(fw) >= 4 and fw[2] == "110000",
        "F3 update installs the program, the robot restarts and reports it (%s; %.0f s, %d -> %d bytes)" % (app.fw_version, info["seconds"], info["bytes"], info["packed"]))
    chk(app.connected and app.locked and sim.param("kp_h") == -0.125, "F4 after the update: reconnected, LOCKED, saved control constants kept")
    pk = ota.lzss_pack(raw)
    cc, rc = ota.crc32(pk), ota.crc32(raw)
    begin = lambda p, r_: "ota begin %x %x %08x %08x" % (len(p), len(r_), ota.crc32(p), ota.crc32(r_))
    bad = bytearray(pk)
    bad[499] ^= 1
    chk(_ota_try(app, sim, bytes(bad), "ota begin %x %x %08x %08x" % (len(pk), len(raw), cc, rc)) == "err ota bad_crc" and sim.updates == 1,
        "F5 a corrupted transfer is rejected (bad_crc); the old program keeps running")
    chk(_ota_try(app, sim, pk, "ota begin %x %x %08x %08x" % (len(pk), 230000, cc, rc)) == "err ota too_big", "F6 a program too big for the update area is refused (too_big)")
    r2 = _fake_program(20000, 0, 0)
    p2 = ota.lzss_pack(r2)
    chk(_ota_try(app, sim, p2, begin(p2, r2)) == "err ota not_a_program", "F7 a file that is not a program (bad vector table) is rejected (not_a_program)")
    r3 = _ota_try(app, sim, None, "ota begin %x %x %08x %08x" % (len(pk), len(raw), cc, rc), [(pk[0:128], 0), (pk[256:384], 256)])
    chk(r3 == "err ota gap" and sim.updates == 1, "F8 a missing piece is detected (%s); nothing is installed" % r3)
    chk(ota.lzss_unpack(pk, len(raw)) == raw, "F9 the Python LZSS packer's output decodes back to the program (reference decoder)")
    assert_group(chk, n0)


def test_keys_and_session_log():
    n0 = len(chk.lines)
    app, sim = _app()
    app.send("u"); wait_for(lambda: app.robot_state == "STANDING", 1.5)
    app.key("w", drive_tab=False)
    time.sleep(0.6)
    chk(app.robot_state == "STANDING", "keys: drive keys do nothing outside the Drive tab")
    app.key("escape", drive_tab=False)
    chk(wait_for(lambda: app.robot_state == "LIMP", 1), "keys: Esc = E-STOP (on any tab)")
    app.send("r"); wait_for(lambda: app.robot_state == "LOCKED", 2)
    app.key("u", drive_tab=True)
    chk(wait_for(lambda: app.robot_state == "STANDING", 2), "keys: U = Unlock on the Drive tab")
    app.key("space", drive_tab=True)
    app.key("p", drive_tab=True)
    chk(wait_for(lambda: app.robot_state == "LOCKED", 3), "keys: P = Rest on the Drive tab")
    logf = app.log_file
    app.close()
    txt = open(logf, encoding="utf-8").read()
    nl = txt.count("\n")
    import re
    chk(nl > 100 and ",tx," in txt and ",rx," in txt and re.search(r',rx,"T[A-Z][01],', txt),
        "7  session log written (%d lines: commands, replies, telemetry)" % nl)
    if os.environ.get("BIPED_BLE_TEST") == "1":       # scans the radio: only when asked (never connects to a robot)
        from biped_app.blelink import BleLink
        link = BleLink()
        app3 = build(link, LOG_DIR)
        app3.robot_name = "ABC-Biped-absent-test"
        app3.connect()
        chk(not app3.connected, "real BLE link with no robot of that name: reports 'not connected' cleanly")
        app3.close()
    assert_group(chk, n0)

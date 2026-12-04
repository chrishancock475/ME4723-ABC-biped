"""Port of pc_controller/tests/test_imu_cal.m: the IMU calibration steps against the simulated robot (good run with
the gyro scale, a tilt too small, a wrong sign). Results -> tests/results_imucal.txt."""
from __future__ import annotations

import os
import tempfile
import time

from _util import HERE, Checks, assert_group, wait_for

from biped_app.core import build
from biped_app.imucal import ImuCal
from biped_app.simlink import SimLink

chk = Checks("imucal")


def test_imu_calibration():
    n0 = len(chk.lines)
    link = SimLink()
    app = build(link, os.path.join(HERE, "logs_test"), seq_dir=tempfile.mkdtemp(prefix="biped_seq_"))
    w = ImuCal(app, confirm=lambda m: True)
    app.imu = w                                    # opened BEFORE connecting (as people do)
    time.sleep(0.5)
    chk(not w.buttons()["act"] and "Not connected" in w.note_text, "I1 opened before Connect: says not connected")
    app.connect(); time.sleep(1)
    chk(w.buttons()["act"] and w.note_text == "", "I1b after Connect: Hold enabled, note cleared")
    chk(w.step == 1, "I1c opens at step 1 (Get ready)")
    with app.lock: w.press()
    chk(wait_for(lambda: w.step == 2, 3), "I2 Hold (h) -> step 2")
    with app.lock: w.press()
    chk(wait_for(lambda: w.step == 3, 5), "I2b gyro bias (g) done -> step 3 (gyro scale)")
    link.turn_plan = [1, 0, 1, 2, 2, 3, 3]          # one mixed turn in between: must be ignored
    with app.lock: w.press()
    chk(wait_for(lambda: w.scale_done() and w.wait_for == "", 15), "I3 six good 90 deg turns, two per axis (a mixed turn ignored)")
    chk(all(len(w.turns_on(k)) == 2 for k in (1, 2, 3)), "I3b turns sorted onto X, Y, Z")
    with app.lock: w.press()
    chk(wait_for(lambda: w.step == 4, 4), "I3c Use new scale -> pset gs_* -> step 4")
    got = [link.param("gs_x"), link.param("gs_y"), link.param("gs_z")]
    chk(max(abs(a - b) for a, b in zip(got, [1.02, 0.98, 1.00])) < 1e-3, "I3d robot gyro scale now X %.4f Y %.4f Z %.4f (want 1.02 0.98 1.00)" % tuple(got))
    link.tilt = [4, -0.3]; time.sleep(1.5)
    with app.lock: w.press()
    chk(wait_for(lambda: w.step == 5, 3), "I4 upright recorded -> step 5")
    link.tilt = [90, 2]; time.sleep(1.5)
    with app.lock: w.press()
    chk(wait_for(lambda: w.step == 6, 3), "I4b front down recorded (o f), orientation set -> step 6")
    link.tilt = [5, 0]
    chk(wait_for(lambda: w.checks[0], 4), "I4c check: upright reads near 0 (5 deg accepted)")
    link.tilt = [22, 0]
    chk(wait_for(lambda: w.checks[1], 4), "I4d check: forward lean reads positive")
    with app.lock: w.press()
    chk(wait_for(lambda: w.saved, 4), "I4e saved on the robot (l, psave)")
    chk(link.param("ori") == 1, "I4f robot param ori = 1")
    # tip too small: back to Level
    link.tilt = [0, 0]
    w = ImuCal(app, confirm=lambda m: True); app.imu = w; time.sleep(0.5)
    w.skip(); w.skip(); w.skip()
    chk(w.step == 4, "I5 skip to Level")
    time.sleep(1.2)
    with app.lock: w.press()
    chk(wait_for(lambda: w.step == 5, 3), "I5b level recorded")
    link.tilt = [40, 0]; time.sleep(1.5)
    with app.lock: w.press()
    chk(wait_for(lambda: w.step == 4, 3), "I5c tilt too small -> back to Level")
    chk("too small" in w.note_text, "I5d says the tilt was too small")
    # wrong sign
    link.ori_sign = -1; link.tilt = [0, 0]; time.sleep(1.2)
    with app.lock: w.press()
    wait_for(lambda: w.step == 5, 3)
    link.tilt = [90, 0]; time.sleep(1.5)
    with app.lock: w.press()
    wait_for(lambda: w.step == 6, 3)
    link.tilt = [0, 0]; wait_for(lambda: w.checks[0], 4)
    link.tilt = [22, 0]; time.sleep(2)
    chk(not w.checks[1], "I6 wrong sign: forward check not passed")
    chk("NEGATIVE" in w.note_text, "I6b wrong sign: warns pitch reads NEGATIVE")
    app.close()
    assert_group(chk, n0)

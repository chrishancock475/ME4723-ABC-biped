"""The screens: start the real Toga app with the simulated robot in a temporary data folder, let its self-check
(BIPED_SCREENSHOTS) unlock the robot, show every tab, play the gait plan, run a short walk sequence and fetch the
flight recorder, and save a picture of each screen into tests/ui_shots/. Checks that the app ran without a screen
error and quit by itself, and that every picture exists. Desktop only; skipped when Toga is not installed.
The pictures are for a person to look at: this check does not judge what is drawn."""
from __future__ import annotations

import glob
import os
import shutil
import subprocess
import sys
import tempfile

from _util import HERE, Checks, assert_group

chk = Checks("ui")
SHOTS = os.path.join(HERE, "ui_shots")
EXPECT = ["drive", "tests", "servo_zeros", "robot_view_live", "robot_view_plan", "robot_view_sandbox", "recorder", "trial_log",
          "walk_sequence", "tuning", "motors", "imu_calibration"]


def test_screens_with_simulated_robot():
    try:
        import toga  # noqa: F401
    except ImportError:
        import pytest
        pytest.skip("Toga is not installed")
    n0 = len(chk.lines)
    shutil.rmtree(SHOTS, ignore_errors=True)
    data = tempfile.mkdtemp(prefix="biped_ui_")
    repo = os.path.dirname(os.path.dirname(HERE))
    shutil.copytree(os.path.join(repo, "pc_controller", "sequences"), os.path.join(data, "sequences"))
    env = dict(os.environ, BIPED_PC_DIR=data, BIPED_SCREENSHOTS=SHOTS, PYTHONPATH=os.path.join(os.path.dirname(HERE), "src"))
    p = subprocess.run([sys.executable, "-W", "ignore", "-m", "biped_app", "sim"], env=env, capture_output=True, text=True, timeout=180)
    out = p.stdout + p.stderr
    chk(p.returncode == 0, "UI1 the app started with the simulated robot and quit by itself (exit %s)" % p.returncode)
    chk("UI refresh:" not in out and "Traceback" not in out, "UI2 no screen error while every tab was shown%s" % ("" if "Traceback" not in out else ": " + out[-400:]))
    got = sorted(os.path.basename(f)[7:-4] for f in glob.glob(os.path.join(SHOTS, "tab_*.png")))
    chk(sorted(EXPECT) == got, "UI3 a picture of every screen (%d of %d) in tests/ui_shots" % (len(got), len(EXPECT)))
    chk(os.path.isdir(os.path.join(data, "logs")) and glob.glob(os.path.join(data, "logs", "walkseq_*", "summary.txt"))
        and glob.glob(os.path.join(data, "logs", "bb_*.csv")),
        "UI4 from the screens: a walk sequence ran (summary.txt) and the recorder was fetched (bb_*.csv), in the app's data folder")
    shutil.rmtree(data, ignore_errors=True)
    assert_group(chk, n0)

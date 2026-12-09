"""The robot tests offered on the Tests tab (testList.m). Each is a Python script in pc_controller/tests that uses the
robot's one Bluetooth connection, so the app disconnects while it runs. To add a test, add a row here AND in
testList.m (PARITY.md row X1)."""
from __future__ import annotations

from dataclasses import dataclass


@dataclass
class RobotTest:
    name: str
    script: str
    args: str
    needs: str
    about: str


def _t(name, script, args, needs, about):
    return RobotTest(name, script, args, needs, "\n".join(about))


TESTS = [
    _t("Shake: measure now", "shake_probe.py", "measure", "Robot as it is. Nothing moves.", [
        "Records 2.6 s with the robot's flight recorder and prints how much the gyro's pitch rate holds between 15 and 45 Hz.",
        "Quiet is 0.1 to 0.3 deg/s with the robot standing or held; a shaking servo gives 20 to 45. Lying on its back the",
        "robot shows a shake about 20 times weaker: compare with 0.1 there, not with the 5 deg/s line the script prints."]),
    _t("Shake: which servo", "shake_probe.py", "joints", "HOLD THE ROBOT IN THE AIR for about a minute.", [
        "Powers one joint at a time at its rest-pose angle with the other three limp, and records each.",
        "The joint whose recording shows the shake is the servo that hunts. Ends with all servos on in the rest pose."]),
    _t("Shake: bring it on, then settle", "settle_test.py", "standing", "Robot on the floor, operator ready to catch it. About 3 minutes.", [
        "1 beep: stand the robot on both feet in the rest pose, hands off. 3 quick beeps: the legs spread and come back (twice).",
        "Then the one-foot stand, which has started the shake every time so far: 1 short beep = both feet, hands off;",
        "2 short beeps = the left leg goes limp: fold it up and stand the robot on the right foot for 60 s;",
        "1 long beep = hold the robot, 4 s later the leg snaps back.",
        "1 beep: both feet, hands off. The shake is measured, then the automatic settle is switched on: the legs should",
        "spread once by themselves and the shake should be gone. 1 low beep = finished."]),
    _t("Settle moves, robot lying down", "settle_test.py", "lying", "Robot lying on its back, hands off. The legs move.", [
        "Runs the spread settle move by hand (wig s) and then forces the automatic settle by setting its level very low.",
        "Checks from the flight recorder that the hips go to +19.5 / -19.5 deg and the knees to -8 / +8 deg and back, and",
        "that the automatic settle fires, tries three times and stops. Puts the level back to 5 deg/s at the end."]),
    _t("Shake: servo pulse rate", "shake_probe.py", "frames", "Robot as it is (while a servo shakes).", [
        "Records at servo frame periods of 20 ms (normal), 30 ms, 12.5 ms and 20 ms again. On 2026-11-28 the shake was",
        "the same at all of them, so the pulse rate is not the cause."]),
    _t("Shake: servo 5 V off and on", "shake_probe.py", "supply", "HOLD THE ROBOT: the servos go limp for 3 s.", [
        "Records, switches the servos' 5 V supply off for 3 s and on again, and records again. Prints the power chip's",
        "registers before and after."]),
    _t("One-foot lean", "one_foot_lean.py", "--leg R --seconds 30 --lead 10", "Robot on the table or floor; you handle it at each beep.", [
        "How far the chassis leans sideways when the robot stands on ONE foot (stiffness of the hip and its support).",
        "1 short beep: both feet in the rest pose, hands off. 2 short beeps: the standing leg (--leg L or R) is held",
        "straight and the other goes limp: fold the limp leg up and stand the robot on the one foot, hands off.",
        "A high beep marks the start of the recording. 1 long beep: hold the robot, 4 s later all four servos go back to",
        "the rest pose (the folded leg snaps back). A 60 s stand has started the servo shake every time."]),
    _t("Tip test (balance on)", "tip_test.py", "--tip 5 --trials 3 --k-scale 1", "Robot standing on the floor, operator ready to catch it.", [
        "The robot stands with the balance on. 3 short beeps: hands ready, it unlocks. 1 middle beep: tip it FORWARD slowly",
        "with one finger. 2 low beeps: tip it BACKWARD. 1 high beep: let go (the tilt reached --tip degrees).",
        "Reports the tilt at the release, the swing past rest and the time to settle. 1 long beep: finished, rest pose, locked.",
        "It stops at once (servos limp) beyond 25 deg of tilt."]),
    _t("Stand test", "stand_test.py", "--k-scale 1 --seconds 5", "Robot standing on the floor, operator ready to catch it.", [
        "Unlocks and stands for --seconds with the balance gain --k-scale (0 = balance off), watching the tilt, then",
        "downloads the flight recorder. It also tries to film with the webcam."]),
    _t("Rocking test (locked)", "tilt_release.py", "--trials 3", "Robot standing locked in the rest pose. No motion is commanded.", [
        "At each beep tip the robot a few degrees fore or aft by hand, hold it a second and let go.",
        "Two short beeps = captured. Prints the rocking period and how fast it dies out, to compare with the simulation."]),
    _t("Hip offset for a level stance", "hip_offset_test.py", "--step 2 --max 20 --target -1.8", "Robot standing free in the locked rest pose, operator ready to catch it.", [
        "Shifts BOTH hip zeros together, --step degrees at a time, and reads the pitch after each step until the torso",
        "reads --target. Nothing is saved on the robot: a restart brings the old zeros back. Prints the two new zeros."]),
    _t("Balance signs", "sign_test.py", "--k-scale 1", "HOLD THE ROBOT IN THE AIR and follow the prompts in the output.", [
        "Unlocks with the balance on. Hold it level 3 s, tilt it FORWARD 3 s, level 3 s, tilt it BACK 3 s.",
        "Reports which way each joint's command moved: leaning forward must bring the hips forward and the knees back."]),
    _t("Balance response while tilted by hand", "tilt_record.py", "--seconds 20 --k-scale 1", "HOLD THE ROBOT IN THE AIR and tilt it slowly back and forth.", [
        "Balance on. Records the pitch and the commanded joints and fits how each joint's command follows the pitch."]),
    _t("First walk", "first_walk.py", "--cycles 2 --k-scale 1", "Robot on the floor, operator walking with it. NOT with the standing-only firmware.", [
        "Unlock, 3 s standing, walk --cycles gait cycles, stop, rest pose, lock. E-STOP by itself beyond 30 deg of tilt.",
        "For the working walk (2026-12-05) use Drive's Walk button or the Walk sequence tab: they send the walk settings",
        "first. This script is for trials of new walking tables (checked with analysis/check_leg_contact.py first)."]),
]

# quick checks: single commands over the app's own connection (label, command, tooltip)
QUICK = [
    ("Shake meter", "wig ?", "Prints the shake meter (quiet 0.1, shaking about 10 deg/s), the automatic settle level and the gyro state"),
    ("Settle (lying)", "wig", "Each joint 10 deg away and back, one after the other. ROBOT LYING DOWN OR HELD: a standing robot can tip"),
    ("Settle (standing)", "wig s", "The spread move: both legs spread and come back together. Safe on a robot standing in the rest pose"),
    ("Auto settle on", "wig auto 5", "The robot settles by itself when the shake meter stays above 5 deg/s in the rest pose (the default)"),
    ("Auto settle off", "wig auto 0", "Switch the automatic settle off until the next restart"),
    ("Gyro calibration", "g", "Measure the gyro offset: the robot must be STILL for 2 s. Refused (the old value is kept) if it moves"),
    ("Version", "ver", "Which program the robot runs"),
    ("Loop timing", "lt", "Worst-case times of the control loop since the last call"),
]

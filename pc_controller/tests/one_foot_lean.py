"""one_foot_lean.py --leg L|R [--seconds 30] [--lead 10]  - how far does the chassis lean when the robot stands on ONE foot?

The measurement of 2026-11-26 (asbuilt_100mm_legs.md section 9: 7.5 deg on the left foot), as a script, to compare the
hips with and without the outer hip support. Over Bluetooth (bleak; the PC app must be closed). The robot stays LOCKED.

What happens, with the beeps the operator hears:
  1 short beep   stand the robot on BOTH feet in the rest pose, hands off.  After --lead s: 6 s of baseline.
  2 short beeps  manual motor mode: the standing leg (--leg) is held straight down at its zeros, the OTHER leg goes
                 LIMP. Fold the limp leg up and stand the robot on the one foot, tab flat on the table, hands off.
                 After --lead + 5 s: --seconds s of recording (a high beep marks its start).
  1 long beep    hold the robot: 4 s later h puts all four servos back in the rest pose (the folded leg snaps back).
Prints the baseline roll, the steadiest stretch of the one-foot recording and the lean = the difference.
If the servos buzz after the end (seen once after leaving manual mode, 2026-11-26): x and a real power cycle.
Log: logs_cam/one_foot_<stamp>_serial.log
"""
import argparse
import asyncio
import re
import statistics
import time
import winsound
from pathlib import Path

import smv_ble

HERE = Path(__file__).resolve().parent
# sa <joint> <deg from mid travel, in the joint's + direction>: the values that put each joint at its zero pulse
# (SERVO_DIR -1 / +1 / +1 / -1, 11.11 us per deg). These are only the fallback (config.h SERVO_ZERO_US since 2026-11-28):
# run() reads the zeros the robot really has (pget zero0..3) and prints them.
ZERO_US = {"lh": 1458, "lk": 1555, "rh": 1275, "rk": 1467}
DIR = {"lh": -1, "lk": +1, "rh": +1, "rk": -1}


def beep(f, ms, n=1):
    for _ in range(n):
        winsound.Beep(f, ms)
        time.sleep(0.12)


def tl(R, t0, t1):
    """(pc time, pitch, roll) of the status lines received between t0 and t1"""
    out = []
    for ts, ln in R.lines:
        m = re.match(r"^T(.)([01]),(-?\d+),(-?\d+),(-?\d+)$", ln)
        if m and t0 <= ts <= t1:
            out.append((ts, int(m.group(3)) / 10.0, int(m.group(4)) / 10.0))
    return out


def steadiest(S, min_s=8.0, tol=0.6):
    """longest stretch in which the roll stays within +-tol of its median; (start, end, median roll, median pitch, n)"""
    best = None
    for i in range(len(S)):
        for j in range(len(S) - 1, i, -1):
            if S[j][0] - S[i][0] < min_s:
                break
            r = [s[2] for s in S[i:j + 1]]
            med = statistics.median(r)
            if max(abs(x - med) for x in r) <= tol:
                if best is None or S[j][0] - S[i][0] > best[1] - best[0]:
                    best = (S[i][0], S[j][0], med, statistics.median(s[1] for s in S[i:j + 1]), j - i + 1)
                break
    return best


async def run(a):
    base = HERE / "logs_cam" / f"one_foot_{time.strftime('%Y%m%d_%H%M%S')}"
    R = smv_ble.Robot(str(base) + "_serial.log")
    await R.connect()
    ka = asyncio.create_task(R.keepalive())
    try:
        await asyncio.sleep(1.5)
        T = [ln for _, ln in R.lines if re.match(r"^T.", ln)]
        letter = T[-1][1] if T else "?"
        v = R.batt[-1] if R.batt else 0.0
        print(f"state letter {letter}, battery {v:.2f} V")
        if letter != "L":
            print("the robot is not holding still in the locked rest pose (state L): nothing done")
            return
        for j in ("lh", "lk", "rh", "rk"):                           # the zeros the firmware has now
            k = ("lh", "lk", "rh", "rk").index(j)
            r = await R.ask(f"pget zero{k}", rf"pv zero{k} ")
            if r:
                ZERO_US[j] = float(r.split()[-1])
        print("servo zeros [us]:", ZERO_US)
        # ---- baseline on both feet
        beep(880, 180)
        print(f"BOTH FEET: stand it in the rest pose, hands off ({a.lead:g} s) ...", flush=True)
        await asyncio.sleep(a.lead)
        t0 = time.time(); await asyncio.sleep(6.0)
        B = tl(R, t0, time.time())
        b_roll = statistics.median(s[2] for s in B); b_pitch = statistics.median(s[1] for s in B)
        b_spread = max(s[2] for s in B) - min(s[2] for s in B)
        print(f"baseline, both feet: roll {b_roll:+.1f} deg (spread {b_spread:.1f}, {len(B)} readings), pitch {b_pitch:+.1f} deg")
        # ---- one foot
        st = ("lh", "lk") if a.leg == "L" else ("rh", "rk")
        beep(880, 180, 2)
        for j in st:
            deg = (ZERO_US[j] - 1500.0) / (DIR[j] * 2000.0 / 180.0)
            r = await R.ask(f"sa {j} {deg:.2f}", r"^(ok|err) sa")
            print(f"  sa {j} {deg:.2f} -> {r}")
        other = "right" if a.leg == "L" else "left"
        print(f"ONE FOOT: the {other} leg is limp. Fold it up, stand the robot on the {'left' if a.leg == 'L' else 'right'} foot, "
              f"tab flat, hands off ({a.lead + 5:g} s) ...", flush=True)
        await asyncio.sleep(a.lead + 5)
        beep(1320, 250)
        t0 = time.time(); print(f"recording {a.seconds:g} s ...", flush=True)
        await asyncio.sleep(a.seconds)
        S = tl(R, t0, time.time())
        print("one-foot readings, median per 2 s (roll / pitch):")
        row = []
        for k in range(int(a.seconds // 2)):
            w = [s for s in S if t0 + 2 * k <= s[0] < t0 + 2 * k + 2]
            if w:
                row.append(f"{2 * k:3d} s {statistics.median(s[2] for s in w):+6.1f} / {statistics.median(s[1] for s in w):+5.1f}")
        for i in range(0, len(row), 4):
            print("   " + "   ".join(row[i:i + 4]))
        best = steadiest(S)
        if best:
            print(f"steadiest stretch: {best[1] - best[0]:.0f} s from {best[0] - t0:.0f} s, roll {best[2]:+.1f} deg (within 0.6), pitch {best[3]:+.1f} deg, {best[4]} readings")
            print(f"LEAN on the {'left' if a.leg == 'L' else 'right'} foot: {abs(best[2] - b_roll):.1f} deg (roll {b_roll:+.1f} -> {best[2]:+.1f}); "
                  f"2026-11-26 without the hip support, left foot: 7.5 deg (-1.6 -> -9.3)")
        else:
            print("no stretch of 8 s with the roll steady within 0.6 deg: the robot was not standing still")
        # ---- back to the rest pose
        beep(660, 900)
        print("HOLD THE ROBOT: rest pose in 4 s", flush=True)
        await asyncio.sleep(4.0)
        r = await R.ask("h", r"^(ok|err) h")
        await asyncio.sleep(2.0)
        T = [ln for _, ln in R.lines if re.match(r"^T.", ln)]
        print(f"h -> {r}; state letter {T[-1][1] if T else '?'}, battery {R.batt[-1] if R.batt else 0:.2f} V")
        print("log:", str(base) + "_serial.log")
    finally:
        ka.cancel()
        await R.close()


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--leg", choices=["L", "R"], required=True, help="the foot the robot stands on")
    ap.add_argument("--seconds", type=float, default=30.0)
    ap.add_argument("--lead", type=float, default=10.0, help="time to place the robot before each recording [s]")
    a = ap.parse_args()
    asyncio.run(run(a))


if __name__ == "__main__":
    main()

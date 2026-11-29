"""settle_test.py lying | standing  - the servo settle moves and the automatic settle (firmware of 2026-11-29 or later).

A servo sometimes starts to hunt (shake) with a constant command; a commanded move of 8 deg or more and back stops it
(analysis/results_physics/asbuilt_100mm_legs.md section 21). The firmware has two settle moves, wig (one joint at a time;
robot lying or held) and wig s (the spread: both legs spread and come back together; safe on a standing robot), and runs
the spread by itself when its shake meter stays above a level while the robot holds the rest pose.

  lying     Robot lying on its back, hands off. wig s by hand, then a forced automatic trigger (level 0.001 deg/s);
            the joint motion is read back from the flight recorder. Ends with the level back at 5 deg/s.
  standing  Robot on the floor, operator ready to catch it.
            1 beep         stand it on both feet in the rest pose, hands off
            3 quick beeps  the spread move, by hand (twice), recorded: the robot must not tip
            then the one-foot stand (one_foot_lean.py --leg R --seconds 60: its own beeps), which has started the
            shake every time so far, with the automatic settle switched off
            1 beep         stand it on both feet, hands off: the shake is measured, then the automatic settle is
                           switched on and watched for 6 s; a recording after
            1 low beep     finished
Over Bluetooth (bleak; the PC app must be disconnected). Logs: logs_cam/settle_<stamp>_*.
"""
import asyncio
import re
import subprocess
import sys
import time
import winsound
from pathlib import Path

import numpy as np

import bb_fetch
import shake_probe as P
import smv_ble

HERE = Path(__file__).resolve().parent


async def say(R, c, pat=r"^(ok|err) wig", w=3.0):
    t0 = time.time(); await R.ask(c, pat, w); await asyncio.sleep(0.3)
    print(f"  > {c}: " + " | ".join(l for ts, l in R.lines if ts >= t0 and not re.match(r"^[TQ]", l))[:300], flush=True)


async def recorded(R, base, label, cmds, secs):
    """arm the recorder, send cmds, wait, download; print each joint's range and when it first moved"""
    await R.ask("bb arm", r"^(ok bb|err bb)", 3.0)
    t0 = time.time()
    for c in cmds:
        await R.send(c); await asyncio.sleep(0.25)
    await asyncio.sleep(secs); await R.send("bb stop"); await asyncio.sleep(0.3)
    ev = [l for ts, l in R.lines if ts >= t0 and l.startswith("ev ")]
    rows = bb_fetch.save(await bb_fetch.fetch(R), f"{base}_{label}_bb")
    for k in ("qLh", "qLk", "qRh", "qRk"):
        v = [float(r[k]) for r in rows]; first = next((i for i, x in enumerate(v) if abs(x - v[0]) > 0.3), None)
        print(f"    {label} {k}: start {v[0]:+.1f}, min {min(v):+.1f}, max {max(v):+.1f}, end {v[-1]:+.1f}, "
              f"first moves at {'-' if first is None else f'{first / 100:.2f} s'}", flush=True)
    print(f"    {label} events: {ev}", flush=True)
    return rows


async def upright(R, secs=60):
    """True once the robot has been holding, within 20 deg of pitch and 15 of roll, for 2 s"""
    t0 = time.time(); ok = None
    while time.time() - t0 < secs:
        if R.state == "HOLD" and abs(R.pitch) < 20 and abs(R.roll) < 15:
            ok = ok or time.time()
            if time.time() - ok > 2.0:
                return True
        else:
            ok = None
        await asyncio.sleep(0.1)
    return False


async def lying(base):
    R = smv_ble.Robot(base + "_lying_serial.log"); await R.connect()
    try:
        await asyncio.sleep(1.0)
        await say(R, "ver", r"biped_walker")
        print(f"  state {R.state}, pitch {R.pitch:+.1f}, roll {R.roll:+.1f}, battery {R.batt[-1] if R.batt else '?'}", flush=True)
        if R.state != "HOLD":
            print("  the robot is not holding the rest pose: nothing done"); return 1
        await P.record(R, base, "0_before"); await say(R, "wig ?")
        await recorded(R, base, "spread_by_hand", ["wig s"], 1.6)
        await P.record(R, base, "1_after_spread"); await say(R, "wig ?")
        await recorded(R, base, "forced_auto", ["wig auto 0.001"], 2.3)     # any noise is above this level: fires after 1.5 s
        await asyncio.sleep(9.0); await say(R, "wig ?")                      # two more may fire, 4 s apart; then it must stop
        await say(R, "wig auto 5"); await asyncio.sleep(1.0)
        await P.record(R, base, "2_end"); await say(R, "wig ?")
    finally:
        await R.close()
    return 0


async def standing_spread(base):
    R = smv_ble.Robot(base + "_spread_serial.log"); await R.connect(); rc = 0
    try:
        await asyncio.sleep(1.0)
        winsound.Beep(880, 200)
        print("  stand it on both feet, hands off ...", flush=True)
        if not await upright(R):
            print(f"  not upright and holding within 60 s (state {R.state}, pitch {R.pitch:+.1f}, roll {R.roll:+.1f}): nothing done.\n"
                  "  If the robot IS upright, its gyro was calibrated while it moved: send g with the robot still."); return 1
        await say(R, "wig auto 0")
        for n in (1, 2):
            if not await upright(R, 30):
                print("  not upright: stopped"); return 1
            for _ in range(3):
                winsound.Beep(1500, 120); await asyncio.sleep(0.2)
            await R.ask("bb arm", r"^(ok bb|err bb)", 3.0); await asyncio.sleep(0.4)
            await R.send("wig s"); await asyncio.sleep(1.9); await R.send("bb stop"); await asyncio.sleep(0.3)
            rows = bb_fetch.save(await bb_fetch.fetch(R), f"{base}_spread{n}_bb")
            pit = np.array([float(r["pitch_deg"]) for r in rows]); rol = np.array([float(r["roll_deg"]) for r in rows])
            qh = np.array([float(r["qLh"]) for r in rows])
            print(f"  spread {n}: left hip {qh.min():+.1f}..{qh.max():+.1f}; pitch start {pit[0]:+.1f}, range {pit.min():+.1f}..{pit.max():+.1f}, "
                  f"end {pit[-1]:+.1f}; roll start {rol[0]:+.1f}, range {rol.min():+.1f}..{rol.max():+.1f}, end {rol[-1]:+.1f}", flush=True)
            await asyncio.sleep(1.5)
            if abs(R.pitch) > 25 or abs(R.roll) > 20 or R.state != "HOLD":
                print(f"  TIPPED: state {R.state}, pitch {R.pitch:+.1f}, roll {R.roll:+.1f}"); rc = 1; break
        await P.record(R, base, "after_spreads")
    finally:
        await R.close()
    return rc


async def standing_auto(base):
    R = smv_ble.Robot(base + "_auto_serial.log"); await R.connect()
    try:
        await asyncio.sleep(1.0)
        winsound.Beep(880, 200)
        print("  stand it on both feet, hands off ...", flush=True)
        if not await upright(R):
            print(f"  not upright and holding within 60 s (state {R.state}, pitch {R.pitch:+.1f}, roll {R.roll:+.1f})")
            await say(R, "wig auto 5"); return 1
        a = await P.record(R, base, "1_standing_before")
        await say(R, "wig ?")
        t0 = time.time(); await say(R, "wig auto 5")
        for _ in range(6):
            await asyncio.sleep(1.0)
            t1 = time.time(); await R.ask("wig ?", r"^(ok|err) wig", 2.0)
            m = [l for ts, l in R.lines if ts >= t1 and l.startswith("wig ")]
            print(f"    {time.time() - t0:4.1f} s: {m[-1] if m else '?'} | pitch {R.pitch:+.1f} roll {R.roll:+.1f} state {R.state}", flush=True)
        print("    events:", [f"{ts - t0:.1f} s {l}" for ts, l in R.lines if ts >= t0 and l.startswith("ev ")], flush=True)
        b = await P.record(R, base, "2_standing_after")
        await say(R, "wig ?")
        if a is not None and b is not None:
            print(f"  RESULT: {a:.1f} deg/s rms before, {b:.1f} after -> "
                  + ("the automatic settle stopped the shake" if a > 5 and b < 5 else
                     "no shake was there to stop (the one-foot stand did not bring it on)" if a <= 5 else "STILL SHAKING"), flush=True)
        winsound.Beep(400, 500)
    finally:
        await R.close()
    return 0


def main():
    if len(sys.argv) != 2 or sys.argv[1] not in ("lying", "standing"):
        sys.exit(__doc__)
    base = str(HERE / "logs_cam" / f"settle_{time.strftime('%Y%m%d_%H%M%S')}")
    if sys.argv[1] == "lying":
        sys.exit(asyncio.run(lying(base)))
    if asyncio.run(standing_spread(base)):
        print("the spread move did not pass: the one-foot stand is not run"); sys.exit(1)
    subprocess.run([sys.executable, "-u", str(HERE / "one_foot_lean.py"), "--leg", "R", "--seconds", "60", "--lead", "20"], cwd=str(HERE))
    sys.exit(asyncio.run(standing_auto(base)))


if __name__ == "__main__":
    main()

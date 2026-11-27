"""manual_h_test.py  - does leaving manual motor mode make the servos shake? (2026-11-26 servo-shake diagnosis)

Step A: left leg held in the rest pose with sa, right leg limp and LEFT IN PLACE for 5 s, then h (all servos on).
Step B (only if A was quiet): the same, but one long beep asks the operator to fold the limp right leg up; 8 s later
h makes it snap back. Each step is recorded by the flight recorder (bb arm before h, 2.7 s). If the robot shakes
afterwards the script sends x at once (low buzz) and stops: then a real power cycle is needed.
Robot: on the table, held by hand, locked in the rest pose at the start.
"""
import asyncio
import math
import statistics
import time
import winsound
from pathlib import Path

import bb_fetch
import smv_ble

HERE = Path(__file__).resolve().parent
US_PER_DEG = 2000.0 / 180.0
DIR = {"lh": -1, "lk": +1}
IDX = {"lh": 0, "lk": 1}
REST_Q = {"lh": 7.5, "lk": 0.0}


def spectrum(x, top=4):
    m = statistics.mean(x)
    x = [a - m for a in x]
    n = len(x)
    sp = []
    for kf in range(1, n // 2):
        re = sum(x[i] * math.cos(2 * math.pi * kf * i / n) for i in range(n))
        im = sum(x[i] * math.sin(2 * math.pi * kf * i / n) for i in range(n))
        sp.append((2 * math.hypot(re, im) / n, kf * 100.0 / n))
    return ", ".join(f"{f:.1f} Hz ({a:.1f} deg/s)" for a, f in sorted(sp, reverse=True)[:top])


async def step(R, base, name, fold):
    cmds = []
    for j in ("lk", "lh"):
        z = await R.ask(f"pget zero{IDX[j]}", rf"^pv zero{IDX[j]} ", 3.0)
        rv = await R.ask(f"pget rev_{j}", rf"^pv rev_{j} ", 3.0)
        d = DIR[j] * (-1 if int(float(rv.split()[2])) else 1)
        deg = (float(z.split()[2]) - 1500.0) / (d * US_PER_DEG) + REST_Q[j]
        cmds.append(f"sa {j} {deg:.2f}")
    print(f"  step {name}: {cmds} (left leg held in the rest pose, right leg limp)", flush=True)
    for c in cmds:
        await R.send(c)
    await asyncio.sleep(1.0)
    if fold:
        winsound.Beep(1000, 700)                 # operator: fold the limp right leg up
        await asyncio.sleep(8.0)
    else:
        await asyncio.sleep(5.0)
    print("  bb arm ->", await R.ask("bb arm", r"^(ok bb|err bb)", 3.0), flush=True)
    t0 = time.time()
    print("  h ->", await R.ask("h", r"^(ok h|err h)", 3.0), flush=True)
    await asyncio.sleep(2.7 - min(2.0, time.time() - t0))
    n0 = len(R.lines)
    await asyncio.sleep(1.0)                     # one more second of telemetry to judge by, after the leg has arrived
    pv = [int(ln.split(",")[1]) / 10 for ts, ln in R.lines[n0:] if ln.startswith("T")]
    spread = (max(pv) - min(pv)) if pv else 0.0
    await R.send("bb stop")
    shaking = spread >= 0.5
    if shaking:
        await R.send("x")
        winsound.Beep(300, 600)
    else:
        winsound.Beep(1500, 120)
        winsound.Beep(1500, 120)
    await asyncio.sleep(0.4)
    info = await bb_fetch.fetch(R)
    rows = bb_fetch.save(info, f"{base}_{name}_bb")
    late = rows[-150:]                           # the last 1.5 s of the recording
    rate = [r["rate_dps"] for r in late]
    sd = statistics.pstdev(rate)
    print(f"  step {name}: telemetry pitch spread {spread:.1f} deg -> {'SHAKING, x sent' if shaking else 'quiet'}; "
          f"last 1.5 s of the recording: pitch-rate sd {sd:.2f} deg/s, min {min(rate):+.0f}, max {max(rate):+.0f}; "
          f"lines {spectrum(rate)}", flush=True)
    q = [(r["t_s"], r["qRh"], r["qRk"], r["state"]) for r in rows[::25]]
    print("     t: commanded qRh/qRk state  " + "  ".join(f"{a:.2f}:{b:+.1f}/{c:+.1f} {s}" for a, b, c, s in q), flush=True)
    return shaking or sd > 5.0


async def main():
    base = HERE / "logs_cam" / f"manualh_{time.strftime('%Y%m%d_%H%M%S')}"
    R = smv_ble.Robot(str(base) + "_serial.log")
    await R.connect()
    try:
        await asyncio.sleep(1.0)
        tl = [ln for ts, ln in R.lines if ln.startswith("T")]
        letter = tl[-1][1] if tl else "?"
        print(f"  state letter {letter}, pitch {R.pitch:+.1f}, roll {R.roll:+.1f}, battery {R.batt[-1] if R.batt else '?'} V", flush=True)
        if letter != "L":
            print("  stopping: the robot must start LOCKED in the rest pose")
            return
        if await step(R, base, "A", fold=False):
            print("  RESULT: shaking after step A (no big movement) -> points at the carrier / the partial power-down")
            return
        await asyncio.sleep(1.5)
        if await step(R, base, "B", fold=True):
            print("  RESULT: quiet after A, shaking after B (leg snapped back) -> points at the servos / a supply dip")
        else:
            print("  RESULT: quiet after both steps: the shake was not reproduced")
    finally:
        await R.close()
    print("  log base:", base)


asyncio.run(main())

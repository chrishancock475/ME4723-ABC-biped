"""tilt_release.py [--trials 3] [--min-tilt 3]  - rocking test in the rest pose (spec SPEC-FBW-001, M7 last step).

The robot stays LOCKED in its rest pose and no motion is commanded. For each trial the PC beeps once; the operator
tips the robot a few degrees fore or aft by hand, holds it a second and lets go. The script sees the tilt and the
release in the 10 Hz telemetry, stops the robot's flight recorder 2 s after the release and downloads it
(100 Hz pitch). Two short beeps = captured. It then prints the rocking period and how fast it dies out, to compare
with the simulation (the robot is a pendulum on its rocker soles: the period gives its real pendulum strength).

Output: logs_cam/tilt_<stamp>_<n>_bb.csv / .json and tilt_<stamp>_serial.log.
"""
import argparse
import asyncio
import math
import statistics
import time
import winsound
from pathlib import Path

import bb_fetch
import smv_ble

HERE = Path(__file__).resolve().parent


def beep(kind):
    try:
        if kind == "go":
            winsound.Beep(1000, 600)
        elif kind == "ok":
            winsound.Beep(1500, 120)
            winsound.Beep(1500, 120)
        else:
            winsound.Beep(300, 500)
    except Exception:      # noqa: BLE001
        pass


def analyse(rows):
    """Rocking after the release: equilibrium, extrema, period and decay from the 100 Hz pitch."""
    t = [r["t_s"] for r in rows]
    p = [r["pitch_deg"] for r in rows]
    if len(p) < 100:
        return {"note": "too few samples"}
    # release = the moment of largest |pitch rate| is in the first swing; start from the largest excursion before it
    eq = statistics.mean(p[-40:])                      # last 0.4 s (refined below if it is still rocking)
    dev = [x - eq for x in p]
    i0 = max(range(len(dev) // 2), key=lambda i: abs(dev[i]))     # the held tilt / release point
    # extrema after the release: sign changes of the smoothed slope
    sm = [statistics.mean(p[max(0, i - 2):i + 3]) for i in range(len(p))]
    ext = []
    for i in range(i0 + 3, len(sm) - 3):
        a, b = sm[i] - sm[i - 3], sm[i + 3] - sm[i]
        if a * b < 0 and (not ext or i - ext[-1] > 12):
            ext.append(i)
    out = {"tilt_deg": round(p[i0], 2), "t_release_s": round(t[i0], 2), "end_pitch_deg": round(eq, 2),
           "extrema": [(round(t[i], 2), round(p[i], 2)) for i in ext]}
    if len(ext) >= 2:
        half = [t[b] - t[a] for a, b in zip(ext, ext[1:])]
        out["period_s"] = round(2 * statistics.mean(half), 3)
        mid = statistics.mean([p[i] for i in ext[-2:]]) if len(ext) >= 2 else eq
        amp = [abs(p[i] - mid) for i in ext]
        swings = [abs(p[b] - p[a]) for a, b in zip(ext, ext[1:])]      # peak-to-peak of successive half swings
        out["swings_deg"] = [round(s, 2) for s in swings]
        if len(swings) >= 2 and min(swings) > 0.05:
            r = [b / a for a, b in zip(swings, swings[1:]) if a > 0.1]
            if r:
                g = statistics.mean(r)                                 # amplitude ratio per HALF cycle
                out["decay_per_half_cycle"] = round(g, 3)
                if 0 < g < 1:
                    d = -math.log(g)                                   # log decrement per half cycle
                    out["damping_ratio"] = round(d / math.sqrt(math.pi ** 2 + d ** 2), 3)
        del amp
    return out


async def run(a):
    stamp = time.strftime("%Y%m%d_%H%M%S")
    base = HERE / "logs_cam" / f"tilt_{stamp}"
    base.parent.mkdir(exist_ok=True)
    R = smv_ble.Robot(str(base) + "_serial.log")
    await R.connect()
    results = []
    try:
        await asyncio.sleep(1.5)
        t0 = time.time()
        await R.send("i")
        await asyncio.sleep(0.6)
        tl = [ln for ts, ln in R.lines if ln.startswith("T")]
        letter = tl[-1][1] if tl else "?"
        print(f"  state letter {letter} ({'locked rest pose' if letter == 'L' else 'NOT the locked rest pose'}), "
              f"pitch {R.pitch:+.1f}, roll {R.roll:+.1f}, battery {R.batt[-1] if R.batt else '?'} V", flush=True)
        if letter != "L":
            print("  stopping: the robot must be LOCKED and holding the rest pose (X = limp, F = fallen: send r first)")
            beep("fail")
            return
        for k in range(1, a.trials + 1):
            rest = statistics.median([float(ln.split(",")[1]) / 10 for ts, ln in R.lines if ln.startswith("T")][-8:])
            print(f"  trial {k}: rest pitch {rest:+.1f}. bb arm ->", await R.ask("bb arm", r"^(ok bb|err bb)", 3.0), flush=True)
            beep("go")
            t0 = time.time()
            peak, released = 0.0, False
            while time.time() - t0 < a.wait:
                d = R.pitch - rest
                if abs(d) > abs(peak):
                    peak = d
                if abs(peak) >= a.min_tilt and abs(d) < 0.6 * abs(peak):
                    released = True
                    break
                await asyncio.sleep(0.03)
            if not released:
                print(f"  trial {k}: no tilt and release seen in {a.wait:.0f} s (largest change {peak:+.1f} deg)", flush=True)
                await R.ask("bb stop", r"^(ok bb|err bb)", 3.0)
                beep("fail")
                continue
            await asyncio.sleep(a.after)
            await R.ask("bb stop", r"^(ok bb|err bb)", 3.0)
            beep("ok")
            info = await bb_fetch.fetch(R)
            rows = bb_fetch.save(info, f"{base}_{k}_bb")
            res = analyse(rows)
            res["trial"], res["rest_pitch_deg"], res["peak_seen_deg"] = k, rest, round(peak, 1)
            results.append(res)
            print(f"  trial {k}: {res}", flush=True)
            await asyncio.sleep(1.0)
    finally:
        await R.close()
    per = [r["period_s"] for r in results if "period_s" in r]
    if per:
        print(f"  rocking period: {', '.join(f'{x:.2f}' for x in per)} s (mean {statistics.mean(per):.2f} s)")
    print("  log base:", base)


if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("--trials", type=int, default=3)
    ap.add_argument("--min-tilt", type=float, default=3.0, help="tilt [deg] that counts as the operator's tilt")
    ap.add_argument("--wait", type=float, default=40.0, help="seconds to wait for each tilt")
    ap.add_argument("--after", type=float, default=2.0, help="seconds recorded after the release is seen")
    asyncio.run(run(ap.parse_args()))

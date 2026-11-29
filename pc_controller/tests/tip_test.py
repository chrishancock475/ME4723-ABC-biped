"""tip_test.py [--tip 5] [--trials 3] [--k-scale 1]  - floor test F5 (a), (b): tip the balancing robot and let go.

The robot stands with the balance on. For each trial the operator tips the chassis top slowly with one finger; the PC
watches the pitch (10 Hz status over Bluetooth) and gives a HIGH beep when the tilt reaches --tip degrees from the
resting pitch: let go at that beep. The script then follows the swing back and reports, per trial, the tilt at the
release, how far it swung past the resting pitch on the other side, and how long it took to stay within 1.5 deg.

Beeps:  3 short       hands ready, it unlocks
        1 middle      tip FORWARD now (slowly)          2 low     tip BACKWARD now (slowly)
        1 high        let go
        1 long        finished, it goes back to the locked rest pose
First --trials forward, then --trials backward. (First run, 2026-11-28 22:50: the robot was still lying down when the
script reset it after a fixed 4 s, so the resting pitch was taken while it was being placed, and the robot rocks more
than 1.5 deg while standing, so "settled" never came true: read that run from its log, not from its printout. The
start now waits until the robot is upright.) It stops at once (x, servos limp) if the pitch goes more than 25 deg
from rest or the roll beyond 25 deg, or when the firmware reports a fall.
If the robot is limp at the start (after a fall) it is reset first: stand it on its feet before the three beeps.
Log: logs_cam/tip_<stamp>_serial.log
"""
import argparse
import asyncio
import statistics
import time
import winsound
from pathlib import Path

import smv_ble

HERE = Path(__file__).resolve().parent


async def run(a):
    base = HERE / "logs_cam" / f"tip_{time.strftime('%Y%m%d_%H%M%S')}"
    R = smv_ble.Robot(str(base) + "_serial.log")
    await R.connect()
    ka = asyncio.create_task(R.keepalive())
    stopped = False
    res = []

    def hist(t_from):
        return [(ts, R_) for ts, R_ in samples if ts >= t_from]

    samples = []                                   # (pc time, pitch, roll)

    async def sampler():
        last = None
        while True:
            cur = (R.pitch, R.roll, len(R.lines))
            if cur != last:
                samples.append((time.time(), R.pitch, R.roll)); last = cur
            await asyncio.sleep(0.03)

    sm = asyncio.create_task(sampler())
    try:
        await R.ask("i", r"^(ok i|err i)")
        await asyncio.sleep(0.5)
        if R.state in ("LIMP", "FALLEN"):
            winsound.Beep(500, 700)
            print("  the robot is limp: stand it on its feet now (waiting until it is upright, 60 s at most)", flush=True)
            tu = time.time(); ok_since = None
            while time.time() - tu < 60:           # upright = pitch within 20 deg and roll within 15 deg for 2 s
                if abs(R.pitch) < 20 and abs(R.roll) < 15:
                    ok_since = ok_since or time.time()
                    if time.time() - ok_since > 2.0:
                        break
                else:
                    ok_since = None
                await asyncio.sleep(0.1)
            else:
                print("  not upright after 60 s: nothing done"); return
            print("  r ->", await R.ask("r", r"^(ok r|err r)"), flush=True)
            await asyncio.sleep(3.0)
        print("  pset k_scale", a.k_scale, "->", await R.ask(f"pset k_scale {a.k_scale:g}", r"^(ok pset|err pset)"))
        print(f"  start: battery {R.batt[-1] if R.batt else '?'} V, state {R.state}, pitch {R.pitch:+.1f}, roll {R.roll:+.1f}", flush=True)
        for _ in range(3):
            winsound.Beep(1200, 150); await asyncio.sleep(0.6)
        r = await R.ask("u", r"^(ok u|err u)")
        print("  u ->", r, flush=True)
        if r != "ok u":
            return
        await asyncio.sleep(3.5)                   # glide to the standing pose, balance fades in

        def bad():
            return abs(R.pitch - rest) > 25 or abs(R.roll) > 25 or any("fall" in e for _, e in R.events)

        t0 = time.time(); await asyncio.sleep(2.0)
        w = [s[1] for s in samples if s[0] >= t0]
        rest = statistics.median(w); print(f"  resting pitch {rest:+.1f} deg (moving over {max(w) - min(w):.1f} deg while standing)", flush=True)
        for sign, name in ((+1, "forward"), (-1, "backward")):
            for n in range(a.trials):
                if stopped:
                    break
                await asyncio.sleep(1.0)
                if sign > 0:
                    winsound.Beep(800, 250)
                else:
                    winsound.Beep(400, 200); await asyncio.sleep(0.1); winsound.Beep(400, 200)
                tw = time.time(); hit = False
                while time.time() - tw < a.wait:
                    if bad():
                        break
                    if sign * (R.pitch - rest) >= a.tip:
                        hit = True; break
                    await asyncio.sleep(0.02)
                if bad():
                    await R.send("x"); stopped = True
                    print(f"  *** E-STOP while tipping {name}: pitch {R.pitch:+.1f}, roll {R.roll:+.1f}", flush=True); break
                if not hit:
                    print(f"  {name} {n + 1}: no tip of {a.tip:g} deg seen in {a.wait:g} s", flush=True); continue
                winsound.Beep(1800, 120)
                tb = time.time()
                while time.time() - tb < 6.0:      # follow the swing
                    if bad():
                        await R.send("x"); stopped = True
                        print(f"  *** E-STOP after the {name} tip {n + 1}: pitch {R.pitch:+.1f}, roll {R.roll:+.1f}", flush=True); break
                    await asyncio.sleep(0.02)
                S = [s for s in samples if s[0] >= tb - 0.3]
                dev = [(s[0] - tb, sign * (s[1] - rest)) for s in S]            # + = the way it was tipped
                k = max(range(len(dev)), key=lambda i: dev[i][1]); t_rel, peak = dev[k]
                after = dev[k:]
                over = -min(d for _, d in after)                                 # swing past rest on the other side
                settle = None
                for i, (t, d) in enumerate(after):
                    if all(abs(d2) <= 1.5 for _, d2 in after[i:]) and after[-1][0] - t >= 1.0:
                        settle = t - t_rel; break
                res.append((name, n + 1, peak, over, settle, stopped))
                print(f"  {name} {n + 1}: let go at {peak:+.1f} deg from rest, swung {over:.1f} deg past rest the other way, "
                      + (f"within 1.5 deg after {settle:.1f} s" if settle is not None else "NOT settled within 1.5 deg in 6 s") + (" -> FELL / stopped" if stopped else ""), flush=True)
            if stopped:
                break
        if not stopped:
            winsound.Beep(600, 700)
            await R.send("h"); await asyncio.sleep(2.0); await R.send("l"); await asyncio.sleep(0.4)
            print(f"  back in the locked rest pose, pitch {R.pitch:+.1f}", flush=True)
    finally:
        try:
            await R.ask("pset k_scale 1", r"^(ok pset|err pset)")
        except Exception:      # noqa: BLE001
            pass
        sm.cancel(); ka.cancel()
        await R.close()
        print("  log: " + str(base) + "_serial.log")


if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("--tip", type=float, default=5.0, help="tilt from the resting pitch at which the let-go beep sounds [deg]")
    ap.add_argument("--trials", type=int, default=3)
    ap.add_argument("--k-scale", type=float, default=1.0)
    ap.add_argument("--wait", type=float, default=20.0, help="seconds to wait for each tip")
    asyncio.run(run(ap.parse_args()))

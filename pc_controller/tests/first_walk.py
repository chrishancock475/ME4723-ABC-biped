"""first_walk.py [--cycles 3] [--max-tilt 30]  - a short, watched first walk over Bluetooth.

unlock (u: glide to the start pose, balance fades in), wait 3 s watching the tilt, walk (w) for N gait cycles
(3.2 s each), stop (s), rest pose (h), lock (l). E-STOP (x) at once if |pitch| or |roll| passes --max-tilt, the
robot reports a fall, the battery is below 3.4 V, or on Ctrl-C. Keep-alive every second. Prints the tilt as it goes
and logs everything to logs_cam/first_walk_<time>_serial.log (Q lines = commanded joint angles).
"""
import argparse
import asyncio
import time
from pathlib import Path

import smv_ble

HERE = Path(__file__).resolve().parent


async def run(a):
    R = smv_ble.Robot(str(HERE / "logs_cam" / f"first_walk_{time.strftime('%Y%m%d_%H%M%S')}_serial.log"))
    await R.connect()
    ka = asyncio.create_task(R.keepalive())
    stopped = False

    async def estop(why):
        nonlocal stopped
        if not stopped:
            stopped = True
            await R.send("x")
            R.note("E-STOP: " + why)
            print("  *** E-STOP: " + why, flush=True)

    async def watch(seconds, label):
        t0 = time.time()
        peak = 0.0
        while time.time() - t0 < seconds and not stopped:
            peak = max(peak, abs(R.pitch), abs(R.roll))
            if abs(R.pitch) > a.max_tilt or abs(R.roll) > a.max_tilt:
                await estop(f"tilt pitch {R.pitch:+.1f} roll {R.roll:+.1f}")
            elif any("fall" in e for _, e in R.events):
                await estop("robot reported a fall")
            elif R.batt and R.batt[-1] < 3.4:
                await estop(f"battery {R.batt[-1]} V")
            await asyncio.sleep(0.1)
        print(f"  {label}: state {R.state}, pitch {R.pitch:+.1f}, roll {R.roll:+.1f}, peak tilt {peak:.1f} deg", flush=True)

    try:
        await R.ask("i", r"^(ok i|err i)")
        await asyncio.sleep(0.5)
        if R.state in ("LIMP", "FALLEN"):
            print("  r ->", await R.ask("r", r"^(ok r|err r)"))
            await asyncio.sleep(2.0)
        print(f"  pset k_scale {a.k_scale:g} ->", await R.ask(f"pset k_scale {a.k_scale:g}", r"^(ok pset|err pset)"))
        print(f"  start: battery {R.batt[-1] if R.batt else '?'} V, state {R.state}, pitch {R.pitch:+.1f}", flush=True)
        r = await R.ask("u", r"^(ok u|err u)")
        print("  u ->", r, flush=True)
        if r != "ok u":
            return
        await watch(3.0, "standing, balance on")
        if not stopped:
            r = await R.ask("w", r"^(ok w|err w)")
            print("  w ->", r, flush=True)
            await watch(1.0 + 3.2 * a.cycles, f"walked {a.cycles} cycles")
        if not stopped:
            await R.send("s")
            await watch(3.0, "stopping")
            await R.send("h")
            await asyncio.sleep(2.0)
            await R.send("l")
            await asyncio.sleep(0.5)
            print(f"  end: state {R.state}, pitch {R.pitch:+.1f}", flush=True)
    except (KeyboardInterrupt, asyncio.CancelledError):
        await estop("Ctrl-C")
    finally:
        try:
            await R.ask("pset k_scale 1", r"^(ok pset|err pset)")
        except Exception:      # noqa: BLE001
            pass
        ka.cancel()
        evs = [e for _, e in R.events]
        if evs:
            print("  robot events:", evs, flush=True)
        await R.close()


if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("--cycles", type=int, default=3)
    ap.add_argument("--max-tilt", type=float, default=30.0)
    ap.add_argument("--k-scale", type=float, default=0.5, help="balance gain for this walk (1 = as designed: too strong on the robot, 2026-11-25)")
    asyncio.run(run(ap.parse_args()))

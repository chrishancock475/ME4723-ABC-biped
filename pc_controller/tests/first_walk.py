"""first_walk.py [--cycles 3] [--max-tilt 30] [--cycle-s 11.6] [--k-scale 1]  - a short, watched first walk over Bluetooth.

unlock (u: glide to the start pose, balance fades in), wait 3 s watching the tilt, walk (w) for N gait cycles
(--cycle-s each: 11.6 s for table set 3 = gait S13, two 5.8 s steps; 3.2 s for the older sets), stop (s: the robot
finishes the step it is in), rest pose (h), lock (l). E-STOP (x) at once if |pitch| or |roll| passes --max-tilt, the
robot reports a fall, the battery is below 3.4 V, or on Ctrl-C. Keep-alive every second. Prints the tilt as it goes
and logs everything to logs_cam/first_walk_<time>_serial.log (Q lines = commanded joint angles).
2026-11-26: three short beeps before the unlock; the camera records (<base>.mp4, --no-video skips it); afterwards the
robot's flight recorder is downloaded (the last 2.56 s at 100 Hz: the end of the walk or the fall) to <base>_bb.csv
(--no-bb skips it).
"""
import argparse
import asyncio
import subprocess
import sys
import time
import winsound
from pathlib import Path

import bb_fetch
import smv_ble

HERE = Path(__file__).resolve().parent


async def run(a):
    base = HERE / "logs_cam" / f"first_walk_{time.strftime('%Y%m%d_%H%M%S')}"
    cam = None
    if not a.no_video:
        cam = subprocess.Popen([sys.executable, str(HERE / "track_joints.py"), "record", "--out", str(base), "--camera", "1",
                                "--seconds", str(int(45 + a.cycle_s * (a.cycles + 0.5)))], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    R = smv_ble.Robot(str(base) + "_serial.log")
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
        for _ in range(3):                       # operator: hands ready
            winsound.Beep(1200, 150)
            await asyncio.sleep(0.6)
        r = await R.ask("u", r"^(ok u|err u)")
        print("  u ->", r, flush=True)
        if r != "ok u":
            return
        await watch(3.0, "standing, balance on")
        if not stopped:
            r = await R.ask("w", r"^(ok w|err w)")
            print("  w ->", r, flush=True)
            await watch(1.0 + a.cycle_s * a.cycles, f"walked {a.cycles} cycles")
        if not stopped:
            await R.send("s")
            await watch(a.cycle_s / 2 + 1.5, "stopping")      # it finishes the step it is in, then stands
            await R.send("h")
            await asyncio.sleep(2.0)
            await R.send("l")
            await asyncio.sleep(0.5)
            print(f"  end: state {R.state}, pitch {R.pitch:+.1f}", flush=True)
    except (KeyboardInterrupt, asyncio.CancelledError):
        await estop("Ctrl-C")
    finally:
        if not a.no_bb:      # flight recorder: the last 2.56 s (the next unlock clears it)
            try:
                await asyncio.sleep(0.8)
                if not stopped and R.state not in ("LIMP", "FALLEN"):
                    await R.send("l")
                    await asyncio.sleep(0.4)
                info = await bb_fetch.fetch(R)
                bb_fetch.save(info, str(base) + "_bb")
                for ln in info["summary"]:
                    print("  recorder: " + ln, flush=True)
            except Exception as e:      # noqa: BLE001
                print("  no flight recording:", e, flush=True)
        try:
            await R.ask("pset k_scale 1", r"^(ok pset|err pset)")
        except Exception:      # noqa: BLE001
            pass
        ka.cancel()
        evs = [e for _, e in R.events]
        if evs:
            print("  robot events:", evs, flush=True)
        await R.close()
        if cam:
            Path(str(base) + ".stop_rec").write_text("stop")
            try:
                cam.wait(15)
            except subprocess.TimeoutExpired:
                cam.kill()
            print("  video: " + str(base) + ".mp4", flush=True)
        print("  log base: " + str(base), flush=True)


if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("--cycles", type=int, default=3)
    ap.add_argument("--max-tilt", type=float, default=30.0)
    ap.add_argument("--no-bb", action="store_true", help="skip the flight recorder download")
    ap.add_argument("--no-video", action="store_true", help="do not record the camera")
    ap.add_argument("--k-scale", type=float, default=1.0, help="balance gain for this walk. Gait S13 (table set 3) needs 1: in the "
                    "simulation it falls at 0.5. (0.5 was the default for the short-leg tables of 2026-11-25, which were too strong.)")
    ap.add_argument("--cycle-s", type=float, default=11.6,
                    help="seconds per gait cycle of the tables on the robot: 11.6 for set 3 (gait S13), 3.2 for sets 0 to 2")
    asyncio.run(run(ap.parse_args()))

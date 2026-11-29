"""hip_offset_test.py [--step 2] [--max 20] [--target -1.8]  - find the hip zero offset that stands the torso level.

2026-11-28: after the legs were refitted the robot stands leaning back 11 deg in the rest pose (it read -1.8 that
morning). With the robot standing free in the LOCKED rest pose (balance off) this shifts BOTH hip zeros together, --step
degrees of thigh angle at a time (so the legs keep their split and the foot tabs stay clear), and reads the IMU pitch
after each step. It goes the way that brings the pitch toward --target and stops there, at --max degrees, or when the
robot tips (pitch or roll beyond 25 deg). The zeros are changed with pset only: nothing is saved on the robot, a reboot
brings the old ones back. Prints the offset and the two new zeros.
First run, 2026-11-28 20:33 (with the sign of dq reversed in the code then, so the log reads -8): thighs 8 deg FORWARD
brought the pitch from -10.9 to -2.0, 10 deg to -0.3; zeros 1478 / 1328 -> 1389 / 1417 us.  --restore puts the old zeros back at the end.
Over Bluetooth (bleak; the PC app must be closed). One beep at the start: hands near the robot.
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
US_PER_DEG = 2000.0 / 180.0
DIR = {0: -1, 2: +1}                       # SERVO_DIR of the left and the right hip (config.h)


async def pitch_roll(R, secs=1.0):
    t0 = time.time(); await asyncio.sleep(secs)
    v = []
    for ts, ln in R.lines:
        m = re.match(r"^T(.)([01]),(-?\d+),(-?\d+),(-?\d+)$", ln)
        if m and ts >= t0:
            v.append((int(m.group(3)) / 10.0, int(m.group(4)) / 10.0, m.group(1)))
    if not v:
        return None, None, "?"
    return statistics.median(x[0] for x in v), statistics.median(x[1] for x in v), v[-1][2]


async def run(a):
    R = smv_ble.Robot(str(HERE / "logs_cam" / f"hip_offset_{time.strftime('%Y%m%d_%H%M%S')}_serial.log"))
    await R.connect()
    ka = asyncio.create_task(R.keepalive())
    try:
        await asyncio.sleep(1.0)
        z = {}
        for k in (0, 2):
            r = await R.ask(f"pget zero{k}", rf"pv zero{k} "); z[k] = float(r.split()[-1])
        p0, r0, letter = await pitch_roll(R, 1.5)
        print(f"state {letter}, battery {R.batt[-1] if R.batt else '?'} V, hip zeros {z[0]:.0f} / {z[2]:.0f} us, pitch {p0:+.1f}, roll {r0:+.1f}", flush=True)
        if letter != "L":
            print("not in the locked rest pose (state L): nothing done"); return
        winsound.Beep(1000, 300)
        await asyncio.sleep(1.0)

        async def set_off(dq):                     # dq = thigh angle added to both hips [deg], + = forward:
            # pulse = zero + dir * q * us/deg, so a thigh that should stand dq further forward at the same q needs zero + dir * dq * us/deg
            for k in (0, 2):
                await R.ask(f"pset zero{k} {z[k] + DIR[k] * dq * US_PER_DEG:.1f}", r"^(ok pset|err pset)")

        hist = [(0.0, p0, r0)]
        sign = +1.0                                # first try: thighs forward (a torso leaning back comes forward with them)
        dq = 0.0; best = (abs(p0 - a.target), 0.0)
        for n in range(int(a.max / a.step)):
            dq += sign * a.step
            await set_off(dq)
            p, rl, letter = await pitch_roll(R, 1.6)
            hist.append((dq, p, rl))
            print(f"  hips {dq:+5.1f} deg: pitch {p:+6.1f}, roll {rl:+5.1f}", flush=True)
            if abs(p) > 25 or abs(rl) > 25:
                print("  the robot tipped: stopping"); break
            if n == 0 and abs(p - a.target) > abs(p0 - a.target) + 0.3:      # wrong way: go back and turn round
                print("  that made it worse: turning round", flush=True)
                dq = 0.0; sign = -sign; await set_off(0.0); await asyncio.sleep(1.5)
                continue
            if abs(p - a.target) < best[0]:
                best = (abs(p - a.target), dq)
            if (p - a.target) * (p0 - a.target) <= 0:                         # passed the target
                break
        dq = best[1]
        await set_off(dq)
        p, rl, letter = await pitch_roll(R, 2.0)
        zl, zr = z[0] + DIR[0] * dq * US_PER_DEG, z[2] + DIR[2] * dq * US_PER_DEG
        print(f"closest to {a.target:+.1f} deg: hips {dq:+.1f} deg -> pitch {p:+.1f}, roll {rl:+.1f}; hip zeros now {zl:.0f} / {zr:.0f} us (were {z[0]:.0f} / {z[2]:.0f})")
        if a.restore:
            await set_off(0.0); await asyncio.sleep(1.0)
            print("old zeros put back")
        else:
            print("left set for this session (pset only, not saved)")
    finally:
        ka.cancel()
        await R.close()


if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("--step", type=float, default=2.0)
    ap.add_argument("--max", type=float, default=20.0)
    ap.add_argument("--target", type=float, default=-1.8, help="pitch to reach [deg] (the rest pose read -1.8 on 2026-11-28 14:40)")
    ap.add_argument("--restore", action="store_true")
    asyncio.run(run(ap.parse_args()))

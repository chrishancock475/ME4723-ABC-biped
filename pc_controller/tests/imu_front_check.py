"""imu_front_check.py - check (and with --apply redo) the IMU orientation calibration over Bluetooth (2026-12-02).

The robot's pitch zero was set on 2026-11-29 with the robot lying FLAT ON ITS FRONT (firmware "o f": that pose is taken
as exactly 90 deg forward). This script repeats that pose and reads what the robot reports there:
  about +90 deg  -> the calibration still fits; a rest pitch of +3 deg is then the robot really leaning forward
  clearly not 90 -> the sensor or the way the robot lies has changed
With --apply it then stores the new orientation (o, then o f) and writes the axes to pc_controller/imu_axes_<time>.txt.
Nothing is saved on the robot (no psave): the new axes last until the next power cycle.

Steps (the script beeps before each):
  1. robot standing still in the rest pose, locked            (1 beep)   -> gyro bias, reading, and with --apply "o"
  2. servos go limp; lay the robot flat on its front, still   (2 beeps)  -> reading, and with --apply "o f"
  3. stand the robot up again, hands off                      (3 beeps)  -> reset, reading

  py -3 pc_controller/tests/imu_front_check.py [--apply]
"""
import asyncio, os, sys, time, re, argparse, winsound
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import smv_ble as S

HERE = os.path.dirname(os.path.abspath(__file__))


def tele(R, t0):
    v = []
    for ts, ln in R.lines:
        m = re.match(r"T[A-Z]\d,(-?\d+),(-?\d+),", ln)
        if ts >= t0 and m: v.append((ts, int(m.group(1)) / 10, int(m.group(2)) / 10))
    return v


async def wait_still(R, cond, what, tmax=150):
    """wait until cond(pitch, roll) holds and the reading is steady for 3 s; returns (pitch, roll) means or None"""
    t0 = time.time(); print("  waiting: " + what, flush=True)
    while time.time() - t0 < tmax:
        await asyncio.sleep(0.25)
        v = [x for x in tele(R, time.time() - 3.0)]
        if len(v) > 15:
            p = [x[1] for x in v]; r = [x[2] for x in v]
            if max(p) - min(p) < 0.5 and max(r) - min(r) < 0.5 and cond(sum(p) / len(p), sum(r) / len(r)):
                return sum(p) / len(p), sum(r) / len(r)
    return None


async def main():
    ap = argparse.ArgumentParser(); ap.add_argument("--apply", action="store_true"); a = ap.parse_args()
    stamp = time.strftime("%Y%m%d_%H%M%S")
    R = S.Robot(os.path.join(HERE, "logs_cam", "imu_front_%s_serial.log" % stamp))
    await R.connect(); ka = asyncio.create_task(R.keepalive())
    try:
        winsound.Beep(1000, 250)
        s = await wait_still(R, lambda p, r: abs(p) < 12 and abs(r) < 12, "robot standing still in the rest pose")
        if not s: print("  the robot did not stand still: stopped"); return
        print("  g ->", await R.ask("g", r"^(ok|err) g", timeout=6.0)); await asyncio.sleep(2.0)
        s = await wait_still(R, lambda p, r: abs(p) < 12, "reading the rest pose")
        print("  STANDING: pitch %+.2f, roll %+.2f deg" % s, flush=True)
        if a.apply:
            await R.send("o"); await asyncio.sleep(2.0)
            print("  o sent (the up direction, roughly)")
        print("  x ->", await R.ask("x", r"^(ok|err) x"));
        for _ in range(2): winsound.Beep(1000, 250); await asyncio.sleep(0.15)
        f = await wait_still(R, lambda p, r: abs(p) > 60, "lay the robot FLAT ON ITS FRONT and let go")
        if not f: print("  the robot was not laid on its front within the time: stopped"); return
        await asyncio.sleep(1.5); f = await wait_still(R, lambda p, r: abs(p) > 60, "reading the front pose")
        print("  ON ITS FRONT: pitch %+.2f, roll %+.2f deg  (90.00 = the calibration of 2026-11-29 still fits this pose)" % f, flush=True)
        if a.apply:
            t0 = time.time(); await R.send("o f"); await asyncio.sleep(3.0)
            ax = [ln for ts, ln in R.lines if ts >= t0 and ("{" in ln or "IMU" in ln or "tilt too small" in ln)]
            print("\n".join("    " + x for x in ax))
            if any("{" in x for x in ax):
                fn = os.path.join(os.path.dirname(HERE), "imu_axes_%s.txt" % stamp)
                open(fn, "w").write("IMU orientation, o / o f over Bluetooth, %s (robot lying flat on its front = exact)\n" % stamp + "\n".join(ax) + "\n")
                print("  written:", fn)
            f2 = await wait_still(R, lambda p, r: abs(p) > 60, "front pose with the new axes")
            if f2: print("  ON ITS FRONT, new axes: pitch %+.2f, roll %+.2f deg" % f2)
        for _ in range(3): winsound.Beep(1000, 250); await asyncio.sleep(0.15)
        u = await wait_still(R, lambda p, r: abs(p) < 25 and abs(r) < 25, "stand the robot up again (hold it upright)")
        if not u: print("  the robot was not stood up within the time"); return
        print("  r ->", await R.ask("r", r"^(ok|err) r", timeout=4.0)); await asyncio.sleep(3.0)
        s2 = await wait_still(R, lambda p, r: abs(p) < 12, "hands off: reading the rest pose")
        if s2: print("  STANDING AGAIN: pitch %+.2f, roll %+.2f deg" % s2, flush=True)
    finally:
        ka.cancel(); await R.close()


if __name__ == "__main__":
    asyncio.run(main())

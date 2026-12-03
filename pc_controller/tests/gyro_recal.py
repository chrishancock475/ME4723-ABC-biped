"""gyro_recal.py - measure the gyro bias again with the robot standing still (firmware command g), over Bluetooth,
and print the tilt the robot reports before and after (2026-12-02).

Why: the tilt is the gyro integrated and pulled toward the accelerometer with the time constant acc_tau. A gyro bias b
[deg/s] left over from the start-up calibration shows as a steady tilt error of b x acc_tau: 0.5 deg/s is 0.5 deg at
acc_tau 1 s and 2.5 deg at acc_tau 5 s. The start-up calibration takes 2 s right after power-on, so a robot that is
still being set down then gets a wrong bias.

  py -3 pc_controller/tests/gyro_recal.py            the robot must stand still, locked, not held
"""
import asyncio, os, sys, time, re
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import smv_ble as S


async def tilt(R, secs):
    t0 = time.time(); await asyncio.sleep(secs)
    v = []
    for ts, ln in R.lines:
        m = re.match(r"T[A-Z]\d,(-?\d+),(-?\d+),", ln)
        if ts >= t0 and m: v.append((int(m.group(1)) / 10, int(m.group(2)) / 10))
    if not v: return None
    return sum(a for a, _ in v) / len(v), sum(b for _, b in v) / len(v), len(v)


async def main():
    logd = os.path.join(os.path.dirname(os.path.abspath(__file__)), "logs_cam")
    R = S.Robot(os.path.join(logd, "gyro_recal_%s_serial.log" % time.strftime("%Y%m%d_%H%M%S")))
    await R.connect(); ka = asyncio.create_task(R.keepalive())
    try:
        tau = await R.ask("pget acc_tau", r"^pv acc_tau ")
        print("  acc_tau on the robot:", tau)
        b = await tilt(R, 2.0); print("  before: pitch %+.2f, roll %+.2f deg (%d readings)" % b)
        r = await R.ask("g", r"^(ok|err) g", timeout=6.0); print("  g ->", r)
        await asyncio.sleep(1.0 + 3 * float(tau.split()[-1]) if tau else 4.0)      # let the filter settle (3 time constants)
        a = await tilt(R, 2.0); print("  after:  pitch %+.2f, roll %+.2f deg (%d readings)" % a)
        if "--tau1" in sys.argv:
            print("  ", await R.ask("pset acc_tau 1", r"^(ok|err) pset")); await asyncio.sleep(4.0)
            a = await tilt(R, 2.0); print("  at acc_tau 1: pitch %+.2f, roll %+.2f deg" % a[:2])
    finally:
        ka.cancel(); await R.close()


if __name__ == "__main__":
    asyncio.run(main())

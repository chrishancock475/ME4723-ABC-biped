"""rest_read.py - read the pitch and roll of the robot standing locked in its rest pose, over Bluetooth (2026-12-07).
No motion: sends only i (status) and g (gyro bias, robot still). For the 180-degree level check of a surface: run it,
turn the robot half a turn on the same spot, run it again; the slope is half the difference.

  python pc_controller/tests/rest_read.py [label]
"""
import asyncio, os, sys, time, re
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import smv_ble as S


async def main():
    label = sys.argv[1] if len(sys.argv) > 1 else "x"
    logd = os.path.join(os.path.dirname(os.path.abspath(__file__)), "logs_cam")
    R = S.Robot(os.path.join(logd, "rest_read_%s_%s_serial.log" % (label, time.strftime("%Y%m%d_%H%M%S"))))
    await R.connect(); ka = asyncio.create_task(R.keepalive())
    try:
        r = await R.ask("g", r"ok g|err g", timeout=5); print("g ->", r)
        await asyncio.sleep(1.0)
        v = []; st = ""
        for _ in range(8):
            ln = await R.ask("i", r"state \w+.*pitch", timeout=2.5)
            m = re.search(r"state (\w+).*pitch (-?[\d.]+) deg, roll (-?[\d.]+) deg", ln or "")
            if m: st = m.group(1); v.append((float(m.group(2)), float(m.group(3))))
            await asyncio.sleep(0.5)
        if v:
            p = [a for a, _ in v]; q = [b for _, b in v]
            print("%s: state %s, pitch %+.2f (%+.1f..%+.1f), roll %+.2f (%+.1f..%+.1f), n %d" % (
                label, st, sum(p) / len(p), min(p), max(p), sum(q) / len(q), min(q), max(q), len(v)))
        else:
            print("no status line")
    finally:
        ka.cancel(); await R.close()

asyncio.run(main())

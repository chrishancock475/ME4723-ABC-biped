"""After installing the recorder firmware: version, tick time with and without recording, download at two packet gaps.
The robot stays LOCKED throughout (no motion)."""
import asyncio
import os
import sys
import time

T = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, T)
import bb_fetch      # noqa: E402
import smv_ble       # noqa: E402


async def lt(R, what):
    r = await R.ask("lt", r"max tick \d+", 6.0)
    print(f"  lt ({what}): {r}", flush=True)
    await asyncio.sleep(0.3)
    return r


async def main():
    stamp = time.strftime("%Y%m%d_%H%M%S")
    base = os.path.join(T, "logs_cam", "bbcheck_" + stamp)
    R = smv_ble.Robot(base + "_serial.log")
    await R.connect()
    try:
        t0 = time.time()
        await R.send("ver")
        await asyncio.sleep(2.0)
        for ts, l in R.lines:
            if ts >= t0 and (l.startswith("ver ") or l.startswith("tables ")):
                print("  " + l)
        print("  bb ->", await R.ask("bb", r"^bb \d+", 3.0), flush=True)
        await lt(R, "reset counters")
        await asyncio.sleep(6.0)
        await lt(R, "6 s, recorder stopped")
        print("  bb arm ->", await R.ask("bb arm", r"^(ok bb|err bb)", 3.0))
        await asyncio.sleep(0.3)
        await lt(R, "reset counters")
        await asyncio.sleep(6.0)
        await lt(R, "6 s, recorder running")
        print("  bb stop ->", await R.ask("bb stop", r"^(ok bb|err bb)", 3.0), flush=True)
        for gap in (70, 30):
            t1 = time.time()
            info = await bb_fetch.fetch(R, gap)
            dt = time.time() - t1
            rows = bb_fetch.save(info, f"{base}_gap{gap}")
            print(f"  download at gap {gap} ms: {len(rows)} of {info['samples_on_robot']} samples in {dt:.1f} s, missing after retries {len(info['missing'])}; status {info['status']}", flush=True)
            for ln in info["summary"]:
                print("     " + ln)
        # how many needed a retry at gap 30: count the retry notes in the log
        print("  telemetry now:", R.state, R.pitch, R.roll)
    finally:
        await R.close()
    notes = [l for l in open(base + "_serial.log", encoding="utf-8") if "missing, asking again" in l]
    print("  retry notes:", len(notes))
    for l in notes:
        print("    " + l.strip())
    print("  log base:", base)


asyncio.run(main())

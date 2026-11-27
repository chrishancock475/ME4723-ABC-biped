"""bb_fetch.py - fetch and decode the robot's flight recorder (firmware Blackbox.h, spec SPEC-FBW-001 tool R1).

    py -3 bb_fetch.py                    download the stored recording over Bluetooth (robot LOCKED), write a CSV
    py -3 bb_fetch.py --arm 3            record 3 s now (max 2.56 s kept) with the robot as it is, then download
    py -3 bb_fetch.py --decode <log>     decode the '#' lines of a saved serial / Bluetooth log (no robot needed)
    py -3 bb_fetch.py --selftest         check the decoder against a reference encoder (no robot needed)
    options: --gap 30 (ms between Bluetooth packets for the download, 20-200), --out <base name>
    Download time for the full 256 samples (bare Nano, 2026-11-26): 39 s at gap 70, 19 s at 30, 16 s at 20, no loss.

The recorder keeps the last 2.56 s of the control loop at 100 Hz: IMU pitch, pitch rate and roll, the four commanded
joint angles, the four balance corrections, the robot state, the gait clock and the balance fade. It starts on unlock
and stops 0.5 s after a fall, x or h. THE NEXT UNLOCK CLEARS IT: fetch before unlocking again.

Output: logs_cam/bb_<stamp>.csv with the same first columns as the simulation's trace.csv
(t_s, pitch_deg, roll_deg, qLh..qRk, duLh..duRk), then rate_dps, state, gait, locked, gain, phase, robot_ms;
logs_cam/bb_<stamp>_serial.log (raw lines) and bb_<stamp>.json (status, clock offset, k_scale, missing samples).
Other test scripts use  rec = await bb_fetch.fetch(R)  with an open smv_ble.Robot.
"""
import argparse
import asyncio
import base64
import csv
import json
import struct
import sys
import time
from pathlib import Path

HERE = Path(__file__).resolve().parent
FMT = "<HH3h4h4hBB"                      # firmware BbSample, 28 bytes
STATE = ["HOLD", "RUN", "FALLEN", "LIMP", "CAL", "?", "?", "?"]
GAIT = ["standing", "starting", "walking", "stopping"]
COLS = ["t_s", "pitch_deg", "roll_deg", "qLh", "qLk", "qRh", "qRk", "duLh", "duLk", "duRh", "duRk",
        "rate_dps", "state", "gait", "locked", "gain", "phase", "robot_ms"]
assert struct.calcsize(FMT) == 28


def decode_line(ln):
    """'#' + 38 base64 characters -> dict (index, raw fields in engineering units); None if it is not a sample."""
    ln = ln.strip()
    if len(ln) != 39 or ln[0] != "#":
        return None
    try:
        raw = base64.b64decode(ln[1:] + "==", validate=True)
    except Exception:      # noqa: BLE001
        return None
    if len(raw) != 28:
        return None
    v = struct.unpack(FMT, raw)
    fl = v[0]
    return {"i": fl & 0x3FF, "state": STATE[(fl >> 10) & 7], "gait": GAIT[(fl >> 13) & 3], "locked": fl >> 15,
            "ms16": v[1], "pitch_deg": v[2] / 100.0, "rate_dps": v[3] / 10.0, "roll_deg": v[4] / 100.0,
            "q": [x / 100.0 for x in v[5:9]], "du": [x / 100.0 for x in v[9:13]],
            "gain": v[13] / 200.0, "phase": v[14] / 256.0}


def encode_sample(i, state, gait, locked, ms, pitch, rate, roll, q, du, gain, phase):
    """Reference encoder: the layout in Blackbox.h, written independently of decode_line (for --selftest)."""
    c = lambda x, k: max(-32767, min(32767, int(round(x * k))))      # noqa: E731
    fl = (i & 0x3FF) | (state << 10) | (gait << 13) | (0x8000 if locked else 0)
    b = bytearray()
    b += fl.to_bytes(2, "little") + (ms & 0xFFFF).to_bytes(2, "little")
    for x, k in [(pitch, 100), (rate, 10), (roll, 100)] + [(x, 100) for x in q] + [(x, 100) for x in du]:
        b += c(x, k).to_bytes(2, "little", signed=True)
    b += bytes([int(gain * 200 + 0.5), int(phase * 256) & 255])
    al = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
    out = "#"
    for j in range(0, 28, 3):          # the same loop as Blackbox::line
        w = b[j] << 16 | (b[j + 1] << 8 if j + 1 < 28 else 0) | (b[j + 2] if j + 2 < 28 else 0)
        out += al[w >> 18] + al[(w >> 12) & 63]
        if j + 1 < 28:
            out += al[(w >> 6) & 63]
        if j + 2 < 28:
            out += al[w & 63]
    return out


def assemble(samples, last_ms=None):
    """dict index -> sample  ->  rows in time order with robot_ms unwrapped and t_s from the first sample.
    last_ms = the robot's full millis() at the newest sample (the bb status line), to make robot_ms absolute."""
    idx = sorted(samples)
    rows, prev, ext = [], None, 0
    for i in idx:
        s = samples[i]
        if prev is not None:
            ext += (s["ms16"] - prev) & 0xFFFF          # forward steps only (10 ms each; a gap of < 65 s is safe)
        prev = s["ms16"]
        rows.append((i, ext, s))
    off = (last_ms - rows[-1][1]) if (rows and last_ms is not None) else (rows[0][2]["ms16"] if rows else 0)
    out = []
    for i, ext, s in rows:
        out.append({"i": i, "t_s": round((ext - rows[0][1]) / 1000.0, 3), "pitch_deg": s["pitch_deg"], "roll_deg": s["roll_deg"],
                    "qLh": s["q"][0], "qLk": s["q"][1], "qRh": s["q"][2], "qRk": s["q"][3],
                    "duLh": s["du"][0], "duLk": s["du"][1], "duRh": s["du"][2], "duRk": s["du"][3],
                    "rate_dps": s["rate_dps"], "state": s["state"], "gait": s["gait"], "locked": s["locked"],
                    "gain": s["gain"], "phase": round(s["phase"], 4), "robot_ms": ext + off})
    return out


def write_csv(rows, path):
    with open(path, "w", newline="", encoding="utf-8") as f:
        w = csv.DictWriter(f, fieldnames=COLS, extrasaction="ignore")
        w.writeheader()
        w.writerows(rows)


def summary(rows):
    """A few plain lines about the recording (what happened, when)."""
    if not rows:
        return ["no samples"]
    out = [f"{len(rows)} samples, {rows[-1]['t_s'] - rows[0]['t_s']:.2f} s, robot ms {rows[0]['robot_ms']}..{rows[-1]['robot_ms']}"]
    steps = [round(1000 * (b["t_s"] - a["t_s"])) for a, b in zip(rows, rows[1:])]
    if steps and (min(steps) < 8 or max(steps) > 12):
        out.append(f"sample spacing {min(steps)}..{max(steps)} ms (10 expected): late control ticks or missing samples")
    p = [r["pitch_deg"] for r in rows]
    rl = [r["roll_deg"] for r in rows]
    out.append(f"pitch {min(p):+.1f}..{max(p):+.1f} deg, roll {min(rl):+.1f}..{max(rl):+.1f} deg")
    g0 = next((r for r in rows if r["gain"] > 0), None)
    if g0:
        out.append(f"balance starts to fade in at t = {g0['t_s']:.2f} s (pitch {g0['pitch_deg']:+.1f} deg)")
    else:
        out.append("balance gain 0 for the whole recording")
    dmax = max(max(abs(r[k]) for k in ("duLh", "duLk", "duRh", "duRk")) for r in rows)
    out.append(f"largest balance correction {dmax:.1f} deg")
    end = next((r for r in rows if r["state"] != "RUN"), None)
    run = [r for r in rows if r["state"] == "RUN"]
    if end and run:
        d = "" if not g0 else f", {end['t_s'] - g0['t_s']:.2f} s after the balance came on"
        out.append(f"state RUN -> {end['state']} at t = {end['t_s']:.2f} s{d}: pitch {end['pitch_deg']:+.1f}, roll {end['roll_deg']:+.1f} deg")
    return out


async def fetch(R, gap=30, timeout_extra=6.0):
    """Download the recording through an open smv_ble.Robot. Returns {"rows", "status", "missing", "k_scale", ...}.
    The robot must be LOCKED. Samples lost on the way are asked for again (up to 3 rounds, at the 70 ms gap)."""
    t_pc = time.time()
    st = await R.ask("bb", r"^bb \d+ \d+ \d+", 3.0)
    if not st:
        raise RuntimeError("no answer to bb: firmware without the flight recorder?")
    f = st.split()
    count, mode, now_ms = int(f[1]), int(f[2]), int(f[3])
    last_ms = int(f[4]) if len(f) > 4 else None
    info = {"status": st, "pc_time_at_status": t_pc, "robot_ms_at_status": now_ms, "robot_ms_newest_sample": last_ms,
            "mode_before": mode, "samples_on_robot": count, "gap_ms": gap}
    k = await R.ask("pget k_scale", r"^pv k_scale ", 2.5)
    info["k_scale"] = float(k.split()[2]) if k else None
    got = {}

    async def pull(frm, n, g):
        t0 = time.time()
        await R.send(f"bb get {frm} {n} {g}")
        limit = t0 + n * 2 * g / 1000.0 * 1.6 + timeout_extra
        while time.time() < limit:
            await asyncio.sleep(0.05)
            for ts, ln in R.lines:
                if ts < t0:
                    continue
                if ln.startswith("err bb"):
                    raise RuntimeError(f"bb get refused: {ln} (the robot must be locked)")
                if ln.startswith("bbend"):
                    limit = 0
        for ts, ln in R.lines:
            if ts >= t0:
                s = decode_line(ln)
                if s and frm <= s["i"] < frm + n:
                    got[s["i"]] = s

    if count:
        await pull(0, count, gap)
        for _ in range(3):
            miss = [i for i in range(count) if i not in got]
            if not miss:
                break
            a = miss[0]
            b = next((j for j in range(a, count) if j in got), count)
            R.note(f"flight recorder: {len(miss)} samples missing, asking again for {a}..{b - 1}")
            await pull(a, b - a, 70)
    info["missing"] = [i for i in range(count) if i not in got]
    info["rows"] = assemble(got, last_ms)
    return info


def save(info, base):
    rows = info.pop("rows")
    write_csv(rows, str(base) + ".csv")
    info["summary"] = summary(rows)
    with open(str(base) + ".json", "w", encoding="utf-8") as f:
        json.dump(info, f, indent=1)
    info["rows"] = rows
    return rows


async def run(a):
    import smv_ble
    stamp = time.strftime("%Y%m%d_%H%M%S")
    base = Path(a.out) if a.out else HERE / "logs_cam" / f"bb_{stamp}"
    base.parent.mkdir(exist_ok=True)
    R = smv_ble.Robot(str(base) + "_serial.log")
    await R.connect()
    try:
        if a.arm > 0:
            r = await R.ask("bb arm", r"^(ok bb|err bb)", 3.0)
            print("  bb arm ->", r, flush=True)
            await asyncio.sleep(a.arm)
            print("  bb stop ->", await R.ask("bb stop", r"^(ok bb|err bb)", 3.0), flush=True)
        t0 = time.time()
        info = await fetch(R, a.gap)
        rows = save(info, base)
        print(f"  {info['status']}   k_scale {info['k_scale']}   downloaded in {time.time() - t0:.1f} s"
              f"{'' if not info['missing'] else '   MISSING ' + str(len(info['missing'])) + ' samples'}")
        for ln in info["summary"]:
            print("  " + ln)
        print(f"  -> {base}.csv" if rows else "  nothing recorded")
    finally:
        await R.close()


def decode_file(path, out):
    got = {}
    last = None
    for ln in open(path, encoding="utf-8", errors="replace"):
        f = ln.split()
        body = next((x for x in f if x.startswith("#") and len(x) == 39), None)       # works with "<pc ms> < #..." logs too
        s = decode_line(body) if body else None
        if s:
            got[s["i"]] = s
        if "bb" in f and len(f) >= f.index("bb") + 5 and all(x.isdigit() for x in f[f.index("bb") + 1:f.index("bb") + 5]):
            last = int(f[f.index("bb") + 4])
    rows = assemble(got, last)
    base = Path(out) if out else Path(path).with_suffix("")
    write_csv(rows, str(base) + "_bb.csv")
    for ln in summary(rows):
        print("  " + ln)
    print(f"  -> {base}_bb.csv")


def selftest():
    import math
    import random
    random.seed(4723)
    ok = True
    n = 256
    samples, lines = [], []
    ms0 = 4_000_000_000 % (1 << 32) - 1200          # crosses a 16-bit wrap inside the recording
    for i in range(n):
        t = i * 0.01
        s = dict(i=i, state=1 if t < 2.0 else 2, gait=(i // 64) & 3, locked=t >= 2.0, ms=ms0 + 10 * i,
                 pitch=-7.6 + 60 * max(0, t - 1.4) ** 2 * (-1), rate=-300.0 * max(0, t - 1.4) + random.uniform(-3, 3),
                 roll=3 * math.sin(6.28 * t), q=[14.5 + random.uniform(-25, 25), -90 * random.random(), -4.6, 15.0],
                 du=[random.uniform(-25, 25) for _ in range(4)], gain=min(1.0, max(0.0, (t - 1.0) / 0.5)), phase=(t / 3.2) % 1)
        samples.append(s)
        lines.append(encode_sample(**s))
    assert all(len(x) == 39 for x in lines)
    random.shuffle(lines)                           # arrival order must not matter
    got = {}
    for ln in lines[:-3] + ["T L1,-76,3,395", "ok bb", lines[-3][:20], "#" + "!" * 38] + lines[-3:]:
        d = decode_line(ln)
        if d:
            got[d["i"]] = d
    rows = assemble(got, last_ms=samples[-1]["ms"])
    if len(rows) != n:
        ok = False
        print("FAIL: sample count", len(rows))
    worst = {k: 0.0 for k in ("pitch", "rate", "roll", "q", "du", "gain", "phase", "t")}
    for s, r in zip(samples, rows):
        worst["pitch"] = max(worst["pitch"], abs(s["pitch"] - r["pitch_deg"]))
        worst["rate"] = max(worst["rate"], abs(s["rate"] - r["rate_dps"]))
        worst["roll"] = max(worst["roll"], abs(s["roll"] - r["roll_deg"]))
        worst["q"] = max(worst["q"], max(abs(a - b) for a, b in zip(s["q"], (r["qLh"], r["qLk"], r["qRh"], r["qRk"]))))
        worst["du"] = max(worst["du"], max(abs(a - b) for a, b in zip(s["du"], (r["duLh"], r["duLk"], r["duRh"], r["duRk"]))))
        worst["gain"] = max(worst["gain"], abs(s["gain"] - r["gain"]))
        worst["phase"] = max(worst["phase"], abs(s["phase"] - r["phase"]))
        worst["t"] = max(worst["t"], abs((s["ms"] - samples[0]["ms"]) / 1000 - r["t_s"]))
        if r["robot_ms"] != s["ms"] or r["state"] != STATE[s["state"]] or r["gait"] != GAIT[s["gait"]] or r["locked"] != int(s["locked"]):
            ok = False
            print("FAIL: sample", s["i"], r)
            break
    lim = {"pitch": 0.0051, "rate": 0.051, "roll": 0.0051, "q": 0.0051, "du": 0.0051, "gain": 0.0051, "phase": 1 / 256 + 1e-4, "t": 1e-9}     # phase is cut to 1/256 and printed to 4 places
    for k in worst:
        good = worst[k] <= lim[k]
        ok = ok and good
        print(f"  {'ok  ' if good else 'FAIL'} {k:5s} worst error {worst[k]:.4f} (limit {lim[k]:.4f})")
    for ln in summary(rows):
        print("  " + ln)
    print("SELFTEST", "PASS" if ok else "FAIL")
    return 0 if ok else 1


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--arm", type=float, default=0, help="record this many seconds now (balance state unchanged), then download")
    ap.add_argument("--gap", type=int, default=30, help="ms between Bluetooth packets during the download (20-200)")
    ap.add_argument("--out", default="", help="output base name (default logs_cam/bb_<stamp>)")
    ap.add_argument("--decode", default="", help="decode the '#' lines of this log file instead of connecting")
    ap.add_argument("--selftest", action="store_true")
    a = ap.parse_args()
    if a.selftest:
        sys.exit(selftest())
    if a.decode:
        decode_file(a.decode, a.out)
        return
    try:
        asyncio.run(run(a))
    except KeyboardInterrupt:
        print("stopped")


if __name__ == "__main__":
    main()

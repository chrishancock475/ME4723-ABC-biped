"""smv_ble.py - suspended motion tests over BLUETOOTH (when the USB port can't be reached, e.g. the left leg's side).

    py -3 smv_ble.py t4|t5|ramp|t6|t7|t8|t10|t11|t12|probe --leg L --forward left [--camera 1] [--cycles N]

Same tests and scoring as smv_run.ps1, but the robot is driven over Bluetooth LE (bleak; the PC app must be closed).
Firmware from 2026-11-25 15:5x streams the commanded joint angles over Bluetooth after "tq" (Q lines); they are
written into <base>_serial.log in the USB telemetry format, so track_joints.py analyse + compare_smv.py /
ramp_analyse.py score the run as usual. With older firmware (no Q lines) the commanded angles are rebuilt from the
commands sent (probe / t4 / t5 / ramp / t6 only; t7 / t8 / t10-t12 need the stream).

Ctrl-C = E-STOP (sends x). The robot stays LOCKED throughout (these tests need no unlock), so the keep-alive lock
does not apply; the runner still sends k every second.
probe: each joint 10 deg and back in turn (C1..C4 wiring / direction check); prints what the camera measured.
"""
import argparse
import asyncio
import json
import math
import re
import subprocess
import sys
import time
from pathlib import Path

from bleak import BleakClient, BleakScanner

HERE = Path(__file__).resolve().parent
NAME = "ABC-Biped"
RX = "6E400002-B5A3-F393-E0A9-E50E24DCCA9E"     # PC -> robot
TX = "6E400003-B5A3-F393-E0A9-E50E24DCCA9E"     # robot -> PC (notify, 20-byte packets)
TELE_HZ = 10.0
STATE_LETTER = {"C": "CAL", "X": "LIMP", "F": "FALLEN", "O": "HOLD", "L": "HOLD"}
GAIT_LETTER = {"S": "standing", "A": "starting", "W": "walking", "P": "stopping"}


class Robot:
    def __init__(self, log_path):
        self.log = open(log_path, "w", encoding="utf-8")
        self.lines = []            # (pc_s, text) received
        self.buf = ""
        self.client = None
        self.last_tx = 0.0
        self.batt = []
        self.state = "HOLD"         # from the compact status (T lines)
        self.pitch = self.roll = 0.0
        self.qlines = 0             # Q lines received (commanded joint angles)
        self.last_q = None          # latest commanded [qLh, qLk, qRh, qRk] from the Q stream
        self.ka_paused = False      # T10: stop the keep-alive
        self.events = []            # (pc_s, text) of "ev ..." lines

    def w(self, d, text):
        self.log.write(f"{int(time.time() * 1000)} {d} {text}\n")
        self.log.flush()

    def note(self, s):
        print(f"  # {s}", flush=True)
        self.w("#", s)

    def _rx(self, _, data: bytearray):
        self.buf += data.decode("utf-8", "replace")
        while "\n" in self.buf:
            ln, self.buf = self.buf.split("\n", 1)
            ln = ln.strip("\r")
            if not ln or ln == "ok k":
                continue
            self.lines.append((time.time(), ln))
            self.w("<", ln)
            m = re.match(r"^T(.)([01]),(-?\d+),(-?\d+),(-?\d+)$", ln)
            if m:
                c = m.group(1)
                self.state = STATE_LETTER.get(c, "RUN") if not (c == "L" and self.state == "RUN") else "RUN"
                self.code = c                # the raw letter: S standing, A starting, W walking, P stopping (also while finishing a step), ...
                self.pitch, self.roll = int(m.group(3)) / 10.0, int(m.group(4)) / 10.0
                if int(m.group(5)) > 0:
                    self.batt.append(int(m.group(5)) / 100.0)
            q = re.match(r"^Q(\d+),(-?\d+),(-?\d+),(-?\d+),(-?\d+),([SAWP])$", ln)
            if q:     # the same row as the USB telemetry (robot ms first): compare_smv / the watchdog read it as such
                self.qlines += 1
                v = [int(q.group(k)) / 10.0 for k in range(2, 6)]
                self.last_q = v
                self.w("<", f"{q.group(1)},{self.state},{GAIT_LETTER[q.group(6)]},0.000,0.00,{self.pitch:.2f},0.0,"
                            f"{self.roll:.2f},{v[0]:.1f},{v[1]:.1f},{v[2]:.1f},{v[3]:.1f},0.00,0.00,0.00,0.00")
            if ln.startswith("ev "):
                self.events.append((time.time(), ln))

    async def connect(self):
        dev = await BleakScanner.find_device_by_name(NAME, timeout=15)
        if not dev:
            sys.exit(f"robot '{NAME}' not found: powered, PC Bluetooth on, PC app closed?")
        self.client = BleakClient(dev)
        await self.client.connect()
        await self.client.start_notify(TX, self._rx)
        self.note("connected over Bluetooth")

    async def send(self, cmd):
        gap = 0.045 - (time.time() - self.last_tx)       # writes >= 40 ms apart (as the PC app)
        if gap > 0:
            await asyncio.sleep(gap)
        self.w(">", cmd)
        await self.client.write_gatt_char(RX, (cmd + "\n").encode(), response=False)
        self.last_tx = time.time()

    async def ask(self, cmd, pattern, timeout=2.5):
        t0 = time.time()
        await self.send(cmd)
        rx = re.compile(pattern)
        while time.time() - t0 < timeout:
            for ts, ln in self.lines:
                if ts >= t0 and rx.search(ln):
                    return ln
            await asyncio.sleep(0.02)
        return None

    async def must(self, cmd, pattern, what):
        r = await self.ask(cmd, pattern)
        if not r or r.startswith("err "):
            raise RuntimeError(f"{what}: {cmd} -> {r}")
        return r

    async def keepalive(self):
        while True:
            await asyncio.sleep(1.0)
            if time.time() - self.last_tx > 0.9 and not self.ka_paused:
                try:
                    await self.send("k")
                except Exception:      # noqa: BLE001
                    pass

    async def close(self):
        try:
            await self.client.disconnect()
        except Exception:      # noqa: BLE001
            pass
        self.log.close()


async def run(a):
    stamp = time.strftime("%Y%m%d_%H%M%S")
    base = HERE / "logs_cam" / f"smv_{a.test}_{a.leg}_{stamp}"
    base.parent.mkdir(exist_ok=True)
    R = Robot(str(base) + "_serial.log")
    R.note(f"test {a.test}, leg {a.leg}, forward {a.forward}, Bluetooth -> {base}")
    await R.connect()
    ka = asyncio.create_task(R.keepalive())
    cam, result, why, estopped = None, "PASS-RUN", "", False
    psetUsed, t10_result = [False], [None]

    async def restore(Rb):
        # k_scale / fall_p back: the saved values, or config.h's (pdef) when nothing is saved (after a USB upload)
        r = await Rb.ask("pload", r"^(ok pload|err pload)", 2.5)
        if r and "nothing_saved" in r:
            await Rb.must("pdef", r"^(ok pdef|err pdef)", "pdef")
        elif not r or r.startswith("err "):
            raise RuntimeError(f"pload ({r})")
    q = [0.0] * 4
    try:
        ver = await R.ask("ver", r"^ver ", 3)
        R.note(f"firmware: {ver}")
        # tq TOGGLES the joint stream and it stays on in the robot between connections: listen first, and only
        # send tq when no Q lines arrive
        await asyncio.sleep(1.5)
        if R.qlines == 0:
            await R.ask("tq", r"^(ok tq|err tq)", 2.5)
            n0, t0 = R.qlines, time.time()
            while R.qlines - n0 < 3 and time.time() - t0 < 3.0:
                await asyncio.sleep(0.1)
        n0 = R.qlines
        await asyncio.sleep(2.0)
        stream = R.qlines - n0 >= 3                   # ~10 per second when on, but they arrive in bursts
        R.note("joint stream: " + ("on (Q lines)" if stream else "NOT available (old firmware): commands rebuilt"))
        if a.test in ("t7", "t8", "t10", "t11", "t12") and not stream:
            raise RuntimeError(f"{a.test} needs the joint stream (tq): upload the 2026-11-25 15:5x firmware")
        if a.test in ("t7", "t8", "t10", "t11", "t12"):
            ori = await R.must("pget ori", r"^(pv ori |err pget)", "ori")
            if float(ori.split()[2]) != 1:
                raise RuntimeError("IMU orientation not calibrated (ori 0)")
        await R.must("i", r"^(ok i|err i)", "status")
        await asyncio.sleep(0.5)
        if R.batt and R.batt[-1] < a.min_start_v:
            raise RuntimeError(f"battery {R.batt[-1]} V < {a.min_start_v} V")
        rp = []
        for n in ("rp_lh", "rp_lk", "rp_rh", "rp_rk"):
            r = await R.must(f"pget {n}", rf"^(pv {n} |err pget)", n)
            rp.append(float(r.split()[2]))
        order = 1 if rp[0] >= rp[2] else -1
        nearH = 0 if a.leg == "L" else 2
        nearK = nearH + 1
        away = order if a.leg == "L" else -order
        q = rp[:]

        async def Q(j, deg, hold=2.0):
            n = q[:]
            n[j] = deg
            if (n[0] - n[2]) * order < 10:
                raise RuntimeError(f"plan error: q {j} {deg} puts the hips {abs(n[0] - n[2]):.1f} deg apart / crossed")
            r = await R.ask(f"q {j} {deg:g}", r"^(ok q|err q)", 2.5)
            if r != "ok q":
                raise RuntimeError(f"q {j} {deg:g} refused ({r})")
            q[:] = n
            await asyncio.sleep(hold)

        if not a.no_video:
            cam = subprocess.Popen([sys.executable, str(HERE / "track_joints.py"), "record", "--out", str(base),
                                    "--camera", str(a.camera), "--seconds", "3600", "--leg", a.leg, "--forward", a.forward])
            t0 = time.time()
            while not Path(str(base) + "_frames.csv").exists() and time.time() - t0 < 15:
                await asyncio.sleep(0.2)
            if not Path(str(base) + "_frames.csv").exists():
                raise RuntimeError("the camera did not start")
            await asyncio.sleep(1.5)

        # sync wiggle (as smv_run.ps1), also enters calibration at the rest pose
        r = await R.ask(f"q {nearH} {rp[nearH]:g}", r"^(ok q|err q)", 2.5)
        if r != "ok q":
            raise RuntimeError(f"no safe q in this firmware ({r})")
        R.note("sync wiggle")
        await asyncio.sleep(1.0)
        for _ in range(2):
            await Q(nearH, rp[nearH] + 5 * away, 0.6)
            await Q(nearH, rp[nearH], 0.8)
        await R.send("h")
        q[:] = rp
        await asyncio.sleep(1.5)

        R.note(f"BEGIN {a.test}")
        if a.test == "t4":
            R.note("T4 rest hold 60 s")
            await asyncio.sleep(60)
        elif a.test == "t5":
            await R.ask(f"q {nearH} {rp[nearH]:g}", r"^(ok q|err q)")
            await asyncio.sleep(1.0)
            far = 2 - nearH
            R.note(f"T5 hip {nearH}")
            await Q(far, rp[far] - 17.5 * away, 1.5)
            for d in (5, -5, 15, -15, 0):
                await Q(nearH, rp[nearH] + d, 2.0)
            await Q(far, rp[far], 1.5)
            R.note(f"T5 knee {nearK}")
            await Q(nearH, rp[nearH] + 22.5 * away, 1.5)
            for d in (-5, -15, -30, 5, 0):
                await Q(nearK, rp[nearK] + d, 2.0)
            await Q(nearH, rp[nearH], 1.5)
            await R.send("h")
            q[:] = rp
            await asyncio.sleep(1.5)
        elif a.test == "ramp":
            R.note(f"RAMP 1 deg/s, leg {a.leg}")
            await R.ask(f"q {nearH} {rp[nearH]:g}", r"^(ok q|err q)")
            await asyncio.sleep(1.5)
            h0 = rp[nearH]
            path = [h0 + away * d for d in range(1, 21)] + [h0 + away * d for d in range(19, -6, -1)] + \
                   [h0 + away * d for d in range(-4, 1)]
            R.note(f"RAMP hip {nearH} from {h0}")
            for v in path:
                await Q(nearH, round(v, 2), 1.0)
            await asyncio.sleep(1.0)
            R.note(f"RAMP knee {nearK}")
            k0 = rp[nearK]
            for d in list(range(1, 41)) + list(range(39, -6, -1)) + list(range(-4, 1)):
                await Q(nearK, k0 - d, 1.0)
            await asyncio.sleep(1.0)
            await R.send("h")
            q[:] = rp
            await asyncio.sleep(1.5)
        elif a.test == "t6":
            R.note("T6 E-STOP timing: near leg raised and bent, then x")
            await R.ask(f"q {nearH} {rp[nearH]:g}", r"^(ok q|err q)")
            await asyncio.sleep(1.0)
            await Q(nearH, rp[nearH] + 22.5 * away, 1.0)
            await Q(nearK, -40, 2.0)
            await R.send("x")
            estopped = True
            await asyncio.sleep(3.0)
            await R.must("r", r"^(ok r|err r)", "reset after the E-STOP")
            estopped = False
            q[:] = rp
            await asyncio.sleep(2.0)
        elif a.test == "t7":
            R.note("T7 unlock glide (rest -> start pose), then T9 rest glide")
            await R.must("u", r"^(ok u|err u)", "unlock")
            await asyncio.sleep(3.0)
            await R.send("h")
            await asyncio.sleep(2.5)
            await R.must("l", r"^(ok l|err l)", "lock")
        elif a.test in ("t8", "t11", "t12"):
            cyc = a.cycles or {"t8": 6, "t11": 3, "t12": 90}[a.test]
            R.note(f"{a.test} gait in the air: {cyc} cycles")
            if a.test != "t11":
                await R.must("pset k_scale 0", r"^(ok pset|err pset)", "k_scale 0")
            await R.must("pset fall_p 60", r"^(ok pset|err pset)", "fall_p 60")
            psetUsed[0] = True
            await R.must("u", r"^(ok u|err u)", "unlock")
            await asyncio.sleep(2.0)
            await R.must("w", r"^(ok w|err w)", "walk")
            t_end = time.time() + 1.0 + a.cycle_s * cyc
            while time.time() < t_end:
                if R.batt and R.batt[-1] < a.min_v:
                    raise RuntimeError(f"battery {R.batt[-1]} V below {a.min_v} V")
                if any("fall" in e for _, e in R.events):
                    raise RuntimeError("fall detected")
                await asyncio.sleep(0.5)
            await R.send("s")
            await asyncio.sleep(a.cycle_s / 2 + 1.5)      # the robot finishes the step it is in before it stands
            await R.send("h")
            await asyncio.sleep(2.5)
            await restore(R)
            psetUsed[0] = False
            await R.must("l", r"^(ok l|err l)", "lock")
        elif a.test == "t10":
            R.note("T10 keep-alive lock: unlock, walk 2 cycles, then silence")
            await R.must("pset k_scale 0", r"^(ok pset|err pset)", "k_scale 0")
            await R.must("pset fall_p 60", r"^(ok pset|err pset)", "fall_p 60")
            psetUsed[0] = True
            await R.must("u", r"^(ok u|err u)", "unlock")
            await asyncio.sleep(1.5)
            await R.must("w", r"^(ok w|err w)", "walk")
            await asyncio.sleep(1.0 + a.cycle_s * 2)
            R.ka_paused = True
            t_last = R.last_tx
            R.note("T10 silence (no keep-alive) from here")
            t0 = time.time()
            lock = None
            while time.time() - t0 < 8:
                ev = [t for t, e in R.events if t > t_last and "no keep-alive" in e]
                if ev:
                    lock = ev[0] - t_last
                    break
                await asyncio.sleep(0.05)
            R.ka_paused = False
            R.note(f"T10 lock after {lock:.2f} s of silence" if lock is not None else "T10 NO lock within 8 s")
            t10_result[0] = lock
            await asyncio.sleep(3.0)          # the walk stops at the next landing
            await R.send("s")
            await asyncio.sleep(2.5)
            await R.send("h")
            await asyncio.sleep(2.5)
            await restore(R)
            psetUsed[0] = False
            await R.must("l", r"^(ok l|err l)", "lock")
        elif a.test == "probe":
            await R.ask(f"q {nearH} {rp[nearH]:g}", r"^(ok q|err q)")
            await asyncio.sleep(1.5)
            plan = [(0, rp[0] + 10 * order), (1, rp[1] - 10), (2, rp[2] - 10 * order), (3, rp[3] - 10)]
            for j, v in plan:
                R.note(f"PROBE q{j} {v:g}")
                await Q(j, v, 2.0)
                R.note(f"PROBE back q{j}")
                await Q(j, rp[j], 2.0)
            await R.send("h")
            q[:] = rp
            await asyncio.sleep(1.5)
        R.note(f"END {a.test}")
    except (KeyboardInterrupt, asyncio.CancelledError):
        result, why = "ESTOP", "Ctrl-C"
        try:
            await R.send("x")
            estopped = True
        except Exception:      # noqa: BLE001
            pass
    except Exception as e:      # noqa: BLE001
        result, why = "ABORT", str(e)
        R.note("ABORT: " + why)
    finally:
        try:
            if not estopped:
                await R.send("s")
                await asyncio.sleep(0.3)
                await R.send("h")
                await asyncio.sleep(1.5)
            if psetUsed[0]:
                await R.send("pload")
                await asyncio.sleep(0.5)
                await R.send("pdef")
                await asyncio.sleep(0.5)
            await R.send("l")
            await asyncio.sleep(0.5)
        except Exception:      # noqa: BLE001
            pass
        if cam:
            Path(str(base) + ".stop_rec").write_text("stop")
            try:
                cam.wait(15)
            except subprocess.TimeoutExpired:
                cam.kill()
        ka.cancel()
        await R.close()

    if R.qlines == 0:
        synth_telemetry(str(base) + "_serial.log")
    run = {"test": a.test, "leg": a.leg, "forward": a.forward, "port": "BLE", "camera": a.camera, "cycles": 0,
           "result": result, "reason": why, "battery_min_V": min(R.batt) if R.batt else None,
           "battery_last_V": R.batt[-1] if R.batt else None, "video": not a.no_video, "watchdog": False,
           "started": stamp, "cycles": a.cycles,
           "link": "bluetooth, joint stream (tq)" if R.qlines else "bluetooth (commanded angles rebuilt from the sent commands)",
           "t10_lock_s": t10_result[0]}
    Path(str(base) + "_run.json").write_text(json.dumps(run, indent=1))
    print(f"run: {result} {why}\nlog: {base}_serial.log", flush=True)
    if cam and Path(str(base) + ".mp4").exists():
        subprocess.run([sys.executable, str(HERE / "track_joints.py"), "analyse", str(base)])
        if a.test == "ramp":
            subprocess.run([sys.executable, str(HERE / "ramp_analyse.py"), str(base)])
        elif a.test == "probe":
            probe_report(str(base))
        else:
            subprocess.run([sys.executable, str(HERE / "compare_smv.py"), str(base)])


def synth_telemetry(log_path):
    """Append USB-format telemetry rows (10 Hz) rebuilt from the confirmed q / h / x / r commands and the robot's
    compact Bluetooth status (state, pitch, roll)."""
    rows = [ln.rstrip("\n").split(" ", 2) for ln in open(log_path, encoding="utf-8") if ln[:1].isdigit()]
    rows = [(int(r[0]) / 1000.0, r[1], r[2] if len(r) > 2 else "") for r in rows if len(r) >= 2]
    rp = {}
    for _, d, tx in rows:
        m = re.match(r"^pv (rp_[lr][hk]) (-?[\d.]+)", tx)
        if d == "<" and m:
            rp[m.group(1)] = float(m.group(2))
    rest = [rp.get(k, 0.0) for k in ("rp_lh", "rp_lk", "rp_rh", "rp_rk")]
    events = []          # (time, kind, joint, value)
    pending = None
    for t, d, tx in rows:
        if d == ">":
            p = tx.split()
            if p and p[0] == "q" and len(p) == 3:
                pending = (int(p[1]), float(p[2]))
            elif tx in ("h", "r"):
                events.append((t, "rest", 0, 0))
            elif tx == "x":
                events.append((t, "limp", 0, 0))
        elif d == "<" and tx.startswith("ok q") and pending:
            events.append((t, "q", *pending))
            pending = None
    status = []
    for t, d, tx in rows:
        m = re.match(r"^T(.)([01]),(-?\d+),(-?\d+),(-?\d+)$", tx) if d == "<" else None
        if m:
            status.append((t, STATE_LETTER.get(m.group(1), "RUN"), int(m.group(3)) / 10.0, int(m.group(4)) / 10.0))
    if not rows:
        return
    t0, t1 = rows[0][0], rows[-1][0]
    cur, state, ei, si = rest[:], "HOLD", 0, 0
    pitch = roll = 0.0
    out = []
    t = t0
    while t <= t1:
        while ei < len(events) and events[ei][0] <= t:
            _, kind, j, v = events[ei]
            if kind == "q":
                cur[j] = v
                state = "CAL"
            elif kind == "rest":
                cur, state = rest[:], "HOLD"
            else:
                state = "LIMP"
            ei += 1
        while si < len(status) and status[si][0] <= t:
            _, st, pitch, roll = status[si]
            if st in ("LIMP", "FALLEN", "CAL", "HOLD"):
                state = st if not (st == "HOLD" and state == "CAL") else state
            si += 1
        ms = int(t * 1000)
        out.append(f"{ms} < {ms},{state},standing,0.000,0.00,{pitch:.2f},0.0,{roll:.2f},"
                   f"{cur[0]:.1f},{cur[1]:.1f},{cur[2]:.1f},{cur[3]:.1f},0.00,0.00,0.00,0.00")
        t += 1.0 / TELE_HZ
    with open(log_path, "a", encoding="utf-8") as f:
        f.write("\n".join(out) + "\n")


def probe_report(base):
    import csv
    import numpy as np
    A = [r for r in csv.DictReader(open(base + "_angles.csv")) if r["ok"] == "1"]
    t = np.array([float(r["unix_s"]) for r in A])
    hip = np.array([float(r["hip_deg"]) for r in A])
    kn = np.array([float(r["knee_deg"]) for r in A])
    notes = [(int(ln.split(" ", 2)[0]) / 1000.0, ln.split(" ", 2)[2].strip()) for ln in open(base + "_serial.log", encoding="utf-8")
             if " # PROBE" in ln]

    def at(ts):
        m = (t > ts - 0.6) & (t < ts - 0.1)
        return (float(np.median(hip[m])), float(np.median(kn[m]))) if m.any() else (math.nan, math.nan)
    print("\nprobe: what moved for each 10 deg command (measured hip / knee change)")
    for (ta, na), (tb, _) in zip(notes[0::2], notes[1::2]):
        h0, k0 = at(ta)
        h1, k1 = at(tb)
        print(f"  {na:<22} hip {h1 - h0:+6.1f}  knee {k1 - k0:+6.1f}")


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("test", choices=["t4", "t5", "ramp", "t6", "t7", "t8", "t10", "t11", "t12", "probe"])
    ap.add_argument("--leg", choices=["L", "R"], default="L")
    ap.add_argument("--forward", choices=["left", "right"], default="left")
    ap.add_argument("--camera", type=int, default=1)
    ap.add_argument("--min-start-v", type=float, default=3.7)
    ap.add_argument("--min-v", type=float, default=3.4, help="gait tests stop below this battery voltage")
    ap.add_argument("--cycles", type=int, default=0, help="gait cycles (default t8 6, t11 3, t12 90)")
    ap.add_argument("--cycle-s", type=float, default=11.6,
                    help="seconds per gait cycle of the tables on the robot: 11.6 for set 3 (gait S13), 3.2 for sets 0 to 2")
    ap.add_argument("--no-video", action="store_true")
    a = ap.parse_args()
    try:
        asyncio.run(run(a))
    except KeyboardInterrupt:
        print("stopped")


if __name__ == "__main__":
    main()

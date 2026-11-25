"""Score one suspended motion validation run against the spec (docs/SPEC_suspended_motion_validation.md, section 7).

  py -3 compare_smv.py logs_cam/smv_t8_L_20261125_101500            (base name written by smv_run.ps1)
  py -3 compare_smv.py <base> --ble-log air_walk_keepalive_<time>.txt   (T10: keep-alive lock timing)

Reads <base>_serial.log (smv_run.ps1: '<unix_ms> <dir> <text>', dir < received, > sent, # note),
<base>_angles.csv (track_joints.py analyse) and <base>_run.json / <base>_meta.json.
Writes <base>_result.md (metric table, PASS / FAIL) and <base>_plot.png (commanded vs measured).

Time base: telemetry rows carry the firmware ms; they are mapped to PC time with the smallest observed
(PC receive - firmware) offset. Video frames carry the PC time they were read. The total lag (camera + servo) is
found by cross-correlating the measured near hip with its command in the sync wiggle; the servo lag is that minus
the camera latency in logs_cam/camera_latency.json (track_joints.py latency), when it exists.
"""
import argparse
import csv
import json
import re
import sys
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))
from track_joints import JOINT_COL, parse_log_line, parse_tele  # noqa: E402

HERE = Path(__file__).resolve().parent
Q_MIN = {"qLh": -50, "qLk": -110, "qRh": -50, "qRk": -110}   # firmware config.h
Q_MAX = {"qLh": 75, "qLk": 15, "qRh": 75, "qRk": 15}
LIM = dict(step=2.0, rms=3.0, peak=6.0, lag=0.060, jitter=1.0, hold=3.0, estop=0.2, glide=(0.9, 1.1), overshoot=2.0,
           rom=3.0, stop=1.7, keepalive=3.3, reject=5.0, endurance=1.0)


class Run:
    def __init__(self, base):
        self.base = Path(str(base).removesuffix(".mp4"))
        b = str(self.base)
        self.run = json.loads(Path(b + "_run.json").read_text(encoding="utf-8-sig")) if Path(b + "_run.json").exists() else {}
        self.meta = json.loads(Path(b + "_meta.json").read_text()) if Path(b + "_meta.json").exists() else {}
        m = re.search(r"smv_([a-z0-9]+)_([LR])_", self.base.name)
        self.test = self.run.get("test") or (m.group(1) if m else "?")
        self.leg = self.run.get("leg") or self.meta.get("leg") or (m.group(2) if m else "L")
        self.hipc, self.kneec = JOINT_COL[self.leg]
        # serial log
        self.tele, self.sent, self.notes, self.recv = [], [], [], []
        for ln in open(b + "_serial.log", encoding="utf-8-sig", errors="replace"):
            r = parse_log_line(ln)
            if not r:
                continue
            ms, d, text = r
            if d == ">":
                self.sent.append((ms / 1000.0, text.strip()))
            elif d == "#":
                self.notes.append((ms / 1000.0, text.strip()))
            else:
                t = parse_tele(text)
                if t:
                    self.tele.append((ms, t))
                else:
                    self.recv.append((ms / 1000.0, text.strip()))
        if self.tele:
            off = min(pc - t["ms"] for pc, t in self.tele)
            self.tt = np.array([(t["ms"] + off) / 1000.0 for _, t in self.tele])
            self.T = {c: np.array([t[c] for _, t in self.tele]) for c in ("qLh", "qLk", "qRh", "qRk")}
            self.state = [t["state"] for _, t in self.tele]
            self.gait = [t["gait"] for _, t in self.tele]
        # video angles
        self.vt = None
        ap = Path(b + "_angles.csv")
        if ap.exists():
            rows = [r for r in csv.DictReader(open(ap)) if r["ok"] == "1"]
            allrows = sum(1 for _ in open(ap)) - 1
            self.reject = 100.0 * (1 - len(rows) / allrows) if allrows else 100.0
            if rows:
                self.vt = np.array([float(r["unix_s"]) for r in rows])
                self.vh = np.array([float(r["hip_deg"]) for r in rows])
                self.vk = np.array([float(r["knee_deg"]) for r in rows])
                self.hk = np.array([float(r["hk_px"]) for r in rows])
        cl = HERE / "logs_cam" / "camera_latency.json"
        self.cam_lat = json.loads(cl.read_text())["median_s"] if cl.exists() else None

    def note_t(self, prefix):
        return next((t for t, n in self.notes if n.startswith(prefix)), None)

    def sent_t(self, cmd, after=0.0):
        return next((t for t, c in self.sent if c == cmd and t >= after), None)

    def cmd_at(self, col, t):
        return np.interp(t, self.tt, self.T[col])


def xcorr_lag(r, t0, t1, meas, col, max_lag=0.5):
    """lag [s] that best aligns the measured angle with the command in [t0, t1] (100 Hz grid)"""
    g = np.arange(t0, t1, 0.01)
    if len(g) < 50:
        return None
    m = np.interp(g, r.vt, meas)
    best, best_l = None, None
    for lag in np.arange(-0.1, max_lag, 0.005):
        c = r.cmd_at(col, g - lag)
        if np.std(c) < 0.5:
            return None
        e = np.mean(((m - m.mean()) - (c - c.mean())) ** 2)
        if best is None or e < best:
            best, best_l = e, lag
    return float(best_l)


def window(r, t0, t1, lag):
    k = (r.vt >= t0) & (r.vt <= t1)
    t = r.vt[k]
    return t, r.vh[k], r.vk[k], r.cmd_at(r.hipc, t - lag), r.cmd_at(r.kneec, t - lag)


def holds(t, cmd, min_len=1.2):
    """segments where the command stays constant (+-0.05 deg) for >= min_len s: list of (t_start, t_end, value)"""
    out, i = [], 0
    while i < len(t):
        j = i
        while j + 1 < len(t) and abs(cmd[j + 1] - cmd[i]) < 0.05:
            j += 1
        if t[j] - t[i] >= min_len:
            out.append((t[i], t[j], float(cmd[i])))
        i = j + 1
    return out


def glide(t, cmd, meas, t_from, t_to):
    """command glide duration, measured overshoot and final error for one rest <-> start move"""
    k = (t >= t_from) & (t <= t_to)
    t, c, m = t[k], cmd[k], meas[k]
    if len(t) < 10 or abs(c[-1] - c[0]) < 1:
        return None
    # the glide is min-jerk: its first / last few % are very slow, so time it from the first to the last change of
    # the command (telemetry is 0.1 deg resolution, ~0.15 s apart)
    thr = max(0.05, 0.02 * abs(c[-1] - c[0]))
    moving = np.nonzero(np.abs(c - c[0]) > thr)[0]
    done = np.nonzero(np.abs(c - c[-1]) > thr)[0]
    if not len(moving) or not len(done):
        return None
    i0 = max(0, moving[0] - 1)
    # duration from the 10 % -> 90 % crossing times (interpolated); a min-jerk move spends 52 % of its time there
    fr = (c - c[0]) / (c[-1] - c[0])
    def cross(level):
        j = int(np.argmax(fr >= level))
        if j == 0:
            return t[0]
        return t[j - 1] + (level - fr[j - 1]) / max(1e-9, fr[j] - fr[j - 1]) * (t[j] - t[j - 1])
    dur = (cross(0.9) - cross(0.1)) / 0.52
    # measured relative to the steady offset just before the glide (camera / sticker offsets are not glide errors)
    bias = float(np.median((m - c)[:max(3, i0)]))
    mr = m - bias
    sgn = np.sign(c[-1] - c[0])
    over = max(0.0, float(np.max(sgn * (mr - c[-1]))))
    final = float(np.median(mr[-8:]) - c[-1])
    return dur, over, final


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("base")
    ap.add_argument("--ble-log", help="air_walk log of the BLE side (T10)")
    ap.add_argument("--no-plot", action="store_true")
    a = ap.parse_args()
    r = Run(a.base)
    res = []   # (metric, value text, limit text, ok or None)

    def add(name, val, lim, ok):
        res.append((name, val, lim, ok))

    if not r.tele:
        sys.exit("no telemetry rows in the serial log")
    t_beg, t_end = r.note_t("BEGIN") or r.tt[0], r.note_t("END") or r.tt[-1]
    t_sync = r.note_t("sync wiggle")
    # firmware limits on all four joints
    lim_ok = all(np.all((r.T[c] >= Q_MIN[c] - 0.05) & (r.T[c] <= Q_MAX[c] + 0.05)) for c in r.T)
    add("Commanded joints inside Q_MIN / Q_MAX", "yes" if lim_ok else "NO", "always", lim_ok)
    fell = "FALLEN" in r.state
    add("No fall detected", "yes" if not fell else "FALLEN", "always", not fell)
    batt = [float(m.group(1)) for _, s in r.recv for m in [re.search(r"battery ([\d.]+) V", s)] if m]
    if batt:
        add("Battery (min)", f"{min(batt):.2f} V", ">= 3.40 V", min(batt) >= 3.4)

    lag = 0.0
    if r.vt is not None:
        add("Frames rejected", f"{r.reject:.1f} %", f"< {LIM['reject']:.0f} %", r.reject < LIM["reject"])
        hkm = float(np.median(r.hk))
        add("Scale (H-K = 100 mm)", f"{100 / hkm:.3f} mm/px ({hkm:.0f} px)", "info", None)
        if t_sync:
            l = xcorr_lag(r, t_sync, t_beg, r.vh, r.hipc)
            if l is not None:
                lag = l
        add("Total lag, camera + servo (sync wiggle)", f"{lag * 1000:.0f} ms", "info", None)
        if r.cam_lat is not None:
            sl = lag - r.cam_lat
            add("Servo lag (total - camera latency)", f"{sl * 1000:.0f} ms", f"<= {LIM['lag'] * 1000:.0f} ms", sl <= LIM["lag"])
        t, mh, mk, ch, ck = window(r, t_beg, t_end, lag)
        test = r.test

        if test == "t4":
            k = t >= t_beg + 1.0
            for nm, m, c in (("hip", mh[k], ch[k]), ("knee", mk[k], ck[k])):
                err = float(np.median(m - c))
                mf = np.convolve(m, np.ones(5) / 5, "valid")
                pp = float(mf.max() - mf.min()) if len(mf) else float("nan")
                add(f"T4 {nm}: rest pose error", f"{err:+.1f} deg", f"+-{LIM['hold']:.0f} deg", abs(err) <= LIM["hold"])
                add(f"T4 {nm}: jitter p-p", f"{pp:.2f} deg", f"< {LIM['jitter']:.0f} deg", pp < LIM["jitter"])

        if test == "t5":
            for nm, cmdcol, m_this, m_other, c_this, c_other in (("hip", r.hipc, mh, mk, ch, ck), ("knee", r.kneec, mk, mh, ck, ch)):
                hs = holds(t, c_this)
                lv = []
                for h0, h1, v in hs:
                    kk = (t >= h1 - min(1.0, 0.5 * (h1 - h0))) & (t <= h1)    # the settled end of each hold
                    if kk.sum() >= 5:
                        lv.append((v, float(np.median(m_this[kk])), float(np.median(m_other[kk])), float(np.median(c_other[kk]))))
                if len(lv) < 3:
                    add(f"T5 {nm}: steps found", str(len(lv)), ">= 3", False)
                    continue
                dc = np.diff([x[0] for x in lv])
                dm = np.diff([x[1] for x in lv])
                do = np.diff([x[2] for x in lv])
                big = np.abs(dc) >= 1
                if not big.any():
                    add(f"T5 {nm}: steps found", "0 moves", ">= 3", False)
                    continue
                slope = float(np.polyfit(dc[big], dm[big], 1)[0]) if big.sum() >= 2 else float(dm[big][0] / dc[big][0])
                add(f"T5 {nm}: direction (measured / commanded slope)", f"{slope:+.2f}", "> 0 (about +1)", slope > 0.5)
                serr = float(np.max(np.abs(dm[big] - dc[big])))
                add(f"T5 {nm}: worst step error", f"{serr:.1f} deg", f"+-{LIM['step']:.0f} deg", serr <= LIM["step"])
                # wiring: the other joint of this leg must not follow (it is commanded still while this one steps)
                same = big & (np.abs(np.diff([x[3] for x in lv])) < 0.5)   # steps where the other joint was commanded still
                other = "knee" if nm == "hip" else "hip"
                if same.any():
                    oth = float(np.max(np.abs(do[same])))
                    add(f"T5 {nm} steps: {other} stays still (wiring)", f"{oth:.1f} deg", "< 3 deg", oth < 3)

        if test == "t6":
            tx = r.sent_t("x", t_beg)
            if tx:
                pre = (t > tx - 0.6) & (t < tx)
                if pre.sum() >= 3:
                    base_k, base_h = np.median(mk[pre]), np.median(mh[pre])
                    moved = np.nonzero((t >= tx) & ((np.abs(mk - base_k) > 2) | (np.abs(mh - base_h) > 2)))[0]
                    if len(moved):
                        d = t[moved[0]] - tx - (r.cam_lat or 0.0)
                        add("T6 E-STOP to limp (leg starts to drop)", f"{d * 1000:.0f} ms" + ("" if r.cam_lat else " (camera latency not removed)"),
                            f"<= {LIM['estop'] * 1000:.0f} ms", d <= LIM["estop"])
                    else:
                        add("T6 E-STOP to limp", "leg did not move", "<= 200 ms", False)
            # USB prints "servos LIMP"; over Bluetooth the compact status reports state X (limp) and locked = 1
            lp = any("servos LIMP" in s for _, s in r.recv) or any(s.startswith("TX1,") for _, s in r.recv)
            add("T6 state LIMP, LOCKED reported", "yes" if lp else "NO", "yes", lp)

        if test == "t7":
            tu, th_ = r.sent_t("u", t_beg), r.sent_t("h", t_beg)
            for lbl, ta, tb in (("T7 unlock glide", tu, th_), ("T9 rest glide", th_, t_end)):
                if ta is None or tb is None:
                    continue
                for nm, col, m in (("hip", r.hipc, mh), ("knee", r.kneec, mk)):
                    g = glide(t, r.cmd_at(col, t - lag), m, ta, tb)
                    if g is None:
                        continue
                    dur, over, fin = g
                    add(f"{lbl} {nm}: duration (command)", f"{dur:.2f} s", "1.0 +-0.1 s", LIM["glide"][0] <= dur <= LIM["glide"][1])
                    add(f"{lbl} {nm}: overshoot", f"{over:.1f} deg", f"<= {LIM['overshoot']:.0f} deg", over <= LIM["overshoot"])
                    add(f"{lbl} {nm}: final pose error", f"{fin:+.1f} deg", "+-3 deg", abs(fin) <= 3)

        if test in ("t8", "t11", "t12"):
            tw, ts = r.sent_t("w", t_beg), r.sent_t("s", t_beg)
            if tw and ts:
                g0, g1 = tw + 1.5, ts
                k = (t >= g0) & (t <= g1)
                lw = xcorr_lag(r, g0, g1, r.vh, r.hipc)
                if lw is not None:
                    add("Gait: total lag (hip)", f"{lw * 1000:.0f} ms", "info", None)
                    if r.cam_lat is not None:
                        add("Gait: servo lag", f"{(lw - r.cam_lat) * 1000:.0f} ms", "<= 60 ms", lw - r.cam_lat <= LIM["lag"])
                for nm, m, c in (("hip", mh[k], ch[k]), ("knee", mk[k], ck[k])):
                    if len(m) < 30:
                        continue
                    e = m - c
                    rms, peak = float(np.sqrt(np.mean(e ** 2))), float(np.max(np.abs(e)))
                    add(f"Gait {nm}: RMS error", f"{rms:.2f} deg", f"<= {LIM['rms']:.0f} deg", rms <= LIM["rms"])
                    add(f"Gait {nm}: peak error", f"{peak:.1f} deg", f"<= {LIM['peak']:.0f} deg", peak <= LIM["peak"])
                    romm = np.percentile(m, 98) - np.percentile(m, 2)
                    romc = np.percentile(c, 98) - np.percentile(c, 2)
                    add(f"Gait {nm}: range of motion meas / cmd", f"{romm:.1f} / {romc:.1f} deg", f"+-{LIM['rom']:.0f} deg", abs(romm - romc) <= LIM["rom"])
                    add(f"Gait {nm}: bias (mean error)", f"{float(np.mean(e)):+.2f} deg", "info", None)
                    if test == "t12" and len(e) > 200:
                        n = len(e) // 10
                        r0, r1 = np.sqrt(np.mean(e[:n] ** 2)), np.sqrt(np.mean(e[-n:] ** 2))
                        add(f"T12 {nm}: RMS change first -> last 10 %", f"{r0:.2f} -> {r1:.2f} deg", f"<= {LIM['endurance']:.0f} deg", abs(r1 - r0) <= LIM["endurance"])

    # telemetry-only checks
    if r.test in ("t8", "t11", "t12"):
        ts = r.sent_t("s", t_beg)
        if ts:
            kk = [i for i, x in enumerate(r.tt) if x >= ts and r.gait[i] == "standing"]
            if kk:
                d = r.tt[kk[0]] - ts
                add("T9 stop: s -> standing", f"{d:.2f} s", f"<= {LIM['stop']:.1f} s (one step)", d <= LIM["stop"])
            else:
                add("T9 stop: s -> standing", "never", "<= 1.7 s", False)
        pl = [s for _, s in r.recv if s.startswith("pv k_scale") or s.startswith("pv fall_p")]
        if pl:
            add("pload restored", " / ".join(pl[-2:]), "saved values", None)
    if a.ble_log:
        txt = Path(a.ble_log).read_text(errors="replace")
        m0 = re.search(r"t0_unix ([\d.]+)", txt)
        sends = [float(x) for x in re.findall(r"^\s*([\d.]+) > ", txt, re.M)]
        lock = [t for t, s in r.recv if "LOCKED: no keep-alive" in s]
        if m0 and sends and lock:
            last = float(m0.group(1)) + max(s for s in sends if float(m0.group(1)) + s < lock[0])
            d = lock[0] - last
            add("T10 keep-alive lock after the last BLE message", f"{d:.2f} s", f"<= {LIM['keepalive']:.1f} s", d <= LIM["keepalive"])
        else:
            add("T10 keep-alive lock", "not found (need t0_unix in the BLE log and LOCKED on USB)", "<= 3.3 s", False)

    # report
    verdict = "PASS" if all(x[3] is None or bool(x[3]) for x in res) else "FAIL"   # (numpy bools: not "is False")
    if r.run.get("result") not in (None, "PASS-RUN"):
        verdict = "FAIL"
    lines = [f"# SMV result: {r.base.name}", "",
             f"Test **{r.test}**, leg {r.leg}, run {r.run.get('result', '?')} {r.run.get('reason', '')}".rstrip(), "",
             "| Metric | Value | Limit | Result |", "|---|---|---|---|"]
    for n, v, l, ok in res:
        lines.append(f"| {n} | {v} | {l} | {'info' if ok is None else ('PASS' if ok else '**FAIL**')} |")
    lines += ["", f"**Overall: {verdict}**", ""]
    Path(str(r.base) + "_result.md").write_text("\n".join(lines), encoding="utf-8")
    print("\n".join(lines))

    if not a.no_plot and r.vt is not None:
        import matplotlib
        matplotlib.use("Agg")
        import matplotlib.pyplot as plt
        fig, ax = plt.subplots(2, 1, figsize=(11, 6), sharex=True)
        t0 = r.vt[0]
        for i, (nm, col, m) in enumerate((("hip", r.hipc, r.vh), ("knee", r.kneec, r.vk))):
            ax[i].plot(r.tt - t0, r.T[col], color="#999999", lw=1, label="commanded (telemetry)")
            ax[i].plot(r.vt - t0, m, color="#1f6fb4", lw=1.2, label="measured (video)")
            for ts_, c in r.sent:
                if t0 <= ts_ <= r.vt[-1]:
                    ax[i].axvline(ts_ - t0, color="#d08000", lw=0.5, alpha=0.6)
            ax[i].set_ylabel(f"{nm} {col} [deg]")
            ax[i].grid(alpha=0.3)
        ax[0].legend(loc="upper right", fontsize=8)
        ax[1].set_xlabel("time from the first video frame [s]  (orange = commands sent)")
        ax[0].set_title(f"{r.base.name}: {verdict}")
        fig.tight_layout()
        fig.savefig(str(r.base) + "_plot.png", dpi=110)
        print("plot: " + str(r.base) + "_plot.png")


if __name__ == "__main__":
    main()

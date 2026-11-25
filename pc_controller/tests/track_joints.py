"""Webcam joint tracker for the suspended motion validation (docs/SPEC_suspended_motion_validation.md).

Finds five colored markers on the near leg (spec 3.4) and measures the real hip and knee angles,
in the firmware convention: hip + = thigh forward, knee + = shin forward (relative to the thigh),
both from the torso line T1 (upper) -> T2 (lower).

  py -3 track_joints.py pick --camera 1                   click T1 T2 H K F on a live frame -> smv_markers.json
  py -3 track_joints.py pick --image photo.jpg            same, on a still
  py -3 track_joints.py image photo.jpg --forward right   angles of one still (T0 protractor check)
  py -3 track_joints.py record --out logs_cam/run1 --camera 1 --seconds 60 --leg L --forward right [--show]
  py -3 track_joints.py analyse logs_cam/run1             video -> run1_angles.csv
  py -3 track_joints.py latency --camera 1                camera latency: point the camera at this screen

record writes <out>.mp4, <out>_frames.csv (frame, PC unix time of each frame) and <out>_meta.json; it stops after
--seconds, on q / Esc in the preview window, or when the file <out>.stop_rec appears (smv_run.ps1 writes it).

Watchdog (record --watch <serial log> ...): compares the measured angles with the commanded ones from the
smv_run.ps1 serial log and writes <out>.estop when they differ by more than --trip-deg for --trip-s. smv_run.ps1
sends x (limp) when that file appears. It is a second stop, never a replacement for the operator's E-STOP.

Forward: which way the robot walks in the image (right or left). Camera index 1 = Logi C270 on this PC.
Needs only Python 3 + OpenCV + NumPy.
"""
import argparse
import csv
import json
import math
import os
import sys
import time
from collections import deque
from pathlib import Path

import cv2
import numpy as np

HERE = Path(__file__).resolve().parent
MARKERS_FILE = Path(os.environ.get("SMV_MARKERS", HERE / "smv_markers.json"))   # SMV_MARKERS: tests use their own
NAMES = ["T", "H", "K", "F"]           # T = the two torso markers (same color)
DEFAULT_MARKERS = {                      # HSV ranges (OpenCV: H 0..180). Re-pick under your lighting.
    "T": {"ranges": [[[100, 120, 60], [130, 255, 255]]], "count": 2},   # blue
    "H": {"ranges": [[[40, 80, 60], [85, 255, 255]]], "count": 1},      # green
    "K": {"ranges": [[[20, 110, 110], [35, 255, 255]]], "count": 1},    # yellow
    "F": {"ranges": [[[0, 120, 70], [8, 255, 255]], [[170, 120, 70], [180, 255, 255]]], "count": 1},  # red
    "min_area": 20,
}
JOINT_COL = {"L": ("qLh", "qLk"), "R": ("qRh", "qRk")}
TELE_COLS = "ms,state,gait,tau,speed,pitch_deg,pitchrate_dps,roll_deg,qLh,qLk,qRh,qRk,duLh,duLk,duRh,duRk".split(",")


# ----------------------------------------------------------------------------- markers and angles
def load_markers(path=MARKERS_FILE):
    if Path(path).exists():
        m = json.loads(Path(path).read_text())
        for k, v in DEFAULT_MARKERS.items():
            m.setdefault(k, v)
        return m
    return json.loads(json.dumps(DEFAULT_MARKERS))


def open_cam(index, w=1280, h=720, fps=30):
    for api in (cv2.CAP_DSHOW, cv2.CAP_MSMF, cv2.CAP_ANY):
        cap = cv2.VideoCapture(index, api)
        if cap.isOpened():
            cap.set(cv2.CAP_PROP_FRAME_WIDTH, w)
            cap.set(cv2.CAP_PROP_FRAME_HEIGHT, h)
            cap.set(cv2.CAP_PROP_FPS, fps)
            cap.set(cv2.CAP_PROP_BUFFERSIZE, 1)
            ok, f = cap.read()
            if ok:
                return cap, f
        cap.release()
    sys.exit(f"camera {index} did not open (unplugged, or another app such as Camera / Teams / the PC app has it)")


def find_markers(frame, M):
    """-> dict name -> list of (x, y, area); T sorted top first."""
    hsv = cv2.cvtColor(frame, cv2.COLOR_BGR2HSV)
    k3 = np.ones((3, 3), np.uint8)
    out = {}
    for name in NAMES:
        spec = M[name]
        if spec.get("count", 1) == 0:          # fixed-torso mode: no torso stickers
            out[name] = []
            continue
        mask = None
        for lo, hi in spec["ranges"]:
            m = cv2.inRange(hsv, np.array(lo, np.uint8), np.array(hi, np.uint8))
            mask = m if mask is None else mask | m
        mask = cv2.morphologyEx(mask, cv2.MORPH_OPEN, k3)
        n, _, stats, cents = cv2.connectedComponentsWithStats(mask, 8)
        blobs = [(cents[i][0], cents[i][1], int(stats[i, cv2.CC_STAT_AREA]),
                  roundness(stats[i])) for i in range(1, n)
                 if stats[i, cv2.CC_STAT_AREA] >= M.get("min_area", 20)]
        blobs.sort(key=lambda b: -b[2])
        if M.get("pos") and name in ("H", "K", "F"):
            out[name] = blobs                      # all candidates: chosen by position below
            continue
        blobs = blobs[:spec["count"]]
        if name == "T":
            blobs.sort(key=lambda b: b[1])
        out[name] = blobs
    if M.get("pos"):
        choose_by_position(out, M["pos"], frame.shape)
    return out


def roundness(st):
    """1 for a filled round / square blob (a sticker), near 0 for a thin wire or cable"""
    bw, bh, a = st[cv2.CC_STAT_WIDTH], st[cv2.CC_STAT_HEIGHT], st[cv2.CC_STAT_AREA]
    return float(min(bw, bh) / max(bw, bh, 1) * min(1.0, a / max(1, 0.75 * bw * bh)))


_TRACK = {}     # last accepted K / F position (pixels) per video: the next frame takes the candidate nearest to it


def reset_track():
    _TRACK.clear()


def choose_by_position(out, pos, shape):
    """Pick H, K, F from the color candidates by geometry (used when the stickers' colors are close to wires):
    H near where it was clicked (the hip axis does not move with the chassis clamped; if no blob is there the
    clicked point itself is used), K one thigh length from H, F one shin length from K and far from H."""
    h, w = shape[:2]
    P = {n: np.array([pos[n][0] * w, pos[n][1] * h]) for n in ("H", "K", "F")}
    hk0, kf0 = np.linalg.norm(P["K"] - P["H"]), np.linalg.norm(P["F"] - P["K"])
    dist = lambda b, c: float(np.hypot(b[0] - c[0], b[1] - c[1]))
    stick = lambda bs: sorted([b for b in bs if b[3] > 0.4], key=lambda b: -b[2])   # round blobs, largest first
    for n in ("H", "K", "F"):
        out[n] = stick(out[n])
    # the hip axis cannot move (chassis clamped): always the clicked point, so H never jumps between a pale
    # sticker blob and nothing (that read as 2 deg of fake jitter)
    H = (P["H"][0], P["H"][1], 0, 1.0)
    out["H"] = [H]
    def ang_ok(b, frm, ref_vec, max_deg):        # direction from frm within max_deg of the clicked direction
        v = np.array([b[0] - frm[0], b[1] - frm[1]])
        c = float(v @ ref_vec) / max(1e-6, np.linalg.norm(v) * np.linalg.norm(ref_vec))
        return c > math.cos(math.radians(max_deg))
    ks = [b for b in out["K"] if abs(dist(b, H) - hk0) < 0.2 * hk0 and ang_ok(b, H, P["K"] - P["H"], 80)]   # gait hip -28..+53 deg
    if ks:   # nearest to the last frame's K (or the clicked K), not the largest: a wire segment can be larger
        ref = _TRACK.get("K", P["K"])
        ks = [min(ks, key=lambda b: dist(b, ref))]
    out["K"] = ks[:1]
    if not ks:
        out["F"] = []
        return
    K = ks[0]
    _TRACK["K"] = (K[0], K[1])
    # F: one shin length from K; with the knee folded to -90 deg H-F shrinks to ~0.71 of the straight leg
    fs = [b for b in out["F"] if abs(dist(b, K) - kf0) < 0.25 * kf0 and dist(b, H) > 0.55 * (hk0 + kf0)
          and ang_ok(b, K, P["F"] - P["K"], 160)]
    if fs:
        ref = _TRACK.get("F", P["F"])
        fs = [min(fs, key=lambda b: dist(b, ref))]
        _TRACK["F"] = (fs[0][0], fs[0][1])
    out["F"] = fs[:1]


def perp(a, forward):
    """unit vector 90 deg from a, toward the robot's forward side (image coordinates, y down)"""
    return np.array([a[1], -a[0]]) if forward == "right" else np.array([-a[1], a[0]])


def fixed_down(M):
    """fixed-torso mode (chassis clamped, no T stickers): the torso 'down' direction in the image, else None.
    Default: straight down in the image (camera level, chassis vertical; the robot's IMU pitch tells you if not)."""
    if M.get("T", {}).get("count", 2) != 0:
        return None
    return M.get("fixed_torso_down", [0.0, 1.0])


def angles(mk, forward, fixed=None, hip_gain=1.0):
    """-> (torso_deg, hip_deg, knee_deg, hk_px) or None if a marker is missing.
    fixed: torso 'down' vector in the image when there are no torso markers (fixed_down)."""
    if not mk["H"] or not mk["K"] or not mk["F"]:
        return None
    if fixed is None and len(mk["T"]) < 2:
        return None
    H, K, F = (np.array(mk[n][0][:2]) for n in ("H", "K", "F"))
    if fixed is not None:
        d = np.array(fixed, float)
    else:
        T1, T2 = (np.array(b[:2]) for b in mk["T"])
        d = T2 - T1
    if np.linalg.norm(d) < 1:
        return None
    d = d / np.linalg.norm(d)                                  # "down" along the torso
    fwd_img = np.array([1.0, 0.0]) if forward == "right" else np.array([-1.0, 0.0])
    torso = math.degrees(math.atan2(-d @ fwd_img, d @ np.array([0.0, 1.0])))   # + = top leaning forward
    v = K - H
    hk = float(np.linalg.norm(v))
    if hk < 1:
        return None
    hip = math.degrees(math.atan2(v @ perp(d, forward), v @ d))
    u = v / hk
    s = F - K
    knee = math.degrees(math.atan2(s @ perp(u, forward), s @ u))
    if hip_gain != 1.0:
        # measurement correction (smv_markers.json "hip_gain"): the hip axis is hidden, so the thigh line H->K is
        # distorted; scale the thigh angle and keep the shin line (hip + knee, independent of H) unchanged
        shin = hip + knee
        hip = hip * hip_gain
        knee = shin - hip
    return torso, hip, knee, hk


def overlay(frame, mk, a, extra=""):
    col = {"T": (255, 80, 0), "H": (0, 200, 0), "K": (0, 220, 255), "F": (0, 0, 255)}
    for n in NAMES:
        for b in mk[n]:
            cv2.circle(frame, (int(b[0]), int(b[1])), 9, col[n], 2)
    if len(mk["T"]) == 2:
        cv2.line(frame, tuple(int(c) for c in mk["T"][0][:2]), tuple(int(c) for c in mk["T"][1][:2]), col["T"], 1)
    if mk["H"] and mk["K"]:
        cv2.line(frame, tuple(int(c) for c in mk["H"][0][:2]), tuple(int(c) for c in mk["K"][0][:2]), col["H"], 2)
    if mk["K"] and mk["F"]:
        cv2.line(frame, tuple(int(c) for c in mk["K"][0][:2]), tuple(int(c) for c in mk["F"][0][:2]), col["K"], 2)
    txt = "markers missing" if a is None else f"torso {a[0]:+6.1f}  hip {a[1]:+6.1f}  knee {a[2]:+6.1f}  HK {a[3]:.0f}px"
    cv2.putText(frame, txt + extra, (10, 28), cv2.FONT_HERSHEY_SIMPLEX, 0.7, (0, 0, 0), 4)
    cv2.putText(frame, txt + extra, (10, 28), cv2.FONT_HERSHEY_SIMPLEX, 0.7, (255, 255, 255), 1)
    return frame


# ----------------------------------------------------------------------------- watchdog (reads smv_run.ps1's serial log)
class TeleTail:
    """incremental reader of the serial log: lines '<unix_ms> < <text>'; keeps (pc_s, q dict) of telemetry rows"""

    def __init__(self, path):
        self.path, self.pos, self.rows, self.buf = Path(path), 0, deque(maxlen=2000), ""

    def poll(self):
        if not self.path.exists():
            return
        with open(self.path, "r", encoding="utf-8-sig", errors="replace") as f:
            f.seek(self.pos)
            self.buf += f.read()
            self.pos = f.tell()
        *lines, self.buf = self.buf.split("\n")
        for ln in lines:
            r = parse_log_line(ln)
            if r and r[1] == "<":
                t = parse_tele(r[2])
                if t:
                    self.rows.append((r[0] / 1000.0, t))

    def at(self, t):
        """commanded row at PC time t (nearest earlier), or None"""
        best = None
        for ts, row in reversed(self.rows):
            if ts <= t:
                best = (ts, row)
                break
        return best


def parse_log_line(ln):
    p = ln.rstrip("\r").split(" ", 2)
    if len(p) < 3 or not p[0].isdigit():
        return None
    return int(p[0]), p[1], p[2]


def parse_tele(text):
    f = text.strip().split(",")
    if len(f) != len(TELE_COLS) or not f[0].isdigit():
        return None
    try:
        r = {c: float(v) for c, v in zip(TELE_COLS, f) if c not in ("state", "gait")}
    except ValueError:
        return None
    r["state"], r["gait"] = f[1], f[2]
    return r


# ----------------------------------------------------------------------------- commands
def cmd_record(a):
    reset_track()
    M = load_markers()
    out = Path(a.out)
    out.parent.mkdir(parents=True, exist_ok=True)
    stop_file, estop_file = Path(str(out) + ".stop_rec"), Path(str(out) + ".estop")
    for p in (stop_file, estop_file):
        if p.exists():
            p.unlink()
    cap, f = open_cam(a.camera, a.width, a.height)
    h, w = f.shape[:2]
    vw = cv2.VideoWriter(str(out) + ".mp4", cv2.VideoWriter_fourcc(*"mp4v"), 30, (w, h))
    if not vw.isOpened():
        sys.exit("could not open the video writer")
    fr = open(str(out) + "_frames.csv", "w", newline="")
    fr.write("frame,unix_s\n")
    tail = TeleTail(a.watch) if a.watch else None
    hipc, kneec = JOINT_COL[a.leg]
    bad_since, tripped, n, t0 = None, False, 0, time.time()
    live = a.show or tail is not None
    print(f"recording {w}x{h} from camera {a.camera} -> {out}.mp4" + ("  (watchdog on)" if tail else ""), flush=True)
    try:
        while time.time() - t0 < a.seconds and not stop_file.exists():
            ok, f = cap.read()
            ts = time.time()
            if not ok:
                continue
            vw.write(f)
            fr.write(f"{n},{ts:.4f}\n")
            n += 1
            if not live:
                continue
            mk = find_markers(f, M)
            ang = angles(mk, a.forward, fixed_down(M), M.get("hip_gain", 1.0))
            extra = ""
            if tail is not None:
                tail.poll()
                c = tail.at(ts - a.lag)
                if c and ang and ts - c[0] < 0.5 + a.lag and c[1]["state"] in ("RUN", "CAL"):
                    err = max(abs(ang[1] - c[1][hipc]), abs(ang[2] - c[1][kneec]))
                    extra = f"  err {err:4.1f}"
                    if err > a.trip_deg:
                        bad_since = bad_since or ts
                        if ts - bad_since > a.trip_s and not tripped:
                            why = (f"measured hip {ang[1]:.1f} knee {ang[2]:.1f} vs commanded {c[1][hipc]:.1f} {c[1][kneec]:.1f}"
                                   f" for {ts - bad_since:.2f} s")
                            estop_file.write_text(why)
                            tripped = True
                            print("WATCHDOG TRIP: " + why, flush=True)
                    else:
                        bad_since = None
                else:
                    bad_since = None
            if a.show:
                cv2.imshow("track_joints (q = stop)", overlay(f, mk, ang, extra))
                if cv2.waitKey(1) & 0xFF in (ord("q"), 27):
                    break
    finally:
        dt = time.time() - t0
        vw.release()
        fr.close()
        cap.release()
        cv2.destroyAllWindows()
        meta = {"camera": a.camera, "width": w, "height": h, "frames": n, "seconds": round(dt, 2),
                "fps": round(n / dt, 2) if dt else 0, "leg": a.leg, "forward": a.forward, "lag_s": a.lag,
                "watchdog": bool(tail), "tripped": tripped, "markers": M}
        Path(str(out) + "_meta.json").write_text(json.dumps(meta, indent=1))
        print(f"recorded {n} frames in {dt:.1f} s ({meta['fps']} fps)", flush=True)
    if a.analyse:
        analyse(out, show=False)


def analyse(base, show=False):
    reset_track()
    base = Path(str(base).removesuffix(".mp4"))
    meta = json.loads(Path(str(base) + "_meta.json").read_text())
    M = meta.get("markers") or load_markers()
    if MARKERS_FILE.exists():
        M = load_markers()                     # re-picked colors win
    forward = meta["forward"]
    times = {}
    fp = Path(str(base) + "_frames.csv")
    if fp.exists():
        with open(fp) as f:
            for r in csv.DictReader(f):
                times[int(r["frame"])] = float(r["unix_s"])
    cap = cv2.VideoCapture(str(base) + ".mp4")
    rows, i = [], 0
    while True:
        ok, f = cap.read()
        if not ok:
            break
        mk = find_markers(f, M)
        a = angles(mk, forward, fixed_down(M), M.get("hip_gain", 1.0))
        areas = {n: (mk[n][0][2] if mk[n] else 0) for n in ("H", "K", "F")}
        if M.get("pos") and mk["H"] and mk["H"][0][2] == 0:
            areas.pop("H")                       # hip taken from the clicked point: no blob to check
        if fixed_down(M) is None:
            areas["T"] = min((b[2] for b in mk["T"]), default=0) if len(mk["T"]) == 2 else 0
        rows.append([i, times.get(i, i / 30.0), a, areas])
        if show:
            cv2.imshow("analyse (q = stop)", overlay(f, mk, a))
            if cv2.waitKey(1) & 0xFF in (ord("q"), 27):
                show = False
                cv2.destroyAllWindows()
        i += 1
    cap.release()
    # quality: blob areas within 3x their median, H-K length within 10 % of its median
    med = {n: np.median([r[3][n] for r in rows if r[3].get(n, 0) > 0] or [1]) for n in ("T", "H", "K", "F")}
    hks = [r[2][3] for r in rows if r[2]]
    hkm = float(np.median(hks)) if hks else 0
    nbad = 0
    with open(str(base) + "_angles.csv", "w", newline="") as f:
        wr = csv.writer(f)
        wr.writerow(["frame", "unix_s", "torso_deg", "hip_deg", "knee_deg", "hk_px", "ok", "flags"])
        for fr_i, ts, a, ar in rows:
            flags = [n for n in ar if ar[n] == 0 or ar[n] > 3 * med[n]]
            if a and hkm and abs(a[3] - hkm) > 0.1 * hkm:
                flags.append("len")
            ok = a is not None and not flags
            nbad += not ok
            wr.writerow([fr_i, f"{ts:.4f}"] + ([f"{a[0]:.2f}", f"{a[1]:.2f}", f"{a[2]:.2f}", f"{a[3]:.1f}"] if a else ["", "", "", ""])
                        + [int(ok), "+".join(flags)])
    n = len(rows)
    rej = 100.0 * nbad / n if n else 100
    print(f"{base.name}: {n} frames, {rej:.1f} % rejected, H-K {hkm:.1f} px = {100.0 / hkm if hkm else float('nan'):.3f} mm/px"
          f" -> {base.name}_angles.csv")
    return rej, hkm


def cmd_image(a):
    M = load_markers()
    f = cv2.imread(a.path)
    if f is None:
        sys.exit("cannot read " + a.path)
    mk = find_markers(f, M)
    ang = angles(mk, a.forward, fixed_down(M), M.get("hip_gain", 1.0))
    if ang is None:
        print("markers missing: " + ", ".join(f"{n} {len(mk[n])}" for n in NAMES))
    else:
        print(f"torso {ang[0]:+.2f}  hip {ang[1]:+.2f}  knee {ang[2]:+.2f} deg   H-K {ang[3]:.1f} px ({100 / ang[3]:.3f} mm/px)")
    out = Path(a.path).with_name(Path(a.path).stem + "_marked.jpg")
    cv2.imwrite(str(out), overlay(f, mk, ang))
    print("overlay: " + str(out))


def cmd_pick(a):
    if a.image:
        f = cv2.imread(a.image)
    else:
        cap, f = open_cam(a.camera, a.width, a.height)
        for _ in range(15):                       # let the exposure settle
            ok, g = cap.read()
            f = g if ok else f
        cap.release()
    order = ["T1 (torso, upper)", "T2 (torso, lower)", "H (hip axis)", "K (knee axis)", "F (shin)"]
    if a.no_torso:
        order = order[2:]
    npts = len(order)
    pts = []
    disp = f.copy()

    def click(ev, x, y, *_):
        if ev == cv2.EVENT_LBUTTONDOWN and len(pts) < npts:
            pts.append((x, y))
            cv2.circle(disp, (x, y), 8, (255, 255, 255), 2)

    cv2.namedWindow("pick")
    cv2.setMouseCallback("pick", click)
    while len(pts) < npts:
        d = disp.copy()
        cv2.putText(d, "click " + order[len(pts)] + "   (Esc = cancel)", (10, 28), cv2.FONT_HERSHEY_SIMPLEX, 0.7, (0, 0, 255), 2)
        cv2.imshow("pick", d)
        if cv2.waitKey(20) & 0xFF == 27:
            sys.exit("cancelled")
    cv2.destroyAllWindows()
    hsv = cv2.cvtColor(f, cv2.COLOR_BGR2HSV)

    def sample(p):
        x, y = p
        return np.median(hsv[max(0, y - 3):y + 4, max(0, x - 3):x + 4].reshape(-1, 3), axis=0)

    def ranges(samples):
        hsvs = np.array(samples)
        h = float(np.median(hsvs[:, 0]))
        smin = float(hsvs[:, 1].min())
        slo = max(60, smin - 60) if not a.no_torso else max(12, 0.5 * smin)    # pale stickers: position does the rest
        vlo = max(40, float(hsvs[:, 2].min()) - 70)
        lo, hi = h - 10, h + 10
        r = [[[max(0, lo), slo, vlo], [min(180, hi), 255, 255]]]
        if lo < 0:
            r.append([[180 + lo, slo, vlo], [180, 255, 255]])
        if hi > 180:
            r.append([[0, slo, vlo], [hi - 180, 255, 255]])
        return [[[int(round(v)) for v in lohi] for lohi in rr] for rr in r]

    s = [sample(p) for p in pts]
    M = load_markers()
    if a.no_torso:                                # chassis clamped: fixed torso, straight down in the image
        s = [s[0], s[0]] + s
        M["T"] = {"ranges": [], "count": 0}
        M["fixed_torso_down"] = [0.0, 1.0]
        hh, ww = f.shape[:2]
        M["pos"] = {n: [pts[i][0] / ww, pts[i][1] / hh] for i, n in enumerate(("H", "K", "F"))}
    else:
        M.pop("pos", None)
        M["T"] = {"ranges": ranges(s[0:2]), "count": 2}
        M.pop("fixed_torso_down", None)
    for name, smp in zip(("H", "K", "F"), s[2:]):
        M[name] = {"ranges": ranges([smp]), "count": 1}
    MARKERS_FILE.write_text(json.dumps(M, indent=1))
    mk = find_markers(f, M)
    found = ", ".join(f"{n} {len(mk[n])}/{M[n]['count']}" for n in NAMES if M[n]["count"])
    print("saved " + str(MARKERS_FILE) + "   found on this frame: " + found)
    hues = [int(v[0]) for v in s]
    if len(set(h // 15 for h in hues[1:])) < (3 if a.no_torso else 4):
        print("warning: two marker colors are close in hue - use clearly different colors (blue, green, yellow, red)")


def cmd_latency(a):
    cap, _ = open_cam(a.camera, 640, 480)
    win = "latency: point the camera at this window"
    cv2.namedWindow(win, cv2.WINDOW_NORMAL)
    cv2.resizeWindow(win, 800, 600)
    white, black = np.full((600, 800, 3), 255, np.uint8), np.zeros((600, 800, 3), np.uint8)
    lat, state, t_sw = [], False, None
    lvl = deque(maxlen=60)
    t_end = time.time() + a.seconds
    nxt = time.time() + 1.0
    while time.time() < t_end:
        if time.time() >= nxt:
            state = not state
            cv2.imshow(win, white if state else black)
            cv2.waitKey(1)
            t_sw, nxt = time.time(), time.time() + 1.0
        else:
            cv2.imshow(win, white if state else black)
            cv2.waitKey(1)
        ok, f = cap.read()
        ts = time.time()
        if not ok:
            continue
        g = float(f[f.shape[0] // 3:2 * f.shape[0] // 3, f.shape[1] // 3:2 * f.shape[1] // 3].mean())
        lvl.append(g)
        if t_sw and len(lvl) > 20:
            lo, hi = min(lvl), max(lvl)
            if hi - lo > 40 and ((state and g > (lo + hi) / 2) or (not state and g < (lo + hi) / 2)):
                lat.append(ts - t_sw)
                t_sw = None
    cap.release()
    cv2.destroyAllWindows()
    if len(lat) < 3:
        sys.exit("no clear flashes seen: aim the camera at the flashing window, closer")
    m = float(np.median(lat))
    out = HERE / "logs_cam" / "camera_latency.json"
    out.parent.mkdir(exist_ok=True)
    out.write_text(json.dumps({"camera": a.camera, "median_s": round(m, 4), "samples": [round(x, 4) for x in lat],
                               "note": "includes the display latency (upper bound of the camera latency)",
                               "measured": time.strftime("%Y-%m-%d %H:%M:%S")}, indent=1))
    print(f"camera + display latency: median {m * 1000:.0f} ms ({len(lat)} flashes) -> {out}")


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = p.add_subparsers(dest="cmd", required=True)
    r = sub.add_parser("record")
    r.add_argument("--out", required=True)
    r.add_argument("--camera", type=int, default=1)
    r.add_argument("--seconds", type=float, default=60)
    r.add_argument("--width", type=int, default=640, help="the C270 gives 30 fps at 640x480 but only ~7.7 at 1280x720")
    r.add_argument("--height", type=int, default=480)
    r.add_argument("--leg", choices=["L", "R"], default="L")
    r.add_argument("--forward", choices=["right", "left"], default="right")
    r.add_argument("--show", action="store_true", help="live preview with markers and angles")
    r.add_argument("--watch", help="serial log written by smv_run.ps1: enables the watchdog")
    r.add_argument("--trip-deg", type=float, default=15)
    r.add_argument("--trip-s", type=float, default=0.3)
    r.add_argument("--lag", type=float, default=0.15, help="compare with the command this long ago [s]")
    r.add_argument("--analyse", action="store_true", help="write the angles CSV when done")
    an = sub.add_parser("analyse")
    an.add_argument("base")
    an.add_argument("--show", action="store_true")
    im = sub.add_parser("image")
    im.add_argument("path")
    im.add_argument("--forward", choices=["right", "left"], default="right")
    pk = sub.add_parser("pick")
    pk.add_argument("--camera", type=int, default=1)
    pk.add_argument("--image")
    pk.add_argument("--no-torso", action="store_true",
                    help="no blue torso stickers (chassis clamped): click H K F only; torso = straight down in the image")
    pk.add_argument("--width", type=int, default=1280)
    pk.add_argument("--height", type=int, default=720)
    la = sub.add_parser("latency")
    la.add_argument("--camera", type=int, default=1)
    la.add_argument("--seconds", type=float, default=15)
    a = p.parse_args()
    if a.cmd == "record":
        cmd_record(a)
    elif a.cmd == "analyse":
        analyse(a.base, a.show)
    elif a.cmd == "image":
        cmd_image(a)
    elif a.cmd == "pick":
        cmd_pick(a)
    else:
        cmd_latency(a)


if __name__ == "__main__":
    main()

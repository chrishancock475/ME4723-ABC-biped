"""fit_hip_pivot.py <t5 base> [--apply]  - find the hidden hip axis from a T5 run.

During T5's hip steps (knee held still) the knee (K) and foot (F) stickers both turn about the hip axis, so one
centre is fitted to both arcs (robust, outliers dropped). --apply writes it as the hip point (pos.H) into
smv_markers.json. Prints the pivot, the arc radii and the fit RMS. Used when the hip horn is hidden (no sticker on
the axis); see smv_results_20261125/README.md.
"""
import json
import sys
from pathlib import Path

import cv2
import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent))
import track_joints as tj  # noqa: E402

base = sys.argv[1].removesuffix(".mp4")
notes = []
for ln in open(base + "_serial.log", encoding="utf-8-sig", errors="replace"):
    r = tj.parse_log_line(ln)
    if r and r[1] == "#":
        notes.append((r[0] / 1000.0, r[2].strip()))
t_hip = next(t for t, n in notes if n.startswith("T5 hip"))
t_knee = next(t for t, n in notes if n.startswith("T5 knee"))
times = [float(l.split(",")[1]) for l in open(base + "_frames.csv").read().splitlines()[1:]]
M = tj.load_markers()
tj.reset_track()
cap = cv2.VideoCapture(base + ".mp4")
K, F, i, shape = [], [], 0, None
while True:
    ok, f = cap.read()
    if not ok:
        break
    shape = f.shape
    mk = tj.find_markers(f, M)
    if i < len(times) and t_hip <= times[i] <= t_knee and mk["K"] and mk["F"]:
        K.append(mk["K"][0][:2])
        F.append(mk["F"][0][:2])
    i += 1
K, F = np.array(K), np.array(F)
h, w = shape[:2]
keep = np.ones(len(K), bool)
for _ in range(4):
    X = np.r_[K[keep, 0], F[keep, 0]]
    Y = np.r_[K[keep, 1], F[keep, 1]]
    nK = int(keep.sum())
    A = np.zeros((len(X), 4))
    A[:, 0], A[:, 1] = 2 * X, 2 * Y
    A[:nK, 2], A[nK:, 3] = 1, 1
    cx, cy = np.linalg.lstsq(A, X**2 + Y**2, rcond=None)[0][:2]
    rK, rF = np.hypot(K[:, 0] - cx, K[:, 1] - cy), np.hypot(F[:, 0] - cx, F[:, 1] - cy)
    e = np.maximum(abs(rK - np.median(rK[keep])), abs(rF - np.median(rF[keep])))
    keep = e < max(3, 2.5 * np.median(e))
print(f"{len(K)} frames, kept {keep.sum()}: pivot ({cx:.1f}, {cy:.1f}) px in {w}x{h}, rK {np.median(rK[keep]):.1f}, "
      f"rF {np.median(rF[keep]):.1f}, rms {e[keep].std():.2f} px")
Path(base + "_hip_pivot.json").write_text(json.dumps({"cx": cx, "cy": cy, "w": w, "h": h, "rms": float(e[keep].std())}))
if "--apply" in sys.argv:
    p = tj.MARKERS_FILE
    m = json.loads(p.read_text())
    m["pos"]["H"] = [cx / w, cy / h]
    m["hip_pivot_from"] = f"K+F arc fit of {Path(base).name}, rms {e[keep].std():.2f} px"
    p.write_text(json.dumps(m, indent=1))
    print("hip point written to " + str(p))

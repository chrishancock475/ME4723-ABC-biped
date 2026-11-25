"""shake_check.py <out_prefix> [seconds] [camera]  - film the robot and measure frame-to-frame motion (jitter).
Prints the mean and peak changed-pixel fraction between consecutive frames and saves a heat map of where pixels
change (bright = moving) next to the last frame."""
import sys, time
import cv2
import numpy as np

pre = sys.argv[1]
secs = float(sys.argv[2]) if len(sys.argv) > 2 else 4
cam = int(sys.argv[3]) if len(sys.argv) > 3 else 1
cap = cv2.VideoCapture(cam, cv2.CAP_DSHOW)
for _ in range(10):
    cap.read()
prev, acc, fr, n = None, None, [], 0
t0 = time.time()
while time.time() - t0 < secs:
    ok, f = cap.read()
    if not ok:
        continue
    g = cv2.GaussianBlur(cv2.cvtColor(f, cv2.COLOR_BGR2GRAY), (5, 5), 0)
    if prev is not None:
        d = cv2.absdiff(g, prev) > 25
        fr.append(d.mean())
        acc = d.astype(np.float32) if acc is None else acc + d
    prev, last, n = g, f, n + 1
cap.release()
fr = np.array(fr)
heat = cv2.applyColorMap(np.uint8(255 * np.clip(acc / max(1, len(fr)) * 4, 0, 1)), cv2.COLORMAP_JET)
cv2.imwrite(pre + '_heat.jpg', np.hstack([last, heat]))
print(f'frames {n}, {n / secs:.1f} fps; moving pixels per frame: mean {100 * fr.mean():.3f} %, peak {100 * fr.max():.3f} %')
print(pre + '_heat.jpg')

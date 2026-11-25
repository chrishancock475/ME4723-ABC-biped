"""Watch a webcam and report when the scene moves.

The Logitech C270 (index 1 on this PC) is the external camera. Index 0 is the
built-in USB2.0 HD UVC camera. This does not talk to the robot.

  py -3 pc_controller/tests/watch_motion.py --list
  py -3 pc_controller/tests/watch_motion.py --seconds 20
  py -3 pc_controller/tests/watch_motion.py --camera 1 --seconds 60

Prints one line a second: STILL or MOVE, plus a score (mean absolute frame
difference, 0-255). Saves the first frame and the first MOVE frame under
pc_controller/tests/logs_cam/. A score near the measured noise floor is still.
"""
import argparse
import sys
import time
from datetime import datetime
from pathlib import Path

import cv2
import numpy as np

HERE = Path(__file__).resolve().parent
OUT = HERE / "logs_cam"
KNOWN = {
    0: "USB2.0 HD UVC WebCam",
    1: "Logi C270 HD WebCam",
}


def open_cam(index):
    cap = cv2.VideoCapture(index, cv2.CAP_DSHOW)
    cap.set(cv2.CAP_PROP_FRAME_WIDTH, 640)
    cap.set(cv2.CAP_PROP_FRAME_HEIGHT, 480)
    cap.set(cv2.CAP_PROP_BUFFERSIZE, 1)
    if not cap.isOpened():
        cap.release()
        return None
    return cap


def grab(cap):
    ok, frame = cap.read()
    if not ok or frame is None:
        return None
    return frame


def gray(frame):
    g = cv2.cvtColor(frame, cv2.COLOR_BGR2GRAY)
    return cv2.GaussianBlur(g, (7, 7), 0)


def score(a, b):
    return float(np.mean(cv2.absdiff(a, b)))


def list_cams(n):
    for i in range(n):
        cap = open_cam(i)
        if cap is None:
            print(f"{i}: closed ({KNOWN.get(i, 'unknown')})")
            continue
        frame = None
        for _ in range(8):
            frame = grab(cap)
            if frame is not None:
                break
        cap.release()
        if frame is None:
            print(f"{i}: open but no frame ({KNOWN.get(i, 'unknown')})")
            continue
        OUT.mkdir(parents=True, exist_ok=True)
        path = OUT / f"cam{i}_preview.jpg"
        cv2.imwrite(str(path), frame)
        print(f"{i}: {frame.shape[1]}x{frame.shape[0]} {KNOWN.get(i, 'unknown')} -> {path}")


def watch(index, seconds):
    cap = open_cam(index)
    if cap is None:
        print(f"camera {index} did not open ({KNOWN.get(index, 'unknown')})", file=sys.stderr)
        return 1
    prev = None
    for _ in range(10):
        frame = grab(cap)
        if frame is not None:
            prev = gray(frame)
        time.sleep(0.05)
    if prev is None:
        cap.release()
        print(f"camera {index} gave no frames", file=sys.stderr)
        return 1

    noise = []
    t_cal = time.time()
    while time.time() - t_cal < 1.0:
        frame = grab(cap)
        if frame is None:
            continue
        g = gray(frame)
        noise.append(score(prev, g))
        prev = g
        time.sleep(0.05)
    floor = float(np.median(noise)) if noise else 1.0
    limit = max(4.0, floor * 5.0)

    OUT.mkdir(parents=True, exist_ok=True)
    stamp = datetime.now().strftime("%Y%m%d_%H%M%S")
    first = OUT / f"watch_{stamp}_first.jpg"
    cv2.imwrite(str(first), frame)
    logf = OUT / f"watch_{stamp}.txt"
    name = KNOWN.get(index, "camera")
    print(f"camera {index}: {name}")
    print(f"noise {floor:.2f}  move above {limit:.2f}")
    print(f"first: {first}")
    print(f"log: {logf}")

    moved = False
    move_path = None
    t0 = time.time()
    next_report = t0
    window = []
    with logf.open("w", encoding="utf-8") as log:
        log.write(f"camera {index}: {name}\nnoise {floor:.2f} move above {limit:.2f}\n")
        while time.time() - t0 < seconds:
            frame = grab(cap)
            if frame is None:
                time.sleep(0.05)
                continue
            g = gray(frame)
            s = score(prev, g)
            prev = g
            window.append(s)
            if len(window) > 5:
                window.pop(0)
            now = time.time()
            if now >= next_report:
                level = float(np.median(window))
                flag = "MOVE" if level > limit else "STILL"
                line = f"{now - t0:6.1f}  {flag}  {level:.2f}"
                print(line, flush=True)
                log.write(line + "\n")
                log.flush()
                if flag == "MOVE" and not moved:
                    move_path = OUT / f"watch_{stamp}_move.jpg"
                    cv2.imwrite(str(move_path), frame)
                    moved = True
                    print(f"move frame: {move_path}", flush=True)
                next_report += 1.0
            time.sleep(0.05)
    cap.release()
    print("MOVE" if moved else "STILL")
    return 0


def main():
    p = argparse.ArgumentParser(description="Watch a webcam for motion")
    p.add_argument("--list", action="store_true", help="open cameras 0..n-1 and save one frame each")
    p.add_argument("--count", type=int, default=2, help="how many indexes --list tries")
    p.add_argument("--camera", type=int, default=1, help="camera index (default 1, Logi C270)")
    p.add_argument("--seconds", type=float, default=20.0)
    args = p.parse_args()
    if args.list:
        list_cams(args.count)
        return 0
    return watch(args.camera, args.seconds)


if __name__ == "__main__":
    sys.exit(main())

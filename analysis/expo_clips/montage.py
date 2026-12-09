"""montage.py - B-roll montage for the Capstone Expo, to play in a loop on a laptop (2026-12-06; user: "prepare a montage
of B-roll footage that I can play at the expo on a laptop").
Output: docs/expo_video/broll_montage.mp4 (1920 x 1080, 30 fps, H.264, no audio; rendered media is not in git).
Parts, in order:
  title card
  the real robot's four-step walk of 2026-12-06 01:21 (webcam, hands off, hard floor; the working walk, 71.4 s), 4 times
  faster, with a step counter. The trial camera stops 85 s after it starts (every four-step recording is cut short): this
  one runs into the carry of step 3 with nobody in front of the camera, and the part ends with the last recorded frame.
  (2026-12-06: the 22:32 recording used before stopped after step 2, so steps 3 and 4 played over a frozen picture. The
  09:47 run shows more, to the lift of step 4, but a person walks in front of the camera twice.)
  one step of that run at real speed
  the finished expo clips whose captions are still true (04, 05, 01, 02, 03, 08, 07, 09b, 10) and 12 s of the app replay
Left out on purpose: 06 and 11 (they quote the 1.6 s step of the old plan), 12 (earlier model, "does not match the
hardware"), 13 (says the offset shin is not printed: it is on the robot).
The webcam file's frames are not evenly spaced (its 30 fps header is nominal), so the walk is timed from the run's
_frames.csv (time of every frame) and _serial.log (the robot's "ev seq" events)."""
import os, re, sys, csv, subprocess
import numpy as np, cv2
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from common import *

CAM = os.path.join(ROOT, 'pc_controller', 'tests', 'logs_cam', 'first_walk_20261206_012122')
FADE = 12                                   # frames of dissolve between parts
VX, VY, VW, VH = 400, 152, 1120, 840        # where the 4:3 webcam picture goes (clear of the corner tag)
FFMPEG = 'C:/Program Files/Shotcut/ffmpeg.exe'   # optional: makes the file about ten times smaller


class Out:
    def __init__(self, path):
        self.w = cv2.VideoWriter(path, cv2.CAP_MSMF, cv2.VideoWriter_fourcc(*'avc1'), FPS, (W, H))
        if not self.w.isOpened(): raise RuntimeError('H.264 writer did not open')
        self.last = None; self.n = 0; self.fade = 0
    def cut(self): self.fade = FADE if self.last is not None else 0; self.prev = self.last
    def add(self, f):
        if self.fade:
            a = 1 - self.fade / (FADE + 1.0); self.fade -= 1
            f2 = cv2.addWeighted(f, a, self.prev, 1 - a, 0)
        else: f2 = f
        self.w.write(f2); self.last = f; self.n += 1


def card(lines, tagtext=None, tagcol=MUTED):
    fig = new_fig()
    for y, text, fs, bold, col in lines:
        fig.text(0.5, y, text, ha='center', va='center', fontsize=fs, fontweight='bold' if bold else 'normal', color=col)
    if tagtext: tag(fig, tagtext, tagcol)
    f = frame_of(fig); plt.close(fig); return f


def cam_bg(head, sub, big=None, small=None):
    fig = new_fig(); title(fig, head, sub); tag(fig, 'Hardware: real footage', C_OK)
    if big is not None:
        fig.text(0.905, 0.60, small, ha='center', va='center', fontsize=24, color=MUTED)
        fig.text(0.905, 0.52, big, ha='center', va='center', fontsize=90, fontweight='bold', color=INK)
    f = frame_of(fig); plt.close(fig)
    cv2.rectangle(f, (VX - 3, VY - 3), (VX + VW + 2, VY + VH + 2), (43, 38, 34), 3)
    return f


def cam_part(out, t0, t1, speed, head, sub, events):
    ft = np.array([float(r['unix_s']) for r in csv.DictReader(open(CAM + '_frames.csv'))])
    cap = cv2.VideoCapture(CAM + '.mp4'); cur = -1; img = None
    t1 = min(t1, ft[-1])                    # never past the last recorded frame: no frozen picture
    bgs = {}
    out.cut()
    for k in range(int((t1 - t0) / speed * FPS)):
        t = t0 + k * speed / FPS
        i = int(np.clip(np.searchsorted(ft, t), 0, len(ft) - 1))
        while cur < i:
            ok, fr = cap.read(); cur += 1
            if ok: img = fr
        n = sum(1 for e in events if e <= t)
        if n not in bgs: bgs[n] = cam_bg(head, sub, str(n) if n else '-', 'step') if events else cam_bg(head, sub)
        f = bgs[n].copy(); f[VY:VY + VH, VX:VX + VW] = cv2.resize(img, (VW, VH), interpolation=cv2.INTER_CUBIC)
        out.add(f)
    cap.release()


def clip_part(out, name, seconds=None):
    cap = cv2.VideoCapture(os.path.join(OUT, name)); out.cut(); n = 0
    while True:
        ok, f = cap.read()
        if not ok or (seconds and n >= seconds * FPS): break
        if f.shape[1] != W or f.shape[0] != H: f = cv2.resize(f, (W, H), interpolation=cv2.INTER_AREA)
        out.add(f); n += 1
    cap.release()
    if n == 0: raise RuntimeError('no frames read from ' + name)
    for _ in range(15): out.add(out.last)          # half a second on the last frame


def main():
    ev = {}
    for line in open(CAM + '_serial.log', errors='replace'):
        m = re.match(r'(\d+) < (ok w$|ev seq (step|landed|done) ?(\d*))', line.strip())
        if m: ev[m.group(2).replace('ev seq ', '')] = int(m.group(1)) / 1000.0
    steps = [ev['step %d' % i] for i in (1, 2, 3, 4)]
    print('events:', {k: round(v - ev['ok w'], 1) for k, v in ev.items()})
    final = os.path.join(OUT, 'broll_montage.mp4'); path = os.path.join(OUT, 'broll_montage_raw.mp4'); out = Out(path)
    c = card([(0.62, 'Team Autonomous Biped Controls', 64, True, INK),
              (0.50, 'Inverted Pendulum Based Balancing Bipedal Robot', 40, False, INK),
              (0.40, 'G02  |  ME 4723 Capstone', 30, False, MUTED),
              (0.26, 'Two legs, a hip and a knee on each: four micro servos, an Arduino Nano 33 IoT, curved feet.', 24, False, MUTED)])
    for _ in range(4 * FPS): out.add(c)
    cam_part(out, ev['ok w'] - 3, ev['done 4'] + 3, 4.0, 'Walking on the real robot, hands off',
             'A four-step run (71.4 s), 2026-12-06, shown 4 times faster. The camera recording ends during step 3.', steps)
    cam_part(out, steps[1] - 0.5, ev['landed 2'] + 1.0, 1.0, 'One step at real speed',
             'The robot shifts its weight, lifts and carries one leg, lands, then balances before the next step.', [])
    for name in ('04_cad_turntable.mp4', '05_exploded_view.mp4', '01_problem_tipping.mp4', '02_rocker_sole.mp4', '03_inward_tab_margin.mp4',
                 '08_passive_self_righting.mp4', '07_control_loop.mp4', '09b_one_leg_balance_video.mp4', '10_knee_shake_before_after.mp4'):
        clip_part(out, name)
    clip_part(out, os.path.join('app_replay', 'app_replay_labeled_inset.mp4'), 12)
    out.w.release()
    print('%s: %d frames, %.1f s, %.0f MB' % (path, out.n, out.n / FPS, os.path.getsize(path) / 1e6))
    if os.path.exists(FFMPEG):                      # re-encode at a sensible bit rate; the raw file is this script's own
        r = subprocess.run([FFMPEG, '-y', '-loglevel', 'error', '-i', path, '-c:v', 'libx264', '-crf', '20', '-preset', 'medium',
                            '-pix_fmt', 'yuv420p', '-movflags', '+faststart', '-an', final])
        if r.returncode == 0 and os.path.getsize(final) > 1e6:
            os.remove(path); print('%s: %.0f MB' % (final, os.path.getsize(final) / 1e6))
        else: print('ffmpeg failed; the raw file is kept')
    else:
        os.replace(path, final); print('no ffmpeg found: kept the large file as', final)


if __name__ == '__main__':
    main()

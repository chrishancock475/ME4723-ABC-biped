"""trials_montage.py - every successful walking trial that has a video, in one clip, grouped by the controls that were
running, with how well each set of controls did (2026-12-06; user: "include all successful trials into one clip montage
comparing the controls used and how effective they were").
Output: docs/expo_video/trials_controls_montage.mp4 (1920 x 1080, 30 fps, H.264, no audio; rendered media is not in git).
A trial counts as successful when the robot's own log shows the commanded steps done and no fall (firmware 'ev seq done N'
from 2026-12-05 on; before that: both walk commands sent, no 'ev fall', locked by the script at the end). Hands-off under
the user's rule (no touch unless they say so). The attempt counts are the runs in pc_controller/tests/logs_cam with the same
settings (table in docs/claude_notes/abc-biped-cad-state.md, 2026-12-06).
The trial camera stops 85 s after it starts, so the four-step videos end before the run does: a tile whose recording has
ended is greyed and says so, and the result quoted is the robot's log, not the picture.
Runs of one stage play side by side, lined up on the walk command, 4 times faster."""
import os, re, sys, csv, subprocess
import numpy as np, cv2
from PIL import Image, ImageDraw, ImageFont
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from common import *
import matplotlib

CAMDIR = os.path.join(ROOT, 'pc_controller', 'tests', 'logs_cam')
FFMPEG = 'C:/Program Files/Shotcut/ffmpeg.exe'
SPEED, FADE = 4.0, 12
GX, GY, TW, TH = 40, 150, 600, 450          # video grid: 2 x 2 tiles of 600 x 450 from (40, 150)
FDIR = os.path.join(os.path.dirname(matplotlib.__file__), 'mpl-data', 'fonts', 'ttf')
F_B = ImageFont.truetype(os.path.join(FDIR, 'DejaVuSans-Bold.ttf'), 22)
F_N = ImageFont.truetype(os.path.join(FDIR, 'DejaVuSans.ttf'), 20)
COL = ['#6f7780', '#0072bd', '#d95319', '#7e2f8e', '#2e8b57', '#f2b01e']

# stage: title, date line, controls (lines), result headline, result lines, runs [(stamp, label)]
STAGES = [
 dict(n=1, name='Balance loop, step timed from the PC', when='2026-12-02',
      ctrl=['Gain-scheduled LQR balance (hip and knee)', '5.45 Hz notch filter on the knee correction',
            'A PC script leans the robot, sends the step', 'and stops the gait on one leg'],
      big='1 step', res=['First whole step with a standing landing.', 'One run, not repeated that night.'],
      runs=[('20261202_232604', '23:26   1 step, stands')]),
 dict(n=2, name='Two steps, lean set per leg from the PC', when='2026-12-03',
      ctrl=['Same balance loop and notch filter', 'PC trims the knees until the contact point on',
            'the sole is at a target, a different one per leg', 'Chassis rotation cut to 1/2 and 1/4'],
      big='4 of 8', res=['runs took both steps and ended standing', '(18:54 to 19:32, same settings).'],
      runs=[('20261203_185443', '18:54   2 steps, stands'), ('20261203_190847', '19:08   2 steps, stands'),
            ('20261203_192135', '19:21   2 steps, stands'), ('20261203_192540', '19:25   2 steps, stands')]),
 dict(n=3, name='Step sequencer and contact hold on the robot', when='2026-12-05, early evening',
      ctrl=['The whole step sequence runs in the firmware', 'Contact hold: the knees keep the contact point',
            'on the sole at its target between steps', 'Self-motion predictor (internal model control)'],
      big='4 of 16', res=['runs finished their 1 or 2 steps standing.', 'No PC timing left, but not yet repeatable.'],
      runs=[('20261205_191547', '19:15   1 step'), ('20261205_191816', '19:18   1 step'),
            ('20261205_192114', '19:21   2 steps'), ('20261205_204555', '20:45   1 step')]),
 dict(n=4, name='Same controls, right knee zero corrected 2 deg', when='2026-12-05, 22:27 and 22:32',
      ctrl=['Controls of stage 3, slower hold (0.1 deg/s)', 'Half the chassis rotation kept in the finish',
            'Right knee servo zero moved 2.0 deg back', '(a calibration fix, not a control change)'],
      big='2 of 2', res=['four-step runs: 86.9 s and 97.6 s.', 'Before the zero fix: 0 of 11 four-step runs.'],
      runs=[('20261205_222740', '22:27   4 steps, 86.9 s'), ('20261205_223240', '22:32   4 steps, 97.6 s')]),
 dict(n=5, name='Working walk: contact hold twice as fast', when='2026-12-06, 01:16 to 01:25',
      ctrl=['Controls of stage 4', 'Contact hold speed 0.1 -> 0.2 deg/s:', 'less waiting between steps',
            'Saved as the master walk settings'],
      big='3 of 3', res=['four-step runs: 75.2, 71.4 and 77.2 s.', 'The most repeatable set so far.'],
      runs=[('20261206_011602', '01:16   4 steps, 75.2 s'), ('20261206_012122', '01:21   4 steps, 71.4 s'),
            ('20261206_012530', '01:25   4 steps, 77.2 s')]),
 dict(n=6, name='Fastest: hold at 1 deg/s, more gain, learning', when='2026-12-06, 09:44 to 09:51',
      ctrl=['09:44  hold speed 1.0 deg/s', '09:47  + hold gain 0.2 -> 0.4', '09:51  + iterative learning: each landing',
            '          starts from the trim it needed last time'],
      big='3 of 5', res=['four-step runs: 63.9, 57.9 and 61.8 s.', 'Two repeats of the 09:47 settings fell:', 'faster, but less repeatable.'],
      runs=[('20261206_094438', '09:44   4 steps, 63.9 s'), ('20261206_094759', '09:47   4 steps, 57.9 s'),
            ('20261206_095112', '09:51   4 steps, 61.8 s')]),
]
FOUR = [('22:27', 86.9, 4), ('22:32', 97.6, 4), ('01:16', 75.2, 5), ('01:21', 71.4, 5), ('01:25', 77.2, 5),
        ('09:44', 63.9, 6), ('09:47', 57.9, 6), ('09:51', 61.8, 6)]
RATE = [(1, '1 step', 1, 1), (2, '2 steps', 4, 8), (3, '1-2 steps', 4, 16), (4, '4 steps', 2, 2), (5, '4 steps', 3, 3), (6, '4 steps', 3, 5)]


class Out:
    def __init__(self, path):
        self.w = cv2.VideoWriter(path, cv2.CAP_MSMF, cv2.VideoWriter_fourcc(*'avc1'), FPS, (W, H))
        if not self.w.isOpened(): raise RuntimeError('H.264 writer did not open')
        self.last = None; self.n = 0; self.fade = 0
    def cut(self): self.fade = FADE if self.last is not None else 0; self.prev = self.last
    def add(self, f, repeat=1):
        for _ in range(repeat):
            if self.fade:
                a = 1 - self.fade / (FADE + 1.0); self.fade -= 1
                f2 = cv2.addWeighted(f, a, self.prev, 1 - a, 0)
            else: f2 = f
            self.w.write(f2); self.last = f; self.n += 1


class Run:
    """one trial: its video, the time of every frame, the walk command(s) and the step events"""
    def __init__(self, stamp):
        self.base = os.path.join(CAMDIR, 'first_walk_' + stamp)
        self.ft = np.array([float(r['unix_s']) for r in csv.DictReader(open(self.base + '_frames.csv'))])
        self.w = []; self.steps = []; self.end = None; fall = False
        for line in open(self.base + '_serial.log', errors='replace'):
            m = re.match(r'(\d+) ([<>]) (.*)', line.strip())
            if not m: continue
            t, d, s = int(m.group(1)) / 1000.0, m.group(2), m.group(3)
            if d == '>' and re.match(r'w( \d+)?$', s): self.w.append(t)
            if d == '<' and s.startswith('ev seq step'): self.steps.append(t)
            if d == '<' and s.startswith('ev seq done'): self.end = t
            if d == '<' and s.startswith('ev locked') and self.end is None: self.end = t
            if d == '<' and 'fall' in s: fall = True
        if fall or not self.w or self.end is None: raise RuntimeError('not a successful run: ' + stamp)
        if not self.steps: self.steps = [t + 1.3 for t in self.w]      # PC-timed runs: the lift is seen 1.3 s after 'w'
        self.t0 = self.w[0] - 2.0
        self.cap = cv2.VideoCapture(self.base + '.mp4'); self.cur = -1; self.img = None
    def frame(self, t):
        """(picture at time t, True while the recording still runs)"""
        live = t <= self.ft[-1]
        i = int(np.clip(np.searchsorted(self.ft, t), 0, len(self.ft) - 1))
        while self.cur < i:
            ok, fr = self.cap.read(); self.cur += 1
            if ok: self.img = fr
        return self.img, live


def strip(text, right, col, w=TW):
    """label band along the bottom of a tile picture (w x 34)"""
    im = Image.new('RGB', (w, 34), col); d = ImageDraw.Draw(im)
    d.text((10, 4), text, font=F_B, fill='white')
    if right: d.text((w - 10 - d.textlength(right, font=F_N), 6), right, font=F_N, fill='white')
    return cv2.cvtColor(np.asarray(im), cv2.COLOR_RGB2BGR)


def ended_note():
    im = Image.new('RGB', (TW, 64), (34, 38, 43)); d = ImageDraw.Draw(im)
    for k, s in enumerate(['Camera recording ended here (it stops after 85 s).', 'The robot went on: its logged result is below.']):
        d.text(((TW - d.textlength(s, font=F_N)) / 2, 6 + 26 * k), s, font=F_N, fill='white')
    return cv2.cvtColor(np.asarray(im), cv2.COLOR_RGB2BGR)


def stage_bg(st):
    fig = new_fig(); c = COL[st['n'] - 1]
    fig.text(0.021, 0.945, 'Stage %d' % st['n'], ha='left', va='center', fontsize=26, fontweight='bold', color='white',
             bbox=dict(boxstyle='round,pad=0.35', facecolor=c, edgecolor='none'))
    fig.text(0.118, 0.945, st['name'], ha='left', va='center', fontsize=36, fontweight='bold', color=INK)
    fig.text(0.021, 0.888, st['when'] + '.  Real robot, hands off, hard floor.  Webcam, shown 4 times faster.', ha='left', va='center', fontsize=20, color=MUTED)
    x = 0.672
    fig.text(x, 0.80, 'Controls running', fontsize=24, fontweight='bold', color=c, va='center')
    for k, s in enumerate(st['ctrl']): fig.text(x, 0.752 - 0.042 * k, s, fontsize=19.5, color=INK, va='center')
    fig.text(x, 0.535, 'How well it did', fontsize=24, fontweight='bold', color=c, va='center')
    fig.text(x, 0.445, st['big'], fontsize=76, fontweight='bold', color=INK, va='center')
    for k, s in enumerate(st['res']): fig.text(x, 0.355 - 0.042 * k, s, fontsize=19.5, color=INK, va='center')
    fig.text(x, 0.115, 'Result = the robot\'s own log (steps done, no fall).', fontsize=15, color=MUTED, va='center')
    tag(fig, 'Hardware: real footage', C_OK)
    f = frame_of(fig); plt.close(fig); return f


def tile_pos(n):
    if n == 1: return [(GX + 60, GY + 22, 1080, 810)]            # one big picture
    if n == 2: return [(GX, GY + 225, TW, TH), (GX + TW, GY + 225, TW, TH)]
    return [(GX, GY, TW, TH), (GX + TW, GY, TW, TH), (GX, GY + TH, TW, TH), (GX + TW, GY + TH, TW, TH)][:n]


def stage_part(out, st):
    runs = [Run(s) for s, _ in st['runs']]; pos = tile_pos(len(runs)); bg = stage_bg(st); note = ended_note()
    c = tuple(int(COL[st['n'] - 1][i:i + 2], 16) for i in (1, 3, 5))
    dur = max(min(r.end + 1.5, r.ft[-1]) - r.t0 for r in runs); strips = {}     # the stage ends with its last live picture
    out.cut()
    for k in range(int(dur / SPEED * FPS)):
        f = bg.copy(); dt = k * SPEED / FPS
        for j, (r, (x, y, w, h)) in enumerate(zip(runs, pos)):
            t = min(r.t0 + dt, r.end + 1.5)
            img, live = r.frame(t)
            p = cv2.resize(img, (w, h), interpolation=cv2.INTER_CUBIC if w > 640 else INTER)
            if not live:
                p = cv2.addWeighted(cv2.cvtColor(cv2.cvtColor(p, cv2.COLOR_BGR2GRAY), cv2.COLOR_GRAY2BGR), 0.45, np.full_like(p, 235), 0.55, 0)
                yy = h // 2 - 50; xx = (w - TW) // 2; p[yy:yy + 64, xx:xx + TW] = note
            n = sum(1 for e in r.steps if e <= t); done = t >= r.end
            key = (j, n, done, live)
            if key not in strips:
                right = 'finished, standing' if done else ('step %d' % n if n else 'standing')
                if not live: right = 'log: all %d steps done, standing' % len(r.steps)
                strips[key] = strip(st['runs'][j][1], right, c, w)
            p[h - 34:h, 0:w] = strips[key]
            f[y:y + h, x:x + w] = p
            cv2.rectangle(f, (x, y), (x + w - 1, y + h - 1), (43, 38, 34), 2)
        out.add(f)
    out.add(out.last, 45)                                      # 1.5 s on the end state
    for r in runs: r.cap.release()


def text_card(lines, tagtext=None):
    fig = new_fig()
    for y, text, fs, bold, col in lines:
        fig.text(0.5, y, text, ha='center', va='center', fontsize=fs, fontweight='bold' if bold else 'normal', color=col)
    if tagtext: tag(fig, tagtext, C_OK)
    f = frame_of(fig); plt.close(fig); return f


def summary_card():
    fig = new_fig(); title(fig, 'What each set of controls achieved', 'Real robot, hands off. Counts: runs with the same settings. Times: walk command to "done" in the log.')
    ax = fig.add_axes([0.11, 0.17, 0.36, 0.58]); ax.set_facecolor(BG)
    for k, (st, what, ok, n) in enumerate(RATE):
        y = len(RATE) - 1 - k
        ax.barh(y, 100, color='#e2e0d8', height=0.62); ax.barh(y, 100.0 * ok / n, color=COL[st - 1], height=0.62)
        ax.text(102, y, '%d of %d' % (ok, n), va='center', fontsize=22, fontweight='bold')
        ax.text(-3, y, 'Stage %d\n%s' % (st, what), va='center', ha='right', fontsize=17)
    ax.set_xlim(0, 100); ax.set_ylim(-0.6, len(RATE) - 0.4); ax.set_yticks([]); ax.set_xticks([0, 50, 100]); ax.set_xticklabels(['0', '50', '100 %'], fontsize=17)
    for s in ('top', 'right', 'left'): ax.spines[s].set_visible(False)
    ax.set_title('Runs that finished standing', fontsize=24, fontweight='bold', loc='left', pad=14)
    ax2 = fig.add_axes([0.62, 0.17, 0.35, 0.58]); ax2.set_facecolor(BG)
    for k, (lab, s, st) in enumerate(FOUR):
        ax2.bar(k, s, color=COL[st - 1], width=0.7); ax2.text(k, s + 1.5, '%.0f' % s, ha='center', fontsize=18, fontweight='bold')
    ax2.set_xticks(range(len(FOUR))); ax2.set_xticklabels([f[0] for f in FOUR], fontsize=15); ax2.set_ylim(0, 112)
    ax2.set_ylabel('seconds for four steps', fontsize=19); ax2.tick_params(axis='y', labelsize=16)
    for s in ('top', 'right'): ax2.spines[s].set_visible(False)
    ax2.set_title('Time for four steps (8 runs)', fontsize=24, fontweight='bold', loc='left', pad=14)
    for st, x, lab in ((4, 0.5, 'stage 4'), (5, 3, 'stage 5'), (6, 6, 'stage 6')):
        ax2.text(x, 106, lab, ha='center', fontsize=17, fontweight='bold', color=COL[st - 1])
    fig.text(0.04, 0.085, 'Stage 5 is the most repeatable (3 of 3). Stage 6 is the fastest (57.9 s), but two repeats fell.', ha='left', fontsize=20, color=INK)
    fig.text(0.04, 0.040, 'Small samples: these are counts, not rates.', ha='left', fontsize=18, color=MUTED)
    tag(fig, 'Hardware data', C_OK)
    f = frame_of(fig); plt.close(fig); return f


INTER = cv2.INTER_AREA


def main():
    final = os.path.join(OUT, 'trials_controls_montage.mp4'); path = os.path.join(OUT, 'trials_controls_montage_raw.mp4'); out = Out(path)
    nrun = sum(len(s['runs']) for s in STAGES)
    out.add(text_card([(0.64, 'Every successful walking trial on video', 58, True, INK),
                       (0.53, 'grouped by the controls that were running', 38, False, INK),
                       (0.41, '%d runs, 2026-12-02 to 2026-12-06. Real robot, hands off, hard floor.' % nrun, 26, False, MUTED),
                       (0.35, 'A run counts when the robot\'s own log shows its steps done and no fall.', 26, False, MUTED),
                       (0.25, 'The trial camera stops after 85 s, so the four-step videos end before the run does:', 22, False, MUTED),
                       (0.21, 'those tiles turn grey and the logged result is shown instead.', 22, False, MUTED)]), 5 * FPS)
    for st in STAGES:
        stage_part(out, st); print('stage', st['n'], out.n / FPS)
    out.cut(); out.add(summary_card(), 12 * FPS)
    out.w.release()
    print('%s: %d frames, %.1f s, %.0f MB' % (path, out.n, out.n / FPS, os.path.getsize(path) / 1e6))
    if os.path.exists(FFMPEG):
        r = subprocess.run([FFMPEG, '-y', '-loglevel', 'error', '-i', path, '-c:v', 'libx264', '-crf', '20', '-preset', 'medium',
                            '-pix_fmt', 'yuv420p', '-movflags', '+faststart', '-an', final])
        if r.returncode == 0 and os.path.getsize(final) > 1e6: os.remove(path); print('%s: %.0f MB' % (final, os.path.getsize(final) / 1e6))
        else: print('ffmpeg failed; the raw file is kept')
    else: os.replace(path, final)


if __name__ == '__main__':
    main()

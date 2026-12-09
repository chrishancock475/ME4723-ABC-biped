"""expo_figures.py - still figures for the Capstone Expo table, one set per category of the judges' rubric (Problem,
Solution, Innovation, Presentation energy; Expo-Rubric-Fall-2024, which the user confirmed is current, 2026-12-06).
Output: docs/expo_judges/figures/*.png (1920 x 1080: screen, slide or print) and README.md there (what each one is for).
Every number is from the robot's logs, docs/BOM_price_list.md or docs/expo_judges/JUDGES_CHEAT_SHEET.md; nothing unconfirmed
is drawn (no research-humanoid price, no mass on a scale).
  P1  the problem (last frame of clip 01)                 S1  validation scorecard
  P2  cost of one robot                                   S2  what each set of controls achieved (trials_montage card)
  I1  rocker sole (still 02)   I2  inward tab (still 03)  S3  a four-step walk as the robot logged it
  I3  control architecture     I4  planned foot path      S4  self-righting  S5  one-leg balance  S6  knee shake (clip frames)
  E1  the robot in numbers     E2  what it is made of (clip 05 frame)   E3  CAD view (still 04)"""
import os, re, sys, shutil
import numpy as np, cv2
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from common import *
from matplotlib.patches import FancyBboxPatch, FancyArrowPatch, Rectangle
import trials_montage as TM
sys.path.insert(0, os.path.join(ROOT, 'analysis'))
import walk_speed_budget as WSB

FIG = os.path.join(ROOT, 'docs', 'expo_judges', 'figures'); os.makedirs(FIG, exist_ok=True)
LOGS = os.path.join(ROOT, 'pc_controller', 'tests', 'logs_cam')
C_SIM = '#0072bd'


def title(fig, text, sub=None):
    fig.text(0.04, 0.93, text, ha='left', va='center', fontsize=40, fontweight='bold', color=INK)
    if sub: fig.text(0.04, 0.875, sub, ha='left', va='center', fontsize=20, color=MUTED)


def save(fig, name):
    f = frame_of(fig); plt.close(fig); cv2.imwrite(os.path.join(FIG, name + '.png'), f); print(name)


def clip_frame(clip, name, at=-1.0):
    """a frame of a finished clip (at < 0: that many seconds before the end)"""
    cap = cv2.VideoCapture(os.path.join(OUT, clip)); n = int(cap.get(cv2.CAP_PROP_FRAME_COUNT))
    k = n + int(at * FPS) if at < 0 else int(at * FPS)
    cap.set(cv2.CAP_PROP_POS_FRAMES, max(0, min(n - 1, k))); ok, f = cap.read(); cap.release()
    if not ok: raise RuntimeError('no frame from ' + clip)
    cv2.imwrite(os.path.join(FIG, name + '.png'), f); print(name)


# ------------------------------------------------------------------ S1 validation scorecard
def scorecard():
    rows = [('Stands on one foot with no sideways joint', 'CAD geometry, then the robot', '31 mm outside the foot \u2192 15 mm inside; 4 to 5 s on one leg', 'r'),
            ('Rights itself with the motors off', 'tilt-and-release test', 'comes back from 9 deg and 11.6 deg (goes over at 15 deg)', 'r'),
            ('Balances actively', 'stand tests, on-board recorder', 'stands quietly; tilt read 200 times a second', 'r'),
            ('Knee shake removed', 'recorded, modelled, re-tested', '5.45 Hz shake: knee swing 14.6 \u2192 3.4 deg, one filter retuned', 'r'),
            ('Walks, hands off', 'runs logged by the robot', '4 of 4 steps, eight times; 6 at best; 24 steps over six runs in a row', 'r'),
            ('Safe to hand to a student', 'firmware tests', 'boots locked; locks after 3 s without the PC; locks on a fall', 'r'),
            ('Bluetooth link', 'automated hardware test', '18 of 19 checks pass', 'r'),
            ('Servos big enough', 'torque and speed analysis', 'micro servos pass at the planned step time', 's'),
            ('Robust to pushes and errors', '3D physics simulation (earlier model)', '5 of 6 robustness tests pass', 's'),
            ('Walks several body lengths', 'best run on the robot', 'NOT MET: 6 steps, about 0.29 m (a little over one body height)', 'n')]
    fig = new_fig(); title(fig, 'Proof that it works', 'Every critical aspect, how it was tested and what came out. Team Autonomous Biped Controls (G02), results as of 2026-12-06.')
    ax = fig.add_axes([0, 0, 1, 1]); ax.axis('off'); ax.set_xlim(0, 1); ax.set_ylim(0, 1)
    x0, x1, x2, x3 = 0.04, 0.075, 0.375, 0.60; top, h = 0.80, 0.066
    for x, s in ((x1, 'Critical aspect'), (x2, 'How it was tested'), (x3, 'Result')):
        ax.text(x, top + 0.012, s, fontsize=22, fontweight='bold', color=MUTED, va='bottom')
    col = {'r': C_OK, 's': C_SIM, 'n': C_BAD}
    for k, (a, how, res, kind) in enumerate(rows):
        y = top - h * (k + 1)
        ax.add_patch(Rectangle((x0 - 0.01, y), 0.94, h, facecolor='white' if k % 2 == 0 else '#eceae3', edgecolor='none'))
        ax.add_patch(Rectangle((x0 - 0.01, y), 0.012, h, facecolor=col[kind], edgecolor='none'))
        ax.text(x0 + 0.014, y + h / 2, {'r': '✓', 's': '✓', 'n': '✗'}[kind], fontsize=28, fontweight='bold', color=col[kind], va='center', ha='center')
        ax.text(x1, y + h / 2, a, fontsize=17.5, fontweight='bold', va='center')
        ax.text(x2, y + h / 2, how, fontsize=16, va='center', color=MUTED)
        ax.text(x3, y + h / 2, res, fontsize=15.5, va='center', color=C_BAD if kind == 'n' else INK)
    for x, c, s in ((0.04, C_OK, 'measured on the real robot'), (0.33, C_SIM, 'analysis or simulation'), (0.58, C_BAD, 'our own target, not met yet')):
        ax.add_patch(Rectangle((x, 0.052), 0.018, 0.03, facecolor=c, edgecolor='none')); ax.text(x + 0.026, 0.067, s, fontsize=20, va='center')
    save(fig, 'S1_validation_scorecard')


# ------------------------------------------------------------------ S3 a four-step walk as logged
def walk_record():
    run = os.path.join(LOGS, 'first_walk_20261206_094759_serial.log'); ev, T = WSB.load(run)
    tw = next(t for t, s in ev if s == 'ok w'); T = T[(T[:, 0] > tw - 4) & (T[:, 0] < tw + 62)]
    fig = new_fig(); title(fig, 'A four-step walk, as the robot logged it',
                           'Real robot, hands off, 2026-12-06 09:47. Tilt from its own IMU. Shaded bands: the steps, from the lift to the landing.')
    ax = fig.add_axes([0.07, 0.14, 0.63, 0.66]); ax.set_facecolor('white')
    st = [(t - tw, s) for t, s in ev if s.startswith('ev seq step')]; ld = [t - tw for t, s in ev if s.startswith('ev seq landed')]
    done = next(t - tw for t, s in ev if s.startswith('ev seq done'))
    for k, ((t0, s), t1) in enumerate(zip(st, ld)):
        c = C_R if s.strip().endswith('R') else C_L
        ax.axvspan(t0, t1, color=c, alpha=0.16, lw=0)
        ax.text((t0 + t1) / 2, 12.6, 'step %d' % (k + 1), ha='center', fontsize=22, fontweight='bold', color=c)
        ax.text((t0 + t1) / 2, 11.0, '%.1f s' % (t1 - t0), ha='center', fontsize=17, color=c)
    ax.plot(T[:, 0] - tw, T[:, 1], '-', color=INK, lw=3, label='forward / back tilt (pitch)')
    ax.plot(T[:, 0] - tw, T[:, 2], '-', color=C_ACC, lw=3, label='sideways tilt (roll)')
    ax.axhline(0, color=MUTED, lw=1); ax.axvline(0, color=MUTED, lw=1.5, ls='--'); ax.axvline(done, color=C_OK, lw=2.5, ls='--')
    ax.text(0.4, 12.6, 'walk\ncommand', fontsize=14, color=MUTED, va='center'); ax.text(done - 0.4, -12.6, 'done: standing', fontsize=17, color=C_OK, ha='right')
    ax.set_xlim(-3, 62); ax.set_ylim(-14, 14); ax.set_xlabel('seconds after the walk command', fontsize=22); ax.set_ylabel('tilt [degrees]', fontsize=22)
    ax.tick_params(labelsize=18); ax.grid(alpha=0.3); ax.legend(loc='lower left', fontsize=18, framealpha=0.95, bbox_to_anchor=(0.30, 0.02))
    x = 0.735
    fig.text(x, 0.74, '4 steps', fontsize=64, fontweight='bold', va='center'); fig.text(x, 0.655, 'in %.1f s, no hand on it' % done, fontsize=24, va='center')
    lines = ['Each step: lean, lift, carry,', 'land, then re-balance.', '', 'The sideways tilt of about 5 deg', 'in every step is the robot rolling', 'onto the tab of one foot.', '', 'Between steps the tilt comes back', 'to within about 1 deg of upright', 'before the next step starts.']
    for k, s in enumerate(lines): fig.text(x, 0.56 - 0.042 * k, s, fontsize=18, va='center')
    tag(fig, 'Hardware data', C_OK); save(fig, 'S3_four_step_walk_record')
    p, r = T[:, 1], T[:, 2]; print('  pitch %.1f..%.1f roll %.1f..%.1f done %.1f' % (p.min(), p.max(), r.min(), r.max(), done))


# ------------------------------------------------------------------ I3 control architecture
def box(ax, x, y, w, h, head, sub, c, fs=22):
    ax.add_patch(FancyBboxPatch((x, y), w, h, boxstyle='round,pad=0.004,rounding_size=0.012', facecolor='white', edgecolor=c, lw=3.5, zorder=3))
    ax.add_patch(Rectangle((x, y + h - 0.012), w, 0.012, facecolor=c, edgecolor='none', zorder=4))
    ax.text(x + w / 2, y + h * 0.62, head, ha='center', va='center', fontsize=fs, fontweight='bold', zorder=5)
    ax.text(x + w / 2, y + h * 0.27, sub, ha='center', va='center', fontsize=15.5, color=MUTED, zorder=5, linespacing=1.25)


def arrow(ax, p, q, c=INK, style='-|>', rad=0.0, lw=3):
    ax.add_patch(FancyArrowPatch(p, q, arrowstyle=style, mutation_scale=26, color=c, lw=lw, zorder=2, connectionstyle='arc3,rad=%g' % rad))


def control_arch():
    fig = new_fig(); title(fig, 'How it balances and steps', 'One loop, 200 times a second, all on the robot\'s own Arduino. Bluetooth only carries commands and settings.')
    ax = fig.add_axes([0, 0, 1, 1]); ax.axis('off'); ax.set_xlim(0, 1); ax.set_ylim(0, 1)
    y = 0.47; h = 0.15
    box(ax, 0.035, y, 0.13, h, 'IMU', 'tilt and tilt rate\n200 times a second', C_OK)
    box(ax, 0.235, y, 0.20, h, 'Balance controller', 'gain-scheduled LQR\n64 gain sets along the step', C_R)
    box(ax, 0.535, y, 0.15, h, 'Joint angles', '2 hips + 2 knees', C_L)
    box(ax, 0.745, y, 0.21, h, 'Servos and robot', '4 micro servos, 50 frames a second\ncurved soles on the floor', '#5c6670')
    box(ax, 0.235, 0.20, 0.20, h, 'Self-motion predictor', 'internal model control:\npredicts the tilt its own\ncorrection will cause', C_ACC, fs=20)
    box(ax, 0.47, 0.70, 0.26, 0.12, 'Step sequencer', 'settle  >  lean  >  step  >  land  >  finish', '#7e2f8e', fs=20)
    box(ax, 0.235, 0.70, 0.19, 0.12, 'Gait table', 'planned step: 48 mm, 3.48 s', '#7e2f8e', fs=20)
    box(ax, 0.775, 0.70, 0.18, 0.12, 'Contact hold', 'knees put the weight\nback on the foot tab', '#7e2f8e', fs=20)
    ym = y + h / 2
    ax.plot(0.198, ym, 'o', ms=30, mfc='white', mec=INK, mew=3, zorder=6); ax.text(0.198, ym, '−', ha='center', va='center', fontsize=24, zorder=7)
    ax.plot(0.485, ym, 'o', ms=30, mfc='white', mec=INK, mew=3, zorder=6); ax.text(0.485, ym, '+', ha='center', va='center', fontsize=22, zorder=7)
    arrow(ax, (0.165, ym), (0.186, ym)); arrow(ax, (0.210, ym), (0.235, ym)); arrow(ax, (0.435, ym), (0.473, ym)); arrow(ax, (0.497, ym), (0.535, ym))
    arrow(ax, (0.685, ym), (0.745, ym))
    arrow(ax, (0.36, 0.70), (0.478, ym + 0.022), '#7e2f8e', rad=-0.15); arrow(ax, (0.47, 0.76), (0.425, 0.76), '#7e2f8e'); arrow(ax, (0.73, 0.76), (0.775, 0.76), '#7e2f8e')
    arrow(ax, (0.80, 0.70), (0.494, ym + 0.018), '#7e2f8e', rad=0.12)
    arrow(ax, (0.45, y), (0.40, 0.35), C_ACC, rad=-0.2); arrow(ax, (0.235, 0.275), (0.198, ym - 0.022), C_ACC, rad=-0.3)
    ax.text(0.455, 0.345, 'knee correction', fontsize=15, color=MUTED); ax.text(0.052, 0.33, 'predicted\nself-motion', fontsize=15, color=MUTED, ha='center')
    # feedback path: robot -> IMU
    ax.plot([0.85, 0.85, 0.10], [y, 0.10, 0.10], '-', color=INK, lw=3, zorder=1); arrow(ax, (0.10, 0.10), (0.10, y))
    ax.text(0.50, 0.118, 'the robot tilts', fontsize=17, color=MUTED, ha='center')
    ax.text(0.61, 0.445, 'the balance correction is\nadded to the planned angles', fontsize=15, color=MUTED, ha='center', va='top')
    tag(fig, 'Diagram', MUTED); save(fig, 'I3_control_architecture')


# ------------------------------------------------------------------ I4 planned foot path
def foot_path():
    src = open(os.path.join(ROOT, 'firmware', 'biped_walker', 'gait_tables_walk_Bd48.h')).read()
    thcad = np.array([float(x) for x in re.search(r'TH_CAD\[4\] = \{([^}]*)\}', src).group(1).replace('f', '').split(',')])
    blk = src[src.index('GAIT_TH[256][4]'):]; blk = blk[:blk.index('};')]
    th = np.array([[float(v) for v in r.replace('f', '').split(',')] for r in re.findall(r'\{([^{}]*)\}', blk)])[:256]
    q = thcad - th; TC = 6.96; t = np.arange(256) * TC / 256; L = 100.0; ARC = 46.6 / R
    d = lambda a: np.array([np.sin(a), -np.cos(a)])
    def leg(qh, qk):
        a = qh + qk; knee = L * d(qh); C = knee - L * d(a); b = np.clip(0.0, a - ARC, a + ARC)
        return dict(a=a, C=C, knee=knee, foot=knee + L * d(a), low=C + R * d(b))
    n = len(t); hip = np.zeros((n, 2)); legs = []
    for i in range(n):
        l = [leg(q[i, 0], q[i, 1]), leg(q[i, 2], q[i, 3])]; legs.append(l)
        s = 0 if l[0]['low'][1] < l[1]['low'][1] else 1
        hip[i, 1] = -min(l[0]['low'][1], l[1]['low'][1])
        if i: p, c = legs[i - 1][s], l[s]; hip[i, 0] = hip[i - 1, 0] - R * (c['a'] - p['a']) - (c['C'][0] - p['C'][0])
    fig = new_fig(); title(fig, 'The planned step: a slow, rolling gait', 'Side view of one gait cycle (two steps). The body stays balanced over the foot on the floor the whole time.')
    ax = fig.add_axes([0.06, 0.41, 0.90, 0.43]); ax.set_facecolor(BG)
    col = [C_L, C_R]; nm = ['left foot', 'right foot']
    for i in range(0, n, 16):
        for s in (0, 1):
            aa = np.linspace(legs[i][s]['a'] - ARC, legs[i][s]['a'] + ARC, 20); Cw = hip[i] + legs[i][s]['C']
            ax.plot(Cw[0] + R * np.sin(aa), Cw[1] - R * np.cos(aa), color=col[s], lw=1.5, alpha=0.30)
    for s in (0, 1):
        P = np.array([hip[i] + legs[i][s]['foot'] for i in range(n)]); ax.plot(P[:, 0], P[:, 1], color=col[s], lw=4, label=nm[s] + ' (middle of the sole)')
    ax.axhline(0, color='#8f8b80', lw=3); ax.set_aspect('equal'); ax.set_ylim(-4, 68)
    ax.set_xlabel('forward [mm]', fontsize=19); ax.set_ylabel('height [mm]', fontsize=19); ax.tick_params(labelsize=16); ax.legend(fontsize=16, loc='upper left', ncol=1, frameon=False)
    for sp in ('top', 'right'): ax.spines[sp].set_visible(False)
    ax2 = fig.add_axes([0.06, 0.10, 0.62, 0.22]); ax2.set_facecolor('white')
    for s in (0, 1):
        Lw = np.array([(hip[i] + legs[i][s]['low'])[1] for i in range(n)]); ax2.plot(t, Lw, color=col[s], lw=4)
    ph = [('rock', 0.71), ('lift', 0.78), ('carry', 0.54), ('down', 0.48), ('load', 0.97)]; x = 0.0
    for k in range(2):
        for j, (nme, dur) in enumerate(ph):
            ax2.axvspan(x, x + dur, color=MUTED, alpha=0.06 + 0.07 * (j % 2), lw=0); ax2.text(x + dur / 2, 27.5, nme, ha='center', fontsize=15, color=MUTED); x += dur
    ax2.set_xlim(0, TC); ax2.set_ylim(-1, 31); ax2.set_xlabel('gait time [s]', fontsize=19); ax2.set_ylabel('sole above\nthe floor [mm]', fontsize=19); ax2.tick_params(labelsize=16)
    xx = 0.715
    for k, (b, s) in enumerate((('48 mm', 'step length'), ('3.48 s', 'planned time per step'), ('24 mm', 'foot lift'), ('82 deg', 'knee fold in the carry'))):
        fig.text(xx, 0.305 - 0.062 * k, b, fontsize=30, fontweight='bold', va='center'); fig.text(xx + 0.095, 0.305 - 0.062 * k, s, fontsize=19, va='center', color=MUTED)
    tag(fig, 'Planned motion (gait table Bd48)', MUTED); save(fig, 'I4_planned_foot_path')


# ------------------------------------------------------------------ P2 cost
def cost():
    g = [('Electronics', 105.09, 'Nano 33 IoT + Nano Motor Carrier'), ('Servos', 31.20, '4 metal-gear micro servos'), ('Power', 8.24, '18650 cell, holder, lead'),
         ('Fasteners', 4.04, '64 screws and nuts'), ('Printed parts', 3.42, 'about 285 g of ABS')]
    fig = new_fig(); title(fig, 'What one robot costs to build', 'Bought new, part by part, without the kit. Prices read from the sellers\' pages in December 2026.')
    ax = fig.add_axes([0.24, 0.16, 0.38, 0.60]); ax.set_facecolor(BG); cols = [C_R, C_L, C_ACC, '#5c6670', C_OK]
    for k, (nme, v, sub) in enumerate(g):
        y = len(g) - 1 - k; ax.barh(y, v, color=cols[k], height=0.62)
        ax.text(v + 2, y, '$%.2f' % v, va='center', fontsize=24, fontweight='bold')
        ax.text(-3, y + 0.12, nme, va='center', ha='right', fontsize=22, fontweight='bold'); ax.text(-3, y - 0.2, sub, va='center', ha='right', fontsize=15, color=MUTED)
    ax.set_xlim(0, 135); ax.set_ylim(-0.6, len(g) - 0.4); ax.axis('off')
    x = 0.70
    fig.text(x, 0.70, '$152', fontsize=110, fontweight='bold', va='center'); fig.text(x, 0.585, 'of parts in one robot', fontsize=26, va='center')
    fig.text(x, 0.47, '$169', fontsize=44, fontweight='bold', va='center', color=MUTED); fig.text(x + 0.105, 0.47, 'out of pocket\n(whole packs and spools)', fontsize=18, va='center', color=MUTED)
    fig.text(x, 0.36, '$289', fontsize=44, fontweight='bold', va='center', color=MUTED); fig.text(x + 0.105, 0.36, 'list price of the Arduino\nEngineering Kit it is built on', fontsize=18, va='center', color=MUTED)
    fig.text(x, 0.22, 'Four servos. No ankle joints, no hip roll:\nthe shape of the foot does that job.', fontsize=20, va='center')
    tag(fig, 'Prices: December 2026', MUTED); save(fig, 'P2_cost_of_one_robot')


# ------------------------------------------------------------------ E1 the robot in numbers
def numbers():
    fig = new_fig(); title(fig, 'The robot in numbers', 'Team Autonomous Biped Controls (G02): Inverted Pendulum Based Balancing Bipedal Robot.')
    items = [('4', 'servos', 'hip and knee on each leg;\nno ankle, no hip roll'), ('$152', 'of parts', 'on an Arduino Nano 33 IoT\nand Motor Carrier'),
             ('200', 'readings a second', 'of its tilt, into a gain-scheduled\nLQR running on the robot'), ('10 deg', 'self-righting', 'tilt it and let go, motors off:\nthe curved soles rock it back'),
             ('4 of 4', 'steps, eight times', 'hands off; six steps at best'), ('24', 'steps in a row', 'over six four-step runs,\nno fall between them'),
             ('57.9 s', 'fastest four steps', 'about 11 s a step is typical'), ('9', 'lessons', 'a course that goes with it:\nbalance first, then a step')]
    cols = [C_L, C_R, C_OK, C_ACC, '#7e2f8e', C_L, C_R, C_OK]
    for k, (big, what, sub) in enumerate(items):
        x = 0.045 + 0.2375 * (k % 4); y = 0.50 - 0.40 * (k // 4)
        ax = fig.add_axes([x, y, 0.215, 0.33]); ax.axis('off'); ax.set_xlim(0, 1); ax.set_ylim(0, 1)
        ax.add_patch(FancyBboxPatch((0.01, 0.01), 0.98, 0.98, boxstyle='round,pad=0,rounding_size=0.05', facecolor='white', edgecolor=cols[k], lw=3.5))
        ax.text(0.08, 0.72, big, fontsize=62, fontweight='bold', va='center', color=cols[k]); ax.text(0.08, 0.45, what, fontsize=23, fontweight='bold', va='center')
        ax.text(0.08, 0.20, sub, fontsize=16.5, va='center', color=MUTED, linespacing=1.3)
    save(fig, 'E1_robot_in_numbers')


README = """# Expo figures, by rubric category

Made by `analysis/expo_clips/expo_figures.py` (2026-12-06). 1920 x 1080 PNG: put them on the laptop, a slide or paper.
The rubric (Expo-Rubric-Fall-2024, confirmed current by the user) scores Problem, Solution, Innovation and Presentation energy, 1 to 5 each.

| Category | Figure | Use it when you say |
|---|---|---|
| **Problem** | `P1_problem_tips_sideways.png` | "A simple biped has nothing to lean with: lift a foot and it tips." |
| | `P2_cost_of_one_robot.png` | "About $152 of parts." (The research-humanoid price is not on it: it is still to confirm.) |
| **Solution** | `S1_validation_scorecard.png` | Walk the judge down it: every critical aspect, how it was tested, the result. Includes the target not met. |
| | `S2_controls_progress.png` | "Each control we added, and how many runs it finished." |
| | `S3_four_step_walk_record.png` | "This is the robot's own log of four steps in 57.9 s." |
| | `S4_self_righting.png` | After the judge does the push test. |
| | `S5_one_leg_balance.png` | "4 to 5 s on one leg, hands off." |
| | `S6_knee_shake_before_after.png` | "We found a 5.45 Hz shake and removed it." |
| **Innovation** | `I1_rocker_sole.png` | With the spare shin in your hand: "the sole is an arc centred on the hip". |
| | `I2_inward_tab.png` | "The tab puts the support under the body." |
| | `I3_control_architecture.png` | "Gain-scheduled LQR, an internal-model predictor, a contact hold." Not MPC. |
| | `I4_planned_foot_path.png` | "A slow rolling gait: always balanced over the foot on the floor." |
| **Presentation energy** | `E1_robot_in_numbers.png` | Leave it on screen between judges. |
| | `E2_what_it_is_made_of.png`, `E3_cad_view.png` | When a judge asks what is inside. These two are the earlier CAD (one-piece shin); the robot now has the offset shins. |

Videos to go with them: `docs/expo_video/broll_montage.mp4` (loop) and `docs/expo_video/trials_controls_montage.mp4`.
"""


def main():
    clip_frame('01_problem_tipping.mp4', 'P1_problem_tips_sideways', 3.8); cost()
    scorecard()
    f = TM.summary_card(); cv2.imwrite(os.path.join(FIG, 'S2_controls_progress.png'), f); print('S2_controls_progress')
    walk_record()
    clip_frame('08_passive_self_righting.mp4', 'S4_self_righting'); clip_frame('09b_one_leg_balance_video.mp4', 'S5_one_leg_balance')
    clip_frame('10_knee_shake_before_after.mp4', 'S6_knee_shake_before_after')
    shutil.copy(os.path.join(OUT, '02_rocker_sole.png'), os.path.join(FIG, 'I1_rocker_sole.png'))
    shutil.copy(os.path.join(OUT, '03_inward_tab_margin.png'), os.path.join(FIG, 'I2_inward_tab.png'))
    control_arch(); foot_path(); numbers()
    clip_frame('05_exploded_view.mp4', 'E2_what_it_is_made_of', 4.0)
    shutil.copy(os.path.join(OUT, '04_cad_turntable.png'), os.path.join(FIG, 'E3_cad_view.png'))
    open(os.path.join(FIG, 'README.md'), 'w', encoding='utf-8', newline='\n').write(README)


if __name__ == '__main__':
    main()

"""clips_data.py - Expo clips 7, 9, 10, 11, 12: diagram, charts and data.
  python analysis/expo_clips/clips_data.py [7 9 9b 10 11 12]
 7  control loop block diagram (firmware/biped_walker: 200 Hz loop, gain-scheduled LQR, gait clock, 50 Hz servo frames)
 9  one-leg balance: a drawing of the robot driven by the tilt the ROBOT measured in the hands-off hold of 2026-12-01 22:43
    (telemetry in first_walk_20261201_224317_serial.log, about 10 Hz); 9b = the webcam footage of that run with the same plot
10  knee shake before / after: the robot's 100 Hz recorder, 2026-12-01 22:15 (no notch) and 22:18 (rate notch at 5.45 Hz)
11  servo torque over the planned gait cycle (analysis/results_rocker/viewer_data.json, servo_comparison.csv)
12  robustness tests of the 3D rigid-body sim (results_physics/rGcS50_l375_*: the batch behind "5 of 6")"""
import sys, os, json, csv, math
import numpy as np
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from common import *
from PIL import Image

LOGS = os.path.join(ROOT, 'pc_controller', 'tests', 'logs_cam')


# ------------------------------------------------------------------------------------------------ clip 7
def clip7():
    T = 7.5; n = int(T * FPS)
    boxes = [   # key, x, y, w, h, title, sub, colour   (figure fractions)
        ('imu', 0.04, 0.42, 0.15, 0.18, 'IMU', 'tilt and tilt rate,\n200 times a second', '#2e8b57'),
        ('lqr', 0.25, 0.42, 0.21, 0.18, 'Balance controller', 'gain-scheduled LQR', C_R),
        ('cmd', 0.57, 0.42, 0.15, 0.18, 'Joint angles', '2 hips + 2 knees', C_L),
        ('cop', 0.78, 0.42, 0.18, 0.18, 'Co-processor', 'servo pulses,\n50 frames a second', '#5c6670'),
        ('gait', 0.425, 0.15, 0.18, 0.15, 'Gait clock', 'the stepping motion', C_ACC),
        ('robot', 0.34, 0.69, 0.32, 0.11, 'The robot: 4 servos, 2 legs', '', C_BODY),
    ]
    B = {b[0]: b for b in boxes}; SUM = (0.515, 0.51)

    def mid(k, side):
        _, x, y, w, h = B[k][:5]
        return {'l': (x, y + h / 2), 'r': (x + w, y + h / 2), 't': (x + w / 2, y + h), 'b': (x + w / 2, y)}[side]
    arrows = [   # from, to, time it lights [s]
        (mid('imu', 'r'), mid('lqr', 'l'), 1.0), (mid('lqr', 'r'), (SUM[0] - 0.024, SUM[1]), 1.8), (mid('gait', 't'), (SUM[0], SUM[1] - 0.042), 2.6),
        ((SUM[0] + 0.024, SUM[1]), mid('cmd', 'l'), 3.4), (mid('cmd', 'r'), mid('cop', 'l'), 4.2),
        (mid('cop', 't'), mid('robot', 'r'), 5.0), (mid('robot', 'l'), mid('imu', 't'), 5.8)]
    with Clip('07_control_loop') as c:
        for i in range(n):
            t = i / FPS
            fig = new_fig(); ax = fig.add_axes((0, 0, 1, 1)); ax.set_facecolor(BG); ax.axis('off'); ax.set_xlim(0, 1); ax.set_ylim(0, 1)
            title(fig, 'How it balances', 'One loop, 200 times a second, all on the robot\'s own Arduino.')
            for k, x, y, w, h, tt, sub, colr in boxes:
                ax.add_patch(FancyBboxPatch((x, y), w, h, boxstyle='round,pad=0.004,rounding_size=0.014', facecolor='white', edgecolor=colr, lw=5, zorder=5))
                ax.add_patch(matplotlib.patches.Rectangle((x, y + h - 0.022), w, 0.022, facecolor=colr, edgecolor='none', zorder=6))
                ax.text(x + w / 2, y + (h - 0.022) * (0.66 if sub else 0.5), tt, ha='center', va='center', fontsize=25, fontweight='bold', zorder=7)
                if sub: ax.text(x + w / 2, y + (h - 0.022) * 0.27, sub, ha='center', va='center', fontsize=19, color=MUTED, zorder=7, linespacing=1.15)
            ax.add_patch(matplotlib.patches.Ellipse(SUM, 0.044, 0.078, facecolor='white', edgecolor=INK, lw=3.5, zorder=5))
            ax.text(SUM[0], SUM[1] - 0.004, '+', ha='center', va='center', fontsize=40, fontweight='bold', zorder=6)
            for (p0, p1, t0) in arrows:
                on = t >= t0; flash = on and (t - t0) < 0.8
                colr = C_ACC if flash else (INK if on else '#c4c7cb'); lw = 7 if flash else 4
                ax.annotate('', xy=p1, xytext=p0, arrowprops=dict(arrowstyle='-|>,head_length=0.9,head_width=0.45', color=colr, lw=lw, shrinkA=4, shrinkB=4), zorder=4)
                if flash:                      # a dot running along the arrow
                    k = (t - t0) / 0.8; ax.plot(p0[0] + (p1[0] - p0[0]) * k, p0[1] + (p1[1] - p0[1]) * k, 'o', ms=20, mfc=C_ACC, mec=INK, mew=2, zorder=8)
            ax.text(0.83, 0.70, 'the servos move the legs', ha='center', fontsize=20, color=MUTED)
            ax.text(0.17, 0.70, 'the robot tilts', ha='center', fontsize=20, color=MUTED)
            ax.text(0.53, 0.37, 'added on top', ha='left', fontsize=20, color=MUTED)
            ax.text(0.42, 0.065, 'Bluetooth only carries commands and settings. The balancing never leaves the robot.', ha='center', fontsize=23, color=INK)
            tag(fig, 'Diagram')
            f = frame_of(fig); c.add(f); plt.close(fig)
            if i == n - 1: c.still(f)


# ------------------------------------------------------------------------------------------------ clip 9
def hold_telemetry():
    """[t s after the walk command, pitch deg, roll deg] from the 22:43 run's serial log"""
    L = open(os.path.join(LOGS, 'first_walk_20261201_224317_serial.log'), errors='ignore').read().splitlines()
    tw = next(int(l.split()[0]) for l in L if l.endswith('< ok w')); out = []
    for l in L:
        p = l.split(' < T')
        if len(p) == 2 and ',' in p[1]:
            f = p[1].split(',')
            try: out.append(((int(l.split()[0]) - tw) / 1000.0, int(f[1]) / 10.0, int(f[2]) / 10.0))
            except ValueError: pass
    return np.array(out), tw


def tilt_inset(fig, rect, tel, t_now, t0, t1):
    ax = fig.add_axes(rect); ax.set_facecolor('white')
    m = (tel[:, 0] >= t0) & (tel[:, 0] <= t_now)
    ax.axhspan(-2, 2, color='#e8f3ec', zorder=0)
    ax.plot(tel[m, 0], tel[m, 1], '-', color=C_L, lw=4, label='forward / back tilt (pitch)')
    ax.plot(tel[m, 0], tel[m, 2], '-', color=C_R, lw=4, label='side tilt (roll)')
    if m.any():
        ax.plot(tel[m, 0][-1], tel[m, 1][-1], 'o', ms=13, mfc=C_L, mec=INK); ax.plot(tel[m, 0][-1], tel[m, 2][-1], 'o', ms=13, mfc=C_R, mec=INK)
    ax.set_xlim(t0, t1); ax.set_ylim(-12, 12); ax.set_yticks([-10, -5, 0, 5, 10]); ax.grid(True, color='#dcdcdc', lw=1.2)
    ax.set_xlabel('seconds after the step command', fontsize=20); ax.set_ylabel('tilt [degrees]', fontsize=20); ax.tick_params(labelsize=18)
    ax.legend(loc='upper left', fontsize=17, frameon=False, ncol=1)
    ax.set_title('Tilt measured by the robot (hardware data)', fontsize=22, fontweight='bold', loc='left')
    return ax


def clip9():
    tel, _ = hold_telemetry(); t0, t1 = -1.0, 6.4; n = int((t1 - t0) * FPS)
    stand = np.array([1.3, -2.0, -9.5, -2.0]); hold = np.array([2.8, -5.0, 39.3, -79.9])     # commanded poses: standing, and the hold (recorder)
    with Clip('09_one_leg_balance') as c:
        for i in range(n):
            t = t0 + i / FPS
            pitch = float(np.interp(t, tel[:, 0], tel[:, 1])); roll = float(np.interp(t, tel[:, 0], tel[:, 2]))
            q = stand + (hold - stand) * minjerk((t - 0.6) / 1.3)
            fig = new_fig(); ax = full_ax(fig, (-300, 300), (-45, 327), (0.0, 0.0, 0.50, 0.83))
            title(fig, 'Balancing on one leg, hands off', 'The robot holds itself on one curved foot for about 5 seconds. 2026-12-01, 22:43.')
            floor(ax, -300, 300, depth=45)
            low = []
            for k in (0, 1):
                _, _, so, _ = leg_side((0.0, 0.0), q[2 * k], q[2 * k + 1], pitch); low.append(-so[:, 1].min())
            sag = 30 * math.sin(math.radians(roll)); dl = [low[0] + sag, low[1] - sag]; Hh = max(dl)
            hipL = (0.0, Hh - sag); hipR = (0.0, Hh + sag)
            draw_torso_side(ax, (0.0, Hh), pitch)
            draw_leg_side(ax, hipR, q[2], q[3], pitch, colour=C_R, lw=13, z=5)
            draw_leg_side(ax, hipL, q[0], q[1], pitch, colour=C_L, lw=13, z=7)
            ax.text(0, -36, 'side view, front of the robot to the right', ha='center', fontsize=19, color=MUTED)
            if t > 1.9: ax.text(150, 150, 'right foot\nin the air', ha='center', fontsize=24, color=C_R, fontweight='bold')
            tilt_inset(fig, (0.56, 0.20, 0.40, 0.52), tel, t, t0, t1)
            fig.text(0.76, 0.085, 'Drawing: the robot\'s measured tilt on its commanded leg pose.', ha='center', fontsize=19, color=MUTED)
            tag(fig, 'Hardware data, drawn (not video)', C_OK)
            c.add_fig(fig); plt.close(fig)


def clip9b():
    """the webcam footage of the same run with the same plot (real hardware; a spotter's hand is near the top of the picture)"""
    tel, tw = hold_telemetry(); t0, t1 = -1.0, 6.4; n = int((t1 - t0) * FPS)
    fr = [(int(r['frame']), float(r['unix_s'])) for r in csv.DictReader(open(os.path.join(LOGS, 'first_walk_20261201_224317_frames.csv')))]
    ft = np.array([x[1] for x in fr]); cap = cv2.VideoCapture(os.path.join(LOGS, 'first_walk_20261201_224317.mp4')); lag = 0.15
    with Clip('09b_one_leg_balance_video') as c:
        last = None
        for i in range(n):
            t = t0 + i / FPS
            k = int(np.abs(ft - (tw / 1000.0 + t + lag)).argmin())
            if last is None or k != last[0]:
                cap.set(cv2.CAP_PROP_POS_FRAMES, k); ok, im = cap.read(); last = (k, im)
            im = last[1][:, 130:610]                                   # 480 x 480: the robot, without most of the left edge
            im = cv2.resize(im, (860, 860), interpolation=cv2.INTER_CUBIC)
            fig = new_fig()
            title(fig, 'Balancing on one leg, hands off', 'Webcam footage, 2026-12-01 22:43. The hand at the top is a spotter waiting to catch it.')
            tilt_inset(fig, (0.56, 0.22, 0.40, 0.50), tel, t, t0, t1)
            tag(fig, 'Hardware: real footage and data', C_OK)
            f = frame_of(fig); plt.close(fig)
            f[190:190 + 860, 70:70 + 860] = im
            cv2.rectangle(f, (70, 190), (930, 1050), (43, 38, 34), 3)
            c.add(f)


# ------------------------------------------------------------------------------------------------ clip 10
def clip10():
    def load(tag_):
        r = list(csv.DictReader(open(os.path.join(LOGS, 'first_walk_20261201_%s_bb.csv' % tag_))))
        return np.array([float(x['t_s']) for x in r]), np.array([float(x['duLk']) for x in r])
    tb, kb = load('221540'); ta, ka = load('221849')
    kb = kb - kb.mean(); ka = ka - ka.mean()
    T = 7.0; n = int(T * FPS); draw = 5.0
    with Clip('10_knee_shake_before_after') as c:
        for i in range(n):
            t = i / FPS; tt = 2.55 * min(1.0, t / draw)
            fig = new_fig()
            title(fig, 'Finding and fixing a knee shake', 'The standing knee\'s balance correction during a one-leg hold, recorded on the robot at 100 samples a second.')
            for j, (x, y, colr, head, big, sub) in enumerate((
                    (tb, kb, C_BAD, 'Before', '14.6° swing', 'shaking 5.45 times a second'),
                    (ta, ka, C_OK, 'After: one filter retuned', '3.4° swing', 'the 5.45 Hz shake is filtered out')))  :
                ax = fig.add_axes((0.07 + 0.47 * j, 0.20, 0.41, 0.50)); ax.set_facecolor('white')
                m = x <= tt
                ax.plot(x[m], y[m], '-', color=colr, lw=4)
                if m.any(): ax.plot(x[m][-1], y[m][-1], 'o', ms=14, mfc=colr, mec=INK)
                ax.set_xlim(0, 2.55); ax.set_ylim(-9, 9); ax.grid(True, color='#dcdcdc', lw=1.2); ax.tick_params(labelsize=18)
                ax.set_xlabel('time [seconds]', fontsize=20)
                if j == 0: ax.set_ylabel('knee correction [degrees]', fontsize=20)
                ax.set_title(head, fontsize=28, fontweight='bold', loc='left', color=colr)
                if t > draw:
                    a = ease((t - draw) / 0.5)
                    ax.text(0.03, 0.95, big, transform=ax.transAxes, ha='left', va='top', fontsize=40, fontweight='bold', color=colr, alpha=a)
                    ax.text(0.03, 0.82, sub, transform=ax.transAxes, ha='left', va='top', fontsize=21, color=MUTED, alpha=a,
                            bbox=dict(boxstyle='round,pad=0.15', facecolor='white', edgecolor='none', alpha=0.8 * a))
            fig.text(0.5, 0.09, 'Robot held lightly by hand for both recordings, 2026-12-01 22:15 and 22:18.', ha='center', fontsize=21, color=MUTED)
            tag(fig, 'Hardware data', C_OK)
            c.add_fig(fig); plt.close(fig)


# ------------------------------------------------------------------------------------------------ clip 11
def clip11():
    d = json.load(open(os.path.join(ROOT, 'analysis', 'results_rocker', 'viewer_data.json')))
    col = {k: j for j, k in enumerate(d['cols'])}; D = np.array(d['data'], float); t = D[:, col['t']]
    sc = list(csv.DictReader(open(os.path.join(ROOT, 'analysis', 'results_rocker', 'servo_comparison.csv'))))
    kit = float(sc[0]['Allowable_peak_Nm']); mg = float(sc[1]['Allowable_peak_Nm']); worst = float(sc[1]['Peak_hip_Nm'])
    hip = np.maximum(np.abs(D[:, col['tLh']]), np.abs(D[:, col['tRh']])); knee = np.maximum(np.abs(D[:, col['tLk']]), np.abs(D[:, col['tRk']]))
    T = 5.5; n = int(T * FPS); draw = 3.4
    with Clip('11_servo_torque_check') as c:
        for i in range(n):
            tt = i / FPS; x1 = t[-1] * min(1.0, tt / draw); m = t <= x1
            fig = new_fig()
            title(fig, 'Are small servos strong enough?', 'Torque each joint needs over one walking cycle (1.6 s per step), against what a micro servo may be asked for.')
            ax = fig.add_axes((0.09, 0.16, 0.62, 0.62)); ax.set_facecolor('white')
            ax.fill_between(t[m], 0, hip[m], color=C_R, alpha=0.18); ax.plot(t[m], hip[m], '-', color=C_R, lw=4.5, label='hip')
            ax.fill_between(t[m], 0, knee[m], color=C_L, alpha=0.18); ax.plot(t[m], knee[m], '-', color=C_L, lw=4.5, label='knee')
            ax.axhline(mg, color=C_OK, lw=3.5, ls='--'); ax.text(t[-1] * 0.99, mg + 0.004, 'MG92B-class micro servo: %.2f N·m allowed' % mg, ha='right', fontsize=20, color=C_OK, fontweight='bold')
            ax.axhline(kit, color=C_ACC, lw=3.5, ls='--'); ax.text(t[-1] * 0.99, kit - 0.011, 'kit micro servo: %.2f N·m allowed' % kit, ha='right', fontsize=20, color='#a8760a', fontweight='bold')
            ax.set_xlim(0, t[-1]); ax.set_ylim(0, 0.18); ax.grid(True, color='#dcdcdc', lw=1.2); ax.tick_params(labelsize=18)
            ax.set_xlabel('time in the walking cycle [seconds]', fontsize=21); ax.set_ylabel('joint torque [N·m]', fontsize=21)
            ax.legend(loc='upper left', fontsize=20, frameon=False, ncol=2)
            if tt > draw:
                a = ease((tt - draw) / 0.5)
                fig.text(0.86, 0.66, 'peak needed', ha='center', fontsize=24, color=MUTED, alpha=a)
                fig.text(0.86, 0.565, '%.2f N·m' % max(knee.max(), hip.max()), ha='center', fontsize=54, fontweight='bold', color=INK, alpha=a)
                fig.text(0.86, 0.50, 'at the knee, in this gait', ha='center', fontsize=20, color=MUTED, alpha=a)
                fig.text(0.86, 0.39, 'worst case (faster gait)', ha='center', fontsize=24, color=MUTED, alpha=a)
                fig.text(0.86, 0.295, '%.3f N·m' % worst, ha='center', fontsize=54, fontweight='bold', color=INK, alpha=a)
                fig.text(0.86, 0.23, 'at the hip: inside the MG92B limit,\nover the kit servo\'s', ha='center', fontsize=20, color=MUTED, alpha=a)
            tag(fig, 'Calculation (MATLAB model)')
            c.add_fig(fig); plt.close(fig)


# ------------------------------------------------------------------------------------------------ clip 12
def clip12():
    tests = [('nom', 'Normal floor and servos', True), ('mu03', 'Slippery floor (friction 0.3)', True), ('wn45', 'Slow servos (4.5 Hz)', True),
             ('s15', 'Faster steps (1.5 s)', True), ('s17', 'Slower steps (1.7 s)', True), ('wn8', 'Fast servos (8 Hz)', False)]
    gifs = [Image.open(os.path.join(ROOT, 'analysis', 'results_physics', 'rGcS50_l375_%s' % k, 'physics_startstop.gif')) for k, _, _ in tests]
    T = 7.0; n = int(T * FPS); tw, th = 560, 342; x0s = [100, 680, 1260]; y0s = [200, 600]
    with Clip('12_robustness_montage') as c:
        for i in range(n):
            fig = new_fig()
            title(fig, 'Stress-testing the controller in simulation', '3D rigid-body model of an earlier revision (rev G), walking for about a minute per test. Shown about 8 times faster.')
            tag(fig, 'Simulation (does not match the hardware)')
            if i / FPS > 4.6:
                fig.text(0.5, 0.045, '5 of 6 tests passed', ha='center', fontsize=44, fontweight='bold', color=INK, alpha=ease((i / FPS - 4.6) / 0.5))
            f = frame_of(fig); plt.close(fig)
            for j, (g, (key, lab, ok)) in enumerate(zip(gifs, tests)):
                k = min(g.n_frames - 1, int(i / n * min(g.n_frames, 713))) if ok else min(g.n_frames - 1, int(i / n * 713))
                g.seek(k); im = np.asarray(g.convert('RGB')); im = cv2.cvtColor(cv2.resize(im, (tw, th), interpolation=cv2.INTER_CUBIC), cv2.COLOR_RGB2BGR)
                x, y = x0s[j % 3], y0s[j // 3]
                f[y:y + th, x:x + tw] = im
                colr = (87, 139, 46) if ok else (43, 57, 192)
                cv2.rectangle(f, (x - 2, y - 2), (x + tw + 2, y + th + 2), colr, 5)
            c.add(f)
    # labels are drawn in a second pass with matplotlib so the fonts match
    return tests, x0s, y0s, tw, th


def clip12_full():
    """clip 12 with its labels (one pass)"""
    tests = [('nom', 'Normal conditions', True), ('mu03', 'Slippery floor', True), ('wn45', 'Slow servos (4.5 Hz)', True),
             ('s15', 'Faster steps (1.5 s)', True), ('s17', 'Slower steps (1.7 s)', True), ('wn8', 'Fast servos (8 Hz)', False)]
    gifs = [Image.open(os.path.join(ROOT, 'analysis', 'results_physics', 'rGcS50_l375_%s' % k, 'physics_startstop.gif')) for k, _, _ in tests]
    T = 7.0; n = int(T * FPS); tw, th = 540, 330; x0s = [130, 690, 1250]; y0s = [205, 610]
    with Clip('12_robustness_montage') as c:
        for i in range(n):
            t = i / FPS
            fig = new_fig()
            title(fig, 'Stress-testing the controller in simulation', '3D rigid-body model of an earlier revision (rev G). Each test: about a minute of walking, shown 8 times faster.')
            for j, (key, lab, ok) in enumerate(tests):
                x, y = x0s[j % 3], y0s[j // 3]
                fig.text((x + 6) / W, 1 - (y + th + 36) / H, lab, ha='left', va='center', fontsize=22, color=INK, fontweight='bold')
                a = ease((t - 3.0 - 0.25 * j) / 0.4)
                fig.text((x + tw - 6) / W, 1 - (y + th + 36) / H, 'passed' if ok else 'fell', ha='right', va='center', fontsize=22,
                         color=C_OK if ok else C_BAD, fontweight='bold', alpha=a)
            if t > 5.0: fig.text(0.40, 0.035, '5 of 6 tests passed', ha='center', fontsize=40, fontweight='bold', color=INK, alpha=ease((t - 5.0) / 0.5))
            tag(fig, 'Simulation (does not match the hardware)')
            f = frame_of(fig); plt.close(fig)
            for j, (g, (key, lab, ok)) in enumerate(zip(gifs, tests)):
                k = min(g.n_frames - 1, int(i / n * 713))
                g.seek(k); im = np.asarray(g.convert('RGB')); im = cv2.cvtColor(cv2.resize(im, (tw, th), interpolation=cv2.INTER_CUBIC), cv2.COLOR_RGB2BGR)
                x, y = x0s[j % 3], y0s[j // 3]
                f[y:y + th, x:x + tw] = im
                cv2.rectangle(f, (x - 2, y - 2), (x + tw + 2, y + th + 2), (43, 38, 34), 3)
            c.add(f)


if __name__ == '__main__':
    todo = sys.argv[1:] or ['7', '9', '9b', '10', '11', '12']
    for k in todo: {'7': clip7, '9': clip9, '9b': clip9b, '10': clip10, '11': clip11, '12': clip12_full}[k]()

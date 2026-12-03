"""clips_concept.py - Expo clips 1, 2, 3, 6, 8: 2D drawings from the project's own geometry and analysis numbers.
  python analysis/expo_clips/clips_concept.py [1 2 3 6 8]
Sources: geometry and margins from analysis/PROJECT_PLAN.html (Rev B) and biped_rocker_analysis.m; clip 6 plays
analysis/results_rocker/viewer_data.json (the planned gait, 50 mm steps, 1.6 s per step); clip 8 uses the rocking period and
decay measured on the robot (tilt_release.py, 2026-11-26: 1.34 to 1.44 s, 0.94 per half cycle)."""
import sys, os, json, math
import numpy as np
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from common import *

SCENE = (0, 0, 1, 0.83)   # the drawing sits under the title band
COM_H = 141.0          # centre of mass above the floor [mm] (Rev B)
INNER = LEG_Y - FOOT_W / 2      # 30.95: inner edge of the sole from the midline


def rot_about(P, piv, ang):
    c, s = math.cos(ang), math.sin(ang)
    P = np.asarray(P, float) - piv
    return P @ np.array([[c, s], [-s, c]]) + piv


def front_robot(ax, lift=0.0, tab=False, tip=0.0, pivot=(INNER, 0.0), com_x=0.0, z0=5):
    """front view (the robot's left leg on the picture's right, standing; its right leg lifted by `lift` mm);
    the whole robot turned by `tip` rad about `pivot` (falling toward the lifted side). Returns the CoM point."""
    piv = np.array(pivot, float)

    def poly(P, fc, ec=INK, lw=2.4, z=z0):
        P = rot_about(P, piv, tip); ax.fill(P[:, 0], P[:, 1], facecolor=fc, edgecolor=ec, lw=lw, zorder=z, joinstyle='round')

    def rect(x0, x1, y0, y1): return [[x0, y0], [x1, y0], [x1, y1], [x0, y1]]
    poly(rect(-46, 46, 178, 290), C_BODY, z=z0 + 2)                                   # chassis
    poly(rect(-3, 3, 141, 178), '#5c6670', z=z0)                                      # battery bracket
    c = rot_about([[0, 130]], piv, tip)[0]
    ax.add_patch(plt.Circle(c, 11, facecolor='#5c6670', edgecolor=INK, lw=2.2, zorder=z0 + 1))   # 18650 cell, end on
    # standing (left) leg, picture right
    poly(rect(LEG_Y - 9, LEG_Y + 9, 8, 205), C_L, z=z0 + 3)
    poly(rect(INNER, INNER + FOOT_W, 0, 9), C_L, z=z0 + 4)
    if tab: poly(rect(-TAB_OVER, INNER, 0, 4.5), C_L, z=z0 + 4)
    # lifted (right) leg, picture left
    poly(rect(-LEG_Y - 9, -LEG_Y + 9, 8 + lift, 205), C_R, z=z0 + 3)
    poly(rect(-INNER - FOOT_W, -INNER, lift, 9 + lift), C_R, z=z0 + 4)
    if tab: poly(rect(-INNER, TAB_OVER, lift, 4.5 + lift), C_R, z=z0 + 4)
    return rot_about([[com_x, COM_H]], piv, tip)[0]


def com_marker(ax, p, z=30):
    ax.add_patch(plt.Circle(p, 8.5, facecolor='white', edgecolor=INK, lw=2.6, zorder=z))
    for a0 in (0, 180):
        ax.add_patch(matplotlib.patches.Wedge(p, 8.5, a0, a0 + 90, facecolor=INK, edgecolor='none', zorder=z + 1))


def dim(ax, x0, x1, y, text, colour, fs=30):
    ax.annotate('', xy=(x0, y), xytext=(x1, y), arrowprops=dict(arrowstyle='<|-|>', color=colour, lw=3, shrinkA=0, shrinkB=0), zorder=40)
    ax.text((x0 + x1) / 2, y - 6, text, ha='center', va='top', fontsize=fs, color=colour, fontweight='bold', zorder=40)


# ------------------------------------------------------------------------------------------------ clip 1
def clip1():
    T = 7.0; n = int(T * FPS)
    with Clip('01_problem_tipping') as c:
        for i in range(n):
            t = i / FPS
            fig = new_fig(); ax = full_ax(fig, (-430, 430), (-100, 301), SCENE)
            title(fig, 'The problem: lift one foot and it tips sideways', 'Front view. Hip and knee joints only: nothing can shift the weight sideways.')
            floor(ax, -430, 430, depth=100)
            lift = 34 * minjerk((t - 1.2) / 1.2)
            # tipping: from 3.4 s, about the standing foot's inner edge, toward the lifted side (drawn slower than real)
            tf = max(0.0, t - 3.4); phi0 = math.atan2(INNER, COM_H)
            tip = min(math.atan2(34.0, INNER + INNER + FOOT_W), 0.012 * (math.cosh(tf / 0.36) - 1))   # + = top toward the lifted side; it stops when the lifted foot is back on the floor
            p = front_robot(ax, lift=lift, tab=False, tip=tip)
            com_marker(ax, p)
            if t > 2.0:
                a = ease((t - 2.0) / 0.5)
                ax.plot([p[0], p[0]], [p[1] - 9, 0], '--', color=C_BAD, lw=3.5, alpha=a, zorder=29)
                ax.plot([INNER, INNER + FOOT_W], [-7, -7], '-', color=C_OK, lw=9, alpha=a, zorder=29, solid_capstyle='butt')
                ax.text(INNER + FOOT_W / 2 + 4, -26, 'the only foot\non the ground', ha='left', va='top', fontsize=22, color=C_OK, alpha=a, fontweight='bold')
                ax.annotate('centre of mass', xy=(p[0] - 8, p[1] + 6), xytext=(p[0] - 150, p[1] + 62), fontsize=24, color=INK, alpha=a, ha='center', va='center', zorder=45,
                            arrowprops=dict(arrowstyle='-', color=INK, lw=2, alpha=a), bbox=dict(boxstyle='round,pad=0.25', facecolor=BG, edgecolor='none', alpha=0.9 * a))
            if 2.5 < t and tip < 0.05:
                a = ease((t - 2.5) / 0.4)
                ax.annotate('', xy=(0, -14), xytext=(INNER, -14), arrowprops=dict(arrowstyle='<|-|>', color=C_BAD, lw=3, shrinkA=0, shrinkB=0, alpha=a), zorder=40)
                ax.text(INNER / 2 - 4, -22, '31 mm\noutside the foot', ha='right', va='top', fontsize=28, color=C_BAD, fontweight='bold', alpha=a, zorder=40)
            if tip > 0.2:
                fig.text(0.76, 0.52, 'It tips over:\nit cannot stand on one foot.', ha='center', fontsize=40, color=C_BAD, fontweight='bold', alpha=ease((tip - 0.2) / 0.15), linespacing=1.3)
            tag(fig, 'Simulation (illustration, slowed)')
            c.add_fig(fig); plt.close(fig)


# ------------------------------------------------------------------------------------------------ clip 2
def clip2():
    T = 9.0; n = int(T * FPS)
    with Clip('02_rocker_sole') as c:
        still = None
        for i in range(n):
            t = i / FPS
            fig = new_fig(); ax = full_ax(fig, (-560, 560), (-95, 428), SCENE)
            title(fig, 'The rocker sole: a slice of a wheel', 'Side view of one straight leg: thigh 100 mm + shin 100 mm. The sole is a 200 mm arc centred on the hip.')
            floor(ax, -560, 560, depth=100)
            ph = 13.0 * math.sin(2 * math.pi * max(0.0, t - 1.0) / 4.0) * ease(t / 1.0)       # roll angle [deg]
            hx = R * math.radians(ph); hip = (hx, R)
            # the full faint wheel, with spokes so the turning shows
            ax.add_patch(plt.Circle(hip, R, facecolor='none', edgecolor='#a9b1ba', lw=3, ls=(0, (6, 6)), zorder=3))
            for k in range(8):
                a = math.radians(-ph + 45 * k)
                ax.plot([hip[0], hip[0] + R * math.sin(a)], [hip[1], hip[1] - R * math.cos(a)], '-', color='#d7dbe0', lw=1.6, zorder=2)
            ax.plot([-560, 560], [R, R], '--', color=C_OK, lw=3, zorder=4)
            ax.text(-540, R + 14, 'hip stays level', ha='left', va='bottom', fontsize=30, color=C_OK, fontweight='bold')
            draw_leg_side(ax, hip, -ph, 0, colour=C_L, lw=17, z=6)
            ax.plot(hip[0], hip[1], 'o', ms=26, mfc=C_ACC, mec=INK, mew=2.6, zorder=9)
            # radius
            ax.annotate('', xy=(hx, 0), xytext=(hx, R), arrowprops=dict(arrowstyle='<|-|>', color=INK, lw=2.6, shrinkA=14, shrinkB=2), zorder=10)
            ax.text(hx + 16, R * 0.52, 'R = 200 mm', ha='left', va='center', fontsize=30, color=INK, fontweight='bold', zorder=10,
                    bbox=dict(boxstyle='round,pad=0.2', facecolor=BG, edgecolor='none', alpha=0.85))
            ax.plot(hx, 0, 'v', ms=18, mfc=C_ACC, mec=INK, mew=2, zorder=10)
            ax.text(hx, R + 36, 'hip', ha='center', va='bottom', fontsize=26, color=INK, fontweight='bold')
            tag(fig, 'Simulation (geometry)')
            f = frame_of(fig); c.add(f); plt.close(fig)
            if still is None and t >= 2.0: still = f; c.still(f)


# ------------------------------------------------------------------------------------------------ clip 3
def clip3():
    T = 7.5; n = int(T * FPS)
    with Clip('03_inward_tab_margin') as c:
        done = False
        for i in range(n):
            t = i / FPS
            fig = new_fig(); ax = full_ax(fig, (-430, 430), (-100, 301), SCENE)
            title(fig, 'The fix: a tab under each foot reaches across the midline', 'Front view of the final design standing on one leg.')
            floor(ax, -430, 430, depth=100)
            lift = 34 * minjerk((t - 1.2) / 1.2)
            cx = -5.0 * minjerk((t - 1.2) / 1.2)            # the lifted leg pulls the centre of mass 5 mm its way (margin 15 mm)
            sway = 0.012 * math.sin(2 * math.pi * (t - 2.4) / 1.4) * math.exp(-(max(0, t - 2.4)) / 1.6) if t > 2.4 else 0.0
            p = front_robot(ax, lift=lift, tab=True, tip=sway, pivot=(cx, 0.0), com_x=cx)
            com_marker(ax, p)
            ax.plot([0, 0], [-62, 300], ':', color=MUTED, lw=2, zorder=3); ax.text(0, -66, 'midline', fontsize=20, color=MUTED, va='top', ha='center')
            ax.annotate('centre of mass', xy=(p[0] - 8, p[1] + 6), xytext=(p[0] - 150, p[1] + 62), fontsize=24, color=INK, ha='center', va='center', zorder=45,
                        arrowprops=dict(arrowstyle='-', color=INK, lw=2), bbox=dict(boxstyle='round,pad=0.25', facecolor=BG, edgecolor='none', alpha=0.9))
            if t > 2.0:
                a = ease((t - 2.0) / 0.5)
                ax.plot([p[0], p[0]], [p[1] - 9, 0], '--', color=C_OK, lw=3.5, alpha=a, zorder=29)
                ax.plot([-TAB_OVER, INNER + FOOT_W], [-7, -7], '-', color=C_OK, lw=9, alpha=a, zorder=29, solid_capstyle='butt')
                ax.text(INNER + FOOT_W + 8, -8, 'support: sole + tab', ha='left', va='center', fontsize=22, color=C_OK, alpha=a, fontweight='bold')
            if t > 2.6:
                a = ease((t - 2.6) / 0.4)
                ax.annotate('tab reaches 20 mm\npast the midline', xy=(-TAB_OVER + 2, 5), xytext=(-250, 60), fontsize=26, color=C_L, fontweight='bold', ha='center', va='center', alpha=a,
                            arrowprops=dict(arrowstyle='-|>', color=C_L, lw=2.6, alpha=a), zorder=40)
            if t > 3.4:
                a = ease((t - 3.4) / 0.4)
                ax.annotate('', xy=(-TAB_OVER, -18), xytext=(p[0], -18), arrowprops=dict(arrowstyle='<|-|>', color=C_OK, lw=3, shrinkA=0, shrinkB=0, alpha=a), zorder=40)
                ax.text(-12, -26, '15 mm inside', ha='center', va='top', fontsize=28, color=C_OK, fontweight='bold', alpha=a, zorder=40)
            if t > 4.4:
                a = ease((t - 4.4) / 0.5); k = ease((t - 4.9) / 1.2); v = -31 + 46 * k
                fig.text(0.80, 0.56, 'one-foot margin', ha='center', fontsize=28, color=MUTED, alpha=a)
                fig.text(0.80, 0.46, '%+.0f mm' % v, ha='center', fontsize=84, color=C_BAD if v < 0 else C_OK, fontweight='bold', alpha=a)
                fig.text(0.80, 0.40, 'without tab: -31 mm     with tab: +15 mm', ha='center', fontsize=20, color=MUTED, alpha=a)
            tag(fig, 'Simulation (illustration)')
            f = frame_of(fig); c.add(f); plt.close(fig)
            if not done and t >= 6.6: done = True; c.still(f)


# ------------------------------------------------------------------------------------------------ clip 6
def clip6():
    d = json.load(open(os.path.join(ROOT, 'analysis', 'results_rocker', 'viewer_data.json')))
    col = {k: j for j, k in enumerate(d['cols'])}; D = np.array(d['data'], float); Tc = d['params']['Tc']; step = 1000 * d['params']['step']
    per = int(round(Tc * FPS)); loops = 2; n = per * loops
    trL, trR = [], []
    with Clip('06_planned_gait') as c:
        for i in range(n):
            k = i % per; lp = i // per; r = D[int(k * len(D) / per)]
            x0 = lp * 2 * step
            fig = new_fig(); ax = full_ax(fig, (-330, 520), (-70, 327), SCENE)
            title(fig, 'The planned walk: rolling over each foot', '50 mm steps, 1.6 s per step. The standing leg stays straight and rolls; the swinging knee folds to clear the floor.')
            floor(ax, -330, 520, depth=80)
            for xt in np.arange(-300, 521, 50): ax.plot([xt, xt], [0, -9], '-', color='#8f8b80', lw=2, zorder=2)
            hip = (1000 * r[col['hipx']] + x0, 1000 * r[col['hipz']])
            draw_torso_side(ax, hip, 0)
            kR, aR, sR, _ = draw_leg_side(ax, hip, r[col['qRh']], r[col['qRk']], colour=C_R, lw=13, z=5)
            kL, aL, sL, _ = draw_leg_side(ax, hip, r[col['qLh']], r[col['qLk']], colour=C_L, lw=13, z=7)
            trL.append(sL[len(sL) // 2]); trR.append(sR[len(sR) // 2])
            for tr, cc in ((trL, C_L), (trR, C_R)):
                P = np.array(tr); ax.plot(P[:, 0], P[:, 1], '-', color=cc, lw=2, alpha=0.35, zorder=3)
            ax.plot([-330, 520], [200, 200], ':', color=MUTED, lw=1.6, zorder=2)
            steps = int((i / per) * 2 + 0.5)
            fig.text(0.86, 0.80, 'step', ha='center', fontsize=26, color=MUTED); fig.text(0.86, 0.71, '%d' % min(4, steps), ha='center', fontsize=80, fontweight='bold', color=INK)
            ax.text(330, 18, 'forward', fontsize=22, color=MUTED, ha='left'); ax.annotate('', xy=(480, 26), xytext=(425, 26), arrowprops=dict(arrowstyle='-|>', color=MUTED, lw=2.4))
            tag(fig, 'Simulation (the plan, not hardware)')
            c.add_fig(fig); plt.close(fig)


# ------------------------------------------------------------------------------------------------ clip 8
def clip8():
    T = 5.6; n = int(T * FPS); Tp = 1.40; dec = 0.94       # measured on the robot: period [s], amplitude ratio per half cycle
    with Clip('08_passive_self_righting') as c:
        for i in range(n):
            t = i / FPS
            fig = new_fig(); ax = full_ax(fig, (-420, 420), (-55, 337), SCENE)
            title(fig, 'Self-righting with the motors doing nothing', 'Side view, rest pose. Tilted to 13 degrees and let go: the curved soles rock it back upright.')
            floor(ax, -420, 420, depth=60)
            if t < 1.0: th = 13.0
            else:
                tt = t - 1.0; th = 13.0 * dec ** (2 * tt / Tp) * math.cos(2 * math.pi * tt / Tp)
            # both legs straight, hips split +-7.5 deg: the body is one rigid rocker; it rolls R x angle
            hx = R * math.radians(th); q = (7.5, -7.5); low = []
            for qq in q:
                _, _, so, _ = leg_side((hx, 0.0), qq, 0, th); low.append(-so[:, 1].min())
            hip = (hx, max(low))
            ax.plot([0, 0], [0, 330], ':', color=MUTED, lw=2, zorder=2)
            draw_torso_side(ax, hip, th)
            draw_leg_side(ax, hip, q[1], 0, th, colour=C_R, lw=13, z=5)
            draw_leg_side(ax, hip, q[0], 0, th, colour=C_L, lw=13, z=7)
            # tilt arc
            a = math.radians(th); top = (hip[0] + 150 * math.sin(a), hip[1] + 150 * math.cos(a))
            ax.plot([hip[0], top[0]], [hip[1], top[1]], '-', color=C_ACC, lw=4, zorder=12)
            ax.plot([hip[0], hip[0]], [hip[1], hip[1] + 150], '--', color=MUTED, lw=2.4, zorder=11)
            fig.text(0.80, 0.62, 'tilt', ha='center', fontsize=26, color=MUTED)
            fig.text(0.80, 0.52, '%+.0f°' % th, ha='center', fontsize=84, fontweight='bold', color=INK)
            if t < 1.6: fig.text(0.80, 0.42, '13° tilt, no control', ha='center', fontsize=30, color=C_BAD, fontweight='bold')
            else: fig.text(0.80, 0.42, 'no control: it rocks back', ha='center', fontsize=30, color=C_OK, fontweight='bold')
            tag(fig, 'Simulation (timing measured on the robot)')
            c.add_fig(fig); plt.close(fig)


if __name__ == '__main__':
    todo = sys.argv[1:] or ['1', '2', '3', '6', '8']
    for k in todo: {'1': clip1, '2': clip2, '3': clip3, '6': clip6, '8': clip8}[k]()

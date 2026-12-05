"""make_figures.py - figures for docs/site_slides (index.html), 2026-12-03.

    python docs/site_slides/tools/make_figures.py

Writes into docs/site_slides/assets/:
  robot_revK.png          rev K assembly, off-screen VTK render of analysis/cad/renders_revK/stl, coloured by function
                          (same code and colours as Expo clip 04, analysis/expo_clips/clips_cad.py)
  gait_Bd48_keyframes.png the planned 48 mm step (gait Bd48, the gait installed on the robot as table set 18), drawn
                          from analysis/results_bal_Bd48/viewer_data.json with the Expo clips' 2D drawing (common.py)
  gait_Bd48_plan.png      copy of analysis/results_bal_Bd48/gait.png (MATLAB, make_balanced_gait.m)
  control_loop.png        copy of docs/expo_video/07_control_loop.png (Expo clip 07 still)
  app_robot_view.png      copy of pc_controller/tabs_view.png (MATLAB app, Robot view tab)
Reads the repo only; writes only into docs/site_slides/assets.
"""
import os, sys, json, math, shutil
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
SITE = os.path.dirname(HERE)
ROOT = os.path.dirname(os.path.dirname(SITE))
ASSETS = os.path.join(SITE, 'assets')
sys.path.insert(0, os.path.join(ROOT, 'analysis', 'expo_clips'))

import common as cm                     # noqa: E402  (look, geometry, 2D leg drawing)
import matplotlib.pyplot as plt         # noqa: E402

PAGE_BG = '#FBF8F3'                     # index.html --bg


def robot_revK():
    import clips_cad as cc
    from PIL import ImageDraw
    cc.W, cc.H = 1500, 1100              # Scene and grab read these module globals
    cc.BG = PAGE_BG
    parts = cc.load_assembly()
    sc = cc.Scene()
    sc.ren.SetBackground(*cc.rgbf(PAGE_BG))
    for p in parts:
        sc.ren.AddActor(p['actor'])
    sc.view(35, 14, 860, cc.CENTRE + np.array([0, 4, 0]))
    sc.cam.SetWindowCenter(-0.42, 0.06)
    img = sc.grab()
    d = ImageDraw.Draw(img)
    keys = ['chassis', 'thigh', 'shin', 'servo', 'board', 'batt', 'bracket', 'support', 'hw']
    labels = {'chassis': 'Chassis 101-J', 'thigh': 'Thighs 104-J', 'shin': 'Shin and foot 105-J (one piece)',
              'servo': '4 micro servos, direct drive', 'board': 'Nano 33 IoT + Nano Motor Carrier',
              'batt': '18650 cell, 70 mm below the hips', 'bracket': 'Battery bracket 102-F, holder 103-C',
              'support': 'Hip and knee supports', 'hw': 'Screws, nuts, servo horns'}
    f = cc.font(32, False); x, y = 50, 200
    d.text((x, 110), 'Rev K assembly', font=cc.font(44), fill=cc.rgb(cm.INK))
    for k in keys:
        d.rounded_rectangle((x, y, x + 40, y + 40), radius=7, fill=cc.rgb(cc.COL[k]), outline=cc.rgb(cm.INK), width=2)
        d.text((x + 58, y + 2), labels[k], font=f, fill=cc.rgb(cm.INK)); y += 62
    tag = 'CAD model (SolidWorks)'; ft = cc.font(30); tw = d.textlength(tag, font=ft)
    x1, y1 = cc.W - 28, cc.H - 28
    d.rounded_rectangle((x1 - tw - 30, y1 - 52, x1, y1), radius=9, fill=cc.rgb(cm.MUTED))
    d.text((x1 - tw - 15, y1 - 45), tag, font=ft, fill=(255, 255, 255))
    out = os.path.join(ASSETS, 'robot_revK.png'); img.save(out, optimize=True); print('wrote', out)


def gait_keyframes():
    vd = json.load(open(os.path.join(ROOT, 'analysis', 'results_bal_Bd48', 'viewer_data.json')))
    col = {k: j for j, k in enumerate(vd['cols'])}
    D = np.array(vd['data'], float)
    p = vd['params']
    assert abs(p['step'] - 0.048) < 1e-9 and abs(p['L1'] - 0.1) < 1e-9 and abs(p['R'] - 0.2) < 1e-9
    Ts = p['Tc'] / 2                                         # 3.48 s per step
    # phase ends from analysis/results_bal_Bd48/gait_summary.txt: rock 0.71, lift 0.78, carry 0.54, down 0.48, load 0.97
    keys = [(0.00, 'Stand on\ntwo feet'), (0.71, 'Rock onto\nthe left foot'), (1.10, 'Lift: the\nknee folds'),
            (1.49, 'Knee folded\n82°'), (2.03, 'Carry the\nfoot forward'), (2.51, 'Set it\ndown'),
            (3.00, 'Load the\nfront foot'), (Ts - 1e-6, 'Standing,\nmirrored')]
    hip0 = np.array([0.0, 0.0])
    hips = []

    def row(t):
        return D[int(np.argmin(np.abs(D[:, col['t']] - t)))]

    # world placement: the left foot (stance in this step) rolls without slipping; at t = 0 both feet are down
    def place(r):
        qLh, qLk, qRh, qRk, pit = (r[col[k]] for k in ('qLh', 'qLk', 'qRh', 'qRk', 'pitch_deg'))
        kL, aL, sL, cL = cm.leg_side(hip0, qLh, qLk, pit)
        kR, aR, sR, cR = cm.leg_side(hip0, qRh, qRk, pit)
        floor_y = min(sL[:, 1].min(), sR[:, 1].min())
        return floor_y, cL, math.radians(qLh + qLk) - math.radians(pit)
    fy0, c0, b0 = place(row(0.0))
    contact0 = c0[0]                                          # left contact x (hip frame) at t = 0
    fig = plt.figure(figsize=(18, 5.4), dpi=110, facecolor=PAGE_BG)
    n = len(keys); w = 1.0 / n
    for i, (t, lab) in enumerate(keys):
        r = row(t)
        fy, c, b = place(r)
        # rolling: as the foot turns back (b falls) its contact moves forward along the floor by R * (b0 - b)
        cx_world = contact0 - 200.0 * (b - b0)
        hipx = cx_world - c[0]
        hip = (hipx, -fy)
        ax = cm.full_ax(fig, (-110, 150), (-28, 345), rect=(i * w, 0.02, w, 0.80))
        ax.set_facecolor(PAGE_BG)
        cm.floor(ax, -110, 150, 0.0, depth=22)
        ax.plot([contact0, contact0], [-3, -18], '-', color=cm.INK, lw=1.6, zorder=3)   # left foot's contact at t = 0
        ax.plot([hip[0], hip[0]], [-3, -18], '-', color=cm.C_L, lw=1.6, zorder=3)      # under the hip now
        hips.append(hip[0])
        cm.draw_leg_side(ax, (hip[0], hip[1]), r[col['qRh']], r[col['qRk']], r[col['pitch_deg']], colour=cm.C_R, lw=6, z=4, alpha=0.75)
        cm.draw_torso_side(ax, (hip[0], hip[1]), r[col['pitch_deg']], z=5)
        cm.draw_leg_side(ax, (hip[0], hip[1]), r[col['qLh']], r[col['qLk']], r[col['pitch_deg']], colour=cm.C_L, lw=7, z=7)
        fig.text((i + 0.5) * w, 0.90, '%d  %s' % (i + 1, lab), ha='center', va='center', fontsize=12.5, color=cm.INK, fontweight='bold')
        fig.text((i + 0.5) * w, 0.80, 't = %.2f s' % max(t, 0), ha='center', va='center', fontsize=11, color=cm.MUTED)
    print('hip travel over the step: %.1f mm' % (hips[-1] - hips[0]))
    fig.text(0.006, 0.035, 'Orange: left leg (standing). Blue: right leg (stepping). Black tick: first contact of the left foot; '
             'orange tick: under the hip (it moves %.0f mm).' % (hips[-1] - hips[0]), fontsize=11, color=cm.MUTED, ha='left')
    fig.text(0.994, 0.035, 'Planned motion (MATLAB), not hardware footage', fontsize=11, color='white', fontweight='bold', ha='right',
             bbox=dict(boxstyle='round,pad=0.35', facecolor=cm.MUTED, edgecolor='none'))
    out = os.path.join(ASSETS, 'gait_Bd48_keyframes.png')
    fig.savefig(out, facecolor=PAGE_BG, dpi=110); plt.close(fig); print('wrote', out)


def copies():
    for src, dst in [(('analysis', 'results_bal_Bd48', 'gait.png'), 'gait_Bd48_plan.png'),
                     (('docs', 'expo_video', '07_control_loop.png'), 'control_loop.png'),
                     (('pc_controller', 'tabs_view.png'), 'app_robot_view.png')]:
        s = os.path.join(ROOT, *src); d = os.path.join(ASSETS, dst)
        shutil.copyfile(s, d); print('copied', s, '->', d)


if __name__ == '__main__':
    os.makedirs(ASSETS, exist_ok=True)
    what = sys.argv[1:] or ['cad', 'gait', 'copy']
    if 'gait' in what: gait_keyframes()
    if 'copy' in what: copies()
    if 'cad' in what: robot_revK()

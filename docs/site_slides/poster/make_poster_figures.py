"""make_poster_figures.py - figures for the Expo poster (2026-12-03), sized to the draft poster's picture frames.

    python docs/site_slides/poster/make_poster_figures.py

Writes into docs/site_slides/poster/fig/:
  revK_iso.jpg       portrait (frame 8.39 x 13.81 in), rev K assembly, VTK render of analysis/cad/renders_revK/stl
  revK_views.png     strip (frame 12.45 x 4.22 in): the rev K assembly from the front, the side and at 3/4
  gait_Bd48_2x4.png  (frame 12.49 x 8.33 in) the planned 48 mm step, gait Bd48, 8 poses in 2 rows
Uses the Expo clip code (analysis/expo_clips/common.py, clips_cad.py) for the look and the colours by function.
"""
import os, sys, json, math
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(os.path.dirname(HERE)))
OUT = os.path.join(HERE, 'fig')
sys.path.insert(0, os.path.join(ROOT, 'analysis', 'expo_clips'))
import common as cm                     # noqa: E402
import matplotlib.pyplot as plt         # noqa: E402

WHITE = '#FFFFFF'


def scene(w, h):
    import clips_cad as cc
    cc.W, cc.H = w, h
    sc = cc.Scene()
    sc.ren.SetBackground(1, 1, 1)
    for p in cc.load_assembly():
        sc.ren.AddActor(p['actor'])
    return cc, sc


def tag(img, cc, text):
    from PIL import ImageDraw
    d = ImageDraw.Draw(img); f = cc.font(int(img.size[1] * (0.028 if img.size[1] > img.size[0] else 0.04))); tw = d.textlength(text, font=f)
    pad = int(img.size[1] * 0.012); x1, y1 = img.size[0] - pad * 2, img.size[1] - pad * 2
    hgt = int(img.size[1] * (0.045 if img.size[1] > img.size[0] else 0.06))
    d.rounded_rectangle((x1 - tw - 2 * pad, y1 - hgt, x1, y1), radius=pad, fill=cc.rgb(cm.MUTED))
    d.text((x1 - tw - pad, y1 - hgt + pad * 0.45), text, font=f, fill=(255, 255, 255))


def revK_iso():
    w, h = 1214, 2000                       # 8.39 : 13.81
    cc, sc = scene(w, h)
    sc.cam.SetViewAngle(18)
    sc.view(35, 16, 1000, cc.CENTRE + np.array([0, -8, 0]))
    img = sc.grab()
    tag(img, cc, 'CAD render, rev K')
    img.save(os.path.join(OUT, 'revK_iso.jpg'), quality=92); print('wrote revK_iso.jpg')


def revK_views():
    from PIL import Image
    cc = None; tiles = []
    for az, el in ((0, 4), (90, 4), (35, 16)):      # front (from +Z, walking direction), side, 3/4
        cc, sc = scene(900, 1000)
        sc.cam.SetViewAngle(20)
        sc.view(az, el, 930, cc.CENTRE + np.array([0, -6, 0]))
        tiles.append(sc.grab())
    W = 2950; H = 1000                       # 12.45 : 4.22
    strip = Image.new('RGB', (W, H), (255, 255, 255))
    gap = (W - 3 * 900) // 4
    for i, t in enumerate(tiles):
        strip.paste(t, (gap + i * (900 + gap), 40))
    from PIL import ImageDraw
    d = ImageDraw.Draw(strip); f = cc.font(78)
    for i, lab in enumerate(('Front', 'Side', 'Three-quarter')):
        x = gap + i * (900 + gap) + 450; tw = d.textlength(lab, font=f)
        d.text((x - tw / 2, 18), lab, font=f, fill=cc.rgb(cm.INK))
    tag(strip, cc, 'CAD render, rev K')
    strip.save(os.path.join(OUT, 'revK_views.png'), optimize=True); print('wrote revK_views.png')


def gait_2x4():
    vd = json.load(open(os.path.join(ROOT, 'analysis', 'results_bal_Bd48', 'viewer_data.json')))
    col = {k: j for j, k in enumerate(vd['cols'])}; D = np.array(vd['data'], float); p = vd['params']
    assert abs(p['step'] - 0.048) < 1e-9 and abs(p['L1'] - 0.1) < 1e-9 and abs(p['R'] - 0.2) < 1e-9
    Ts = p['Tc'] / 2
    keys = [(0.00, 'Stand'), (0.71, 'Rock onto left foot'), (1.10, 'Lift'),
            (1.49, 'Knee folded 82°'), (2.03, 'Carry forward'), (2.51, 'Set down'),
            (3.00, 'Load front foot'), (Ts - 1e-6, 'Stand, mirrored')]
    hip0 = np.array([0.0, 0.0])

    def row(t): return D[int(np.argmin(np.abs(D[:, col['t']] - t)))]

    def place(r):
        qLh, qLk, qRh, qRk, pit = (r[col[k]] for k in ('qLh', 'qLk', 'qRh', 'qRk', 'pitch_deg'))
        kL, aL, sL, cL = cm.leg_side(hip0, qLh, qLk, pit); kR, aR, sR, cR = cm.leg_side(hip0, qRh, qRk, pit)
        return min(sL[:, 1].min(), sR[:, 1].min()), cL, math.radians(qLh + qLk) - math.radians(pit)
    fy0, c0, b0 = place(row(0.0)); contact0 = c0[0]
    fig = plt.figure(figsize=(12.49, 8.33), dpi=160, facecolor=WHITE)
    fig.text(0.02, 0.965, 'One planned step: gait Bd48, 48 mm in 3.48 s', fontsize=30, fontweight='bold', color=cm.INK, va='top')
    hips = []
    for i, (t, lab) in enumerate(keys):
        r = row(t); fy, c, b = place(r)
        hipx = contact0 - 200.0 * (b - b0) - c[0]; hip = (hipx, -fy); hips.append(hipx)
        rr, cc_ = divmod(i, 4)
        ax = cm.full_ax(fig, (-110, 150), (-24, 330), rect=(cc_ * 0.25, 0.47 - rr * 0.42, 0.25, 0.30))
        ax.set_facecolor(WHITE)
        cm.floor(ax, -110, 150, 0.0, depth=20)
        ax.plot([contact0, contact0], [-3, -16], '-', color=cm.INK, lw=1.6, zorder=3)
        ax.plot([hip[0], hip[0]], [-3, -16], '-', color=cm.C_L, lw=1.6, zorder=3)
        cm.draw_leg_side(ax, hip, r[col['qRh']], r[col['qRk']], r[col['pitch_deg']], colour=cm.C_R, lw=6, z=4, alpha=0.75)
        cm.draw_torso_side(ax, hip, r[col['pitch_deg']], z=5)
        cm.draw_leg_side(ax, hip, r[col['qLh']], r[col['qLk']], r[col['pitch_deg']], colour=cm.C_L, lw=7, z=7)
        fig.text((cc_ + 0.5) * 0.25, 0.835 - rr * 0.42, '%d  %s' % (i + 1, lab), ha='center', fontsize=18, fontweight='bold', color=cm.INK)
        fig.text((cc_ + 0.5) * 0.25, 0.795 - rr * 0.42, 't = %.2f s' % max(t, 0), ha='center', fontsize=17, color=cm.MUTED)
    print('hip travel %.1f mm' % (hips[-1] - hips[0]))
    fig.text(0.02, 0.025, 'Orange: standing leg. Blue: stepping leg. Hip moves %.0f mm.' % (hips[-1] - hips[0]),
             fontsize=17, color=cm.MUTED)
    fig.text(0.98, 0.025, 'Plan (MATLAB), not hardware', fontsize=17, color='white', fontweight='bold', ha='right',
             bbox=dict(boxstyle='round,pad=0.35', facecolor=cm.MUTED, edgecolor='none'))
    fig.savefig(os.path.join(OUT, 'gait_Bd48_2x4.png'), facecolor=WHITE, dpi=160); plt.close(fig); print('wrote gait_Bd48_2x4.png')


if __name__ == '__main__':
    os.makedirs(OUT, exist_ok=True)
    what = sys.argv[1:] or ['gait', 'iso', 'views']
    if 'gait' in what: gait_2x4()
    if 'iso' in what: revK_iso()
    if 'views' in what: revK_views()

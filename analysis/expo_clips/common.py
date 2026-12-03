"""common.py - shared look and video writer for the Capstone Expo clips (2026-12-02).
Every clip: 1920 x 1080, 30 fps, H.264 MP4, no audio, the same light background, the same colours (left leg orange, right leg
blue, as the MATLAB app's Robot view), and a "Simulation" tag wherever the picture is not hardware.
Output: docs/expo_video/ (clips NN_name.mp4, stills NN_name.png)."""
import os, math
import numpy as np
import cv2
import matplotlib
matplotlib.use('Agg')
import matplotlib.pyplot as plt
from matplotlib.patches import FancyBboxPatch

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT = os.path.join(ROOT, 'docs', 'expo_video')
W, H, FPS = 1920, 1080, 30
BG = '#f3f2ee'          # plain light background
INK = '#22262b'         # text and outlines
MUTED = '#6f7780'
FLOOR = '#c9c6bd'
C_L = '#d95319'         # left leg (orange)
C_R = '#0072bd'         # right leg (blue)
C_BODY = '#9aa3ad'      # chassis / torso
C_OK = '#2e8b57'
C_BAD = '#c0392b'
C_ACC = '#f2b01e'       # highlight
FONT = 'DejaVu Sans'
plt.rcParams.update({'font.family': FONT, 'font.size': 22, 'axes.edgecolor': INK, 'axes.labelcolor': INK,
                     'xtick.color': INK, 'ytick.color': INK, 'text.color': INK, 'axes.linewidth': 1.6})

# robot geometry [mm] (analysis/foot_contact_fk.py, PROJECT_PLAN Rev B)
LTH, LSH, R = 100.0, 100.0, 200.0
SOLE = (-46.8, 46.8)
LEG_Y = 43.45            # foot centre line from the midline
FOOT_W = 25.0
TAB_OVER = 20.0          # the tab reaches this far past the midline
TAB_S = (-22.9, 18.7)


def new_fig():
    fig = plt.figure(figsize=(W / 100, H / 100), dpi=100, facecolor=BG)
    return fig


def full_ax(fig, xlim, ylim, rect=(0, 0, 1, 1)):
    """an axes without frame, equal scale, data units = mm"""
    ax = fig.add_axes(rect); ax.set_facecolor(BG); ax.axis('off')
    ax.set_xlim(*xlim); ax.set_ylim(*ylim); ax.set_aspect('equal', adjustable='box')
    return ax


def tag(fig, text='Simulation', colour=MUTED):
    """small corner tag: Simulation / Hardware data / CAD"""
    fig.text(0.985, 0.03, text, ha='right', va='bottom', fontsize=20, color='white', fontweight='bold',
             bbox=dict(boxstyle='round,pad=0.35', facecolor=colour, edgecolor='none'))


def title(fig, text, sub=None):
    fig.text(0.04, 0.93, text, ha='left', va='center', fontsize=40, fontweight='bold', color=INK)
    if sub:
        fig.text(0.04, 0.875, sub, ha='left', va='center', fontsize=24, color=MUTED)


def frame_of(fig):
    fig.canvas.draw()
    a = np.asarray(fig.canvas.buffer_rgba())[:, :, :3]
    if a.shape[0] != H or a.shape[1] != W:
        a = cv2.resize(a, (W, H), interpolation=cv2.INTER_AREA)
    return cv2.cvtColor(a, cv2.COLOR_RGB2BGR)


class Clip:
    """with Clip('02_rocker_sole') as c: c.add(frame_bgr) ...; c.still(frame) writes the PNG"""
    def __init__(self, name):
        os.makedirs(OUT, exist_ok=True)
        self.name = name; self.path = os.path.join(OUT, name + '.mp4'); self.n = 0
        self.w = cv2.VideoWriter(self.path, cv2.CAP_MSMF, cv2.VideoWriter_fourcc(*'avc1'), FPS, (W, H))
        if not self.w.isOpened():
            raise RuntimeError('H.264 writer did not open: ' + self.path)

    def add(self, frame, repeat=1):
        for _ in range(repeat):
            self.w.write(frame); self.n += 1

    def add_fig(self, fig, repeat=1):
        self.add(frame_of(fig), repeat)

    def still(self, frame):
        cv2.imwrite(os.path.join(OUT, self.name + '.png'), frame)

    def __enter__(self): return self

    def __exit__(self, *a):
        self.w.release()
        print('%s: %d frames, %.2f s' % (self.name + '.mp4', self.n, self.n / FPS))


def ease(x):
    """smooth 0..1"""
    x = min(1.0, max(0.0, x)); return x * x * (3 - 2 * x)


def minjerk(x):
    x = min(1.0, max(0.0, x)); return 10 * x**3 - 15 * x**4 + 6 * x**5


# ---------------------------------------------------------------- 2D robot, side view
def leg_side(hip, qh, qk, pitch=0.0):
    """side view points of one leg [mm]; hip = (x, y); angles in deg; x forward, y up.
    returns knee, ankle (sole's lowest point of a straight shin), sole polyline, lowest y of the sole"""
    th = math.radians(pitch); a = math.radians(qh) - th; b = math.radians(qh + qk) - th
    kn = np.array(hip) + LTH * np.array([math.sin(a), -math.cos(a)])
    c = kn + (LSH - R) * np.array([math.sin(b), -math.cos(b)])
    g = np.linspace(SOLE[0], SOLE[1], 60) / R
    sole = c + R * np.column_stack([np.sin(b + g), -np.cos(b + g)])
    ank = kn + LSH * np.array([math.sin(b), -math.cos(b)])
    return kn, ank, sole, c


def draw_leg_side(ax, hip, qh, qk, pitch=0.0, colour=C_L, lw=13, z=5, alpha=1.0):
    kn, ank, sole, c = leg_side(hip, qh, qk, pitch)
    ax.plot([hip[0], kn[0], ank[0]], [hip[1], kn[1], ank[1]], '-', color=colour, lw=lw, solid_capstyle='round', solid_joinstyle='round', zorder=z, alpha=alpha)
    ax.plot(sole[:, 0], sole[:, 1], '-', color=colour, lw=lw + 3, solid_capstyle='round', zorder=z, alpha=alpha)
    for p in (hip, kn):
        ax.plot(p[0], p[1], 'o', ms=lw * 1.15, mfc='white', mec=INK, mew=2.2, zorder=z + 1, alpha=alpha)
    return kn, ank, sole, c


def draw_torso_side(ax, hipc, pitch=0.0, z=4, alpha=1.0):
    th = math.radians(pitch)
    box = np.array([[-38, -22], [38, -22], [38, 88], [-38, 88]])
    Rm = np.array([[math.cos(th), math.sin(th)], [-math.sin(th), math.cos(th)]])
    P = box @ Rm + np.array(hipc)
    ax.fill(P[:, 0], P[:, 1], facecolor=C_BODY, edgecolor=INK, lw=2.4, zorder=z, alpha=alpha, joinstyle='round')
    # battery hung 70 mm below the hips
    bb = np.array([[-34, -80], [34, -80], [34, -60], [-34, -60]]) @ Rm + np.array(hipc)
    ax.fill(bb[:, 0], bb[:, 1], facecolor='#5c6670', edgecolor=INK, lw=2, zorder=z - 1, alpha=alpha)
    st = np.array([[0, -22], [0, -60]]) @ Rm + np.array(hipc)
    ax.plot(st[:, 0], st[:, 1], '-', color='#5c6670', lw=6, zorder=z - 2, alpha=alpha)


def floor(ax, x0, x1, y=0.0, depth=26):
    ax.fill([x0, x1, x1, x0], [y, y, y - depth, y - depth], facecolor=FLOOR, edgecolor='none', zorder=1)
    ax.plot([x0, x1], [y, y], '-', color='#8f8b80', lw=3, zorder=2)


def label(ax, xy, text, xytext, colour=INK, fs=26, ha='center', arrow=True, z=20, bold=True):
    kw = dict(fontsize=fs, color=colour, ha=ha, va='center', zorder=z, fontweight='bold' if bold else 'normal')
    if arrow:
        ax.annotate(text, xy=xy, xytext=xytext, arrowprops=dict(arrowstyle='-|>', color=colour, lw=2.6, shrinkA=6, shrinkB=4), **kw)
    else:
        ax.text(xytext[0], xytext[1], text, **kw)

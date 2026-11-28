"""make_sim_video.py - turn the frames of "ABC Biped/Render Sim Playback" (RenderSimPlayback.cs) into a GIF and an MP4.

  python Tools/make_sim_video.py --motion <result folder>/motion.csv --frames <dir> [--frames2 <dir>]
         [--out Recordings/sim_playback] [--title "..."] [--push-t 5.0] [--compare "label=<other>/motion.csv" ...]

One or two views side by side (the second from --frames2), a text panel (time, phase, pitch, corrections) and, under
them, the torso pitch and the balance corrections against time with a cursor. --compare draws the pitch of other runs
in the same plot (for example the balance switched off).
GIF: Pillow. MP4: MATLAB VideoWriter, if `matlab` is on PATH (there is no ffmpeg on the team PC).
"""
import argparse, csv, json, os, shutil, subprocess
from PIL import Image, ImageDraw, ImageFont

PROJ = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ap = argparse.ArgumentParser()
ap.add_argument('--motion', required=True)
ap.add_argument('--frames', required=True)
ap.add_argument('--frames2', default='')
ap.add_argument('--out', default=os.path.join(PROJ, 'Recordings', 'sim_playback'))
ap.add_argument('--title', default='ABC biped - physics simulation')
ap.add_argument('--sub', default='')
ap.add_argument('--push-t', type=float, default=-1)
ap.add_argument('--compare', action='append', default=[])
ap.add_argument('--phases', default='0.5,1.5,2.0', help='end of rest pose, end of glide, end of balance fade-in [s]')
ap.add_argument('--gif-only', action='store_true')
a = ap.parse_args()


def load(path):
    r = list(csv.DictReader(open(path)))
    return {k: [float(x[k]) for x in r] for k in r[0]}


def at(m, key, t):
    ts = m['t_s']
    if t <= ts[0]: return m[key][0]
    if t >= ts[-1]: return m[key][-1]
    lo, hi = 0, len(ts) - 1
    while hi - lo > 1:
        mid = (lo + hi) // 2
        if ts[mid] <= t: lo = mid
        else: hi = mid
    f = (t - ts[lo]) / max(1e-9, ts[hi] - ts[lo])
    return m[key][lo] + f * (m[key][hi] - m[key][lo])


def font(size, bold=False):
    for n in (('consolab.ttf' if bold else 'consola.ttf'), 'arial.ttf'):
        p = os.path.join(os.environ.get('WINDIR', 'C:/Windows'), 'Fonts', n)
        if os.path.exists(p): return ImageFont.truetype(p, size)
    return ImageFont.load_default()


mo = load(a.motion)
cmp_runs = [(c.split('=', 1)[0], load(c.split('=', 1)[1])) for c in a.compare]
log = json.load(open(os.path.join(a.frames, 'frames.json')))
fps = log['fps']
files = sorted(f for f in os.listdir(a.frames) if f.startswith('f') and f.endswith('.png'))
files2 = sorted(f for f in os.listdir(a.frames2) if f.startswith('f') and f.endswith('.png')) if a.frames2 else []
t_rest, t_glide, t_fade = [float(x) for x in a.phases.split(',')]
t_end = mo['t_s'][-1]
has_du = 'duLh' in mo
annot = os.path.join(a.frames, 'annot'); shutil.rmtree(annot, ignore_errors=True); os.makedirs(annot)

first = Image.open(os.path.join(a.frames, files[0]))
vw, vh = first.size
W = vw * (2 if files2 else 1)
PH = 210                                   # plot strip height
TB = 96                                    # text band above the views
H = TB + vh + PH
H += H % 2
# plot geometry
px0, px1, py0, py1 = 70, W - 30, TB + vh + 30, H - 34
allp = mo['pitch_deg'] + [v for _, c in cmp_runs for v in c['pitch_deg']]
pmin, pmax = min(allp), max(allp)
pad = 0.08 * max(1.0, pmax - pmin); pmin -= pad; pmax += pad
X = lambda t: px0 + (px1 - px0) * t / t_end
Y = lambda p: py1 - (py1 - py0) * (p - pmin) / (pmax - pmin)
dmax = max(1.0, max(abs(v) for k in ('duLh', 'duLk', 'duRh', 'duRk') for v in mo[k])) if has_du else 1.0
YD = lambda d: (py0 + py1) / 2 - (py1 - py0) / 2 * d / dmax * 0.9
CMP_COL = [(150, 150, 150), (200, 170, 90), (120, 170, 200)]

# the static part of the plot, drawn once
plot = Image.new('RGB', (W, H - TB - vh), (250, 250, 250))
d = ImageDraw.Draw(plot)
oy = TB + vh
d.rectangle([px0, py0 - oy, px1, py1 - oy], outline=(120, 120, 120))
for tt in range(0, int(t_end) + 1):
    d.line([X(tt), py1 - oy, X(tt), py1 - oy + 4], fill=(90, 90, 90))
    d.text((X(tt) - 4, py1 - oy + 6), str(tt), font=font(13), fill=(60, 60, 60))
d.text(((px0 + px1) / 2 - 20, py1 - oy + 18), 'time [s]', font=font(13), fill=(60, 60, 60))
step = 2 if pmax - pmin < 14 else 5
g = int(pmin // step) * step
while g <= pmax:
    if g >= pmin:
        d.line([px0, Y(g) - oy, px1, Y(g) - oy], fill=(225, 225, 225))
        d.text((px0 - 44, Y(g) - oy - 7), '%+d' % g, font=font(13), fill=(40, 70, 160))
    g += step
d.text((8, py0 - oy - 24), 'torso pitch [deg]', font=font(13, True), fill=(40, 70, 160))
for tt, lab in ((t_rest, 'glide'), (t_glide, 'fade-in'), (t_fade, 'balance on')):
    d.line([X(tt), py0 - oy, X(tt), py1 - oy], fill=(200, 200, 200))
    d.text((X(tt) + 3, py0 - oy + 2), lab, font=font(12), fill=(120, 120, 120))
if a.push_t >= 0:
    d.rectangle([X(a.push_t), py0 - oy, X(a.push_t + 0.1), py1 - oy], fill=(250, 205, 205))
    d.text((X(a.push_t) + 5, py1 - oy - 16), 'push', font=font(12, True), fill=(190, 40, 40))
for k, (lab, c) in enumerate(cmp_runs):
    col = CMP_COL[k % len(CMP_COL)]
    d.line([(X(t), Y(p) - oy) for t, p in zip(c['t_s'], c['pitch_deg']) if t <= t_end], fill=col, width=2)
if has_du:
    for key, col in (('duLh', (230, 140, 30)), ('duLk', (40, 150, 70))):
        d.line([(X(t), YD(v) - oy) for t, v in zip(mo['t_s'], mo[key])], fill=col, width=1)
d.line([(X(t), Y(p) - oy) for t, p in zip(mo['t_s'], mo['pitch_deg'])], fill=(40, 70, 160), width=3)
# legend
lx = px0 + 110
d.line([lx, py0 - oy - 16, lx + 26, py0 - oy - 16], fill=(40, 70, 160), width=3); d.text((lx + 32, py0 - oy - 24), 'this controller', font=font(13), fill=(40, 40, 40)); lx += 170
for k, (lab, c) in enumerate(cmp_runs):
    d.line([lx, py0 - oy - 16, lx + 26, py0 - oy - 16], fill=CMP_COL[k % len(CMP_COL)], width=2); d.text((lx + 32, py0 - oy - 24), lab, font=font(13), fill=(40, 40, 40)); lx += 60 + 8 * len(lab)
if has_du:
    for key, col, lab in (('duLh', (230, 140, 30), 'L hip correction'), ('duLk', (40, 150, 70), 'L knee correction (plot height = +-%.0f deg)' % (dmax / 0.9))):
        d.line([lx, py0 - oy - 16, lx + 26, py0 - oy - 16], fill=col, width=2); d.text((lx + 32, py0 - oy - 24), lab, font=font(13), fill=(40, 40, 40)); lx += 60 + 8 * len(lab)

gif = []
for k, f in enumerate(files):
    t = log['frames'][k]['t']
    im = Image.new('RGB', (W, H), (250, 250, 250))
    im.paste(Image.open(os.path.join(a.frames, f)).convert('RGB'), (0, TB))
    if files2: im.paste(Image.open(os.path.join(a.frames2, files2[min(k, len(files2) - 1)])).convert('RGB'), (vw, TB))
    im.paste(plot, (0, TB + vh))
    ov = Image.new('RGBA', im.size, (0, 0, 0, 0)); o = ImageDraw.Draw(ov)
    phase = ('rest pose' if t < t_rest else 'glide to the standing pose' if t < t_glide else 'balance fading in' if t < t_fade
             else 'PUSH' if a.push_t >= 0 and a.push_t <= t < a.push_t + 0.1 else 'recovering from the push' if a.push_t >= 0 and t >= a.push_t + 0.1 else 'standing, balance on')
    o.rectangle([0, 0, W, TB], fill=(28, 32, 40, 255))
    o.text((20, 10), a.title, font=font(22, True), fill=(255, 255, 255, 255))
    if a.sub: o.text((20, 40), a.sub, font=font(14), fill=(200, 205, 215, 255))
    o.text((20, 66), 't = %4.2f s   %s' % (t, phase), font=font(17), fill=(255, 225, 120, 255) if phase == 'PUSH' else (235, 235, 235, 255))
    line = 'pitch %+5.1f deg' % at(mo, 'pitch_deg', t)
    if has_du: line += '   corrections: L hip %+4.1f  L knee %+4.1f deg' % (at(mo, 'duLh', t), at(mo, 'duLk', t))
    o.text((W // 2 - 60, 66), line, font=font(17), fill=(235, 235, 235, 255))
    o.line([X(t), py0, X(t), py1], fill=(200, 30, 30, 255), width=2)
    yv = Y(at(mo, 'pitch_deg', t)); o.ellipse([X(t) - 5, yv - 5, X(t) + 5, yv + 5], fill=(200, 30, 30, 255))
    im = Image.alpha_composite(im.convert('RGBA'), ov).convert('RGB')
    im.save(os.path.join(annot, f))
    if k % max(1, round(fps / 15)) == 0:
        gw = 640
        gif.append(im.resize((gw, int(gw * H / W)), Image.LANCZOS).quantize(colors=128, method=Image.Quantize.MEDIANCUT, dither=Image.Dither.NONE))
os.makedirs(os.path.dirname(os.path.abspath(a.out)), exist_ok=True)
gif[0].save(a.out + '.gif', save_all=True, append_images=gif[1:], duration=int(1000 / 15), loop=0, optimize=True)
print('wrote %s (%d frames, %.1f MB)' % (a.out + '.gif', len(gif), os.path.getsize(a.out + '.gif') / 1e6))
if not a.gif_only and shutil.which('matlab'):
    m = ("d=dir(fullfile('{a}','f*.png')); v=VideoWriter('{o}','MPEG-4'); v.FrameRate={fps}; v.Quality=92; open(v); "
         "for i=1:numel(d), writeVideo(v, imread(fullfile(d(i).folder,d(i).name))); end; close(v); disp('mp4 done')"
         ).format(a=annot.replace('\\', '/'), o=(a.out + '.mp4').replace('\\', '/'), fps=fps)
    subprocess.run(['matlab', '-batch', m], check=True, shell=(os.name == 'nt'))
    print('wrote %s (%.1f MB)' % (a.out + '.mp4', os.path.getsize(a.out + '.mp4') / 1e6))
elif not a.gif_only:
    print('matlab not on PATH: no MP4 (annotated frames are in %s)' % annot)

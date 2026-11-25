"""make_video.py - turn the frames rendered by "ABC Biped/Render Frames" (RenderBipedFrames.cs) into a GIF and an MP4.

  python Tools/make_video.py [frames_dir] [out_base] [--gif-only]
  defaults: Recordings/frames -> Recordings/abc_biped_walk.gif / .mp4

Each frame gets the HUD text from frames.json (phase, gait time, joint angles q, stance foot, distance).
GIF: Pillow, 512 px wide, 15 fps. MP4: MATLAB VideoWriter (MPEG-4, 30 fps) if `matlab` is on PATH (no ffmpeg needed).
"""
import json, os, shutil, subprocess, sys
from PIL import Image, ImageDraw, ImageFont

PROJ = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
gif_only = '--gif-only' in sys.argv; args = [a for a in sys.argv[1:] if not a.startswith('--')]
frames = os.path.abspath(args[0]) if len(args) > 0 else os.path.join(PROJ, 'Recordings', 'frames')
base = os.path.abspath(args[1]) if len(args) > 1 else os.path.join(PROJ, 'Recordings', 'abc_biped_walk')
log = json.load(open(os.path.join(frames, 'frames.json')))
fps = log['fps']
files = sorted(f for f in os.listdir(frames) if f.startswith('f') and f.endswith('.png'))
annot = os.path.join(frames, 'annot'); shutil.rmtree(annot, ignore_errors=True); os.makedirs(annot)

def font(size, bold=False):
    for n in (('consolab.ttf' if bold else 'consola.ttf'), 'arial.ttf'):
        p = os.path.join(os.environ.get('WINDIR', 'C:/Windows'), 'Fonts', n)
        if os.path.exists(p): return ImageFont.truetype(p, size)
    return ImageFont.load_default()

gif = []
for k, f in enumerate(files):
    im = Image.open(os.path.join(frames, f)).convert('RGB')
    W, H = im.size; s = W / 1280
    ov = Image.new('RGBA', im.size, (0, 0, 0, 0)); d = ImageDraw.Draw(ov)
    lines = log['frames'][k]['status'].split('\n')
    d.rectangle([int(10 * s), int(10 * s), int(720 * s), int(112 * s)], fill=(0, 0, 0, 140))
    d.text((int(20 * s), int(16 * s)), log['header'], font=font(int(20 * s), True), fill=(255, 255, 255, 255))
    for i, l in enumerate(lines):
        d.text((int(20 * s), int(44 * s + i * 21 * s)), l, font=font(int(17 * s)), fill=(235, 235, 235, 255))
    d.text((int(20 * s), H - int(30 * s)), 'joints play the firmware plan (no LQR); torso held level, stance foot rolls on its rocker sole',
           font=font(int(14 * s)), fill=(60, 60, 60, 255))
    im = Image.alpha_composite(im.convert('RGBA'), ov).convert('RGB')
    im.save(os.path.join(annot, f))
    if k % max(1, round(fps / 15)) == 0:
        gif.append(im.resize((512, int(512 * H / W)), Image.LANCZOS).quantize(colors=96, method=Image.Quantize.MEDIANCUT, dither=Image.Dither.NONE))
gif[0].save(base + '.gif', save_all=True, append_images=gif[1:], duration=int(1000 / 15), loop=0, optimize=True)
print('wrote %s (%d frames, %.1f MB)' % (base + '.gif', len(gif), os.path.getsize(base + '.gif') / 1e6))

if gif_only:
    pass
elif shutil.which('matlab'):
    m = ("d=dir(fullfile('{a}','f*.png')); v=VideoWriter('{o}','MPEG-4'); v.FrameRate={fps}; v.Quality=92; open(v); "
         "for i=1:numel(d), writeVideo(v, imread(fullfile(d(i).folder,d(i).name))); end; close(v); disp('mp4 done')"
         ).format(a=annot.replace('\\', '/'), o=(base + '.mp4').replace('\\', '/'), fps=fps)
    subprocess.run(['matlab', '-batch', m], check=True, shell=(os.name == 'nt'))
    print('wrote %s (%.1f MB)' % (base + '.mp4', os.path.getsize(base + '.mp4') / 1e6))
else:
    print('matlab not on PATH: no MP4 (annotated frames are in %s)' % annot)

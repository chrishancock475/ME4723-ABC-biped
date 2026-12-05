"""make_action_photo.py - the poster's "Design in Action" picture: one webcam frame of a hands-off step.

    python docs/site_slides/poster/make_action_photo.py

Source (read only): pc_controller/tests/logs_cam/first_walk_20261203_174859.mp4, the 2026-12-03 17:48 run
(user: "I never touched it"); step 1 was a whole step. Frame taken 1.6 s after the walk command
(camera lag 0.15 s from the run's meta.json): one foot lifted and folded, standing on the other.
The 640 x 480 frame is cropped (300 x 480) and enlarged above a caption strip, to fill the poster slot's 9:16; no other change to the picture.
Writes fig/action_midstep.jpg (1080 x 1920) and copies it over unpacked/ppt/media/image7.jpeg.
"""
import os, csv, shutil
import numpy as np, cv2
from PIL import Image, ImageDraw, ImageFont, ImageFilter

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, '..', '..', '..'))
BASE = os.path.join(ROOT, 'pc_controller', 'tests', 'logs_cam', 'first_walk_20261203_174859')
DT, LAG = 1.6, 0.15
X0 = 65                                   # crop 300 x 480 from x0 (robot sits at x 110..300)
FONT = os.path.join(os.environ.get('WINDIR', r'C:\Windows'), 'Fonts')

fr = np.array([float(r['unix_s']) for r in csv.DictReader(open(BASE + '_frames.csv'))])
w = [int(l.split()[0]) / 1000 for l in open(BASE + '_serial.log') if l.split()[1:3] == ['>', 'w']][0]
i = int(np.argmin(np.abs(fr - (w + DT + LAG))))
cap = cv2.VideoCapture(BASE + '.mp4'); cap.set(cv2.CAP_PROP_POS_FRAMES, i); ok, f = cap.read()
assert ok, 'frame not read'
crop = cv2.cvtColor(f[:, X0:X0 + 300], cv2.COLOR_BGR2RGB)
photo = Image.fromarray(crop).resize((1080, 1728), Image.LANCZOS).filter(ImageFilter.UnsharpMask(3, 60, 2))
img = Image.new('RGB', (1080, 1920), (14, 17, 23)); img.paste(photo, (0, 0))   # caption strip below the photo

d = ImageDraw.Draw(img, 'RGBA')
f1 = ImageFont.truetype(os.path.join(FONT, 'segoeuib.ttf'), 56)
f2 = ImageFont.truetype(os.path.join(FONT, 'segoeui.ttf'), 44)
lines = [('Hands-off, mid-step: one foot lifted', f1), ('Webcam frame, 3 Dec 2026, 17:48', f2)]
y = 1728 + 22
for t, fnt in lines:
    d.text(((1080 - d.textlength(t, font=fnt)) / 2, y), t, font=fnt, fill=(255, 255, 255, 255)); y += 84

out = os.path.join(HERE, 'fig', 'action_midstep.jpg')
img.save(out, quality=92)
shutil.copyfile(out, os.path.join(HERE, 'unpacked', 'ppt', 'media', 'image7.jpeg'))
print('frame', i, 'at %.2f s after w ->' % (fr[i] - w - LAG), out)

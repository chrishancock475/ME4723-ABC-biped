"""Make the app icons from the team's cartoon biped (the "ABC Humanoid Robotics" logo on the poster).

    py -3 tools/make_icons.py [<logo.png>]

<logo.png> is the logo picture as it is in the poster (docs/site_slides/poster/Capstone_Biped_Poster_2026-12-03.pptx,
ppt/media/image1.png, 1024 x 768). Given, the biped is cut out of it (head, arms, legs; not the lettering) into
icons/biped_cartoon.png; without it that saved cut-out is used. Writes the Briefcase icon sets:
  icons/biped_app-square-<n>.png, -round-<n>.png (Android launcher), -adaptive-<n>.png (Android 8+ foreground layer),
  icons/biped_app.ico (Windows), and src/biped_app/resources/biped_app.ico / .png (the window icon, also when run
  with python -m biped_app).
Needs Pillow (in the Python 3.12 that py -3 runs)."""
from __future__ import annotations

import os
import sys

from PIL import Image, ImageDraw

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(os.path.dirname(HERE), "icons")
CUT = os.path.join(OUT, "biped_cartoon.png")
BG = (255, 255, 255, 255)          # Briefcase's default splash colour, which is also the adaptive icon's background


def cut_out(logo: str) -> Image.Image:
    im = Image.open(logo).convert("RGBA")
    assert im.size == (1024, 768), "expected the poster's 1024 x 768 logo picture, got %s" % (im.size,)
    px = im.load()
    for y in range(im.height):
        for x in range(im.width):
            r, g, b, a = px[x, y]
            lettering = x >= 550 or (x >= 532 and 325 <= y <= 415)     # "ABC", "Humanoid", "Robotics"
            frame = x <= 262 or y <= 108 or y >= 620                   # the logo's thin border
            if lettering or frame:
                px[x, y] = (255, 255, 255, 0)
                continue
            m = min(r, g, b)                                           # white paper -> transparent, soft edge
            if m > 215:
                px[x, y] = (r, g, b, int(a * max(0, 255 - m) / 40))
    return im.crop(im.getbbox())


def placed(fig: Image.Image, n: int, frac: float, bg=None, round_=False) -> Image.Image:
    """The biped centred in an n x n picture, its larger side frac of n."""
    s = frac * n / max(fig.size)
    f = fig.resize((max(1, round(fig.width * s)), max(1, round(fig.height * s))), Image.LANCZOS)
    out = Image.new("RGBA", (n, n), (255, 255, 255, 0))
    if bg:
        d = ImageDraw.Draw(out)
        if round_:
            d.ellipse([0, 0, n - 1, n - 1], fill=bg)
        else:
            d.rounded_rectangle([0, 0, n - 1, n - 1], radius=n // 6, fill=bg)
    out.alpha_composite(f, ((n - f.width) // 2, (n - f.height) // 2))
    return out


def main():
    os.makedirs(OUT, exist_ok=True)
    if len(sys.argv) > 1:
        cut_out(sys.argv[1]).save(CUT)
    fig = Image.open(CUT).convert("RGBA")
    for n in (48, 72, 96, 144, 192, 320, 480, 640, 960, 1280):
        placed(fig, n, 0.86, BG).save(os.path.join(OUT, "biped_app-square-%d.png" % n))
    for n in (48, 72, 96, 144, 192):
        placed(fig, n, 0.72, BG, round_=True).save(os.path.join(OUT, "biped_app-round-%d.png" % n))
    for n in (108, 162, 216, 324, 432):     # Android keeps the middle 66 of 108 for sure: the biped fits in 60
        placed(fig, n, 60 / 108).save(os.path.join(OUT, "biped_app-adaptive-%d.png" % n))
    big = placed(fig, 256, 0.94)
    ico = [(16, 16), (24, 24), (32, 32), (48, 48), (64, 64), (128, 128), (256, 256)]
    res = os.path.join(os.path.dirname(HERE), "src", "biped_app", "resources")
    for d in (OUT, res):
        big.save(os.path.join(d, "biped_app.ico"), sizes=ico)
    big.save(os.path.join(res, "biped_app.png"))
    print("icons written to", OUT)


if __name__ == "__main__":
    main()

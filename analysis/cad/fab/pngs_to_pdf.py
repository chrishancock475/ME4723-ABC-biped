"""Pack sheet PNGs into one PDF, every page ANSI B (17 x 11 in).

Used by make_fab_package.m: exportgraphics writes each sheet whole as a PNG, but its
PDF output cut off the bottom of the sheets (title block). Each PNG is centred on a
white 17 x 11 in page at its own dpi.
usage: python pngs_to_pdf.py <out.pdf> <dpi> <page1.png> [<page2.png> ...]
"""
import sys
from PIL import Image

out, dpi, files = sys.argv[1], int(sys.argv[2]), sys.argv[3:]
W, H = 17 * dpi, 11 * dpi
pages = []
for fn in files:
    im = Image.open(fn).convert('RGB')
    if im.width > W or im.height > H:
        im.thumbnail((W, H), Image.LANCZOS)
    pg = Image.new('RGB', (W, H), 'white')
    pg.paste(im, ((W - im.width) // 2, (H - im.height) // 2))
    pages.append(pg)
pages[0].save(out, save_all=True, append_images=pages[1:], resolution=dpi)
print(f'wrote {out}: {len(pages)} pages, {W} x {H} px at {dpi} dpi')

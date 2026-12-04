"""A thin drawing layer over toga.Canvas: world coordinates [mm or s] mapped to the canvas, lines, polygons, text.
Toga changed its Canvas API between releases (canvas.context.Stroke(...) in 0.4; begin_path / stroke on the canvas
itself later), so both are handled here and nowhere else."""
from __future__ import annotations


def rgb(c) -> str:
    if isinstance(c, str):
        return c
    return "#%02x%02x%02x" % tuple(max(0, min(255, int(round(255 * x)))) for x in c)


class Painter:
    def __init__(self, canvas, width=400, height=300):
        self.canvas = canvas
        self.w, self.h = width, height
        self.box = (0, 1, 0, 1)
        self._new = hasattr(canvas, "begin_path")

    def size(self):
        try:
            lw = self.canvas.layout.content_width
            lh = self.canvas.layout.content_height
            if lw and lh:
                self.w, self.h = lw, lh
        except Exception:
            pass
        return self.w, self.h

    def world(self, x0, x1, y0, y1, equal=False, margin=8):
        """Map x0..x1, y0..y1 onto the canvas (y up). equal: same scale on both axes."""
        self.size()
        self.box = (x0, x1, y0, y1)
        sx = (self.w - 2 * margin) / max(1e-9, x1 - x0)
        sy = (self.h - 2 * margin) / max(1e-9, y1 - y0)
        if equal:
            sx = sy = min(sx, sy)
        self.sx, self.sy, self.m = sx, sy, margin
        self.ox = margin + ((self.w - 2 * margin) - sx * (x1 - x0)) / 2
        self.oy = margin + ((self.h - 2 * margin) - sy * (y1 - y0)) / 2

    def px(self, p):
        x0, x1, y0, y1 = self.box
        return self.ox + (p[0] - x0) * self.sx, self.h - (self.oy + (p[1] - y0) * self.sy)

    # ------------------------------------------------------------ primitives
    def clear(self):
        c = self.canvas
        try:                                      # Toga 0.5: empty the drawing list, then redraw
            c.root_state.drawing_actions.clear()
            c.redraw()
            return
        except Exception:
            pass
        for f in (lambda: c.clear(), lambda: c.context.clear()):
            try:
                f()
                return
            except Exception:
                continue

    def line(self, pts, color=(0, 0, 0), width=1.5):
        pts = [self.px(p) for p in pts if p is not None]
        if len(pts) < 2:
            return
        c = self.canvas
        if self._new:
            c.begin_path()
            c.move_to(*pts[0])
            for p in pts[1:]:
                c.line_to(*p)
            c.stroke(stroke_style=rgb(color), line_width=width) if _accepts_kw(c.stroke) else _stroke_old(c, color, width)
        else:
            with c.context.Stroke(pts[0][0], pts[0][1], color=rgb(color), line_width=width) as s:
                for p in pts[1:]:
                    s.line_to(*p)

    def poly(self, pts, fill=(0.8, 0.8, 0.8), stroke=None, width=1.0):
        pts = [self.px(p) for p in pts]
        if len(pts) < 3:
            return
        c = self.canvas
        if self._new:
            c.begin_path()
            c.move_to(*pts[0])
            for p in pts[1:]:
                c.line_to(*p)
            c.close_path()
            try:
                c.fill(fill_style=rgb(fill))
            except TypeError:
                c.fill_style = rgb(fill)
                c.fill()
        else:
            with c.context.Fill(pts[0][0], pts[0][1], color=rgb(fill)) as f:
                for p in pts[1:]:
                    f.line_to(*p)
        if stroke is not None:
            self.line([self._unpx(p) for p in pts] + [self._unpx(pts[0])], stroke, width)

    def _unpx(self, q):
        x0, x1, y0, y1 = self.box
        return (q[0] - self.ox) / self.sx + x0, (self.h - q[1] - self.oy) / self.sy + y0

    def dot(self, p, r=4, color=(0, 0, 0)):
        x, y = p
        rr = r / self.sx
        import math
        self.poly([(x + rr * math.cos(a / 8 * math.pi), y + rr * math.sin(a / 8 * math.pi)) for a in range(16)], fill=color)

    def text(self, s, p, color=(0, 0, 0)):
        x, y = self.px(p)
        c = self.canvas
        try:
            if self._new:
                try:
                    c.fill_text(s, x, y, fill_style=rgb(color))
                except TypeError:
                    c.fill_style = rgb(color)
                    c.fill_text(s, x, y)
            else:
                c.context.write_text(s, x, y)
        except Exception:
            pass


def _accepts_kw(fn) -> bool:
    try:
        import inspect
        return "stroke_style" in inspect.signature(fn).parameters
    except (TypeError, ValueError):
        return False


def _stroke_old(c, color, width):
    c.stroke_style = rgb(color)
    c.line_width = width
    c.stroke()

"""clips_cad.py - Expo clips 4, 5, 13: the CAD, rendered off screen with VTK from the SolidWorks exports.
  python analysis/expo_clips/clips_cad.py [4 5 13]
Source: analysis/cad/renders_revK/stl (one STL per component of "walker assy revK.SLDASM", assembly coordinates, written by
export_revK_stls.ps1) and, for clip 13, the print files of 105-J and 105-L in "STL for printing". The 18650 cell is not a
part of the assembly file: it is drawn as a plain cylinder (18 x 65 mm) in the holder."""
import sys, os, glob, math
import numpy as np
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from common import *
import vtk
from vtk.util.numpy_support import vtk_to_numpy
from PIL import Image, ImageDraw, ImageFont

STL_DIR = os.path.join(ROOT, 'analysis', 'cad', 'renders_revK', 'stl')
FDIR = os.path.join(matplotlib.get_data_path(), 'fonts', 'ttf')
def font(sz, bold=True): return ImageFont.truetype(os.path.join(FDIR, 'DejaVuSans-Bold.ttf' if bold else 'DejaVuSans.ttf'), sz)
def rgb(h): h = h.lstrip('#'); return tuple(int(h[i:i + 2], 16) for i in (0, 2, 4))
def rgbf(h): return tuple(v / 255 for v in rgb(h))

# colours by function
GROUPS = [   # key, label, colour, file-name test
    ('chassis', 'Chassis (3D printed)', '#9aa3ad', lambda f: '101-' in f),
    ('thigh', 'Thighs (3D printed)', '#f2b01e', lambda f: '104-' in f),
    ('shin', 'Shin and foot, one piece (3D printed)', '#d95319', lambda f: '105-' in f),
    ('servo', 'Four micro servos, direct drive', '#0072bd', lambda f: 'ServoMotor' in f),
    ('board', 'Arduino Nano 33 IoT + Motor Carrier', '#2e8b57', lambda f: 'Arduino' in f or 'XT30' in f),
    ('batt', '18650 cell, 70 mm below the hips', '#c0392b', lambda f: False),
    ('bracket', 'Battery bracket and holder (3D printed)', '#5c6670', lambda f: '102-' in f or '103-' in f),
    ('support', 'Hip and knee supports (3D printed)', '#d9cfc0', lambda f: any(k in f for k in ('106-', '107-', '108-', '109-', '110-'))),
    ('hw', 'Screws, nuts, servo horns', '#c8ccd1', lambda f: True),
]
COL = {g[0]: g[2] for g in GROUPS}
CENTRE = np.array([687.9, 826.0, 1299.0])        # robot centre (midline, mid height, hip z)
FLOOR_Y = 710.6


def group_of(fname):
    for key, _, _, test in GROUPS:
        if test(fname): return key


def make_actor(poly, colour, spec=0.25):
    nrm = vtk.vtkPolyDataNormals(); nrm.SetInputData(poly); nrm.SetFeatureAngle(42); nrm.SplittingOn(); nrm.Update()
    m = vtk.vtkPolyDataMapper(); m.SetInputConnection(nrm.GetOutputPort()); m.ScalarVisibilityOff()
    a = vtk.vtkActor(); a.SetMapper(m); p = a.GetProperty()
    p.SetColor(*rgbf(colour)); p.SetAmbient(0.22); p.SetDiffuse(0.78); p.SetSpecular(spec); p.SetSpecularPower(28)
    return a


def read_stl(path):
    r = vtk.vtkSTLReader(); r.SetFileName(path); r.Update(); return r.GetOutput()


def load_assembly():
    """list of dict(name, group, actor, centre)"""
    parts = []
    for f in sorted(glob.glob(os.path.join(STL_DIR, '*.STL'))):
        nm = os.path.basename(f)[6:-4]; g = group_of(nm); pd = read_stl(f)
        b = pd.GetBounds(); c = np.array([(b[0] + b[1]) / 2, (b[2] + b[3]) / 2, (b[4] + b[5]) / 2])
        parts.append(dict(name=nm, group=g, actor=make_actor(pd, COL[g], 0.45 if g == 'hw' else 0.25), centre=c))
    cyl = vtk.vtkCylinderSource(); cyl.SetRadius(9.0); cyl.SetHeight(65.0); cyl.SetResolution(48); cyl.Update()
    tf = vtk.vtkTransform(); tf.Translate(687.9, 841.0, 1303.2); tf.RotateX(90)           # axis along Z (fore-aft)
    tp = vtk.vtkTransformPolyDataFilter(); tp.SetTransform(tf); tp.SetInputData(cyl.GetOutput()); tp.Update()
    parts.append(dict(name='18650 cell', group='batt', actor=make_actor(tp.GetOutput(), COL['batt'], 0.5), centre=np.array([687.9, 841.0, 1303.2])))
    return parts


class Scene:
    def __init__(self, floor=True):
        self.ren = vtk.vtkRenderer(); self.ren.SetBackground(*rgbf(BG))
        self.win = vtk.vtkRenderWindow(); self.win.SetOffScreenRendering(1); self.win.SetMultiSamples(8); self.win.SetSize(W, H); self.win.AddRenderer(self.ren)
        kit = vtk.vtkLightKit(); kit.SetKeyLightIntensity(0.95); kit.SetKeyToFillRatio(2.4); kit.SetKeyToHeadRatio(3.0); kit.SetKeyToBackRatio(3.5)
        kit.SetKeyLightWarmth(0.52); kit.AddLightsToRenderer(self.ren)
        try:
            self.ren.UseSSAOOn(); self.ren.SetSSAORadius(22); self.ren.SetSSAOBias(1.0); self.ren.SetSSAOKernelSize(128); self.ren.SSAOBlurOn()
        except Exception: pass
        if floor:
            d = vtk.vtkDiskSource(); d.SetInnerRadius(0); d.SetOuterRadius(125); d.SetCircumferentialResolution(96); d.Update()
            tf = vtk.vtkTransform(); tf.Translate(CENTRE[0], FLOOR_Y - 0.6, CENTRE[2]); tf.RotateX(-90)
            tp = vtk.vtkTransformPolyDataFilter(); tp.SetTransform(tf); tp.SetInputData(d.GetOutput()); tp.Update()
            a = make_actor(tp.GetOutput(), '#dedbd2', 0.0); a.GetProperty().SetAmbient(0.75); a.GetProperty().SetDiffuse(0.25); self.ren.AddActor(a)
        self.cam = self.ren.GetActiveCamera(); self.cam.SetViewAngle(24)

    def view(self, az, el, dist, focal=CENTRE):
        a, e = math.radians(az), math.radians(el)
        pos = np.array(focal) + dist * np.array([math.sin(a) * math.cos(e), math.sin(e), math.cos(a) * math.cos(e)])
        self.cam.SetFocalPoint(*focal); self.cam.SetPosition(*pos); self.cam.SetViewUp(0, 1, 0); self.ren.ResetCameraClippingRange()

    def grab(self):
        self.win.Render()
        w2i = vtk.vtkWindowToImageFilter(); w2i.SetInput(self.win); w2i.SetInputBufferTypeToRGB(); w2i.ReadFrontBufferOff(); w2i.Update()
        im = w2i.GetOutput(); a = vtk_to_numpy(im.GetPointData().GetScalars()).reshape(H, W, 3)[::-1]
        return Image.fromarray(np.ascontiguousarray(a))

    def to_px(self, p):
        c = vtk.vtkCoordinate(); c.SetCoordinateSystemToWorld(); c.SetValue(*p); x, y = c.GetComputedDisplayValue(self.ren)
        return x, H - y


def text_block(img, title_t, sub, tag_t='CAD model'):
    d = ImageDraw.Draw(img)
    d.text((77, 44), title_t, font=font(54), fill=rgb(INK))
    if sub: d.text((77, 118), sub, font=font(31, False), fill=rgb(MUTED))
    f = font(27); tw = d.textlength(tag_t, font=f); x1, y1 = W - 30, H - 30
    d.rounded_rectangle((x1 - tw - 28, y1 - 48, x1, y1), radius=9, fill=rgb(MUTED)); d.text((x1 - tw - 14, y1 - 41), tag_t, font=f, fill=(255, 255, 255))
    return d


def legend(d, keys, x=77, y=250, alpha=1.0):
    f = font(27, False)
    for k in keys:
        lab = next(g[1] for g in GROUPS if g[0] == k)
        d.rounded_rectangle((x, y, x + 34, y + 34), radius=6, fill=rgb(COL[k]), outline=rgb(INK), width=2)
        d.text((x + 50, y + 1), lab, font=f, fill=rgb(INK)); y += 54


def to_bgr(img): return cv2.cvtColor(np.asarray(img), cv2.COLOR_RGB2BGR)


# ------------------------------------------------------------------------------------------------ clip 4
def clip4():
    parts = load_assembly(); sc = Scene()
    for p in parts: sc.ren.AddActor(p['actor'])
    T = 9.0; n = int(T * FPS)
    with Clip('04_cad_turntable') as c:
        for i in range(n):
            sc.view(35 + 360.0 * i / n, 14, 800, CENTRE + np.array([-70 * 0, 4, 0]))
            # the robot sits right of centre so the legend has room: shift the view window
            sc.cam.SetWindowCenter(-0.30, 0.0)
            img = sc.grab()
            d = text_block(img, 'The final design', 'Rev K assembly from SolidWorks, coloured by function. The battery cell is drawn in as a plain cylinder.')
            legend(d, ['chassis', 'thigh', 'shin', 'servo', 'board', 'batt', 'bracket', 'support', 'hw'])
            f = to_bgr(img); c.add(f)
            if i == 0: c.still(f)


# ------------------------------------------------------------------------------------------------ clip 5
def explode_vectors(parts):
    """offset of each part at full explosion [mm]"""
    major = {}
    for p in parts:
        side = 1.0 if p['centre'][0] > CENTRE[0] else -1.0; g = p['group']; nm = p['name']; v = None
        if g == 'chassis': v = (0, 0, 0)
        elif g == 'board': v = (0, 128 if 'Nano 33' in nm else 80, 0)
        elif g == 'servo': v = (side * 75, 0, 0) if p['centre'][1] > 880 else (side * 150, -20, 0)
        elif g == 'thigh': v = (side * 105, -10, 0)
        elif g == 'shin': v = (side * 100, -95, 0)
        elif g == 'bracket': v = (0, -55, 0) if '102-' in nm else (0, -110, 0)
        elif g == 'batt': v = (0, -165, 0)
        elif g == 'support': v = (side * 190, 0, 0) if p['centre'][1] > 860 else (side * 200, -55, 0)
        if v is not None: p['v'] = np.array(v, float); major[nm] = p
    big = list(major.values())
    for p in parts:                      # hardware travels with the nearest major part
        if 'v' not in p:
            k = min(big, key=lambda q: np.linalg.norm(q['centre'] - p['centre'])); p['v'] = k['v'] * 1.0
            if 'horn' in p['name']: p['v'] = p['v'] + np.array([0, 0, 0])


def clip5():
    parts = load_assembly(); sc = Scene(floor=False); explode_vectors(parts)
    for p in parts: sc.ren.AddActor(p['actor'])
    T = 10.0; n = int(T * FPS)
    labels = [   # text, anchor part test, label position (px), side
        ('Nano 33 IoT\n(IMU + Bluetooth)', lambda p: 'Nano 33' in p['name'], (1500, 215)),
        ('Nano Motor Carrier', lambda p: 'Motor Carrier' in p['name'], (1530, 360)),
        ('4 micro servos\ndirect drive, no linkages', lambda p: p['group'] == 'servo' and p['centre'][1] > 880 and p['centre'][0] > CENTRE[0], (1545, 500)),
        ('Chassis (3D printed)', lambda p: p['group'] == 'chassis', (240, 330)),
        ('Thighs (3D printed)', lambda p: p['group'] == 'thigh' and p['centre'][0] < CENTRE[0], (215, 520)),
        ('Shin and foot,\none printed piece', lambda p: p['group'] == 'shin' and p['centre'][0] < CENTRE[0], (215, 760)),
        ('Battery bracket\n(3D printed)', lambda p: '102-' in p['name'], (1545, 690)),
        ('18650 cell', lambda p: p['group'] == 'batt', (1500, 880)),
    ]
    with Clip('05_exploded_view') as c:
        for i in range(n):
            t = i / FPS
            k = minjerk((t - 1.0) / 2.6) if t < 6.4 else 1 - minjerk((t - 6.4) / 2.6)
            for p in parts: p['actor'].SetPosition(*(p['v'] * k))
            sc.view(32 + 14 * math.sin(2 * math.pi * t / T), 12, 800 + 520 * k, CENTRE + np.array([0, 22 * k, 0]))
            img = sc.grab()
            d = text_block(img, 'What it is made of', 'Printed parts, four hobby servos and a standard Arduino kit. The servos drive the joints directly.')
            a = ease((k - 0.9) / 0.1)
            if a > 0:
                ov = Image.new('RGBA', img.size, (0, 0, 0, 0)); do = ImageDraw.Draw(ov); f = font(29)
                for text, test, pos in labels:
                    pp = next(p for p in parts if test(p)); px = sc.to_px(pp['centre'] + pp['v'] * k)
                    al = int(255 * a)
                    left = pos[0] < W / 2; bb = do.multiline_textbbox(pos, text, font=f, anchor='mm', align='center')
                    ex = bb[2] + 12 if left else bb[0] - 12
                    do.line((ex, pos[1], px[0], px[1]), fill=rgb(INK) + (al,), width=3)
                    do.ellipse((px[0] - 7, px[1] - 7, px[0] + 7, px[1] + 7), fill=rgb(INK) + (al,))
                    do.rounded_rectangle((bb[0] - 14, bb[1] - 10, bb[2] + 14, bb[3] + 10), radius=8, fill=rgb(BG) + (int(235 * a),), outline=rgb(INK) + (al,), width=2)
                    do.multiline_text(pos, text, font=f, fill=rgb(INK) + (al,), anchor='mm', align='center')
                img = Image.alpha_composite(img.convert('RGBA'), ov).convert('RGB')
            c.add(to_bgr(img))


# ------------------------------------------------------------------------------------------------ clip 13
def clip13():
    pdir = os.path.join(ROOT, 'STL for printing')
    fJ = glob.glob(os.path.join(pdir, '105-J*.STL'))[0]; fL = glob.glob(os.path.join(pdir, '105-L*.STL'))[0]

    def shin_actors(path, dx):
        """two actors: the part outside the tab, and the tab (cut off at the sole's inner edge, y = -10 mm); and the tab's range"""
        pd = read_stl(path); out = []
        for inside, colr in ((False, COL['shin']), (True, C_ACC)):
            pl = vtk.vtkPlane(); pl.SetOrigin(0, -10.02, 0); pl.SetNormal(0, -1 if inside else 1, 0)
            cl = vtk.vtkClipPolyData(); cl.SetInputData(pd); cl.SetClipFunction(pl); cl.Update()
            out.append(make_actor(cl.GetOutput(), colr))
            if inside:
                P = vtk_to_numpy(cl.GetOutput().GetPoints().GetData()); m = P[:, 1] < -14
                rng = (float(P[m, 0].min()), float(P[m, 0].max()))
        return out, rng

    sc = Scene(floor=False); sc.cam.ParallelProjectionOn()
    aJ, rJ = shin_actors(fJ, 0.0); aL, rL = shin_actors(fL, 0.0)
    for a in aJ: a.SetPosition(0, -48, 0); sc.ren.AddActor(a)        # current shin: top of the picture
    for a in aL: a.SetPosition(0, 48, 0); sc.ren.AddActor(a)         # new shin: below it
    T = 5.5; n = int(T * FPS)
    with Clip('13_next_steps_tab_shift') as c:
        for i in range(n):
            t = i / FPS
            # looking up at the soles from underneath (toe to the right, the inward tab toward the top), with a slow rock
            tilt = math.radians(14 * math.sin(2 * math.pi * t / T)); focal = np.array([0.0, -23.0, 20.0])
            pos = focal + 600 * np.array([0.0, -math.sin(tilt), -math.cos(tilt)])
            sc.cam.SetFocalPoint(*focal); sc.cam.SetPosition(*pos); sc.cam.SetViewUp(0, -math.cos(tilt), math.sin(tilt))
            sc.cam.SetParallelScale(118); sc.ren.ResetCameraClippingRange()
            img = sc.grab()
            d = text_block(img, 'Next: move the foot tab 4 mm toward the heel',
                           'Seen from underneath. The robot fell backward off the rear of the tab. Designed, not yet printed or tested.')
            k = ease((t - 0.8) / 0.6); f = font(32)
            for off, lab, rng, colr in ((-48, 'Current shin (105-J)', rJ, INK), (48, 'New shin (105-L)', rL, C_BAD)):
                px = sc.to_px((-52, off - 20, 0)); d.text((px[0] - 30, px[1]), lab, font=f, fill=rgb(INK), anchor='rm')
                d.text((px[0] - 30, px[1] + 44), 'tab %+.0f to %+.0f mm' % rng, font=font(26, False), fill=rgb(MUTED), anchor='rm')
            if k > 0:
                # the current tab's two ends carried down as reference lines, and the shift
                for xe in rJ:
                    p0 = sc.to_px((xe, -48 - 62, 0)); p1 = sc.to_px((xe, 48 + 16, 0))
                    for yy in range(int(p0[1]), int(p1[1]), 22): d.line((p0[0], yy, p0[0], yy + 11), fill=rgb(INK), width=3)
                e0 = sc.to_px((rJ[0], 48 - 66, 0)); e1 = sc.to_px((rL[0], 48 - 66, 0)); y = e0[1] - 8
                d.line((e0[0], y, e1[0], y), fill=rgb(C_BAD), width=5)
                d.polygon([(e1[0], y), (e1[0] + 16, y - 10), (e1[0] + 16, y + 10)], fill=rgb(C_BAD))
                d.text((e1[0] - 18, y), '%.0f mm toward the heel' % abs(rL[0] - rJ[0]), font=font(34), fill=rgb(C_BAD), anchor='rm')
            px = sc.to_px((-46, 0, 0)); d.text((sc.to_px((-47, 100, 0))[0], 1015), 'heel', font=font(26, False), fill=rgb(MUTED), anchor='mm')
            d.text((sc.to_px((47, 100, 0))[0], 1015), 'toe', font=font(26, False), fill=rgb(MUTED), anchor='mm')
            lx = 77; d.rounded_rectangle((lx, 200, lx + 34, 234), radius=6, fill=rgb(C_ACC), outline=rgb(INK), width=2)
            d.text((lx + 50, 201), 'inward tab', font=font(27, False), fill=rgb(INK))
            c.add(to_bgr(img))


if __name__ == '__main__':
    todo = sys.argv[1:] or ['4', '5', '13']
    for k in todo: {'4': clip4, '5': clip5, '13': clip13}[k]()

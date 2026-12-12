"""Build the Module 7 3D assembly model for rev L.

Reads the per-part STLs of "walker assy revL.SLDASM" in assembly coordinates (exported by
analysis/cad/export_revL_stls.ps1 into analysis/cad/renders_revL/stl) and writes
  assets/models/biped_revL.glb   one named node per part (mm, SolidWorks frame, Y up)
  assets/models/biped_revL.json  which assembly step each part belongs to, its kind and its fly-in offset
for assets/assembly3d.js. Steps follow module7.html: 1 chassis, 2 bracket, 3 holder, 4 boards,
5 hip servos and hip support bodies, 6 knee servos, thighs and knee support bodies, 7 hips, 8 knees
(shins, horns and the four support legs). Fasteners go with the nearest part they hold.

The assembly file still carries 108-C support legs (FAB-000 note 9); 108-D differs only in its hole
positions, so the model is labeled 108-D.

Only numpy is needed:  python docs/site_slides/tools/make_revL_glb.py
"""
import glob, json, os, re, struct
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
SITE = os.path.dirname(HERE)
REPO = os.path.dirname(os.path.dirname(SITE))
SRC = os.path.join(REPO, 'analysis', 'cad', 'renders_revL', 'stl')
OUT = os.path.join(SITE, 'assets', 'models')


def read_stl(path):
    b = open(path, 'rb').read()
    n = struct.unpack('<I', b[80:84])[0]
    a = np.frombuffer(b, dtype=np.dtype([('n', '<f4', 3), ('v', '<f4', (3, 3)), ('a', '<u2')]), count=n, offset=84)
    return a['v'].astype(np.float64)                     # (n, 3, 3)


def mesh(tris):
    """Flat-shaded indexed mesh: vertices shared only within one face direction."""
    e1 = tris[:, 1] - tris[:, 0]; e2 = tris[:, 2] - tris[:, 0]
    fn = np.cross(e1, e2); ln = np.linalg.norm(fn, axis=1); keep = ln > 1e-12
    tris, fn = tris[keep], fn[keep] / ln[keep, None]
    pos = tris.reshape(-1, 3); nor = np.repeat(fn, 3, axis=0)
    key = np.hstack([np.round(pos * 1000).astype(np.int64), np.round(nor * 50).astype(np.int64)])
    _, first, inv = np.unique(key, axis=0, return_index=True, return_inverse=True)
    return pos[first].astype(np.float32), nor[first].astype(np.float32), inv.reshape(-1).astype(np.uint32)


def label(stem):
    n = stem[len('asm - '):] if stem.startswith('asm - ') else stem
    return n.replace('108-C support leg round ring', '108-D support leg')


def kind(n):
    if n.startswith('210-A'): return 'horn'
    if re.match(r'^2\d\d-A', n): return 'hardware'
    if n.startswith('ServoMotor'): return 'servo'
    if n.startswith('Arduino'): return 'board'
    if n.startswith('XT30'): return 'plug'
    if n.startswith('103-C'): return 'holder'
    return 'printed'


files = sorted(glob.glob(os.path.join(SRC, '*.STL')))
if not files:
    raise SystemExit('no STLs in ' + SRC + ': run analysis/cad/export_revL_stls.ps1 first')
parts = {}
for f in files:
    t = read_stl(f)
    n = label(os.path.splitext(os.path.basename(f))[0])
    parts[n] = {'tris': t, 'kind': kind(n), 'c': t.reshape(-1, 3).mean(axis=0),
                'lo': t.reshape(-1, 3).min(axis=0), 'hi': t.reshape(-1, 3).max(axis=0)}

allp = np.vstack([p['tris'].reshape(-1, 3) for p in parts.values()])
center = (allp.min(axis=0) + allp.max(axis=0)) / 2
side = lambda p: 1.0 if p['c'][0] > center[0] else -1.0

# steps of the main parts
step = {}
for n, p in parts.items():
    if n.startswith('101-K'): step[n] = 1
    elif n.startswith('102-G'): step[n] = 2
    elif n.startswith('103-C'): step[n] = 3
    elif p['kind'] in ('board', 'plug'): step[n] = 4
    elif n.startswith(('106-D', '107-D')): step[n] = 5
    elif n.startswith(('104-K', '109-D', '110-D')): step[n] = 6
    elif n.startswith(('105-M', '111-C', '108-D')): step[n] = 8
servos = sorted([n for n, p in parts.items() if p['kind'] == 'servo'], key=lambda n: -parts[n]['c'][1])
for i, n in enumerate(servos): step[n] = 5 if i < 2 else 6            # the two highest are the hips
horns = sorted([n for n, p in parts.items() if p['kind'] == 'horn'], key=lambda n: -parts[n]['c'][1])
for i, n in enumerate(horns): step[n] = 7 if i < 2 else 8

# fasteners: the step of the nearest main part (the chassis excluded: everything bolts to it)
anchors = [n for n in step if not n.startswith('101-K')]
gap = lambda p, a: np.linalg.norm(np.clip(p['c'], parts[a]['lo'], parts[a]['hi']) - p['c'])
screws = [n for n, p in parts.items() if p['kind'] == 'hardware' and 'nut' not in n]
nuts = [n for n, p in parts.items() if p['kind'] == 'hardware' and 'nut' in n]
legs = [n for n in parts if n.startswith('108-D')]
for n in screws:
    p = parts[n]
    if n.startswith('203-A'):                    # holder to bracket (FAB-003 step 1)
        step[n] = 3; continue
    if n.startswith(('209-A', '205-A')):         # horn screws go in with their horn
        h = min(horns, key=lambda a: gap(p, a))
        if not (n.startswith('205-A') and min(gap(p, a) for a in legs) < gap(p, h)):
            step[n] = step[h]; continue
    step[n] = step[min(anchors, key=lambda a: gap(p, a))]
for n in nuts:                                   # a nut goes in with the screw it takes
    s = min(screws, key=lambda a: np.linalg.norm(parts[a]['c'] - parts[n]['c']))
    step[n] = step[s]

# fly-in offsets [mm], as in the rev J model
off = {}
for n, p in parts.items():
    k, s = p['kind'], side(p)
    if step[n] == 1: o = [0, 70, 0]
    elif step[n] in (2, 3): o = [0, -70, 0]
    elif step[n] == 4: o = [0, 70 if k != 'plug' else 55, 0]
    elif k in ('servo', 'horn') or n.startswith(('106', '107', '109', '110')): o = [55 * s, 0, 0]
    elif k == 'printed': o = [70 * s, 0, 0]
    else: o = None
    if k == 'hardware':
        ext = p['hi'] - p['lo']
        ax = int(np.argmin(ext)) if 'nut' in n else int(np.argmax(ext))
        d = np.zeros(3); d[ax] = 1.0
        a = min(anchors, key=lambda a: np.linalg.norm(np.clip(p['c'], parts[a]['lo'], parts[a]['hi']) - p['c']))
        if np.dot(p['c'] - parts[a]['c'], d) < 0: d = -d
        o = list(d * (22 if 'nut' in n else 30))
    off[n] = [round(float(v), 1) for v in o]

# GLB
order = sorted(parts, key=lambda n: (step[n], n))
bin_parts, views, accs, meshes, nodes = [], [], [], [], []
offset = 0
def add_view(data, target):
    global offset
    pad = (-len(data)) % 4
    views.append({'buffer': 0, 'byteOffset': offset, 'byteLength': len(data), 'target': target})
    bin_parts.append(data + b'\0' * pad); offset += len(data) + pad
    return len(views) - 1
for i, n in enumerate(order):
    v, nr, idx = mesh(parts[n]['tris'])
    bi = add_view(idx.tobytes(), 34963); bp = add_view(v.tobytes(), 34962); bn = add_view(nr.tobytes(), 34962)
    accs.append({'bufferView': bi, 'componentType': 5125, 'count': int(idx.size), 'type': 'SCALAR', 'max': [int(idx.max())], 'min': [0]})
    accs.append({'bufferView': bp, 'componentType': 5126, 'count': int(len(v)), 'type': 'VEC3',
                 'max': v.max(axis=0).tolist(), 'min': v.min(axis=0).tolist()})
    accs.append({'bufferView': bn, 'componentType': 5126, 'count': int(len(nr)), 'type': 'VEC3'})
    meshes.append({'name': n, 'primitives': [{'attributes': {'POSITION': 3 * i + 1, 'NORMAL': 3 * i + 2}, 'indices': 3 * i, 'mode': 4}]})
    nodes.append({'name': n, 'mesh': i})
binary = b''.join(bin_parts)
gl = {'asset': {'version': '2.0', 'generator': 'make_revL_glb.py (Team ABC)'}, 'scene': 0,
      'scenes': [{'nodes': list(range(len(nodes)))}], 'nodes': nodes, 'meshes': meshes,
      'accessors': accs, 'bufferViews': views, 'buffers': [{'byteLength': len(binary)}]}
js = json.dumps(gl, separators=(',', ':')).encode()
js += b' ' * ((-len(js)) % 4)
glb = struct.pack('<III', 0x46546C67, 2, 12 + 8 + len(js) + 8 + len(binary)) + \
      struct.pack('<II', len(js), 0x4E4F534A) + js + struct.pack('<II', len(binary), 0x004E4942) + binary
os.makedirs(OUT, exist_ok=True)
open(os.path.join(OUT, 'biped_revL.glb'), 'wb').write(glb)
meta = {'center': [round(float(c), 3) for c in center],
        'parts': {n: {'step': step[n], 'kind': parts[n]['kind'], 'off': off[n]} for n in order}}
json.dump(meta, open(os.path.join(OUT, 'biped_revL.json'), 'w', encoding='utf-8'), indent=1)
from collections import Counter
print('parts', len(order), 'GLB', round(len(glb) / 1e6, 2), 'MB')
print('per step', sorted(Counter(step.values()).items()))
for s in range(1, 9):
    print(s, ', '.join(sorted({re.sub(r'-\d+$', '', n) for n in order if step[n] == s})))

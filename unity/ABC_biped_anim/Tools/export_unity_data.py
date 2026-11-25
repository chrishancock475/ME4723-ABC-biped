"""export_unity_data.py - regenerate the data the Unity animation reads (Assets/BipedData).

1. gait.json  <- firmware/biped_walker/gait_tables.h (GAIT_TH / GAIT_THD, timing constants)
                 + firmware/biped_walker/config.h (REST_POSE_Q_DEG, REST_MOVE_S)
2. meshes/*.obj + rig.json <- analysis/cad/renders_revJ/stl_revJ (one STL per component of
                 "walker assy revJ.SLDASM" in assembly coordinates, made by analysis/cad/export_revJ_stls.ps1)
                 + analysis/cad/assembly_transforms.json (shin pose -> rocker centre)

Usage (from the repo root or anywhere):  python unity/ABC_biped_anim/Tools/export_unity_data.py [--gait-only]
Needs numpy. Read-only on everything outside unity/ABC_biped_anim/Assets/BipedData.

Frames. Assembly (SolidWorks, mm): X lateral (left leg at +X), Y up, Z forward; right-handed.
Unity (m): x = -X (robot's right), y = Y, z = Z (left-handed). The OBJs keep the assembly axes (in m, relative to
their joint pivot) because Unity's OBJ importer negates x itself; rig.json is already in Unity axes.
Joint pivots are the ones physics_tipover_sim.m uses: hip axis H0, knee axis K0 (both along X).
"""
import json, os, re, struct, sys
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
PROJ = os.path.dirname(HERE)
REPO = os.path.abspath(os.path.join(PROJ, '..', '..'))
OUT = os.path.join(PROJ, 'Assets', 'BipedData')
STL_DIR = os.path.join(REPO, 'analysis', 'cad', 'renders_revJ', 'stl_revJ')
GAIT_H = os.path.join(REPO, 'firmware', 'biped_walker', 'gait_tables.h')
CONFIG_H = os.path.join(REPO, 'firmware', 'biped_walker', 'config.h')
ASM_JSON = os.path.join(REPO, 'analysis', 'cad', 'assembly_transforms.json')

H0 = np.array([687.9, 910.61, 1303.13])   # hip axis point [mm] (physics_tipover_sim buildModel)
K0 = np.array([687.9, 810.61, 1300.36])   # knee axis point [mm]
R_SOLE = 200.0                            # rocker sole radius [mm], centred on the hip axis (CAD pose)


# ------------------------------------------------------------------------------------------- gait
def parse_gait():
    txt = open(GAIT_H, encoding='utf-8').read()
    def const(name):
        m = re.search(r'const\s+(?:float|int)\s+' + name + r'\s*=\s*([-0-9.eE+]+)f?\s*;', txt)
        return float(m.group(1))
    def array(name):
        m = re.search(r'const\s+float\s+' + name + r'\s*\[(\d+)\]\[4\]\s*=\s*\{(.*?)\};', txt, re.S)
        n = int(m.group(1))
        v = [float(x) for x in re.findall(r'[-0-9.]+(?:[eE][-+]?\d+)?(?=f)', m.group(2))]
        assert len(v) == 4 * n, (name, len(v))
        return n, v
    m = re.search(r'const\s+float\s+TH_CAD\[4\]\s*=\s*\{(.*?)\};', txt)
    th_cad = [float(x.strip().rstrip('f')) for x in m.group(1).split(',')]
    n, th = array('GAIT_TH'); n2, thd = array('GAIT_THD'); assert n == n2 == int(const('GAIT_N'))
    cfg = open(CONFIG_H, encoding='utf-8').read()
    rq = re.search(r'REST_POSE_Q_DEG\[4\]\s*=\s*\{(.*?)\}', cfg).group(1)
    rest_q = [float(x.strip().rstrip('f')) for x in rq.split(',')]
    rest_t = float(re.search(r'REST_MOVE_S\s*=\s*([-0-9.]+)', cfg).group(1))
    head = txt.splitlines()[:2]
    g = dict(source='firmware/biped_walker/gait_tables.h', header=' | '.join(h.lstrip('/ ') for h in head),
             GAIT_TC=const('GAIT_TC'), GAIT_TS=const('GAIT_TS'), GAIT_TDS=const('GAIT_TDS'),
             STAND_PHASE0=const('STAND_PHASE0'), RAMP_T=const('RAMP_T'), DECEL_D=const('DECEL_D'),
             TH_CAD=th_cad, GAIT_N=n, GAIT_TH=th, GAIT_THD=thd,
             REST_POSE_Q_DEG=rest_q, REST_MOVE_S=rest_t)
    os.makedirs(os.path.join(OUT, 'Resources'), exist_ok=True)
    with open(os.path.join(OUT, 'Resources', 'gait.json'), 'w') as f:
        json.dump(g, f, indent=1)
    print('gait.json: N=%d, TC=%.3f s, TS=%.3f s, rest q=%s deg' % (n, g['GAIT_TC'], g['GAIT_TS'], rest_q))


# ------------------------------------------------------------------------------------------- meshes
def read_stl(path):
    b = open(path, 'rb').read()
    n = struct.unpack('<I', b[80:84])[0]
    if 84 + 50 * n == len(b):
        a = np.frombuffer(b, dtype=np.dtype([('n', '<f4', 3), ('v', '<f4', (3, 3)), ('a', '<u2')]), count=n, offset=84)
        return a['v'].astype(np.float64)
    tri = [list(map(float, l.split()[1:4])) for l in b.decode('ascii', 'ignore').splitlines() if l.strip().startswith('vertex')]
    return np.array(tri).reshape(-1, 3, 3)


def material_of(n):   # same palette as analysis/cad/render_revJ.m
    if 'ServoMotor' in n: return 'servo'
    if 'servo horn' in n and 'screw' not in n: return 'horn'
    if re.match(r'2[0-9][0-9]-A ', n): return 'hardware'
    if 'Arduino' in n: return 'board'
    if 'XT30' in n: return 'xt30'
    if '103-C' in n: return 'holder'
    return 'printed'


def classify(names, cents):
    """body of each component: torso, thighL, thighR, shinL, shinR (L = assembly +X)"""
    body = {}
    side = lambda c: 'L' if c[0] > H0[0] else 'R'
    near_hip = lambda c: abs(c[1] - H0[1]) < abs(c[1] - K0[1])
    for n0 in names:
        c = cents[n0]; n = ' ' + n0 + ' '     # pad so ' 205-A ' also matches at the start of the name
        if '104-' in n: body[n0] = 'thigh' + side(c)
        elif '105-' in n: body[n0] = 'shin' + side(c)
        elif 'ServoMotor 2-5' in n or 'ServoMotor 2-3' in n: body[n0] = 'thigh' + side(c)   # knee servos ride on the thighs
        elif any(k in n for k in (' 210-A ', ' 209-A ', ' 205-A ')):     # horn, horn screw, horn-to-link M2x8: driven link
            body[n0] = ('thigh' if near_hip(c) else 'shin') + side(c)
        elif ' 206-A ' in n:                                              # servo tab M2x10: the link the servo sits on
            body[n0] = 'torso' if near_hip(c) else 'thigh' + side(c)
        elif ' 204-A ' not in n:
            body[n0] = 'torso'
    screws = [n for n in names if n.startswith(('205-A ', '206-A '))]
    for n in names:
        if n.startswith('204-A '):   # M2 nut: same body as the nearest M2 screw
            s = min(screws, key=lambda k: np.linalg.norm(cents[k] - cents[n]))
            body[n] = body[s]
    return body


def to_unity(P):   # mm assembly -> m Unity
    return np.column_stack([-P[:, 0], P[:, 1], P[:, 2]]) / 1000.0


def write_obj(path, tris_mm, origin_mm):
    # OBJ is right-handed: Unity's importer negates x (and fixes the winding) itself, so write assembly axes as they are
    V = (tris_mm.reshape(-1, 3) - origin_mm) / 1000.0
    key = np.round(V * 1e6).astype(np.int64)                  # weld at 1 um so Unity can smooth normals
    uk, inv = np.unique(key, axis=0, return_inverse=True)
    Vu = np.zeros((len(uk), 3)); Vu[inv.ravel()] = V
    F = inv.ravel().reshape(-1, 3) + 1
    F = F[(F[:, 0] != F[:, 1]) & (F[:, 1] != F[:, 2]) & (F[:, 0] != F[:, 2])]
    with open(path, 'w') as f:
        f.write('# generated by Tools/export_unity_data.py from %s\n' % os.path.relpath(STL_DIR, REPO).replace('\\', '/'))
        f.write('o %s\n' % os.path.splitext(os.path.basename(path))[0])
        np.savetxt(f, Vu, fmt='v %.6f %.6f %.6f')
        np.savetxt(f, F, fmt='f %d %d %d')
    return len(Vu), len(F)


def export_meshes():
    files = sorted(f for f in os.listdir(STL_DIR) if f.lower().endswith('.stl'))
    names = [os.path.splitext(f)[0].replace('asm - ', '') for f in files]
    tris = {n: read_stl(os.path.join(STL_DIR, f)) for n, f in zip(names, files)}
    cents = {n: tris[n].reshape(-1, 3).mean(0) for n in names}
    body = classify(names, cents)
    legx = {L: cents[[n for n in names if '104-' in n and body[n] == 'thigh' + L][0]][0] for L in 'LR'}
    pivot = {'torso': H0.copy()}
    for L in 'LR':
        pivot['thigh' + L] = np.array([legx[L], H0[1], H0[2]])
        pivot['shin' + L] = np.array([legx[L], K0[1], K0[2]])
    mdir = os.path.join(OUT, 'meshes'); os.makedirs(mdir, exist_ok=True)
    for f in os.listdir(mdir):
        if f.endswith('.obj'): os.remove(os.path.join(mdir, f))
    log = ['component -> body (material), centroid [mm]']
    groups = {}
    for n in names:
        groups.setdefault((body[n], material_of(n)), []).append(n)
        log.append('  %-55s %-7s %-9s (%.1f, %.1f, %.1f)' % (n, body[n], material_of(n), *cents[n]))
    meshes = []
    for (b, m), ns in sorted(groups.items()):
        T = np.concatenate([tris[n] for n in ns])
        fn = '%s_%s.obj' % (b, m)
        nv, nf = write_obj(os.path.join(mdir, fn), T, pivot[b])
        meshes.append(dict(body=b, material=m, file='meshes/' + fn, parts=len(ns)))
        log.append('%s: %d parts, %d verts, %d tris' % (fn, len(ns), nv, nf))
    # rocker sole of each shin: the sim puts its centre at part point (0, 0, 200 mm) of the team shin component
    asm = {c['name']: c for c in json.load(open(ASM_JSON, encoding='utf-8-sig'))}
    feet = {}
    for L, cname in (('L', 'shin and foot linkage ch2-2'), ('R', 'shin and foot linkage ch2-1')):
        c = asm[cname]; R = np.array(c['rot']).reshape(3, 3, order='F'); p = np.array(c['pos'])
        ctr = R @ np.array([0, 0, R_SOLE]) + p
        ctr[0] = legx[L]
        P = np.concatenate([tris[n] for n in names if body[n] == 'shin' + L and '105-' in n]).reshape(-1, 3)
        d = np.hypot(P[:, 1] - ctr[1], P[:, 2] - ctr[2])
        on = (np.abs(d - R_SOLE) < 1.0) & (P[:, 1] < ctr[1] - 0.5 * R_SOLE)
        phi = np.arctan2(P[on, 2] - ctr[2], -(P[on, 1] - ctr[1]))   # sole angle, + = toe (+Z)
        rms = np.sqrt(np.mean((d[on] - R_SOLE) ** 2))
        cu = to_unity((ctr - pivot['shin' + L])[None, :])[0]
        feet[L] = dict(arcCentre=cu.tolist(), radius=R_SOLE / 1000, phiMin=float(phi.min()), phiMax=float(phi.max()))
        log.append('foot %s: rocker centre %s mm (%.1f above / %.1f ahead of the hip), %d sole verts, rms %.2f mm, '
                   'sole %.1f..%.1f deg' % (L, np.round(ctr, 1), ctr[1] - H0[1], ctr[2] - H0[2], on.sum(), rms,
                                            np.degrees(phi.min()), np.degrees(phi.max())))
    rig = dict(source='analysis/cad/renders_revJ/stl_revJ (walker assy revJ.SLDASM)',
               note='Unity metres; torso origin = hip axis H0; pivots relative to their parent body pivot',
               hipL=to_unity((pivot['thighL'] - H0)[None])[0].tolist(), hipR=to_unity((pivot['thighR'] - H0)[None])[0].tolist(),
               kneeL=to_unity((pivot['shinL'] - pivot['thighL'])[None])[0].tolist(),
               kneeR=to_unity((pivot['shinR'] - pivot['thighR'])[None])[0].tolist(),
               footL=feet['L'], footR=feet['R'], meshes=meshes)
    with open(os.path.join(OUT, 'Resources', 'rig.json'), 'w') as f:
        json.dump(rig, f, indent=1)
    with open(os.path.join(HERE, 'export_unity_data_log.txt'), 'w') as f:
        f.write('\n'.join(log) + '\n')
    print('\n'.join(l for l in log if not l.startswith('  ')))


if __name__ == '__main__':
    os.makedirs(os.path.join(OUT, 'Resources'), exist_ok=True)
    parse_gait()
    if '--gait-only' not in sys.argv:
        export_meshes()

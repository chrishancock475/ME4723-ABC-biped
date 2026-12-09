"""walk_history.py - one row per sequencer walking attempt (w N) in pc_controller/tests/logs_cam, from its serial log:
start readings, settings, what happened in step 1, outcome. Written 2026-12-07 for "what worked and what did not".
Usage: python analysis/walk_history.py [first stamp, default 20261205_19] > table; also writes analysis/walk_history.csv"""
import glob, re, os, sys, csv
import numpy as np
LOGS = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), 'pc_controller', 'tests', 'logs_cam')
KEYS = ['ch_r', 'ch_k', 'ch_mem', 'zero3', 'phi_fin', 'sq_phl', 'sq_phr', 'sq_lean', 'sq_lout', 'p_trim', 'ch_tol', 'sq_rate', 'fl_k']
first = sys.argv[1] if len(sys.argv) > 1 else '20261205_19'
rows = []
for log in sorted(glob.glob(os.path.join(LOGS, 'first_walk_2026*_serial.log'))):
    b = os.path.basename(log)[11:26]
    if b < first: continue
    ps = {}; tw = None; nreq = 0; ev = []; T = []; ktr = []; hold = []; ver = ''
    for line in open(log, errors='replace'):
        m = re.match(r'(\d+) ([<>]) (.*)', line.strip())
        if not m: continue
        t, d, s = int(m.group(1)) / 1000.0, m.group(2), m.group(3)
        if d == '>':
            mw = re.match(r'w (\d+)$', s)
            if mw and tw is None: tw = t; nreq = int(mw.group(1))
            mp = re.match(r'pset (\w+) (\S+)$', s)
            if mp and tw is None: ps[mp.group(1)] = mp.group(2)
        else:
            if s.startswith('ev ') and not s.startswith('ev up'): ev.append((t, s[3:]))
            mt = re.match(r'T([A-Z])(\d),(-?\d+),(-?\d+),(\d+)', s)
            if mt: T.append((t, mt.group(1), int(mt.group(3)) / 10.0, int(mt.group(4)) / 10.0, int(mt.group(5)) / 100.0))
            mk = re.match(r'pv k_trim (\S+)', s)
            if mk: ktr.append((t, float(mk.group(1))))
            mh = re.match(r'state HOLD.*pitch (\S+) deg, roll (\S+) deg', s)
            if mh: hold.append((t, float(mh.group(1)), float(mh.group(2))))
            mv = re.match(r'ver biped_walker \d+ (\w+)', s)
            if mv: ver = mv.group(1)
    if tw is None: continue
    r = dict(run=b, ver=ver, req=nreq)
    for k in KEYS: r[k] = ps.get(k, '')
    r['rest_p'] = hold[-1][1] if hold else ''
    kb = [k for t, k in ktr if t < tw]; r['ktrim_w'] = round(kb[-1], 2) if kb else ''
    Tb = [x for x in T if tw - 1.5 < x[0] < tw + 0.3]
    r['stand_p'] = round(float(np.mean([x[2] for x in Tb])), 1) if Tb else ''
    r['stand_r'] = round(float(np.mean([x[3] for x in Tb])), 1) if Tb else ''
    r['batt'] = Tb[-1][4] if Tb else ''
    st = [t for t, s in ev if s.startswith('seq step')]; ld = [t for t, s in ev if s.startswith('seq landed')]
    done = [s for t, s in ev if s.startswith('seq done')]; fall = [t for t, s in ev if s.startswith('locked fall')]
    r['steps'] = len(st); r['landed'] = len(ld); r['done'] = 1 if done else 0
    r['settle1'] = round(st[0] - tw, 1) if st else ''
    if st:
        t0 = st[0]; W = [x for x in T if t0 < x[0] < t0 + 4.0]
        r['carry_p'] = min([x[2] for x in W]) if W else ''; r['carry_r'] = max([x[3] for x in W], key=abs) if W else ''
        H = [x for x in T if t0 + 7.5 < x[0] < t0 + 8.6]; r['hold_p'] = round(float(np.mean([x[2] for x in H])), 1) if H else ''
        D = [x for x in T if t0 + 8.6 < x[0] < t0 + 11.0 and abs(x[2]) < 30]; r['xfer_p'] = min([x[2] for x in D]) if D else ''
    else: r['carry_p'] = r['carry_r'] = r['hold_p'] = r['xfer_p'] = ''
    if fall:
        tf = fall[0]; k = sum(1 for t in st if t <= tf); F = [x for x in T if tf - 0.6 < x[0] < tf + 0.1]
        r['fall'] = 'step %d +%.1fs %s' % (k, tf - st[k - 1] if k else tf - tw, ('back' if F and F[-1][2] < 0 else 'fwd') if F else '?')
    else: r['fall'] = ''
    if not st and not fall: r['fall'] = 'no step'
    rows.append(r)
cols = ['run', 'ver', 'req', 'steps', 'landed', 'done', 'fall', 'rest_p', 'ktrim_w', 'stand_p', 'stand_r', 'batt', 'settle1', 'carry_p', 'carry_r', 'hold_p', 'xfer_p'] + KEYS
w = csv.DictWriter(open(os.path.join(os.path.dirname(os.path.abspath(__file__)), 'walk_history.csv'), 'w', newline=''), cols); w.writeheader(); w.writerows(rows)
print(' '.join(cols[:17]) + ' | ' + ' '.join(KEYS))
for r in rows:
    print(' '.join(str(r[c]) if r[c] != '' else '-' for c in cols[:17]) + ' | ' + ' '.join('%s' % (r[k] if r[k] != '' else '-') for k in KEYS))

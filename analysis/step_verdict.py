"""step_verdict.py <first_walk_*_serial.log> - step 1 of a sequencer run against the nine steps that finished with the
working-walk settings (2026-12-05 22:27 to 12-06 23:53). Written 2026-12-07. The backward falls of 12-06/07 all start in the
finish move, 9 to 10 s after "ev seq step 1", as the weight comes onto the left leg; up to 8.5 s they look like good steps.
Pitch > 0 = torso forward. Bands = min..max of the good steps (5 Hz telemetry, mean over +-0.25 s)."""
import sys, re
import numpy as np
BANDS = [('standing trim at w [deg]', None, 0.07, 1.29), ('pitch  8.0 s (landing hold)', 8.0, -3.7, -2.1), ('pitch  9.0 s (finish starts)', 9.0, -4.6, -3.5),
         ('pitch  9.5 s', 9.5, -4.7, -3.9), ('pitch 10.0 s', 10.0, -5.6, -3.4), ('pitch 10.5 s', 10.5, -5.5, -3.2), ('roll   9.5 s', 9.5, -0.5, 0.0), ('roll  10.0 s', 10.0, -0.4, -0.1)]
t0 = tw = None; T = []; K = []; ev = []; z = {}
for line in open(sys.argv[1], errors='replace'):
    m = re.match(r'(\d+) ([<>]) (.*)', line.strip())
    if not m: continue
    t, d, s = int(m.group(1)) / 1000.0, m.group(2), m.group(3)
    if d == '>' and re.match(r'w \d+$', s) and tw is None: tw = t
    mz = re.match(r'pset (zero\d|phi_fin|sq_lout|ch_r) (\S+)', s) if d == '>' else None
    if mz and tw is None: z[mz.group(1)] = mz.group(2)
    if d == '<':
        if s.startswith('ev seq step 1') and t0 is None: t0 = t
        if s.startswith('ev '): ev.append(s[3:])
        mt = re.match(r'T[A-Z]\d,(-?\d+),(-?\d+),', s)
        if mt: T.append((t, int(mt.group(1)) / 10.0, int(mt.group(2)) / 10.0))
        mk = re.match(r'pv k_trim (\S+)', s)
        if mk: K.append((t, float(mk.group(1))))
T = np.array(T)
print('settings sent:', ' '.join('%s=%s' % kv for kv in sorted(z.items())))
if t0 is None: print('no step started:', [e for e in ev if not e.startswith('up')]); sys.exit()
out = 0
for name, g, lo, hi in BANDS:
    if g is None:
        kb = [k for t, k in K if t < tw]; v = kb[-1] if kb else float('nan')
    else:
        w = T[(T[:, 0] - t0 > g - 0.25) & (T[:, 0] - t0 <= g + 0.25)]; v = w[:, 2 if name.startswith('roll') else 1].mean() if len(w) else float('nan')
    ok = lo - 0.3 <= v <= hi + 0.3; out += (not ok) and not np.isnan(v)
    print('  %-30s %6.1f   good %5.1f .. %5.1f   %s' % (name, v, lo, hi, 'ok' if ok else ('-' if np.isnan(v) else 'OUTSIDE (%s)' % ('further back / left' if v < lo else 'further forward / right'))))
fell = any(e.startswith('locked fall') for e in ev); done = [e for e in ev if e.startswith('seq done')]
print('RESULT:', 'FELL' if fell else ('finished: ' + done[0] if done else 'no end event'), '| readings outside the good band:', out)

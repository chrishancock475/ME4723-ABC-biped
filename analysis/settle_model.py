"""settle_model.py - the settle between two steps, from the robot's own logs, and what faster settle laws would do.
Usage: python analysis/settle_model.py <first_walk output .txt with 'k_trim at' lines> ...   (runs made with --log-ktrim)
Each settle: knee trim and pitch at the landing and at the next step's start. The firmware's contact reading is
s = -3.49 x (ch_qs + k_trim - pitch) mm; the hold moves k_trim until s is within ch_tol of the standing side's target.
From the pairs: how much trim the hold really needed per mm of contact error at the landing (g, deg per mm; the kinematic
value 1 / 3.49 = 0.29 would hold only if the pitch did not move with the trim).
Then a one-line model of the hold, de/dt = -(1/g) dk/dt, is run for each measured settle with
  - the firmware's law, dk/dt = clamp(ch_k x e / 3.49, +-ch_r), at several ch_r and ch_k,
  - a predictive start: right after the tilt is quiet, move the trim by c x g0 x e (the model's answer) at RAMP deg/s, then
    the same hold.
The step still starts only when |e| <= ch_tol for sq_hold (0.5 s) and not before the tilt is quiet (0.7 s), as now: the laws
change how fast the contact gets there, not the condition for stepping."""
import sys, re, numpy as np
QS, TOL, HOLD, QUIET, TGT = 6.16, 2.5, 0.5, 0.7, {'L': -20.5, 'R': -23.5}
RAMP = 1.0


def settles(path):
    ev = []
    for line in open(path, errors='replace'):
        m = re.search(r'k_trim at\s+([\d.]+) s after w \((step|landed) (\d+)\s*(\w?)\): (-?[\d.]+), pitch ([-+][\d.]+)', line)
        if m: ev.append((m.group(2), int(m.group(3)), m.group(4), float(m.group(1)), float(m.group(5)), float(m.group(6))))
    out = []
    for i, e in enumerate(ev):
        if e[0] == 'landed' and i + 1 < len(ev) and ev[i + 1][0] == 'step':
            n = ev[i + 1]
            s0 = -3.49 * (QS + e[4] - e[5]); out.append(dict(step=n[1], side=n[2], t=n[3] - e[3], k0=e[4], k1=n[4], p0=e[5], p1=n[5], e0=s0 - TGT[n[2]]))
    return out


def sim(e0, g, chr_, chk, pred=0.0, g0=0.1, dt=0.01):
    """seconds from the landing to the step's start (lean not included)"""
    e, t, ok, ramp = e0, 0.0, 0.0, 0.0
    if pred: ramp = pred * g0 * e0                       # trim still to move by the predictive start [deg, signed]
    while t < 40:
        if t >= QUIET:
            if abs(ramp) > 1e-9: dk = np.sign(ramp) * min(RAMP * dt, abs(ramp)); ramp -= dk
            else: dk = np.clip(chk * e / 3.49, -chr_, chr_) * dt
            e -= dk / g
        ok = ok + dt if (abs(e) <= TOL and t >= QUIET - HOLD) else 0.0
        t += dt
        if ok >= HOLD and t >= QUIET: return t
    return np.nan


S = [dict(s, run=p[-22:-4]) for p in sys.argv[1:] for s in settles(p)]
print('%-20s %4s %4s | %6s %6s | %6s %6s | %7s %7s %6s' % ('run', 'step', 'side', 'k land', 'k step', 'p land', 'p step', 'e0 mm', 'dk deg', 'g'))
for s in S:
    s['dk'] = s['k1'] - s['k0']; s['g'] = s['dk'] / s['e0'] if abs(s['e0']) > 1 else np.nan   # dk = g x e0
    print('%-20s %4d %4s | %+6.2f %+6.2f | %+6.1f %+6.1f | %+7.1f %+7.2f %6.3f   settle %.1f s' % (s['run'], s['step'], s['side'], s['k0'], s['k1'], s['p0'], s['p1'], s['e0'], s['dk'], abs(s['g']), s['t'] - 0.7))
g = np.array([abs(s['g']) for s in S]); g0 = float(np.median(g))
print('\ntrim needed per mm of contact error at the landing: median %.3f deg/mm (%.3f to %.3f); kinematic 1/3.49 = 0.287' % (g0, g.min(), g.max()))
print('sign check: the trim moved the way the contact error asks (dk and e0 the same sign) in %d of %d settles' % (sum(s['dk'] * s['e0'] > 0 for s in S), len(S)))
meas = np.array([s['t'] - 0.7 for s in S])
print('\nmodel against the measured settles (ch_r 0.2, ch_k 0.2): measured mean %.1f s (%.1f..%.1f)' % (meas.mean(), meas.min(), meas.max()))
laws = [('ch_r 0.1 (last night)', dict(chr_=0.1, chk=0.2)), ('ch_r 0.2 (now)', dict(chr_=0.2, chk=0.2)), ('ch_r 0.5', dict(chr_=0.5, chk=0.2)), ('ch_r 1.0', dict(chr_=1.0, chk=0.2)),
        ('ch_r 1.0, ch_k 0.4', dict(chr_=1.0, chk=0.4)), ('predictive x0.7 + hold 0.2', dict(chr_=0.2, chk=0.2, pred=0.7, g0=g0)),
        ('predictive x1.0 + hold 0.2', dict(chr_=0.2, chk=0.2, pred=1.0, g0=g0)), ('predictive x1.0 + ch_r 0.5', dict(chr_=0.5, chk=0.2, pred=1.0, g0=g0))]
print('%-28s %8s %8s %8s   %s' % ('law', 'mean s', 'worst s', 'best s', 'with each settle\'s own g; then with g 30 % lower and 30 % higher than its own'))
for name, kw in laws:
    r = np.array([sim(s['e0'], abs(s['g']), **kw) for s in S]); lo = np.array([sim(s['e0'], abs(s['g']) * 0.7, **kw) for s in S]); hi = np.array([sim(s['e0'], abs(s['g']) * 1.3, **kw) for s in S])
    print('%-28s %8.1f %8.1f %8.1f   g -30 %%: mean %.1f worst %.1f | g +30 %%: mean %.1f worst %.1f' % (name, np.nanmean(r), np.nanmax(r), np.nanmin(r), np.nanmean(lo), np.nanmax(lo), np.nanmean(hi), np.nanmax(hi)))


# ---- PER-SIDE MEMORY (2026-12-06, overnight): the trim each side needed last time, put back at the landing ----
# The trim at a step's start repeats by side (right foot ahead about +0.4, left foot ahead about -0.7 in these runs), so the
# trim the hold found the last time THIS side was the standing side predicts what it will find now. Law: when the tilt is
# quiet after a landing, ramp k_trim to the remembered value for that side at RAMP deg/s, then the same hold. Steps 1 and 2
# of a run have no memory in that run: 'run' = memory from this run only (else the contact feed-forward x0.7), 'kept' = the
# memory also kept from the run before (the mean of the other runs' same step, as a stand-in for a value saved on the robot).
def steps_of(path):
    return {int(m.group(1)): float(m.group(2)) for m in (re.search(r'k_trim at\s+[\d.]+ s after w \(step (\d+)\s*\w?\): (-?[\d.]+)', l) for l in open(path, errors='replace')) if m}


def sim_mem(s, kmem, chr_=0.2, chk=0.2):
    g = abs(s['g']); e_after = (s['k1'] - kmem) * s['e0'] / s['dk']   # contact error left after the preload (dk = g x e0)
    t_ramp = abs(kmem - s['k0']) / RAMP
    return t_ramp + sim(e_after, g, chr_, chk) if abs(e_after) > TOL else max(QUIET + t_ramp, QUIET) + 0.0


K = {p[-22:-4]: steps_of(p) for p in sys.argv[1:]}
print('\ntrim at each step\'s start, by run: ' + '; '.join('%s: %s' % (r, ' '.join('%+.2f' % K[r][n] for n in sorted(K[r]))) for r in K))
rows = {'run': [], 'kept': []}
for s in S:
    k = K[s['run']]; n = s['step']
    others = [K[r][n] for r in K if r != s['run'] and n in K[r]]
    kept = k[n - 2] if n - 2 in k else (np.mean(others) if others else None)
    kept_all = np.mean(others) if others and n <= 2 else kept
    for name, km in (('run', k.get(n - 2)), ('kept', kept_all)):
        t = sim_mem(s, km) if km is not None else sim(s['e0'], abs(s['g']), 0.2, 0.2, pred=0.7, g0=g0)
        rows[name].append(t)
        s['mem_' + name] = (km, t)
print('%-20s %4s %4s | %7s | %8s %7s | %8s %7s' % ('run', 'step', 'side', 'k found', 'mem run', 'settle', 'mem kept', 'settle'))
for s in S:
    a, b = s['mem_run'], s['mem_kept']
    print('%-20s %4d %4s | %+7.2f | %8s %7.1f | %8s %7.1f' % (s['run'], s['step'], s['side'], s['k1'], '%+.2f' % a[0] if a[0] is not None else 'ff', a[1], '%+.2f' % b[0] if b[0] is not None else 'ff', b[1]))
for name in rows:
    r = np.array(rows[name]); print('memory (%s) + hold 0.2: mean %.1f s, worst %.1f s, best %.1f s' % (name, np.nanmean(r), np.nanmax(r), np.nanmin(r)))

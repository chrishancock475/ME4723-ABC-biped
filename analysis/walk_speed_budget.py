"""walk_speed_budget.py - where the time of a sequencer walk (w / w N) goes, and how still the robot is while it waits.
Usage: python analysis/walk_speed_budget.py <run> ...   run = a first_walk_*_serial.log or an app folder logs/walkseq_*
For every completed step: the settle before it (previous landing, or the w command, to the lean), the fixed parts
(lean 0.7 s, carry to the halt, balance sq_land, finish fin_s) and, from the tilt telemetry (pitch and roll, 6 to 8 Hz):
  - balance at the landing (the sq_land wait): how long after the halt the pitch and the roll stay within +-BAND of the value
    they end the wait at, and their range in the rest of the wait;
  - the settle: how long after the landing the tilt is quiet (pitch rate under RATE for 0.5 s, from the telemetry), against
    when the robot really started the next step: the rest is the wait for the contact hold (ch_tol / ch_r)."""
import sys, os, re, csv, glob
import numpy as np
LEAN, LAND, FIN = 0.7, 4.0, 3.0            # s: firmware lean, sq_land and fin_s of the runs of 2026-12-05
BAND, RATE = 1.0, 10.0                     # deg, deg/s


def load(run):
    ev, T = [], []
    if os.path.isdir(run):
        for line in open(os.path.join(run, 'run_log.txt'), errors='replace'):
            m = re.match(r'\s*([\d.]+)\s+< (ev seq \w+.*|ok w)\s*$', line)
            if m: ev.append((float(m.group(1)), m.group(2).strip()))
        for r in csv.DictReader(open(os.path.join(run, 'telemetry.csv'))):
            try: T.append((float(r['t_s']), float(r['pitch_deg']), float(r['roll_deg'])))
            except ValueError: pass
    else:
        for line in open(run, errors='replace'):
            m = re.match(r'(\d+) < (.*)$', line.strip())
            if not m: continue
            t, s = int(m.group(1)) / 1000.0, m.group(2)
            if s.startswith('ev seq') or s == 'ok w' or s.startswith('ev fall'): ev.append((t, s))
            m2 = re.match(r'T[A-Z]\d,(-?\d+),(-?\d+),', s)
            if m2: T.append((t, int(m2.group(1)) / 10.0, int(m2.group(2)) / 10.0))
    return ev, np.array(T)


def quiet_after(t, x, t0, t1, band):
    """seconds after t0 from which x stays within band of its mean over the last second before t1"""
    m = (t >= t0) & (t <= t1)
    if m.sum() < 4: return np.nan, np.nan
    tt, xx = t[m], x[m]; ref = xx[tt >= t1 - 1.0].mean(); bad = np.flatnonzero(np.abs(xx - ref) > band)
    return (tt[bad[-1] + 1] - t0 if len(bad) and bad[-1] + 1 < len(tt) else (0.0 if not len(bad) else t1 - t0)), ref


def rate_quiet(t, p, t0, t1):
    """seconds after t0 at which the pitch rate (telemetry differences, 3-sample mean) has been under RATE for 0.5 s"""
    m = (t >= t0) & (t <= t1)
    if m.sum() < 6: return np.nan
    tt, pp = t[m], p[m]; r = np.abs(np.gradient(pp, tt)); r = np.convolve(r, np.ones(3) / 3, 'same'); start = None
    for i in range(len(tt)):
        if r[i] < RATE:
            if start is None: start = tt[i]
            if tt[i] - start >= 0.5: return start - t0 + 0.5
        else: start = None
    return np.nan


rows = []
print('%-24s %4s %-5s | %6s %6s %6s | %-28s | %-30s' % ('run', 'step', 'leg', 'settle', 'quiet', 'carry', 'landing wait: quiet after, range later', 'finish move: pitch, roll range'))
for run in sys.argv[1:]:
    ev, T = load(run); t, p, r = T[:, 0], T[:, 1], T[:, 2]
    name = os.path.basename(os.path.normpath(run)).replace('first_walk_', '').replace('_serial.log', '')
    prev = [e[0] for e in ev if e[1] == 'ok w']; prev = prev[-1] if prev else None
    steps = [(e[0], e[1].split()) for e in ev if e[1].startswith('ev seq step')]
    lands = {int(e[1].split()[3]): e[0] for e in ev if e[1].startswith('ev seq landed')}
    for ts, w in steps:
        n = int(w[3]); leg = w[4] if len(w) > 4 else '?'
        if n not in lands: print('%-24s %4d %-5s | not completed' % (name, n, leg)); continue
        tl = lands[n]; settle = ts - LEAN - prev if prev is not None else np.nan
        q = rate_quiet(t, p, prev, ts - LEAN) if prev is not None else np.nan
        h0, h1 = tl - FIN - LAND, tl - FIN
        qp, _ = quiet_after(t, p, h0, h1, BAND); qr, _ = quiet_after(t, r, h0, h1, BAND); qh = max(qp, qr)
        m = (t >= h0 + 2.0) & (t <= h1); pr = np.ptp(p[m]) if m.any() else np.nan; rr = np.ptp(r[m]) if m.any() else np.nan
        mf = (t >= h1) & (t <= tl)
        print('%-24s %4d %-5s | %6.1f %6.1f %6.1f | %4.1f s, then pitch %.1f roll %.1f deg | pitch %+.1f..%+.1f roll %+.1f..%+.1f'
              % (name, n, leg, settle, q, tl - ts - LAND - FIN, qh, pr, rr, p[mf].min(), p[mf].max(), r[mf].min(), r[mf].max()))
        rows.append((n, settle, q, tl - ts - LAND - FIN, qh, pr, rr)); prev = tl
a = np.array(rows)
if len(a):
    f = a[a[:, 0] == 1]; l = a[a[:, 0] > 1]
    print('\n%d steps. Per step: settle %.1f s after a landing (%.1f..%.1f; first step after w %.1f) + lean %.1f + carry %.1f + landing wait %.1f + finish %.1f = %.1f s'
          % (len(a), np.nanmean(l[:, 1]), np.nanmin(l[:, 1]), np.nanmax(l[:, 1]), np.nanmean(f[:, 1]), LEAN, a[:, 3].mean(), LAND, FIN, np.nanmean(l[:, 1]) + LEAN + a[:, 3].mean() + LAND + FIN))
    print('tilt quiet after a landing (pitch rate under %g deg/s for 0.5 s): %.1f s mean, %.1f s worst; the settle then waits %.1f s more on average (the contact hold)'
          % (RATE, np.nanmean(l[:, 2]), np.nanmax(l[:, 2]), np.nanmean(l[:, 1] - l[:, 2])))
    print('landing wait (%.0f s): tilt within +-%.0f deg of its end value after %.1f s mean, %.1f s worst; in the last 2 s pitch moves %.1f deg (worst %.1f), roll %.1f (worst %.1f)'
          % (LAND, BAND, np.nanmean(a[:, 4]), np.nanmax(a[:, 4]), np.nanmean(a[:, 5]), np.nanmax(a[:, 5]), np.nanmean(a[:, 6]), np.nanmax(a[:, 6])))

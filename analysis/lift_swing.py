# lift_swing.py - how far the pitch swings after each lift in simulated step runs, and where the standing foot's contact
# goes on its tab meanwhile. For comparing lift speeds (run_ls1.ps1): the robot falls off the tab in the first second
# after the lift, and the sim's pass / fail has not predicted that, so the size of the swing is what is compared.
#   python analysis/lift_swing.py <run folder> [...]  [--tab -26.9,14.7] [--win 1.5]
import sys, os, argparse, numpy as np
ap = argparse.ArgumentParser(); ap.add_argument('runs', nargs='+'); ap.add_argument('--tab', default='-26.9,14.7'); ap.add_argument('--win', type=float, default=1.5)
a = ap.parse_args(); t0, t1 = [float(x) for x in a.tab.split(',')]
print('| Run | Lift at [s] | Stance | Pitch at lift [deg] | Pitch range in %.1f s after [deg] | Swing p-p [deg] | Contact range one-foot [mm] | Worst margin to a tab end [mm] |' % a.win)
print('|---|---|---|---|---|---|---|---|')
for r in a.runs:
    f = os.path.join(r, 'motion.csv')
    if not os.path.isfile(f): print('| %s | no motion.csv |' % os.path.basename(r)); continue
    d = np.genfromtxt(f, delimiter=',', names=True)
    t = d['t_s']; L = d['loadL_BW']; R = d['loadR_BW']
    for leg, own, oth, arc in (('R', R, L, 'arcR_mm'), ('L', L, R, 'arcL_mm')):
        one = (oth < 0.02) & (own > 0.5)                       # this leg carries the robot alone
        e = np.flatnonzero(np.diff(one.astype(int)) == 1)
        for i in e:
            if i + 1 < len(t) and t[i] > 1.0:
                j = np.flatnonzero((t >= t[i]) & (t <= t[i] + a.win) )
                k = np.flatnonzero(~one[i + 1:]); end = i + 1 + (k[0] if len(k) else len(t) - i - 2)
                if t[end] - t[i] < 0.3: continue               # a bounce, not a lift
                p = d['pitch_deg'][j]; c = d[arc][i + 1:end]; c = c[~np.isnan(c)]
                mar = min(c.min() - t0, t1 - c.max()) if len(c) else float('nan')
                print('| %s | %.2f | %s | %+.1f | %+.1f to %+.1f | %.1f | %+.1f to %+.1f | %+.1f |' % (os.path.basename(r), t[i], leg, p[0], p.min(), p.max(), np.ptp(p), c.min() if len(c) else float('nan'), c.max() if len(c) else float('nan'), mar))

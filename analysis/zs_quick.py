"""zs_quick.py <prefix> - quick read of a sim batch (results_physics/<prefix>_*/motion.csv): when and which way each run
falls (|pitch| or |roll| over 25 deg), the pitch and roll just before, and the range of pitch while it is up.
Not a pass/fail score: score_seq.py and check_leg_contact.py do that. 2026-12-07."""
import sys, glob, os, csv
import numpy as np
pre = sys.argv[1]; base = os.path.join(os.path.dirname(os.path.abspath(__file__)), 'results_physics')
print('%-10s %6s %-9s %7s %7s  %s' % ('case', 't_end', 'fall', 'pitch', 'roll', 'pitch range while up / stance at fall'))
for d in sorted(glob.glob(os.path.join(base, pre + '_*'))):
    f = os.path.join(d, 'motion.csv')
    if not os.path.exists(f): print(os.path.basename(d)[len(pre) + 1:], 'no motion.csv'); continue
    R = list(csv.DictReader(open(f))); g = lambda k: np.array([float(r[k]) if r[k] not in ('NaN', '') else np.nan for r in R])
    t, p, ro, fl, fr = g('t_s'), g('pitch_deg'), g('roll_deg'), g('FzL_BW'), g('FzR_BW')
    bad = np.where((np.abs(p) > 25) | (np.abs(ro) > 25))[0]
    if len(bad):
        i = bad[0]; j = max(0, np.searchsorted(t, t[i] - 1.0))
        way = 'back' if p[i] < -25 else 'fwd' if p[i] > 25 else 'side'
        print('%-10s %6.1f %-9s %7.1f %7.1f  %.1f..%.1f  1 s before: pitch %.1f roll %.1f FzL %.2f FzR %.2f' % (
            os.path.basename(d)[len(pre) + 1:], t[-1], '%s@%.1f' % (way, t[i]), p[i], ro[i], np.nanmin(p[:j + 1]), np.nanmax(p[:j + 1]), p[j], ro[j], fl[j], fr[j]))
    else:
        print('%-10s %6.1f %-9s %7.1f %7.1f  %.1f..%.1f' % (os.path.basename(d)[len(pre) + 1:], t[-1], 'up', p[-1], ro[-1], np.nanmin(p), np.nanmax(p)))

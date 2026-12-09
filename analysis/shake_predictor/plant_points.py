# plant_points.py - one point of the robot's response per recording: pitch rate per degree of stance-knee correction at
# the frequency the knee shakes at. Only recordings with a clear single shake line are kept.
import sys, os, glob, numpy as np
from phasors import load, phasor
rows = []
for f in sorted(glob.glob(sys.argv[1])):
    try: d = load(f)
    except Exception: continue
    if 'state' not in d.dtype.names or len(d) < 120: continue
    m = (d['state'] == 'RUN') & (np.abs(d['pitch_deg']) < 6) & (d['gain'] >= 0.99)
    for seg_end in [np.where(m)[0]]:
        if len(seg_end) < 120: continue
        i = seg_end[-150:] if len(seg_end) > 150 else seg_end      # the last 1.5 s of balancing
        if np.any(np.diff(i) != 1): continue
        t = d['t_s'][i]; rate = d['rate_dps'][i]
        st = 'R' if np.std(d['duRk'][i]) > np.std(d['duLk'][i]) else 'L'
        kn = d['du' + st + 'k'][i]; hp = d['du' + st + 'h'][i]
        if np.std(kn) < 1.0: continue
        fr = np.arange(3.0, 12.0, 0.02); a = [abs(phasor(t, kn, g)) for g in fr]; f0 = fr[int(np.argmax(a))]
        K = phasor(t, kn, f0); R = phasor(t, rate, f0); H = phasor(t, hp, f0); P = phasor(t, d['pitch_deg'][i], f0)
        resid = np.std(kn - np.polyval(np.polyfit(t, kn, 1), t)) ; frac = abs(K) / (np.sqrt(2) * resid)
        if frac < 0.8: continue
        G = R / (-K)          # sim sign: du_s = -du (team)
        rows.append((f0, abs(G), np.degrees(np.angle(G)), abs(H / K), np.degrees(np.angle(H / K)), abs(K), frac, st, os.path.basename(f)[11:26]))
for r in sorted(rows): print('%.2f Hz  |rate/knee| %5.1f /s  phase %+6.1f  hip/knee %.2f at %+6.1f  knee amp %4.1f deg  purity %.2f  %s %s' % r)

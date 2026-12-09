# robustness.py - does the predictor still stop the shake when its two numbers (c, delay) are wrong, and on a robot
# that differs from the fitted one? Robot model made a little livelier than fitted (c 0.25) so that it shakes by itself.
import numpy as np, loop_sim as L
def pp(o, a, b, col=3):
    t = o[:, 0]; m = (t >= a) & (t < b); return np.ptp(o[m, col])
base = dict(c=0.25, Td=0.014, T=8.0, noise=3.0)
o = L.run(**base); print('no predictor: knee p-p 6-8 s %.1f deg, pitch p-p %.2f deg' % (pp(o, 6, 8), pp(o, 6, 8, 1)))
print('\nknee p-p in the last 2 s [deg] (robot c 0.25, delay 14 ms, gyro noise 3 deg/s rms)\npred c \ delay  ' + ''.join('%7d ms' % d for d in (0, 5, 10, 14, 20, 30)))
for pc in (0.08, 0.12, 0.17, 0.21, 0.25, 0.30, 0.40):
    print('   %.2f        ' % pc + ''.join('%10.1f' % pp(L.run(pred_c=pc, pred_td=d/1000, **base), 6, 8) for d in (0, 5, 10, 14, 20, 30)))
print('\nother robots, predictor c 0.21 / 14 ms:  knee p-p last 2 s without -> with')
for lab, kw in [('delay 8 ms', dict(Td=0.010)), ('delay 25 ms', dict(Td=0.025)), ('c 0.35', dict(c=0.35)), ('c 0.15', dict(c=0.15)),
                ('servo 12 Hz lag, c 0.4, 10 ms', dict(c=0.4, Td=0.010, servo_hz=12)), ('notch back at 28 Hz', dict(notch=(28, 2.5))),
                ('k_scale 1.0', dict(kscale=1.0)), ('static gain -0.8', dict(gam=-0.8)), ('static gain -0.2', dict(gam=-0.2))]:
    b = dict(base); b.update(kw)
    print('  %-32s %6.1f -> %5.1f' % (lab, pp(L.run(**b), 6, 8), pp(L.run(pred_c=0.21, pred_td=0.014, **b), 6, 8)))
print('\na 2 deg push at t = 0 (no noise): pitch p-p in 0-1 s / 1-2 s / 2-4 s')
for lab, kw in [('now', {}), ('k_knee 0.5', dict(kknee=0.5)), ('predictor 0.21 / 14 ms', dict(pred_c=0.21))]:
    o = L.run(c=0.21, Td=0.014, T=6, **kw); print('  %-24s %.2f / %.2f / %.2f deg, knee p-p 2-4 s %.2f' % (lab, pp(o, 0, 1, 1), pp(o, 1, 2, 1), pp(o, 2, 4, 1), pp(o, 2, 4)))

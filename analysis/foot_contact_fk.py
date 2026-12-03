"""foot_contact_fk.py - forward displacement (forward kinematics) analysis: from the IMU's pitch and roll and the four joint
angles, where is each foot's sole against the floor, and when does the lifted foot reach the ground? (2026-12-02)

Input: a CSV with the columns pitch_deg, roll_deg, qLh, qLk, qRh, qRk [deg]:
  - a robot flight recording (pc_controller/tests/logs_cam/*_bb.csv), or
  - a sim run's trace.csv (analysis/results_physics/<run>/trace.csv), which also has loadL_BW / loadR_BW: the true foot
    loads, used here to check the method.

Geometry (as built, 105-J; the print file's own numbers):
  thigh 100 mm, shin 100 mm, sole R 200 mm centred 200 mm above the sole on the shin line (= the hip when the knee is straight),
  sole arc -46.6 .. +46.6 mm (+ = toe), 25 mm wide, its centre line 43.5 mm from the robot's midline (31 to 56 mm);
  inward tab from the sole's inner edge to 19.4 mm past the midline, arc -22.9 .. +18.7 mm (--tab for 105-L: -25 17 mirrored).
Angles: q hip and q hip + q knee are the thigh's and the shin's angles from the torso's down axis, + = the far end forward;
pitch + = torso top forward; roll - = left side down (the recorder's signs; checked on the sim: see --check).

Method: every point of both soles and tabs is placed in the torso frame and turned by the pitch; the lowest point of each
foot gives how far that sole is below its hip (side view). Roll: on one leg the torso sags toward the lifted side (the hips
give sideways), so the lifted side's hip is lower by lever x sin(roll); a rigid-hip model put the lifted foot 10 to 20 mm
too high. The floor is taken at the lower foot (that foot stands); the other foot's height above it is its CLEARANCE.
Contact is called when the clearance is under --thr mm. It also gives where on the sole each foot touches.
Checked against the sim's true foot loads (--check; batches tl1 / ts1, two-step runs): with lever 60 mm and thr 3 mm it
agrees 95 to 99 % of the time and the hip height is right within 1 mm rms.
Limits: geometry only, with commanded angles and no joint play (1 deg of play at the hip moves a foot about 3 mm); it says
where the foot IS against a standing foot, so it cannot see a foot that is down but carries nothing, or a robot in the air.

  python analysis/foot_contact_fk.py <csv> [--thr 3] [--lever 60] [--tab -22.9 18.7] [--check] [--out file.csv]
"""
import argparse, csv, math, os, sys
import numpy as np

LTH, LSH, R = 100.0, 100.0, 200.0
SOLE_S = (-46.6, 46.6)
Y_SOLE = (31.0, 56.0)       # lateral, from the midline, outward +
Y_TAB = (-19.4, 31.0)


def foot_points(tab):
    """(s [mm along the sole], y [mm from the midline, outward +]) of the sole's and the tab's edge lines"""
    s1 = np.arange(SOLE_S[0], SOLE_S[1] + 0.01, 0.4)
    s2 = np.arange(tab[0], tab[1] + 0.01, 0.4)
    s = np.concatenate([s1, s1, s2, s2])
    y = np.concatenate([np.full_like(s1, Y_SOLE[0]), np.full_like(s1, Y_SOLE[1]), np.full_like(s2, Y_TAB[0]), np.full_like(s2, Y_TAB[1])])
    return s, y


def foot_low(qh, qk, pitch, roll, side, s, y):
    """lowest point of one foot: depth below the hip line [mm], and its s and y. side +1 = left, -1 = right. Angles in rad."""
    a, b = qh, qh + qk
    cx = LTH * np.sin(a) + (LSH - R) * np.sin(b)
    cz = -LTH * np.cos(a) - (LSH - R) * np.cos(b)
    g = s / R
    px = cx[:, None] + R * np.sin(b[:, None] + g[None, :])
    pz = cz[:, None] - R * np.cos(b[:, None] + g[None, :])
    zw = -px * np.sin(pitch)[:, None] + pz * np.cos(pitch)[:, None]          # pitch: top forward
    zw = zw * np.cos(roll)[:, None] + (side * y)[None, :] * np.sin(roll)[:, None]   # roll -: left side down
    i = np.argmin(zw, axis=1)
    k = np.arange(len(i))
    return -zw[k, i], s[i], y[i]


def analyse(rows, tab_l, tab_r, thr, lever=60.0):
    f = lambda c: np.array([float(r[c]) for r in rows])
    d2r = math.pi / 180
    pitch, roll = f('pitch_deg') * d2r, f('roll_deg') * d2r
    zero = np.zeros_like(roll)
    sL, yL = foot_points(tab_l)
    sR, yR = foot_points(tab_r)
    dL, cL, lL = foot_low(f('qLh') * d2r, f('qLk') * d2r, pitch, zero, +1, sL, yL)   # side view: depth of each sole below its hip
    dR, cR, lR = foot_low(f('qRh') * d2r, f('qRk') * d2r, pitch, zero, -1, sR, yR)
    # roll: the torso sags toward the side that is not carried (roll - = right side down), which lowers that hip
    dL = dL + lever / 2 * np.sin(roll)
    dR = dR - lever / 2 * np.sin(roll)
    hip = np.maximum(dL, dR)
    return dict(t=f('t_s'), clrL=hip - dL, clrR=hip - dR, sL=cL, sR=cR, yL=lL, yR=lR, hip=hip,
                onL=(hip - dL) < thr, onR=(hip - dR) < thr)


def events(t, on):
    ev = []
    for i in range(1, len(on)):
        if on[i] != on[i - 1]:
            ev.append((t[i], 'down' if on[i] else 'up'))
    return ev


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument('csv')
    ap.add_argument('--thr', type=float, default=3.0, help='clearance under which a foot counts as on the ground [mm]')
    ap.add_argument('--tab', type=float, nargs=2, default=[-22.9, 18.7], help="the left tab's arc range [mm]; the right is the same unless --tab-r")
    ap.add_argument('--tab-r', type=float, nargs=2, default=None)
    ap.add_argument('--lever', type=float, default=60.0, help='sideways lever of the roll [mm]: the hip of the unloaded side drops by lever x sin(roll) against the other (60 fits the sim; 0 = side view only)')
    ap.add_argument('--check', action='store_true', help='compare with loadL_BW / loadR_BW in the file (sim trace.csv)')
    ap.add_argument('--load', type=float, default=0.05, help='--check: a foot carrying more than this [body weights] is on the ground')
    ap.add_argument('--out', default=None, help='write t, clearances and contact positions to this CSV')
    a = ap.parse_args()
    rows = list(csv.DictReader(open(a.csv)))
    rows = [r for r in rows if r.get('qLh') not in (None, '', 'NaN')]
    res = analyse(rows, a.tab, a.tab_r or a.tab, a.thr, a.lever)
    t = res['t']
    print(a.csv)
    print('%d samples, %.2f s; contact when the clearance is under %.1f mm' % (len(t), t[-1] - t[0], a.thr))
    for F in 'LR':
        c = res['clr' + F]
        print('foot %s: on the ground %4.1f %% of the time, largest clearance %5.1f mm at t = %.2f s' % (F, 100 * res['on' + F].mean(), c.max(), t[c.argmax()]))
    for F in 'LR':
        for te, kind in events(t, res['on' + F]):
            i = int(np.searchsorted(t, te))
            print('  t = %6.2f s  foot %s %-4s  contact %+6.1f mm on the sole, %5.1f mm from the midline; pitch %+5.1f roll %+5.1f' % (
                te, F, kind, res['s' + F][i], res['y' + F][i], float(rows[i]['pitch_deg']), float(rows[i]['roll_deg'])))
    if a.check:
        if 'loadL_BW' not in rows[0]:
            sys.exit('--check needs loadL_BW / loadR_BW (a sim trace.csv)')
        print('check against the true foot loads (on the ground = more than %.2f body weights):' % a.load)
        for F in 'LR':
            true = np.array([float(r['load%s_BW' % F]) for r in rows]) > a.load
            on = res['on' + F]
            agree = (true == on).mean()
            miss = (true & ~on).mean(); false = (~true & on).mean()
            # timing of each true touch-down against the nearest predicted one
            td = [te for te, k in events(t, true) if k == 'down']
            pd = np.array([te for te, k in events(t, on) if k == 'down'])
            td = [x for i, x in enumerate(td) if i == 0 or x - td[i - 1] > 0.3]      # skip the chatter
            err = [float(pd[np.abs(pd - x).argmin()] - x) for x in td[1:]] if len(pd) else []   # td[0] is the start of the run
            c_air = res['clr' + F][~true]
            print('  foot %s: agrees %5.1f %% of the time (loaded but called up %4.1f %%, unloaded but called down %4.1f %%); '
                  'clearance while truly in the air: median %.1f mm, max %.1f mm' % (F, 100 * agree, 100 * miss, 100 * false,
                  float(np.median(c_air)) if len(c_air) else float('nan'), float(c_air.max()) if len(c_air) else float('nan')))
            if err:
                print('          touch-downs: %d, predicted minus true: %s s' % (len(err), ' '.join('%+.2f' % e for e in err)))
    if a.out:
        with open(a.out, 'w', newline='') as fh:
            w = csv.writer(fh)
            w.writerow(['t_s', 'clearL_mm', 'clearR_mm', 'contactL_mm', 'contactR_mm', 'latL_mm', 'latR_mm', 'hip_height_mm', 'onL', 'onR'])
            for i in range(len(t)):
                w.writerow(['%.3f' % t[i], '%.2f' % res['clrL'][i], '%.2f' % res['clrR'][i], '%.1f' % res['sL'][i], '%.1f' % res['sR'][i],
                            '%.1f' % res['yL'][i], '%.1f' % res['yR'][i], '%.2f' % res['hip'][i], int(res['onL'][i]), int(res['onR'][i])])
        print('written:', a.out)


if __name__ == '__main__':
    main()

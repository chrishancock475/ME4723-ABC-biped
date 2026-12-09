# loop_sim.py - the one-leg hold as a closed loop: the firmware's balance controller (biped_walker.ino + Gait.h, 200 Hz)
# against a small model of the robot fitted to the recorded shake (plant_points.py):
#   pitch = slow rocker part + c * (stance-knee correction, Td late)        c = +0.21, Td = 14 ms (sim sign of the correction)
# With pred on, the firmware takes its own predicted share out of the measured pitch and rate before the filters.
import re, sys, numpy as np
FS = 200.0; DT = 1 / FS
def biquad_lp(fc):
    w = 2*np.pi*fc/FS; c = np.cos(w); al = np.sin(w)/1.41421356; a0 = 1 + al
    return [(1-c)/2/a0, (1-c)/a0, (1-c)/2/a0, -2*c/a0, (1-al)/a0]
def biquad_notch(f0, q):
    w = 2*np.pi*f0/FS; c = np.cos(w); al = np.sin(w)/(2*q); a0 = 1 + al
    return [1/a0, -2*c/a0, 1/a0, -2*c/a0, (1-al)/a0]
class Bq:
    def __init__(s, co): s.b0, s.b1, s.b2, s.a1, s.a2 = co; s.z1 = s.z2 = 0.0
    def step(s, x):
        y = s.b0*x + s.z1; s.z1 = s.b1*x - s.a1*y + s.z2; s.z2 = s.b2*x - s.a2*y; return y
def load_K(ik=48, f='../../firmware/biped_walker/gait_tables_walk_Bd48.h'):
    s = open(f).read(); i = s.index('LQR_K['); body = s[s.index('{', i):]
    n = [float(x) for x in re.findall(r'-?\d+\.\d+(?:e[-+]?\d+)?', body)[:64*40]]
    return np.array(n).reshape(64, 4, 10)[ik]
def run(T=6.0, c=0.21, Td=0.014, servo_hz=0.0, gam=-0.46, kscale=0.75, kknee=1.0, notch=(5.45, 2.0), lp=8.0,
        pred_c=0.0, pred_td=0.014, pred_hz=0.0, kick=2.0, noise=0.0, seed=1, umax=25.0):
    K = load_K(); rng = np.random.default_rng(seed)
    w0 = 2*np.pi/1.4; z0 = 0.01; wn = 37.69911; ze = 0.8; TAU = 0.01
    n = int(T*FS); N = 4                                  # plant substeps per control tick
    th = 0.0; thd = np.radians(kick)*w0                   # slow part, kicked
    qa = 0.0; qad = 0.0                                   # the knee correction the leg really makes
    hist = [0.0]*400; ph = [0.0]*400                      # command history (plant delay), and the firmware's own
    qO = np.zeros(4); qdO = np.zeros(4); pF = rF = 0.0
    n1 = Bq(biquad_notch(*notch)) if notch[0] > 0 else None; l1 = Bq(biquad_lp(lp)) if lp > 0 else None
    pm = pmd = 0.0; pself_prev = 0.0; out = []
    prev_pitch = 0.0
    for i in range(n):
        # ---- robot: 50 Hz frames (the command is taken every 4th tick), then Td, then an optional servo lag
        if i % 4 == 0: frame = hist[-1]
        d = Td - 0.010                                     # the frame hold is 10 ms of delay on average already
        k = max(0, int(round(d*FS*N)))
        for _ in range(N):
            ph.append(frame); cmd = ph[-1-k]
            if servo_hz > 0:
                ws = 2*np.pi*servo_hz; qadd = ws*ws*(cmd - qa) - 2*0.8*ws*qad; qad += DT/N*qadd; qa += DT/N*qad
            else: qa = cmd
            thdd = -w0*w0*(th - gam*qa) - 2*z0*w0*thd; thd += DT/N*thdd; th += DT/N*thd
        pitch = th + c*qa; rate = (pitch - prev_pitch)/DT + np.radians(noise)*rng.standard_normal(); prev_pitch = pitch
        # ---- firmware
        ps = 0.0; rs = 0.0
        if pred_c != 0:
            kk = pred_td*FS; k0 = int(kk); fr = kk - k0
            dl = lambda j: hist[-1-j] if j < len(hist) else 0.0
            raw = (1-fr)*dl(k0) + fr*dl(k0+1)
            if pred_hz > 0:
                wp = 2*np.pi*pred_hz; a = wp*wp*(raw - pm) - 2*0.8*wp*pmd; pmd += DT*a; pm += DT*pmd
            else: pm = raw
            ps = pred_c*pm; rs = (ps - pself_prev)/DT; pself_prev = ps
        pF += DT*((pitch - ps) - pF)/TAU
        r = rate - rs
        if n1: r = n1.step(r)
        if l1: r = l1.step(r)
        rF += DT*(r - rF)/TAU
        x = np.r_[pF, rF, qO - 0, qdO - 0]                 # plan = 0: the hold pose, corrections only
        du = -(K @ x)*kscale; du[1] *= kknee; du[3] *= kknee
        du = np.clip(du, -np.radians(umax), np.radians(umax))
        qdd = wn*wn*(du - qO) - 2*ze*wn*qdO; qdO = qdO + DT*qdd; qO = qO + DT*qdO
        hist.append(du[3])                                 # the standing (right) knee
        out.append((i*DT, np.degrees(pitch), np.degrees(rate), np.degrees(du[3]), np.degrees(du[2])))
    return np.array(out)
def summary(o, label):
    t = o[:, 0]; m = t > t[-1] - 2.0; kn = o[m, 3]
    Y = np.abs(np.fft.rfft((kn - kn.mean())*np.hanning(m.sum()))); fr = np.fft.rfftfreq(m.sum(), DT); f0 = fr[np.argmax(Y[1:]) + 1]
    e = o[t < 1.0, 3]; print('%-46s knee p-p first 1 s %6.2f, last 2 s %6.2f deg, pitch p-p last 2 s %5.2f, line %4.1f Hz' % (label, np.ptp(e), np.ptp(kn), np.ptp(o[m, 1]), f0))
if __name__ == '__main__':
    summary(run(), 'as on the robot (notch 5.45)')
    summary(run(notch=(28, 2.5)), 'notch 28')
    summary(run(notch=(7.4, 2.0)), 'notch 7.4')
    summary(run(pred_c=0.21), 'predictor, exact model')

# ctrl_resp.py - the firmware controller alone: knee correction per unit pitch rate at one frequency (sim sign), to
# compare with what the recorder shows (du knee against the rate) and to get the loop gain with the fitted plant.
import numpy as np, loop_sim as L
def C(f, notch=(5.45, 2.0), lp=8.0, kscale=0.75, amp=1.0):
    K = L.load_K(); wn = 37.69911; ze = 0.8; TAU = 0.01; DT = L.DT
    qO = np.zeros(4); qdO = np.zeros(4); pF = rF = 0.0
    n1 = L.Bq(L.biquad_notch(*notch)) if notch[0] > 0 else None; l1 = L.Bq(L.biquad_lp(lp)) if lp > 0 else None
    w = 2*np.pi*f; n = int(6/DT); t = np.arange(n)*DT; rate = np.radians(amp)*w*np.cos(w*t); pitch = np.radians(amp)*np.sin(w*t); kn = np.zeros(n)
    for i in range(n):
        pF += DT*(pitch[i] - pF)/TAU; r = rate[i]
        if n1: r = n1.step(r)
        if l1: r = l1.step(r)
        rF += DT*(r - rF)/TAU
        du = -(K @ np.r_[pF, rF, qO, qdO])*kscale
        qdd = wn*wn*(du - qO) - 2*ze*wn*qdO; qdO = qdO + DT*qdd; qO = qO + DT*qdO; kn[i] = du[3]
    m = t > 3; A = np.c_[np.cos(w*t[m]), np.sin(w*t[m])]
    a = np.linalg.lstsq(A, kn[m], rcond=None)[0]; b = np.linalg.lstsq(A, rate[m], rcond=None)[0]
    return (a[0] - 1j*a[1])/(b[0] - 1j*b[1])
if __name__ == '__main__':
    pts = [(4.64, 5.1, 62.7, 28), (5.50, 7.5, 73.7, 28), (6.83, 10.3, 44.3, 5.45), (7.22, 9.75, 56.6, 5.45)]
    for f, g, ph, nf in pts:
        c = C(f, notch=(nf, 2.5 if nf == 28 else 2.0)); G = g*np.exp(1j*np.radians(ph))
        print('%.2f Hz notch %5.2f: controller %.3f s at %+6.1f deg; robot %.1f /s at %+5.1f; loop gain %.2f at %+6.1f deg' % (f, nf, abs(c), np.degrees(np.angle(c)), g, ph, abs(c*G), np.degrees(np.angle(c*G))))

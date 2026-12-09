# phasors.py - amplitude and phase of pitch, pitch rate and the balance corrections at the shake frequency in recorded holds
import sys, numpy as np
ARGS = sys.argv[1:] if __name__ == "__main__" else []
def load(f):
    d = np.genfromtxt(f, delimiter=',', names=True, dtype=None, encoding='utf8')
    return d
def phasor(t, y, f):
    y = y - np.polyval(np.polyfit(t, y, 1), t)
    A = np.c_[np.cos(2*np.pi*f*t), np.sin(2*np.pi*f*t)]
    c, *_ = np.linalg.lstsq(A, y, rcond=None)
    return c[0] - 1j*c[1]            # y ~ Re(P e^{jwt})
for f in ARGS:
    d = load(f); t = d['t_s']
    m = (d['state'] == 'RUN')
    t = t[m]; rate = d['rate_dps'][m]
    Y = np.fft.rfft((rate - rate.mean())*np.hanning(len(rate))); fr = np.fft.rfftfreq(len(rate), np.median(np.diff(t)))
    k = np.argmax(np.abs(Y[(fr > 3)])) + np.sum(fr <= 3); f0 = fr[k]
    best = max(np.arange(f0-0.4, f0+0.4, 0.02), key=lambda g: abs(phasor(t, rate, g))); f0 = best
    print(f.split('_')[-2], 'f0 %.2f Hz, n %d, dt %.4f' % (f0, len(t), np.median(np.diff(t))))
    R = phasor(t, rate, f0)
    for n in ['pitch_deg', 'rate_dps', 'duRk', 'duRh', 'duLk', 'duLh', 'qRk', 'qRh']:
        P = phasor(t, d[n][m], f0)
        print('  %-9s amp %7.2f  phase vs rate %+7.1f deg' % (n, abs(P), np.degrees(np.angle(P/R))))

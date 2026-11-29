"""bb_spectrum.py <recording _bb.csv> [more ...]  - what shakes in a flight recording, and at what frequency?

For each 100 Hz flight recording (bb_fetch: pitch, roll, gyro pitch rate, the four commanded joint angles q and the
four balance corrections du) this prints, for the part of the recording in one state (the longest run of RUN or HOLD):
  the size of each signal (peak to peak, standard deviation) and its strongest line between 0.5 and 50 Hz;
  how the corrections sit against the pitch at the pitch's own strongest frequency (size per degree, phase lead).
Use: constant q and du with a moving gyro = the servos or the structure shake by themselves;
     du moving at the same frequency as the pitch = the balance loop is part of it.
"""
import csv
import sys

import numpy as np

SIG = ("pitch_deg", "roll_deg", "rate_dps", "qLh", "qLk", "qRh", "qRk", "duLh", "duLk", "duRh", "duRk")


def line(x, fs=100.0, lo=0.5, hi=50.0):
    x = np.asarray(x, float); x = x - np.polyval(np.polyfit(np.arange(len(x)), x, 1), np.arange(len(x)))
    n = len(x); w = np.hanning(n); X = np.fft.rfft(x * w); f = np.fft.rfftfreq(n, 1 / fs)
    a = 2 * np.abs(X) / w.sum(); m = (f >= lo) & (f <= hi)
    k = np.flatnonzero(m)[a[m].argmax()]
    return f[k], a[k], X[k]


def main():
    for path in sys.argv[1:]:
        R = list(csv.DictReader(open(path)))
        st = [r["state"] for r in R]
        best = (0, 0, 0)                      # longest run of one state
        i = 0
        while i < len(st):
            j = i
            while j < len(st) and st[j] == st[i]:
                j += 1
            if j - i > best[0] and st[i] in ("RUN", "HOLD"):
                best = (j - i, i, j)
            i = j
        n, i0, i1 = best
        if n < 64:
            print(f"{path}: no stretch of RUN or HOLD long enough"); continue
        D = {k: np.array([float(r[k]) for r in R[i0:i1]]) for k in SIG if k in R[0]}
        print(f"{path}\n  {st[i0]} for {n / 100:.2f} s, gain {R[i0].get('gain', '?')}")
        for k in SIG:
            if k not in D:
                continue
            f, a, _ = line(D[k])
            print(f"  {k:10s} p-p {np.ptp(D[k]):7.2f}  sd {D[k].std():6.2f}   strongest line {f:5.1f} Hz, amplitude {a:6.2f}")
        fp, ap, Xp = line(D["pitch_deg"], lo=0.5, hi=20)
        x = np.arange(n); w = np.hanning(n); f = np.fft.rfftfreq(n, 0.01); k = np.abs(f - fp).argmin()
        print(f"  at the pitch's strongest line ({fp:.1f} Hz, {ap:.2f} deg):")
        for kk in ("duLh", "duLk", "duRh", "duRk", "rate_dps"):
            y = D[kk] - np.polyval(np.polyfit(x, D[kk], 1), x); Y = np.fft.rfft(y * w)[k]
            g = np.abs(Y) / max(np.abs(Xp), 1e-12); ph = np.degrees(np.angle(Y / Xp))
            print(f"    {kk:9s} {g:6.2f} per deg of pitch, phase {ph:+6.0f} deg (+ = leads the pitch)")


if __name__ == "__main__":
    main()

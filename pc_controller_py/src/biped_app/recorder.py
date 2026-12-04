"""The robot's flight recorder (RecorderTab.m): sample lines, decoding, the frequencies in a signal, the CSV files, and
the download over the app's own link.

The recorder (firmware Blackbox.h) keeps the last 2.56 s of the control loop at 100 samples a second. Protocol as
tests/bb_fetch.py: "bb" -> "bb <samples> <mode> <ms now> <ms newest>"; "bb get <from> <n> <gap ms>" -> one line per
sample ('#' + 38 base64 characters = 28 bytes) and "bbend <n>". Lost samples are asked for again (3 times).
"""
from __future__ import annotations

import base64
import csv
import datetime as _dt
import math
import os
import re
import struct
import time

import numpy as np

COLS = ["t_s", "pitch_deg", "roll_deg", "qLh", "qLk", "qRh", "qRk", "duLh", "duLk", "duRh", "duRk", "rate_dps",
        "state", "gait", "locked", "gain", "phase", "robot_ms"]
STATES = ["HOLD", "RUN", "FALLEN", "LIMP", "CAL", "?", "?", "?"]
GAITS = ["standing", "starting", "walking", "stopping"]
SIGNALS = ["pitch_deg", "rate_dps", "roll_deg", "duLh", "duLk", "duRh", "duRk", "qLh", "qLk", "qRh", "qRk"]
SIGNAL_NAMES = ["tilt (pitch)", "tilt rate", "roll", "correction, left hip", "correction, left knee", "correction, right hip",
                "correction, right knee", "angle, left hip", "angle, left knee", "angle, right hip", "angle, right knee"]
IDLE_S = 4.0
_B64 = re.compile(r"^#[A-Za-z0-9+/]{38}$")
NUMERIC = [c for c in COLS if c not in ("state", "gait")]


def line_bytes(line: str) -> bytes:
    """'#' + 38 base64 characters -> 28 bytes (b'' if the line is not a sample)."""
    line = str(line).strip()
    if not _B64.match(line):
        return b""
    try:
        return base64.b64decode(line[1:] + "==")
    except Exception:
        return b""


def _c16(x: float, k: float) -> int:
    v = x * k
    v = int(math.copysign(math.floor(abs(v) + 0.5), v))
    return max(-32767, min(32767, v))


def encode_sample(i, state, gait, locked, ms, pitch, rate, roll, q, du, gain, phase) -> str:
    """The firmware's layout (Blackbox.h), for the simulated robot and the tests: state 0-4, gait 0-3."""
    fl = (int(i) & 1023) + 1024 * int(state) + 8192 * int(gait) + 32768 * (1 if locked else 0)
    b = struct.pack("<HH", fl, int(ms) % 65536)
    b += struct.pack("<11h", _c16(pitch, 100), _c16(rate, 10), _c16(roll, 100), *[_c16(x, 100) for x in q],
                     *[_c16(x, 100) for x in du])
    rnd = lambda x: int(math.floor(x + 0.5))
    b += bytes([max(0, min(255, rnd(gain * 200))), rnd(phase * 256) % 256])   # uint8 saturates, as MATLAB
    return "#" + base64.b64encode(b).decode().rstrip("=")


def decode(samples, last_ms: float = float("nan")) -> dict:
    """Samples (28-byte rows in any order, or '#...' lines) -> columns (dict of lists) in time order.
    last_ms: the robot's millis() at the newest sample (the bb status line), NaN if not known."""
    raw = []
    for b in samples:
        if isinstance(b, str):
            b = line_bytes(b)
        if len(b) != 28:
            continue
        u = struct.unpack("<HH", b[0:4])
        s = struct.unpack("<11h", b[4:26])
        raw.append((u[0], u[1]) + s + (b[26], b[27]))
    raw.sort(key=lambda r: r[0] & 1023)
    T = {c: [] for c in COLS}
    if not raw:
        return T
    ext = [0]
    for k in range(1, len(raw)):
        ext.append(ext[-1] + (raw[k][1] - raw[k - 1][1]) % 65536)        # 10 ms steps; the 16-bit clock unwrapped
    off = raw[0][1] if math.isnan(last_ms) else last_ms - ext[-1]
    for r, e in zip(raw, ext):
        fl = r[0]
        T["t_s"].append(e / 1000)
        T["pitch_deg"].append(r[2] / 100)
        T["rate_dps"].append(r[3] / 10)
        T["roll_deg"].append(r[4] / 100)
        for k, n in enumerate(["qLh", "qLk", "qRh", "qRk"]):
            T[n].append(r[5 + k] / 100)
        for k, n in enumerate(["duLh", "duLk", "duRh", "duRk"]):
            T[n].append(r[9 + k] / 100)
        T["state"].append(STATES[(fl >> 10) & 7])
        T["gait"].append(GAITS[(fl >> 13) & 3])
        T["locked"].append(fl >> 15)
        T["gain"].append(r[13] / 200)
        T["phase"].append(r[14] / 256)
        T["robot_ms"].append(e + off)
    return T


def rows(T: dict) -> int:
    return len(T.get("t_s", []))


def spectrum(t, x):
    """Amplitude spectrum of x(t): mean and straight-line trend taken off, Hann window, amplitude in x's units."""
    t = np.asarray(t, float).ravel()
    x = np.asarray(x, float).ravel()
    n = x.size
    if n < 16:
        return np.zeros(0), np.zeros(0)
    dt = float(np.median(np.diff(t)))
    if not dt > 0:
        return np.zeros(0), np.zeros(0)
    k1 = np.arange(1, n + 1)
    p = np.polyfit(k1, x, 1)
    x = x - np.polyval(p, k1)
    w = 0.5 - 0.5 * np.cos(2 * np.pi * np.arange(n) / (n - 1))
    N = 4 * 2 ** int(math.ceil(math.log2(n)))
    X = np.fft.fft(x * w, N)
    k = np.arange(N // 2 + 1)
    return k / (N * dt), 2 * np.abs(X[k]) / w.sum()


def peak_above_1hz(f, a):
    """(Hz, amplitude) of the strongest frequency between 1 and 25 Hz, or (nan, nan)."""
    if len(f) == 0:
        return float("nan"), float("nan")
    m = (f >= 1) & (f <= 25)
    if not m.any():
        return float("nan"), float("nan")
    i = int(np.argmax(a[m]))
    return float(f[m][i]), float(a[m][i])


def summary(T: dict) -> list[str]:
    """A few plain lines about a recording (what happened, when), as bb_fetch.py prints."""
    n = rows(T)
    if n == 0:
        return ["no samples"]
    t = T["t_s"]
    L = ["%d samples, %.2f s" % (n, t[-1] - t[0])]
    st = [round(1000 * (t[i + 1] - t[i])) for i in range(n - 1)]
    if st and (min(st) < 8 or max(st) > 12):
        L.append("sample spacing %d to %d ms (10 expected): late control ticks or missing samples" % (min(st), max(st)))
    L.append("tilt (pitch) %+.1f to %+.1f deg, roll %+.1f to %+.1f deg" % (min(T["pitch_deg"]), max(T["pitch_deg"]),
                                                                         min(T["roll_deg"]), max(T["roll_deg"])))
    g0 = next((i for i, g in enumerate(T["gain"]) if g > 0), None)
    if g0 is None:
        L.append("balance off for the whole recording")
    else:
        L.append("balance starts to come on at t = %.2f s (tilt %+.1f deg)" % (t[g0], T["pitch_deg"][g0]))
    du = [abs(v) for c in ("duLh", "duLk", "duRh", "duRk") for v in T[c]]
    L.append("largest balance correction %.1f deg" % max(du))
    states = T["state"]
    e = next((i for i, s in enumerate(states) if s != "RUN"), None)
    if e is not None and "RUN" in states and e > 0:
        L.append("balancing ends at t = %.2f s (%s): tilt %+.1f, roll %+.1f deg" % (t[e], states[e], T["pitch_deg"][e], T["roll_deg"][e]))
    return L


def _fmt(v) -> str:
    if isinstance(v, str):
        return v
    if isinstance(v, float) and v.is_integer() and abs(v) < 1e15:
        return str(int(v))
    return "%.15g" % v


def save_file(T: dict, path: str) -> None:
    """The columns of tests/bb_fetch.py (and of the MATLAB app's writetable), header line first."""
    keep = [c for c in COLS if c in T]
    with open(path, "w", newline="", encoding="utf-8") as f:
        w = csv.writer(f, lineterminator="\n")
        w.writerow(keep)
        for i in range(rows(T)):
            w.writerow([_fmt(T[c][i]) for c in keep])


def open_file(path: str) -> dict:
    with open(path, newline="", encoding="utf-8-sig") as f:
        r = list(csv.reader(f))
    if not r:
        raise ValueError("empty file")
    head = [h.strip() for h in r[0]]
    need = ["t_s", "pitch_deg", "roll_deg", "qLh", "qLk", "qRh", "qRk", "rate_dps"]
    miss = [n for n in need if n not in head]
    if miss:
        raise ValueError("not a flight recording: column %s is missing" % ", ".join(miss))
    T = {h: [] for h in head}
    for row in r[1:]:
        if not row:
            continue
        for h, v in zip(head, row):
            if h in ("state", "gait"):
                T[h].append(v)
            else:
                try:
                    T[h].append(float(v))
                except ValueError:
                    T[h].append(float("nan") if v.strip() == "" else v)
    n = len(T["t_s"])
    for c in ["duLh", "duLk", "duRh", "duRk", "gain"]:
        T.setdefault(c, [0.0] * n)
    T.setdefault("state", ["RUN"] * n)
    return T


class RecorderSession:
    """The download over the app's own link (RecorderTab.fetch / onLine / onTick / endRound) and the recording shown.
    app: the Controller (send, connected, locked, log_dir). on_change(): called when the status or the data change."""

    def __init__(self, app, on_change=None):
        self.app = app
        self.on_change = on_change
        self.data: dict = {c: [] for c in COLS}
        self.source = ""
        self.busy = False
        self.missing: list[int] = []
        self.peak_hz = float("nan")
        self.peak_amp = float("nan")
        self.signal = "rate_dps"
        self.status_text = 'No recording yet. Connect, let the robot balance, press Rest, then "Get from robot". Or open a file.'
        self.status_bad = False
        self.text: list[str] = []
        self.saved_file = ""
        self._got: dict[int, bytes] = {}
        self._count = 0
        self._last_ms = float("nan")
        self._round = 0
        self._t_line = 0.0
        self._stage = ""

    def _status(self, s, bad=False):
        self.status_text, self.status_bad = s, bad
        if self.on_change:
            self.on_change()

    def fetch(self) -> bool:
        a = self.app
        if self.busy:
            return False
        if not a.connected:
            self._status("Not connected: nothing to fetch.", True)
            return False
        if not a.locked:
            self._status("The robot must be LOCKED to send its recording: press Rest (or Lock) first.", True)
            return False
        self._got.clear()
        self._count = 0
        self._round = 0
        self.missing = []
        self._last_ms = float("nan")
        self.busy = True
        self._stage = "status"
        self._t_line = time.monotonic()
        self._status("asking the robot what it recorded...")
        a.send("bb")
        return True

    def on_line(self, line: str) -> bool:
        """Every line from the robot passes here; True = it was a recorder line."""
        if line.startswith("#"):
            if self.busy:
                b = line_bytes(line)
                if len(b) == 28:
                    i = struct.unpack("<H", b[0:2])[0] & 1023
                    self._got[i] = b
                    self._t_line = time.monotonic()
                    if len(self._got) % 16 == 0:
                        self._status("receiving: %d of %d samples..." % (len(self._got), self._count))
            return True
        if line.startswith("bbend"):
            if self.busy and self._stage == "get":
                self._end_round()
            return True
        if re.match(r"^bb \d+ \d+ \d+", line):
            if not (self.busy and self._stage == "status"):
                return True
            f = line.split()
            self._count = int(f[1])
            if len(f) >= 5:
                self._last_ms = float(f[4])
            if self._count == 0:
                self._finish("The robot has no recording: it records while it balances (Unlock), and the next Unlock clears it.")
                return True
            self._stage = "get"
            self._round = 1
            self._t_line = time.monotonic()
            self.app.send("bb get 0 %d 30" % self._count)
            return True
        if line.startswith("err bb") and self.busy:
            self._finish("The robot refused (" + line + "): it must be locked.")
        return False

    def on_tick(self) -> None:
        if not self.busy:
            return
        if not self.app.connected:
            self._finish("The link dropped during the download.")
            return
        if time.monotonic() - self._t_line > IDLE_S:
            if self._stage == "status":
                self._finish("No answer to bb: does this firmware have the flight recorder?")
            else:
                self._end_round()

    def _end_round(self):
        miss = [i for i in range(self._count) if i not in self._got]
        if miss and self._round < 4 and self.app.connected and self.app.locked:
            a = b = miss[0]
            while b + 1 < self._count and (b + 1) not in self._got:
                b += 1
            self._round += 1
            self._t_line = time.monotonic()
            self._status("%d samples missing: asking again for %d to %d..." % (len(miss), a, b))
            self.app.send("bb get %d %d 70" % (a, b - a + 1))
            return
        self.missing = miss
        if len(self._got) < 16:
            self._finish("Too few samples arrived to plot.")
            return
        T = decode(list(self._got.values()), self._last_ms)
        self.busy = False
        self._stage = ""
        self.set_data(T, "robot, fetched " + _dt.datetime.now().strftime("%Y-%m-%d %H:%M:%S"))
        self._auto_save()

    def _finish(self, msg):
        self.busy = False
        self._stage = ""
        self._status(msg, True)

    def _auto_save(self):
        try:
            d = str(self.app.log_dir)
            os.makedirs(d, exist_ok=True)
            f = os.path.join(d, "bb_" + _dt.datetime.now().strftime("%Y%m%d_%H%M%S") + ".csv")
            save_file(self.data, f)
            self.saved_file = f
            self.text += ["", "saved: " + f]
        except OSError as e:
            self.text += ["", "not saved: " + str(e)]
        if self.on_change:
            self.on_change()

    def open_file(self, path: str):
        self.set_data(open_file(path), "file " + os.path.basename(path))

    def save_file(self, path: str):
        save_file(self.data, path)

    def set_signal(self, sig: str):
        self.signal = sig
        self.analyse()
        if self.on_change:
            self.on_change()

    def set_data(self, T: dict, src: str):
        self.data = T
        self.source = src
        self.analyse()
        n = rows(T)
        if n:
            self._status("%s: %d samples, %.2f s" % (src, n, T["t_s"][-1] - T["t_s"][0]))
        elif self.on_change:
            self.on_change()

    def analyse(self):
        T = self.data
        self.peak_hz = self.peak_amp = float("nan")
        n = rows(T)
        if n == 0:
            self.text = []
            return
        t = T["t_s"]
        f, a = spectrum(t, T[self.signal])
        self.freq, self.amp = f, a
        pk = ""
        hz, amp = peak_above_1hz(f, a)
        unit = "deg/s" if self.signal == "rate_dps" else "deg"
        if not math.isnan(hz):
            self.peak_hz, self.peak_amp = hz, amp
            dur = t[-1] - t[0]
            pk = ('Strongest frequency above 1 Hz in "%s": %.2f Hz, amplitude %.2f %s. A recording of %.2f s cannot tell '
                  "frequencies closer than about %.1f Hz apart." % (SIGNAL_NAMES[SIGNALS.index(self.signal)], hz, amp, unit,
                                                                    dur, 2 / dur if dur > 0 else float("nan")))
        L = [self.source] + summary(T)
        if self.missing:
            L.append("%d samples never arrived (the plots skip them)" % len(self.missing))
        if pk:
            L += ["", pk]
        self.text = L

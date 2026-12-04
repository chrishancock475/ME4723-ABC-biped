"""Step-by-step IMU calibration (ImuCalWindow.m, the logic; the UI draws the pictures from this state).

Steps: 1 Get ready (h), 2 Gyro bias (g), 3 Gyro scale (gt: 90 deg turns, 2 per sensor axis -> gs_x/y/z),
4 Upright (o), 5 Flat on its front (o f, the exact reading), 6 Check (upright reads ~0, a forward lean reads +) and
Save (l, psave). The robot stays locked throughout.
"""
from __future__ import annotations

import datetime as _dt
import math
import time

STEPS = ["Get ready", "Gyro bias", "Gyro scale (90°)", "Upright", "Flat on its front", "Check and save"]
TURNS_PER_AXIS = 2
SCALE_OK = (0.95, 1.05)
TIP_LO, TIP_HI = 60, 90
UP_DEG = 8
GYRO_S = 2.0
STILL_DEG = 0.6
CHECK_DEG = 12
LABELS = ["Hold  (h)", "Measure gyro bias  (g)", "Start 90° turns  (gt)", "Record upright  (o)", "Record front down  (o f)",
          "Save on robot  (l, psave)"]
TEXTS = [
    "Hold the robot by its chassis, or stand it on the table with its feet free. Press Hold: the servos hold the rest pose and the robot stays locked. The robot must not be walking for o and g. Keep your fingers away from the legs.",
    "Put the robot down on the table and let go of it. Press Measure: the robot averages its gyro for 2 s. Do not touch the robot or the table until the ring is full. (This also runs at every power-up; Skip if it was still then.)",
    "Turn the whole robot 90 deg about a HORIZONTAL axis, holding it still 1 s before and after each turn: tip it onto its front and back up, onto its side and back up, and lay it on its back, roll it onto its side and back. Press Start: the app finds which sensor axis each turn was about and needs %d good turns per axis." % TURNS_PER_AXIS,
    "Stand the robot UPRIGHT on the table, as straight as you can by eye. It does not have to be exactly level: this reading only tells the robot roughly which way is up (and sets the sideways zero). Hold it still (green lamp) and press Record upright.",
    "Lay the robot FLAT ON ITS FRONT on a level table (top toward the walking direction, the way the feet point), as in the picture. This is the exact reading: pitch 0 will be exactly 90 deg from this pose, so nothing may prop the robot up or let it rock. Hold it still (green lamp) and press Record front down.",
    "Check the result. 1: stand the robot upright - pitch must read near 0 (within %d deg; it now shows how the robot really leans). 2: lean it forward - pitch must go POSITIVE and the live drawing must lean the same way as the robot. Then press Save. If it leans the wrong way, press Back and redo both readings." % UP_DEG,
]


class ImuCal:
    def __init__(self, app, confirm=None):
        self.app = app
        self.confirm = confirm or (lambda msg: False)     # the UI asks; tests answer yes (AutoConfirm)
        self.step = 1
        self.level_ref = [math.nan, math.nan]
        self.checks = [False, False]
        self.saved = False
        self.turns: list[tuple[int, float]] = []
        self.new_scale = [math.nan] * 3
        self.note_text = ""
        self.note_kind = "none"
        self.log: list[str] = []
        self.hist: list[tuple] = []
        self.t0 = time.monotonic()
        self.gyro_start = math.nan
        self.pos_start = self.neg_start = self.lev_start = math.nan
        self.wait_for = ""
        self.sent_at = 0.0
        self.scale_run = False
        self.pset_left = 0
        self.was_connected = False
        self.go_step(1)

    def _t(self):
        return time.monotonic() - self.t0

    # ------------------------------------------------------------ from the app
    def on_tele(self, pitch, roll, _state=None):
        if math.isnan(pitch):
            return
        t = self._t()
        self.hist.append((t, pitch, roll))
        while self.hist and self.hist[0][0] < t - 3:
            self.hist.pop(0)
        if self.step == 6:
            self._check_signs(t, pitch)

    def on_line(self, line: str):
        if line.startswith("T"):
            return
        if "hold first" in line:
            self.go_step(1)
            self.note("The robot is running: it must hold first. Press Hold (h).", "bad")
            return
        w = self.wait_for
        if w == "ok h":
            if line == "ok h":
                self.wait_for = ""
                self.go_step(2)
        elif w == "gyro":
            if line == "done":
                self.wait_for = ""
                self.gyro_start = math.nan
                self.go_step(3)
                self.note("Gyro bias measured.", "good")
        elif w == "level":
            if line.startswith("level recorded"):
                self.wait_for = ""
                self.level_ref = self.mean_tilt()
                self.go_step(5)
            elif line.startswith("tilt too small"):
                self.wait_for = ""
                self.note("The robot had an old level reading pending and has now cleared it. Press Record level again.", "bad")
        elif w == "tilt":
            if line.startswith("IMU orientation set"):
                self.wait_for = ""
                self.go_step(6)
                self.note("Orientation set. Now check it.", "good")
            elif line.startswith("tilt too small"):
                self.wait_for = ""
                self.go_step(4)
                self.note("Tilt too small: the robot must lie flat on its front for the second reading. Start again from upright.", "bad")
        elif w == "gt":
            if line.startswith("gt "):
                self._on_turn(line)
        elif w == "pset":
            if line == "ok pset":
                self.pset_left -= 1
                if self.pset_left <= 0:
                    self.wait_for = ""
                    self.go_step(4)
                    self.note("New gyro scale sent: X %.4f  Y %.4f  Z %.4f (saved with the rest at the end)." % tuple(self.new_scale), "good")
            elif line.startswith("err pset"):
                self.wait_for = ""
                self.note("The robot refused the gyro scale: " + line, "bad")
        elif w == "psave":
            if line == "ok psave":
                self.wait_for = ""
                self.saved = True
                self.app.send("pget ori")
                self.note("Saved on the robot: the orientation is kept after a restart (ori = 1).", "good")
            elif line.startswith("err psave"):
                self.wait_for = ""
                self.note("The robot refused to save: " + line, "bad")

    # ------------------------------------------------------------ steps
    def go_step(self, k: int):
        k = max(1, min(6, k))
        if self.wait_for in ("level", "tilt", "pset"):
            self.wait_for = ""
        self.scale_run = False
        self.step = k
        self.pos_start = self.neg_start = self.lev_start = math.nan
        if k == 6:
            self.checks = [False, False]
            self.saved = False
        if k == 3 and self.app.connected and not all(n in self.app.params for n in ("gs_x", "gs_y", "gs_z")):
            self.app.send("plist")
        self.note("", "none")
        if not self.app.connected:
            self.note("Not connected: connect in the Controller window.", "bad")

    def text(self) -> str:
        return TEXTS[self.step - 1]

    def buttons(self) -> dict:
        """The action button's label and the enables (refreshButtons)."""
        busy = self.wait_for != ""
        con = self.app.connected
        can = con and not busy
        label = LABELS[self.step - 1]
        if self.step == 3:
            if self.scale_run:
                label, can = "Stop after this turn", con
            elif self.scale_done():
                label = "Use new scale  (pset gs_*)"
        if self.step == 6:
            can = can and all(self.checks) and not self.saved
        return {"label": label, "act": can, "back": self.step > 1 and not busy and self.step != 5,
                "next": self.step in (1, 2, 3) and not busy}

    def back(self):
        self.go_step(self.step - 1)

    def skip(self):
        self.go_step(self.step + 1)

    def press(self):
        a = self.app
        if not a.connected:
            self.note("Not connected: connect in the Controller window.", "bad")
            return
        s = self.step
        if s == 1:
            self.wait_for = "ok h"
            a.send("h")
        elif s == 2:
            self.wait_for = "gyro"
            self.gyro_start = self._t()
            a.send("g")
            self.note("Measuring - hands off...", "none")
        elif s == 3:
            if self.scale_run:
                self.scale_run = False
                self.note("Stopping after the current turn...", "none")
            elif self.scale_done():
                self._apply_scale()
            else:
                self.scale_run = True
                self._send_turn()
        elif s == 4:
            if not self.is_still() and not self.confirm("The robot is moving. Record the upright reading anyway?"):
                return
            self.wait_for = "level"
            a.send("o")
        elif s == 5:
            tip = self.tip_angle()
            if not self.is_still() and not self.confirm("The robot is moving. Record the front-down reading anyway?"):
                return
            if not math.isnan(tip) and tip < TIP_LO - 5 and not self.confirm(
                    "The robot looks tipped only about %.0f deg. It must lie flat on its front (90). Record it anyway?" % tip):
                return
            self.wait_for = "tilt"
            a.send("o f")
        elif s == 6:
            self.wait_for = "psave"
            a.send("l")
            a.send("psave")
            self.note("Saving...", "none")

    # ------------------------------------------------------------ gyro scale
    def _send_turn(self):
        self.wait_for = "gt"
        self.sent_at = self._t()
        self.app.send("gt")
        self.note("Waiting for a turn: hold still 1 s, turn 90 deg, hold still 1 s...", "none")

    def turns_on(self, k: int) -> list[float]:
        return [r for a, r in self.turns if a == k]

    def scale_done(self) -> bool:
        return all(len(self.turns_on(k)) >= TURNS_PER_AXIS for k in (1, 2, 3))

    def _on_turn(self, line: str):
        f = line[3:].split()
        self.wait_for = ""
        try:
            v = [float(x) for x in f]
        except ValueError:
            v = []
        if len(v) != 9 or any(math.isnan(x) for x in v):
            if "none" in line:
                self.note("No turn seen in 15 s. Press Start to go on.", "bad")
            else:
                self.note("Could not read the robot's answer: " + line, "bad")
            self.scale_run = False
            return
        ang, g0, g1 = v[0:3], v[3:6], v[6:9]
        k = max(range(3), key=lambda i: abs(ang[i]))
        tot = math.sqrt(sum(x * x for x in ang))
        purity = abs(ang[k]) / max(tot, 1e-3)
        n0 = math.sqrt(sum(x * x for x in g0))
        gk = abs(g0[k]) / max(n0, 1e-3)
        p0, p1 = list(g0), list(g1)
        p0[k] = p1[k] = 0
        dot = sum(a * b for a, b in zip(p0, p1))
        nn = math.sqrt(sum(a * a for a in p0)) * math.sqrt(sum(b * b for b in p1))
        acc = math.degrees(math.acos(max(-1, min(1, dot / max(nn, 1e-9)))))
        ax = "XYZ"
        msg = "Turn about %s: gyro %.1f deg, gravity %.1f deg" % (ax[k], abs(ang[k]), acc)
        if acc < 45 or acc > 135:
            self.note(msg + " - not used: turn about 90 deg", "bad")
        elif purity < 0.92:
            self.note(msg + " - not used: the turn mixed axes (%.0f %% on %s); turn about one edge" % (100 * purity, ax[k]), "bad")
        elif gk > 0.6:
            self.note(msg + " - not used: that axis was too close to vertical at the start", "bad")
        elif len(self.turns_on(k + 1)) >= TURNS_PER_AXIS:
            self.note(msg + " - " + ax[k] + " is already done: turn about another axis", "none")
        else:
            self.turns.append((k + 1, acc / abs(ang[k])))
            self.note(msg + " - ratio %.4f" % self.turns[-1][1], "good")
        if self.scale_done():
            self.scale_run = False
            self.note("All axes done. Press Use new scale.", "good")
        elif self.scale_run:
            self._send_turn()

    def _apply_scale(self):
        names = ["gs_x", "gs_y", "gs_z"]
        old = [self.app.params.get(n, math.nan) for n in names]
        if any(math.isnan(x) for x in old):
            self.app.send("plist")
            self.note("Reading the current gyro scale from the robot - press again in a moment.", "bad")
            return
        r = [sum(self.turns_on(k)) / len(self.turns_on(k)) for k in (1, 2, 3)]
        new = [o * x for o, x in zip(old, r)]
        if any(x < SCALE_OK[0] or x > SCALE_OK[1] for x in new) and not self.confirm(
                "The new scale X %.4f  Y %.4f  Z %.4f is outside %.2f-%.2f. Use it anyway?" % (*new, *SCALE_OK)):
            return
        self.new_scale = new
        self.pset_left = 3
        self.wait_for = "pset"
        self.sent_at = self._t()
        for n, x in zip(names, new):
            self.app.send("pset %s %.4f" % (n, x))

    # ------------------------------------------------------------ measurements
    def note(self, s: str, kind: str):
        same = s == self.note_text
        self.note_text, self.note_kind = s, kind
        if s and not same:
            self.log.insert(0, _dt.datetime.now().strftime("%H:%M:%S") + "  " + s)
            del self.log[100:]

    def mean_tilt(self):
        if not self.hist:
            return [math.nan, math.nan]
        last = self.hist[-1][0]
        r = [h for h in self.hist if h[0] >= last - 1]
        return [sum(h[1] for h in r) / len(r), sum(h[2] for h in r) / len(r)]

    def is_still(self) -> bool:
        if len(self.hist) < 5:
            return False
        last = self.hist[-1][0]
        r = [h for h in self.hist if h[0] >= last - 1]
        return self._t() - last < 0.5 and max(h[1] for h in r) - min(h[1] for h in r) < STILL_DEG and \
            max(h[2] for h in r) - min(h[2] for h in r) < STILL_DEG

    def tip_angle(self) -> float:
        if not self.hist or any(math.isnan(x) for x in self.level_ref):
            return math.nan
        d = (self.hist[-1][1] - self.level_ref[0], self.hist[-1][2] - self.level_ref[1])
        return math.hypot(*d)

    def stale(self) -> bool:
        return not self.hist or self._t() - self.hist[-1][0] > 1

    def _check_signs(self, t, pitch):
        self.lev_start = (self.lev_start if not math.isnan(self.lev_start) else t) if abs(pitch) < UP_DEG else math.nan
        self.pos_start = (self.pos_start if not math.isnan(self.pos_start) else t) if pitch > CHECK_DEG else math.nan
        self.neg_start = (self.neg_start if not math.isnan(self.neg_start) else t) if pitch < -CHECK_DEG else math.nan
        before = list(self.checks)
        if not math.isnan(self.lev_start) and t - self.lev_start > 0.5 and self.is_still():
            self.checks[0] = True
        if not math.isnan(self.pos_start) and t - self.pos_start > 0.5:
            self.checks[1] = True
        if not math.isnan(self.neg_start) and t - self.neg_start > 0.5 and not self.checks[1]:
            self.note("Pitch reads NEGATIVE: if you are leaning the robot FORWARD, the orientation is wrong. Press Back and redo.", "bad")
        if before != self.checks:
            if all(self.checks):
                self.note("Both checks passed. Press Save.", "good")
            elif self.checks[0]:
                self.note("Upright reads near 0. Now lean it forward.", "good")
            else:
                self.note("Forward lean reads positive. Now stand it upright.", "good")

    def gyro_fraction(self) -> float:
        return 0.0 if math.isnan(self.gyro_start) else min(1.0, (self._t() - self.gyro_start) / GYRO_S)

    def on_timer(self):
        t = self._t()
        if self.wait_for == "gyro" and t - self.gyro_start > GYRO_S + 4:
            self.wait_for = ""
            self.gyro_start = math.nan
            self.note("No 'done' from the robot. Try again.", "bad")
        if self.wait_for == "gt" and t - self.sent_at > 40:
            self.wait_for = ""
            self.scale_run = False
            self.note("No answer to gt from the robot. Press Start to try again.", "bad")
        if self.wait_for in ("ok h", "level", "tilt", "psave"):
            if not self.hist or t - self.hist[-1][0] > 4:
                self.wait_for = ""
        con = self.app.connected
        if con != self.was_connected:
            self.was_connected = con
            if con:
                self.note("", "none")
            else:
                self.note("Not connected: connect in the Controller window.", "bad")

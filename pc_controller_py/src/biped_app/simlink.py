"""Simulated robot with the same interface as BleLink and the same protocol and rules as the walker firmware
(a line-by-line port of SimLink.m): lock / unlock, keep-alive timeout, home, ok / err replies, events, 10 Hz
telemetry, the joint stream, control constants, wiring, motors, calibration, flight recorder and firmware update.
Timing is simplified (start ramp 1 s, a stop takes 0.8-2.4 s, going home about 2.5 s). It runs on its own thread
whether or not the PC is connected."""
from __future__ import annotations

import datetime as _dt
import math
import random
import struct
import threading
import time

from . import ota as _ota
from .protocol import compact_telemetry, mround, num
from .recorder import encode_sample

P_NAMES = ["kp_h", "kp_k", "ki_h", "ki_k", "kd_h", "kd_k", "i_max", "out_max", "legs", "fade", "fall_p", "fall_r", "fall_t",
           "acc_tau", "zero0", "zero1", "zero2", "zero3", "ori", "batt_k", "ka_ms", "con_lh", "con_lk", "con_rh", "con_rk",
           "rev_lh", "rev_lk", "rev_rh", "rev_rk", "rest", "rp_lh", "rp_lk", "rp_rh", "rp_rk", "rp_t", "gs_x", "gs_y", "gs_z"]
P_DEF = [-0.100845, 0.000486, -0.0036, -0.0034, -0.1035, 0.1883, 10, 25, 0, 0.5, 45, 35, 0.06, 1, 1361, 2000, 1639, 1000, 0,
         236, 3000, 1, 2, 3, 4, 0, 0, 0, 0, 1, 7.5, 0, -7.5, 0, 1, 1.0168, 0.9864, 1.0027]
P_LO = [-5, -5, -5, -5, -5, -5, 0, 0, 0, 0.05, 5, 5, 0.005, 0.05, 600, 600, 600, 600, 0, 50, 1000, 1, 1, 1, 1, 0, 0, 0, 0, 0,
        -30, -60, -30, -60, 0.3, 0.8, 0.8, 0.8]
P_HI = [5, 5, 5, 5, 5, 5, 45, 45, 1, 5, 90, 90, 1, 20, 2400, 2400, 2400, 2400, 1, 1000, 30000, 4, 4, 4, 4, 1, 1, 1, 1, 1,
        30, 10, 30, 10, 5, 1.2, 1.2, 1.2]
P_LIVE = [True] * 14 + [False] * 5 + [True, True] + [False] * 4 + [False] * 4 + [True] + [False] * 4 + [True] + [True] * 3
X_NAMES = ["p_trim", "k_trim", "s_trim", "k_scale", "k_knee", "phi_scale", "phi_ref", "phi_out", "phi_fin", "stop_ph", "notch_q", "notch_f",
           "notch2_f", "notch2_q", "fin_s", "ch_on", "ch_k", "ch_r", "ch_ff", "ch_mem", "ch_tl", "ch_tr", "ch_qs", "ch_tol", "ch_s",
           "sq_ws", "sq_land", "sq_to", "sq_lean", "sq_lift", "sq_lout", "sq_hold", "sq_rate", "sq_phl", "sq_phr", "start_r", "pred_c", "pred_ms"]
X_DEF = [0, 0, 0, 1, 1, 1, 1, 1.5, 0, 0.353517, 2.5, 28,
         0, 2, 3, 0, 0.2, 0.2, 0, 0, -20.5, -20.5, 6.16, 1, -20.5,
         1, 4, 20, 1, 3, 0, 0.5, 5, -1, -1, 1, 0.2, 10]
CODES = ["lh", "lk", "rh", "rk"]
JNAMES = ["left hip", "left knee", "right hip", "right knee"]


def _g(v: float) -> str:
    """MATLAB %.6g."""
    return "%.6g" % v


class SimLink:
    def __init__(self, autostart: bool = True):
        self.line_fcn = None
        self.name = "ABC-Biped (simulated)"
        self.rssi = -55
        self.batt = 3.95
        self.mute = False
        self.seq_fail_settle = 0     # w N: the step sequence ends with "ev seq fail settle" before step seq_fail_settle (0 = never)
        self._seq = None             # w N (walker firmware's step sequencer): n, done, stage, t, side
        self.gyro_moved = 0          # g: this many of the next gyro calibrations are refused ("err g moving": the robot moved)
        self.keep_alive_timeout = 3.0
        self.reboot_s = 3.0
        self.tilt = [0.0, 0.0]
        self.ori_sign = 1
        self.gyro_true = [1.02, 0.98, 1.00]
        self.turn_plan = [1, 1, 2, 2, 3, 3]
        self.bb_drop: list[int] = []
        # the running program
        self.fw_name = "biped_walker_pid"
        self.fw_size = 116996
        self.fw_crc = 305419896
        self.fw_build = "Nov 16 2026 21:00:00"
        self.updates = 0
        # robot state
        self.state = "HOLD"
        self.mode = "STAND"
        self.locked = True
        self.at_home = True
        self.homing = False
        self.powered = [True] * 4
        self.motor_deg = [0.0] * 4
        self.cal_q = [7.5, 0.0, -7.5, 0.0]
        self.settles = 0
        self.shake_auto = 5.0
        # private
        self._lock = threading.RLock()
        self._conn = False
        self._joints = False
        self._bb_lines: list[str] = []
        self._bb_out: list[str] = []
        self._bb_first = True
        self._t0 = time.monotonic()
        self._mode_t = 0.0
        self._stop_dur = 1.0
        self._last_rx = 0.0
        self._armed = False
        self._last_tele = 0.0
        self._walk_req = False
        self._centering = False
        self._queue: list[str] = []
        self._ori_up = None
        self._ori_set = False
        self._gyro_done_at = math.inf
        self._turn_at = math.inf
        self._turn_n = 0
        self._p_val = list(P_DEF)
        self._p_saved = None
        self._p_dirty = False
        self._x_val = list(X_DEF)
        self._ota = self._ota_idle()
        self._away_until = -math.inf
        self._apply_at = math.inf
        self._running = True
        self._thread = None
        if autostart:
            self._thread = threading.Thread(target=self._run, name="biped-sim", daemon=True)
            self._thread.start()

    @staticmethod
    def _ota_idle():
        return {"st": "idle", "cs": 0, "rs": 0, "cc": 0, "rc": 0, "buf": bytearray(), "fail": "", "last": 0.0}

    # ------------------------------------------------------------ link interface (as BleLink)
    def connect(self, name=None):
        with self._lock:
            if self._now() < self._away_until:
                raise ConnectionError('Robot "%s" not found (restarting).' % self.name)
            self._conn = True
            self._last_rx = self._now()

    def disconnect(self):
        with self._lock:
            self._conn = False
            if self._armed:
                self._lock_robot("link lost")

    def is_connected(self) -> bool:
        return self._conn

    def send(self, line: str):
        with self._lock:
            if not self._conn:
                raise ConnectionError("not connected")
            self._last_rx = self._now()
            if self.mute:
                return
            self._queue.append(str(line).strip())        # handled on the next tick, like a radio delay

    def write_data(self, data: bytes):
        """Data characteristic (firmware update): 4-byte offset + data, as Remote.h / Ota.h."""
        with self._lock:
            if not self._conn:
                raise ConnectionError("not connected")
            o = self._ota
            data = bytes(data)
            if o["st"] != "receiving" or o["fail"] or len(data) < 5:
                return
            o["last"] = self._now()
            off = struct.unpack("<I", data[:4])[0]
            d = data[4:]
            got = len(o["buf"])
            if off + len(d) <= got:
                return
            if off != got:
                o["fail"] = "gap"
                return
            if got + len(d) > o["cs"]:
                o["fail"] = "too_long"
                return
            o["buf"] += d

    def close(self):
        self._running = False

    # ------------------------------------------------------------ test hooks
    def drop_link(self):
        with self._lock:
            self._conn = False
            if self._armed:
                self._lock_robot("link lost")

    def fall(self):
        with self._lock:
            self.state = "FALLEN"
            self.mode = "STAND"
            self._walk_req = False
            self.homing = False
            self._lock_robot("fall")
            self._emit("ev fallen")

    def set_at_home(self, tf: bool):
        self.at_home = tf

    def restart(self):
        with self._lock:
            self._p_val = list(P_DEF if self._p_saved is None else self._p_saved)
            self._p_dirty = False
            self.state = "HOLD"
            self.mode = "STAND"
            self.locked = True
            self._armed = False

    def param(self, name: str) -> float:
        return self._p_val[P_NAMES.index(name)]

    def xparam(self, name: str) -> float:
        return self._x_val[X_NAMES.index(name)]

    # ------------------------------------------------------------ internals
    def _now(self):
        return time.monotonic() - self._t0

    def _emit(self, line: str):
        if self._conn and self.line_fcn is not None:
            self.line_fcn(str(line))

    def _reply(self, ok, cmd, why=""):
        self._emit(("ok %s" % cmd) if ok else ("err %s %s" % (cmd, why)))

    def _lock_robot(self, why):
        was = self.locked
        self._walk_req = False
        self.locked = True
        self._armed = False
        if not was:
            self._emit("ev locked " + why)

    def _state_word(self):
        return {"FALLEN": "fallen", "LIMP": "limp", "HOLD": "holding"}.get(self.state, "running")

    def tele_state(self) -> str:
        s = self.state
        if s in ("FALLEN", "LIMP", "CAL"):
            return s
        if s == "HOLD":
            return "LOCKED" if self.locked else "HOLD"
        if self.homing and self.mode != "STAND":
            return "HOMING"
        return {"STAND": "LOCKED" if self.locked else "STANDING", "START": "STARTING", "WALK": "WALKING"}.get(self.mode, "STOPPING")

    def _pi(self, name):
        return P_NAMES.index(name) if name in P_NAMES else None

    def _handle(self, c: str):
        t = self._now()
        lc = c.lower()
        if self._param_cmd(lc) or self._ota_cmd(lc) or self._cal_cmd(lc):
            return
        # the step sequencer, as the firmware of 2026-12-05: w N = N steps, plain w = steps until s (wc = the bare gait clock)
        if lc == "w" or (lc.startswith("w ") and not math.isnan(num(lc[2:]))):
            n = math.inf if lc == "w" else int(mround(num(lc[2:])))
            if n <= 0:
                n = math.inf
            if self.locked:
                self._reply(False, "w", "locked")
            elif self.state != "RUN":
                self._reply(False, "w", self._state_word())
            elif self._seq is not None:
                self._reply(False, "w", "already_stepping")
            elif self.mode != "STAND":
                self._reply(False, "w", "not_standing")
            else:
                side = "R" if self.xparam("start_r") > 0 else "L"
                if math.isfinite(n):
                    n = min(n, 50)
                self._seq = {"n": n, "done": 0, "stage": "settle", "t": t + 0.8, "side": side}
                self._emit("step sequence: %d steps" % n if math.isfinite(n) else "step sequence: until s")
                self._reply(True, "w")
            return
        if lc == "wc":
            if self.locked:
                self._reply(False, "w", "locked")
            elif self.state != "RUN":
                self._reply(False, "w", self._state_word())
            else:
                self.homing = False
                self._walk_req = True
                if self.mode == "STAND":
                    self.mode = "START"
                    self._mode_t = t
                self._reply(True, "w")
        elif lc == "s":
            # with the sequencer running: between steps it ends at once, inside a step that step is completed first
            if self._seq is None:
                self._walk_req = False
            elif self._seq["stage"] == "settle":
                self._emit("ev seq done %d" % self._seq["done"])
                self._seq = None
                self._walk_req = False
            else:
                self._seq["n"] = self._seq["done"] + 1
            self._reply(True, "s")
        elif lc == "b":
            if self.locked:
                self._reply(False, "b", "locked")
            else:
                if self.state == "HOLD":
                    self.state = "RUN"
                self._reply(True, "b")
        elif lc == "u":
            if self.state in ("FALLEN", "LIMP"):
                self._reply(False, "u", "reset_first")
            elif self._ota["st"] != "idle":
                self._reply(False, "u", "updating")
            else:
                if self.state == "HOLD":
                    self.state = "RUN"
                    self._walk_req = False
                    self._bb_record()
                self.locked = False
                self._armed = True
                self._last_rx = t
                self._reply(True, "u")
        elif lc == "l":
            self._lock_robot("lock command")
            self._reply(True, "l")
        elif lc == "k":
            self._reply(True, "k")
        elif lc == "tq":
            self._joints = not self._joints
            self._reply(True, "tq")
        elif lc == "home":
            if self.locked:
                self._reply(False, "home", "locked")
            elif self.state != "RUN":
                self._reply(False, "home", self._state_word())
            elif self.mode != "STAND":
                self._reply(False, "home", "moving")
            elif self.at_home:
                self._reply(True, "home")
                self._emit("ev home_done")
            else:
                self.homing = True
                self._walk_req = False
                self.mode = "START"
                self._mode_t = t
                self._reply(True, "home")
        elif lc == "back":
            self._reply(False, "back", "not_available")
        elif lc in ("h", "hold", "rest"):
            if self.state in ("RUN", "CAL"):
                self._walk_req = False
                self.state = "HOLD"
                self.mode = "STAND"
                self.powered = [True] * 4
            self._reply(True, "h")
        elif lc in ("x", "estop", "limp"):
            self.state = "LIMP"
            self.mode = "STAND"
            self._walk_req = False
            self.homing = False
            self.powered = [False] * 4
            self._lock_robot("emergency stop")
            self._reply(True, "x")
        elif lc == "r":
            if self.state in ("FALLEN", "LIMP"):
                self.state = "HOLD"
                self.locked = True
                self._armed = False
                self.at_home = True
                self.powered = [True] * 4
                self._reply(True, "r")
            else:
                self._reply(False, "r", "not_fallen")
        elif lc == "i":                 # firmware 2026-12-05: the status printout includes "start R|L now R|L"
            side = "R" if self.xparam("start_r") > 0 else "L"
            self._emit("start %s now %s (default stand: %s foot ahead)" % (side, side, "right" if side == "R" else "left"))
            self._reply(True, "i")
        elif lc == "f":
            self._reply(not self.locked, "f", "locked")
        elif lc == "reboot":
            self._reply(True, "reboot")
            self.restart()
            self._emit("ev up 0 software")
        elif lc == "g":
            if self.state == "RUN" and self.mode != "STAND":
                self._emit("stop first (s)")
            else:
                self._emit("gyro bias: keep the robot still...")
                self._gyro_done_at = t + 2
        elif lc == "gt":
            if self.state == "RUN":
                self._emit("hold first (h)")
            else:
                self._turn_at = t + 1.0
        elif lc in ("o", "o f"):
            if self.state == "RUN":
                self._emit("hold first (h)")
            elif self._ori_up is None:
                self._ori_up = list(self.tilt)
                self._emit("level recorded. Now tip the torso FORWARD 20-40 deg and send o, or lay it flat on its front and send o f (front = exact)")
            else:
                d = [self.tilt[0] - self._ori_up[0], self.tilt[1] - self._ori_up[1]]
                self._ori_up = None
                h = math.hypot(d[0], d[1])
                if math.sin(math.radians(h)) < 0.2 or (lc == "o f" and h < 60):
                    self._emit("tilt too small - start again with o (torso level)")
                else:
                    self._ori_set = True
                    self._p_val[self._pi("ori")] = 1
                    self._p_dirty = True
                    self._emit("IMU orientation set. psave keeps it (or paste into config.h):")
                    self._emit("#define IMU_ORIENTATION_SET 1")
        else:
            if self._bb_cmd(lc):
                return
            self._reply(False, lc.split()[0] if lc.split() else "", "unknown")

    def _zline(self):
        zi = self._pi("zero0")
        return "const float SERVO_ZERO_US[4] = {%s};" % ", ".join("%.0f" % self._p_val[zi + k] for k in range(4))

    def _cal_cmd(self, lc: str) -> bool:
        parts = lc.strip().split()
        if not parts:
            return False
        w = parts[0]
        zi = self._pi("zero0")
        n = lambda i: num(parts[i]) if i < len(parts) else float("nan")
        if w == "cal":
            if self.state == "RUN" and self.mode != "STAND":
                self._emit("stop first (s)")
                return True
            ri = self._pi("rp_lh")
            self.cal_q = [self._p_val[ri + k] for k in range(4)]
            if self.xparam("start_r") > 0:      # right foot ahead: legs swapped (the sim stands in its default stand)
                self.cal_q = self.cal_q[2:4] + self.cal_q[0:2]
            self._centering = False
            self.powered = [True] * 4
            self.state = "CAL"
            self._walk_req = False
            self._lock_robot("calibration")
            self._emit("CALIBRATION: rest pose (knees straight, hips split). Hang the robot up. q <joint> <deg> moves one joint; hips stay 15 deg apart.")
        elif w == "q":
            if self.state == "HOLD":
                self._cal_cmd("cal")
            if self.state != "CAL":
                self._reply(False, "q", "unknown")
                return True
            if len(parts) != 3 or n(1) not in (0, 1, 2, 3) or math.isnan(n(2)):
                return True
            j = int(n(1))
            q = list(self.cal_q)
            q[j] = n(2)
            sgn = -1 if self.xparam("start_r") > 0 else 1        # the order of the stand it is in
            if sgn * (q[0] - q[2]) < 15 - 1e-4:
                self._emit("refused: the hips must stay >= 15 deg apart, in the rest pose's order (the foot tabs collide).")
                self._reply(False, "q", "tabs")
                return True
            self.cal_q = q
            self._centering = False
            self._reply(True, "q")
        elif w == "j":
            if self.state != "CAL":
                self._reply(False, "j", "unknown")
                return True
            if len(parts) == 3 and n(1) in (0, 1, 2, 3) and not math.isnan(n(2)):
                self._p_val[zi + int(n(1))] += n(2)
                self._p_dirty = True
                self._emit(self._zline())
        elif w == "p":
            self._emit(self._zline())
        elif w == "wig":
            a = (lc + " ")[3:].strip()
            if a.startswith("auto"):
                v = num(a[4:])
                if not math.isnan(v):
                    self.shake_auto = max(0.0, min(100.0, v))
            elif a != "?":
                if self.state != "HOLD":
                    self._reply(False, "wig", self._state_word())
                    return True
                self.settles += 1
            self._emit("wig 10.00 deg in 0.40 s, shake 0.1 dps, auto %.2f tries 0 gyro ok" % self.shake_auto)
            self._reply(True, "wig")
        else:
            return False
        return True

    def _bb_record(self):
        """The flight recorder's made-up content: 2.56 s of standing with a slow rock (0.7 Hz) and a 5.45 Hz shake."""
        n = 256
        ms0 = mround(1000 * self._now())
        w1, w2 = 2 * math.pi * 0.7, 2 * math.pi * 5.45
        L = []
        for i in range(n):
            t = i * 0.01
            gain = min(1.0, t / 0.5)
            pitch = 1.2 * math.sin(w1 * t) + 0.25 * math.sin(w2 * t) + 0.03 * random.gauss(0, 1)
            rate = 1.2 * w1 * math.cos(w1 * t) + 0.25 * w2 * math.cos(w2 * t) + 0.3 * random.gauss(0, 1)
            roll = 0.4 * math.sin(2 * math.pi * 0.4 * t) + 0.03 * random.gauss(0, 1)
            sh = 1.8 * math.sin(w2 * t - 1.0)
            du = [gain * -0.6 * pitch, gain * sh, gain * -0.6 * pitch, gain * sh]
            q = [a + b for a, b in zip([1.3, -2, -9.5, -2], du)]
            L.append(encode_sample(i, 1, 0, 0, ms0 + 10 * i, pitch, rate, roll, q, du, gain, 0))
        self._bb_lines = L
        self._bb_first = True

    def _bb_cmd(self, lc: str) -> bool:
        f = lc.split()
        if not f or f[0] != "bb":
            return False
        a = f[1] if len(f) > 1 else ""
        if a == "get" and not self.locked:
            self._reply(False, "bb", "lock_first")
            return True
        if a == "arm":
            self._bb_record()
        n = len(self._bb_lines)
        ms = mround(1000 * self._now())
        self._emit("bb %d %d %d %d" % (n, 0, ms, ms - 500))
        self._reply(True, "bb")
        if a == "get":
            v = [0, n, 70]
            for k in range(2, min(5, len(f))):
                v[k - 2] = num(f[k])
            frm = int(min(max(v[0], 0), n))
            to = frm + int(min(max(v[1], 0), n - frm))
            idx = list(range(frm, to))
            if self._bb_first:
                idx = [i for i in idx if i not in self.bb_drop]
                self._bb_first = False
            self._bb_out = [self._bb_lines[i] for i in idx] + ["bbend %d" % to]
        return True

    def _emit_turn(self):
        self._turn_n += 1
        if self._turn_n > len(self.turn_plan):
            self._emit("gt none")
            return
        k = self.turn_plan[self._turn_n - 1]
        if k == 0:
            self._emit("gt 60.00 55.00 3.00 0.000 0.000 1.000 0.000 0.707 0.707")
            return
        gs = [self.param("gs_x"), self.param("gs_y"), self.param("gs_z")]
        ang = [0.0, 0.0, 0.0]
        ang[k - 1] = 90 * gs[k - 1] / self.gyro_true[k - 1] * (-1) ** self._turn_n
        ax = [[0, 0, 1], [0, 0, 1], [1, 0, 0]][k - 1]
        bx = [[0, 1, 0], [1, 0, 0], [0, 1, 0]][k - 1]
        self._emit("gt %.2f %.2f %.2f %.3f %.3f %.3f %.3f %.3f %.3f" % tuple(ang + ax + bx))

    def _param_cmd(self, lc: str) -> bool:
        parts = lc.strip().split()
        if not parts:
            return False
        w = parts[0]
        pv = lambda i: "pv %s %s" % (P_NAMES[i], _g(self._p_val[i]))
        if w == "plist":
            self._reply(True, "plist")
            for i in range(len(P_NAMES)):
                self._emit(pv(i))
            self._emit("pend %d %s" % (len(P_NAMES), "unsaved" if self._p_dirty else "saved"))
        elif w == "pget":
            i = self._pi(parts[1]) if len(parts) >= 2 else None
            if i is None and len(parts) >= 2 and parts[1] in X_NAMES:
                self._emit("pv %s %s" % (parts[1], _g(self._x_val[X_NAMES.index(parts[1])])))
                self._reply(True, "pget")
                return True
            if i is None:
                self._reply(False, "pget", "unknown_name")
            else:
                self._emit(pv(i))
                self._reply(True, "pget")
        elif w == "pset":
            i = self._pi(parts[1]) if len(parts) >= 3 else None
            if i is None and len(parts) >= 3 and parts[1] in X_NAMES and not math.isnan(num(parts[2])):
                self._x_val[X_NAMES.index(parts[1])] = num(parts[2])
                self._emit("pv %s %s" % (parts[1], _g(num(parts[2]))))
                self._reply(True, "pset")
                return True
            if i is None:
                self._reply(False, "pset", "unknown_name")
                return True
            if not P_LIVE[i] and self.state == "RUN":
                self._reply(False, "pset", "balancing_hold_first")
                return True
            if P_NAMES[i].startswith("con_"):
                self._reply(False, "pset", "use_map_command")
                return True
            v = num(parts[2])
            if math.isnan(v) or v < P_LO[i] or v > P_HI[i]:
                self._reply(False, "pset", "out_of_range")
                return True
            self._p_val[i] = v
            self._p_dirty = True
            self._emit(pv(i))
            self._reply(True, "pset")
        elif w == "psave":
            if not self.locked or self.mode != "STAND":
                self._reply(False, "psave", "lock_first")
                return True
            self._p_saved = list(self._p_val)
            self._p_dirty = False
            self._emit("saved %d values in flash: they replace config.h at every start-up" % len(self._p_val))
            self._reply(True, "psave")
        elif w == "pload":
            if self.state == "RUN":
                self._reply(False, "pload", "balancing_hold_first")
            elif self._p_saved is None:
                self._reply(False, "pload", "nothing_saved")
            else:
                self._p_val = list(self._p_saved)
                self._p_dirty = False
                self._reply(True, "pload")
        elif w == "pdef":
            if self.state == "RUN":
                self._reply(False, "pdef", "balancing_hold_first")
            else:
                self._p_val = list(P_DEF)
                self._p_dirty = True
                self._reply(True, "pdef")
        elif w == "map":
            ci = self._pi("con_lh")
            mapline = lambda: "map: left hip C%d, left knee C%d, right hip C%d, right knee C%d" % tuple(int(self._p_val[ci + k]) for k in range(4))
            if len(parts) == 1:
                self._emit(mapline())
                self._reply(True, "map")
                return True
            j = CODES.index(parts[1]) if len(parts) == 3 and parts[1] in CODES else None
            k = num(parts[-1])
            if j is None or k not in (1, 2, 3, 4):
                self._reply(False, "map", "usage")
                return True
            if self.state == "RUN":
                self._reply(False, "map", "balancing_hold_first")
                return True
            old = self._p_val[ci + j]
            for m in range(4):
                if self._p_val[ci + m] == k:
                    self._p_val[ci + m] = old
            self._p_val[ci + j] = k
            self._p_dirty = True
            self._emit(mapline())
            self._reply(True, "map")
        elif w == "sa":
            j = CODES.index(parts[1]) if len(parts) == 3 and parts[1] in CODES else None
            d = num(parts[2]) if len(parts) == 3 else float("nan")
            if j is None or math.isnan(d):
                self._reply(False, "sa", "usage")
                return True
            if self.state == "RUN" and self.mode != "STAND":
                self._reply(False, "sa", "moving")
                return True
            if not (self.state == "CAL" and self._centering):
                self.powered = [False] * 4
                self.motor_deg = [0.0] * 4
                self._lock_robot("manual motor control")
            self.powered[j] = True
            self.motor_deg[j] = max(-85.5, min(85.5, d))
            self.state = "CAL"
            self._centering = True
            self._walk_req = False
            self._reply(True, "sa")
        elif w in ("center", "centre"):
            if self.state == "RUN" and self.mode != "STAND":
                self._reply(False, "center", "moving")
                return True
            j = None
            if len(parts) >= 2:
                joined = "".join(parts[1:])
                if joined in CODES:
                    j = CODES.index(joined)
                elif joined in [x.replace(" ", "") for x in JNAMES]:
                    j = [x.replace(" ", "") for x in JNAMES].index(joined)
            if len(parts) >= 2 and j is None and parts[1] != "all":
                self._reply(False, "center", "usage")
                return True
            if j is None:
                self.powered = [True] * 4
                self.motor_deg = [0.0] * 4
            elif self.state == "CAL" and self._centering:
                self.powered[j] = True
                self.motor_deg[j] = 0.0
            else:
                self.powered = [False] * 4
                self.powered[j] = True
                self.motor_deg = [0.0] * 4
            self.state = "CAL"
            self._centering = True
            self._walk_req = False
            self._lock_robot("centering")
            if j is None:
                self._emit("CENTER: every servo at the middle of its travel (1500 us). Fit each leg fully extended (straight down) now.")
            else:
                on = ", ".join(JNAMES[m] for m in range(4) if self.powered[m])
                self._emit("CENTER %s on C%d: 1500 us. Centred: %s; the others are limp. h leaves." % (
                    JNAMES[j], int(self._p_val[self._pi("con_" + CODES[j])]), on))
            self._reply(True, "center")
        else:
            return False
        return True

    def _ota_cmd(self, lc: str) -> bool:
        parts = lc.strip().split()
        if not parts:
            return False
        w = parts[0]
        if w == "ver":
            self._emit("ver %s %d %08x %s" % (self.fw_name, self.fw_size, self.fw_crc, self.fw_build))
            self._reply(True, "ver")
            return True
        if w != "ota":
            return False
        sub = parts[1] if len(parts) >= 2 else "status"
        o = self._ota
        safe = self.locked and self.mode == "STAND"
        if sub == "status":
            self._emit("ota %s %d/%d" % (o["st"], len(o["buf"]), o["cs"]))
            self._reply(True, "ota")
        elif sub == "begin":
            if not safe:
                self._reply(False, "ota", "lock_first")
                return True
            if len(parts) < 6:
                self._reply(False, "ota", "usage")
                return True
            try:
                v = [int(x, 16) for x in parts[2:6]]
            except ValueError:
                self._reply(False, "ota", "usage")
                return True
            cs, rs = v[0], v[1]
            if cs < 16 or rs < 1024:
                self._reply(False, "ota", "usage")
                return True
            base = (0x3FE00 - cs) // 256 * 256
            img_end = 0x2000 + self.fw_size
            if cs >= 0x3FE00 or base < math.ceil(img_end / 256) * 256 or 0x2000 + rs > base:
                self._reply(False, "ota", "too_big")
                return True
            self._ota = {"st": "receiving", "cs": cs, "rs": rs, "cc": v[2], "rc": v[3], "buf": bytearray(), "fail": "",
                         "last": self._now()}
            self._emit("ota receiving %d bytes at 0x%x" % (cs, base))
            self._reply(True, "ota")
        elif sub == "end":
            if o["st"] == "ready":
                self._reply(True, "ota")
                return True
            if o["st"] != "receiving":
                self._reply(False, "ota", "not_started")
                return True
            if o["fail"]:
                o["st"] = "idle"
                self._reply(False, "ota", o["fail"])
                return True
            if len(o["buf"]) != o["cs"]:
                self._reply(False, "ota", "short_%d" % len(o["buf"]))
                return True
            if _ota.crc32(o["buf"]) != o["cc"]:
                o["st"] = "idle"
                self._reply(False, "ota", "bad_crc")
                return True
            try:
                raw = _ota.lzss_unpack(o["buf"], o["rs"])
            except ValueError:
                raw = b""
            if len(raw) != o["rs"] or _ota.crc32(raw) != o["rc"]:
                o["st"] = "idle"
                self._reply(False, "ota", "bad_image")
                return True
            sp, rv = struct.unpack("<II", raw[:8])
            if sp < 0x20000000 or sp > 0x20008000 or rv % 2 != 1 or rv < 0x2000 or rv >= 0x2000 + o["rs"]:
                o["st"] = "idle"
                self._reply(False, "ota", "not_a_program")
                return True
            o["st"] = "ready"
            self._emit("ota ready")
            self._reply(True, "ota")
        elif sub == "apply":
            if o["st"] != "ready":
                self._reply(False, "ota", "not_ready")
                return True
            if not safe:
                self._reply(False, "ota", "lock_first")
                return True
            self._emit("ota applying: restarting with the new firmware")
            self._reply(True, "ota")
            self._apply_at = self._now() + 0.5
        elif sub == "abort":
            o["st"] = "idle"
            self._reply(True, "ota")
        else:
            self._reply(False, "ota", "usage")
        return True

    def _apply_update(self):
        o = self._ota
        self._apply_at = math.inf
        self.fw_size = o["rs"]
        self.fw_crc = o["rc"]
        self.fw_build = _dt.datetime.now().strftime("%b %d %Y %H:%M:%S")
        self.updates += 1
        self._ota = self._ota_idle()
        self._conn = False
        self._away_until = self._now() + self.reboot_s
        self.restart()

    def _run(self):
        while self._running:
            time.sleep(0.05)
            try:
                with self._lock:
                    self.step()
            except Exception as e:     # pragma: no cover - as the MATLAB timer, never stop the robot
                print("SimLink: %s" % e)

    def step(self):
        t = self._now()
        if t >= self._apply_at:
            self._apply_update()
        if t >= self._gyro_done_at:
            self._gyro_done_at = math.inf
            if self.gyro_moved > 0:
                self.gyro_moved -= 1
                self._emit("NOT done: the robot moved. The gyro bias is unchanged; keep it still and send g again")
                self._reply(False, "g", "moving")
            else:
                self._emit("done")
                self._reply(True, "g")
        if self._seq is not None:                    # w N: settle, step (1 s of walking), land, next
            q = self._seq
            if self.locked or self.state != "RUN":
                self._emit("ev seq fail stopped %d" % q["done"])
                q = None
            elif q["stage"] == "settle" and t >= q["t"]:
                if self.seq_fail_settle > 0 and q["done"] + 1 >= self.seq_fail_settle:
                    self._emit("ev seq fail settle %d" % q["done"])
                    q = None
                else:
                    self._emit("ev seq step %d %s" % (q["done"] + 1, q["side"]))
                    self._walk_req = True
                    self.mode = "START"
                    self._mode_t = t
                    q["stage"], q["t"] = "walk", t + 1.0
            elif q["stage"] == "walk" and t >= q["t"]:
                self._walk_req = False
                q["stage"] = "land"
            elif q["stage"] == "land" and self.mode == "STAND":
                q["done"] += 1
                self._emit("ev seq landed %d" % q["done"])
                q["side"] = "R" if q["side"] == "L" else "L"
                if q["done"] >= q["n"]:
                    self._emit("ev seq done %d" % q["done"])
                    q = None
                else:
                    q["stage"], q["t"] = "settle", t + 0.8
            self._seq = q
        if t >= self._turn_at:
            self._turn_at = math.inf
            self._emit_turn()
        if self._bb_out:
            out, self._bb_out = self._bb_out[:20], self._bb_out[20:]
            for ln in out:
                self._emit(ln)
        if self._ota["st"] == "receiving" and t - self._ota["last"] > 30:
            self._ota["st"] = "idle"
        while self._queue:
            self._handle(self._queue.pop(0))
        if not self.locked and self._armed and t - self._last_rx > self.keep_alive_timeout:
            self._lock_robot("no keep-alive")
        if self.mode == "START":
            if t - self._mode_t > 1.0:
                self.mode = "WALK"
                self._mode_t = t
        elif self.mode == "WALK":
            if not self._walk_req:
                self.mode = "STOP"
                self._mode_t = t
                self._stop_dur = 1.5 if self.homing else 0.8 + 1.6 * random.random()
        elif self.mode == "STOP":
            if t - self._mode_t > self._stop_dur:
                self.mode = "STAND"
                if self.homing:
                    self.at_home = True
                    self.homing = False
                    self._emit("ev home_done")
                else:
                    self.at_home = random.random() < 0.5
        if self._conn and t - self._last_tele >= 0.1:
            self._last_tele = t
            moving = self.mode in ("START", "WALK", "STOP")
            amp = 1 + 9 * moving
            if moving:
                pitch = amp * math.sin(2 * math.pi * t / 1.6) + 0.3 * random.gauss(0, 1)
                roll = 0.6 * amp * math.sin(2 * math.pi * t / 3.2) + 0.3 * random.gauss(0, 1)
            else:
                sgn = self.ori_sign if self._ori_set else 1
                pitch = sgn * self.tilt[0] + 0.08 * random.gauss(0, 1)
                roll = self.tilt[1] + 0.08 * random.gauss(0, 1)
            if self.state == "FALLEN":
                pitch, roll = -78, 20
            self._emit(compact_telemetry(self.tele_state(), self.locked, pitch, roll, self.batt))
            if self._joints:
                if self.state == "CAL":
                    q = list(self.cal_q)
                elif self.state != "RUN":
                    q = [7.5, 0, -7.5, 0]
                elif not moving:
                    q = [1.3, -2, -9.5, -2]
                else:
                    ph = (t / 3.2) % 1
                    sw = math.sin(math.pi * ((2 * ph) % 1)) ** 2
                    hs = 12 * math.cos(2 * math.pi * ph)
                    q = [-hs, -3, hs + 6 * sw, -70 * sw] if ph < 0.5 else [-hs + 6 * sw, -70 * sw, hs, -3]
                gl = {"STAND": "S", "START": "A", "WALK": "W", "STOP": "P"}[self.mode]
                self._emit("Q%d,%d,%d,%d,%d,%s" % (mround(1000 * t), *[mround(10 * x) for x in q], gl))

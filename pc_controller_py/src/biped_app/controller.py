"""The app's logic without a UI (ControllerApp.m): connection, keep-alive, replies and time-outs, telemetry, the
session log, the control constants (Tuning), wiring, motors, servo zeros, the robot tests, the firmware update and the
pose for the Robot view. The UI only reads this state and calls these methods, so the tests drive it directly.

Threads: the link calls line_fcn from its own thread; lines go to an inbox and are worked through, in order, on the
controller's clock thread (every 20 ms), which also runs the 0.25 s timer of the MATLAB app and the Walk sequence
clock. Every change of state happens under self.lock.
"""
from __future__ import annotations

import datetime as _dt
import math
import os
import queue
import re
import subprocess
import sys
import threading
import time

from . import ota as _ota
from . import paths
from .params import config_lines
from .protocol import command_word, num, parse_joints, parse_telemetry
from .testlist import TESTS

NAN = float("nan")


def ternary(c, a, b):
    return a if c else b


class Controller:
    KEEPALIVE_S = 1.0
    REPLY_TIMEOUT_S = 0.5
    UNLOCK_REPLY_S = 4.0        # u: the robot measures its gyro (2 s) before "ok u" (seen 2.1 s on the robot, 2026-12-04)
    BATT_WARN_V = 3.5
    BATT_CRIT_V = 3.4          # battery critical level: stop and charge (pc_controller/UI_DESIGN_SPEC.md UI-ST-6)
    # colour tokens of UI_DESIGN_SPEC.md 9.1 (UI-VD-2: no colour outside that table). Display only: nothing the robot is
    # sent or what the app decides depends on them.
    C_TEXT, C_NEUTRAL = "#1a1a1a", "#595959"          # body text; waiting / unknown
    C_DANGER, C_CAUTION = "#b00020", "#8a5a00"        # FALLEN, LIMP, critical; LOCKED, HOLD, CAL, low, refusals
    C_NORMAL, C_ACTIVE = "#1b7a1b", "#0b5cad"         # STANDING, connected; walking, starting, stopping, homing
    C_ESTOP, C_ESTOP_SURROUND = "#c62828", "#ffd200"  # E-STOP only, on a yellow band (IEC 60204-1 10.7.1)
    C_PITCH, C_ROLL = "#0072b2", "#d55e00"            # chart lines (Okabe-Ito blue / vermilion)
    WAITING = "waiting for the robot"                 # the state word before the first telemetry (UI-ST-3)
    REFUSAL_WORDS = {"locked": "the robot is locked", "lock_first": "lock the robot first",
                     "out_of_range": "the value is out of range", "not_available": "not available on this robot",
                     "tabs": "the hips would be closer than 15 deg", "usage": "wrong form of the command",
                     "unknown": "the robot does not know this command", "use_map_command": "connectors are changed with map",
                     "moving": "the robot was moving", "ori": "calibrate the IMU orientation first",
                     "fallen": "the robot has fallen: reset it first"}
    CHART_S = 10.0
    TIMER_S = 0.25
    NO_REPLY = ["cal", "j", "q", "p", "o", "g", "kp", "ki", "kd", "gains", "legs", "t", "?", "help"]
    SLOW = ["plist", "pget", "pset", "psave", "pload", "pdef", "map", "center", "ver", "ota"]
    MOTOR_MAX_DEG = 85
    MOTOR_TX_S = 0.12
    OTA_CHUNK = _ota.CHUNK
    JOINT_LABELS = ["Left hip", "Left knee", "Right hip", "Right knee"]
    JOINT_CODES = ["lh", "lk", "rh", "rk"]
    CONN_PARAMS = ["con_lh", "con_lk", "con_rh", "con_rk"]
    REV_PARAMS = ["rev_lh", "rev_lk", "rev_rh", "rev_rk"]
    ZERO_PARAMS = ["zero0", "zero1", "zero2", "zero3"]
    US_PER_DEG = 2000 / 180
    ZERO_NUDGE_DEG = [-1, -0.2, 0.2, 1]
    SERVO_DIR_DEF = [-1, 1, 1, -1]
    ZERO_DEF = [1348, 1665, 1198, 1467]
    ZERO_FILE = "zeros_for_firmware.txt"
    TEST_OUT_LINES = 400
    STATE_NAMES = {"L": "LOCKED"}

    def __init__(self, link, log_dir: str | None = None, start_clock: bool = True, is_sim: bool | None = None):
        self.link = link
        self.robot_name = "ABC-Biped"
        self.lock = threading.RLock()
        self.t0 = time.monotonic()
        self.is_sim = is_sim if is_sim is not None else type(link).__name__ == "SimLink"
        # robot state
        self.connected = False
        self.robot_state = "-"
        self.locked = True
        self.batt = NAN
        self.pitch = NAN
        self.roll = NAN
        self.last_reply = ""
        self.last_event = ""
        self.status_text = "press Connect (robot name: %s)" % self.robot_name
        self.log_lines: list[str] = []          # newest first (the main window's log box, 200 lines)
        self.tune_log: list[str] = []           # the Tuning window's log, newest first
        self.hist: list[tuple] = []             # [pc_time pitch roll], last CHART_S
        # control constants
        self.params: dict[str, float] = {}
        self.param_names: list[str] = []
        self.params_status = ""
        self.edited: list[str] = []
        self.edit_vals: dict[str, float] = {}
        self.pset_sent: dict[str, float] = {}
        self.fw_version = ""
        self.start_side = ""                    # "R" / "L": the robot's default stand, which foot is ahead (start_r; "start R now R", 2026-12-05)
        self.stand_side = ""                    # "R" / "L": the foot ahead in the stand the gait clock is at now (same line)
        self.side_n = 0                         # how many of those lines have come (leg_straight waits for a fresh one)
        self.conn_shown = [NAN] * 4             # wiring last copied into the drop-downs
        self.conn_pick = [1, 2, 3, 4]           # the Tuning window's wiring drop-downs
        # motors
        self.motor_deg = [NAN] * 4
        self._motor_want = [NAN] * 4
        self._last_motor_tx = -math.inf
        # joint stream / Robot view
        self.joint_q = [NAN] * 4
        self.joint_t = -math.inf
        self.view_open = lambda: False          # the UI sets this: Robot view tab shown and in Live mode
        self._tq_t = -math.inf
        # tests tab
        self.tests = TESTS
        self.test_running = False
        self.test_name = ""
        self.test_exit = NAN
        self.test_output = ""
        self.test_status = "pick a test"
        self._test_proc = None
        self._test_log = ""
        self._test_t0 = 0.0
        self._test_reconnect = False
        self._test_estop = False
        self._estop_on_connect = False
        # servo zeros
        self._zero_sent = [NAN] * 4
        self._zero_sent_t = [-math.inf] * 4
        self._zero_read_t = -math.inf
        self.zero_out: list[str] = []
        self.clipboard_request = ""             # the UI copies this to the clipboard when it changes
        self.zero_cfg, self.servo_dir = self.read_firmware_config()
        # link bookkeeping
        self._tx_queue: list[str] = []
        self._pending = {"cmd": "", "t": 0.0}
        self.want_connected = False
        self.connecting = False
        self._last_reconnect = 0.0
        self._misses = 0
        self._last_tx = -math.inf
        self.ota_reply = ""
        self.ota_status = ""
        # helpers that hook in (set by their modules)
        self.rec = None                         # recorder.RecorderSession
        self.seq = None                         # walkseq.WalkSeqRunner
        self.walk_btn_run = ""                  # run folder of the sequence the Drive tab's Walk started (walk / stop_walk)
        self.imu = None                         # imucal.ImuCal (while its window is open)
        self.trials = None                      # triallog.TrialLog
        # session log
        self.log_dir = log_dir or paths.log_dir()
        os.makedirs(self.log_dir, exist_ok=True)
        self.log_file = os.path.join(self.log_dir, "session_" + _dt.datetime.now().strftime("%Y%m%d_%H%M%S") + ".csv")
        self._fid = open(self.log_file, "w", encoding="utf-8", newline="")
        self._fid.write("pc_time_s,dir,text\n")
        self._inbox: queue.Queue = queue.Queue()
        link.line_fcn = self._inbox.put
        self._running = True
        self._clock = None
        if start_clock:
            self._clock = threading.Thread(target=self._clock_loop, name="biped-controller", daemon=True)
            self._clock.start()

    # ================================================================ time and closing
    def now(self) -> float:
        return time.monotonic() - self.t0

    def close(self):
        self._running = False
        if self._clock is not None and self._clock is not threading.current_thread():
            self._clock.join(2)
        if self.test_running:
            self._kill_test()
        try:
            self.link.disconnect()
        except Exception:
            pass
        if self.is_sim and hasattr(self.link, "close"):
            self.link.close()
        if self.seq is not None:
            self.seq.close()
        with self.lock:
            if self._fid:
                self._fid.close()
                self._fid = None

    def _clock_loop(self):
        next_timer = 0.0
        next_seq = 0.0
        while self._running:
            try:
                self.process_inbox()
                t = self.now()
                if t >= next_timer:
                    next_timer = t + self.TIMER_S
                    self.on_timer()
                if t >= next_seq:
                    next_seq = t + 0.05
                    if self.seq is not None:
                        with self.lock:
                            self.seq.tick()
                    if self.imu is not None:
                        with self.lock:
                            self.imu.on_timer()
            except Exception as e:      # as the MATLAB timer: report, keep going
                print("Controller clock: %r" % e, file=sys.stderr)
            time.sleep(0.02)

    def process_inbox(self):
        while True:
            try:
                line = self._inbox.get_nowait()
            except queue.Empty:
                return
            with self.lock:
                self.on_line(line)

    # ================================================================ connection
    def connect(self):
        # One attempt at a time: a scan takes seconds, and the 3 s auto-reconnect must not start a second one meanwhile
        # (seen on the phone, 2026-12-04: the Connect button's attempt and the timer's both connected).
        with self.lock:
            self.want_connected = True
            if self.connecting or self.connected:
                return
            self.connecting = True
            self.set_status("scanning for %s..." % self.robot_name)
        try:
            self._connect_once()
        finally:
            with self.lock:
                self.connecting = False
                self._last_reconnect = self.now()

    def _connect_once(self):
        try:
            self.link.connect(self.robot_name)            # (no lock: a scan takes seconds; E-STOP stays usable)
            with self.lock:
                self.connected = True
                self.log("info", "connected (RSSI %g dBm)" % getattr(self.link, "rssi", NAN))
                self.set_status("connected")
                self.send("i")
                if self._estop_on_connect:
                    self._estop_on_connect = False
                    self.estop()
        except Exception as e:
            with self.lock:
                self.connected = False
                self.set_status("not connected: %s" % e)
                self.log("info", "connect failed: %s" % e)

    def disconnect(self):
        with self.lock:
            self.want_connected = False
            self.connected = False
            self.robot_state = "-"
        try:
            self.link.disconnect()
        except Exception:
            pass
        with self.lock:
            self.log("info", "disconnected by user")
            self.set_status("disconnected")

    def set_link(self, link):
        """Use another link (the real robot or the simulated one). Only while disconnected."""
        with self.lock:
            old = self.link
            self.want_connected = False
            self.connected = False
            self.robot_state = "-"
            self.link = link
            self.is_sim = type(link).__name__ == "SimLink"
            self.robot_name = getattr(link, "name", "ABC-Biped") if self.is_sim else "ABC-Biped"
            link.line_fcn = self._inbox.put
            self.set_status("press Connect (robot name: %s)" % self.robot_name)
        try:
            old.disconnect()
            if hasattr(old, "close"):
                old.close()
        except Exception:
            pass

    def toggle_connect(self):
        if self.connected:
            self.disconnect()
        else:
            threading.Thread(target=self.connect, daemon=True).start()

    # ================================================================ commands
    def send(self, cmd: str):
        with self.lock:
            cmd = str(cmd)
            if not self.connected:
                self.set_reply("not connected - nothing sent")
                return
            try:
                self.link.send(cmd)
                self._last_tx = self.now()
                self.log("tx", cmd)
                w = command_word(cmd)
                if w == "pset":
                    f = cmd.strip().split()
                    if len(f) >= 3 and not math.isnan(num(f[2])):
                        self.pset_sent[f[1]] = num(f[2])
                elif w in ("pdef", "pload"):
                    self.pset_sent.clear()
                if w == "wc":
                    w = "w"                  # the robot answers wc (the bare gait clock) with "ok w" / "err w"
                if w != "k" and w not in self.NO_REPLY:
                    self._pending = {"cmd": w, "t": self.now()}
            except Exception as e:
                self.link_lost("send failed: %s" % e)

    def walk_button_file(self) -> str | None:
        """walk_button.txt: the app's sequences folder first, then the copy shipped in the app."""
        for d in ([self.seq.seq_dir] if self.seq is not None else []) + [paths.bundled_sequences_dir()]:
            f = os.path.join(d, "walk_button.txt")
            if os.path.isfile(f):
                return f
        return None

    def walk(self):
        """The Drive tab's Walk (button, W, Up), as MATLAB walk() of 2026-12-05: runs sequences/walk_button.txt
        through the Walk sequence runner (the working walk's settings, about 8 s for the stand to settle, then plain
        w: the robot steps until Stop, a fall or a lock). Without that file it sends a bare w as before."""
        with self.lock:
            f = self.walk_button_file()
            if self.seq is None or not f:
                self.send("w")
                return
            if self.seq.running:
                self.set_reply("Walk: a sequence is already running (Stop ends the walk)")
                return
            with open(f, encoding="utf-8") as fh:
                text = fh.read()
            if self.seq.start(text, 1):
                self.walk_btn_run = self.seq.run_dir
                self.set_reply("Walk: sending the walk settings; the first step follows in about 10 s. Stop ends the walk.")
            else:
                self.set_reply("Walk not started: see the Walk sequence tab")

    def stop_walk(self):
        """The Drive tab's Stop (button, S, Space): s to the robot, as always. If Walk's sequence has not sent its w
        yet, the sequence is ended too (no lock), so the robot does not start walking after a Stop."""
        with self.lock:
            self.send("s")
            q = self.seq
            if q is not None and q.running and self.walk_btn_run and q.run_dir == self.walk_btn_run and not q.walked():
                q.cancel("Stop pressed before the walk began")

    def estop(self):
        self.send("x")            # immediate; never waits for the keep-alive

    def rest(self):
        """The low-power rest pose (firmware h), then lock."""
        self.send("h")
        self.send("l")

    def send_seq(self, cmds):
        """Several commands one after the other, one per timer tick (0.25 s): Bluetooth drops faster writes."""
        with self.lock:
            self._tx_queue += [str(c) for c in cmds]

    def quick(self, cmd: str):
        self.add_log("> " + cmd)
        self.send(cmd)

    # ================================================================ the drive buttons
    def buttons(self) -> dict:
        c, st, un = self.connected, self.robot_state, not self.locked
        standing = st == "STANDING"
        return {
            "Connect": not self.test_running,
            "Unlock": c and st in ("LOCKED", "HOLD") and (self.locked or st == "HOLD"),
            "Lock": c and un,
            "Walk": c and un and standing,
            "Stop": c,
            "Home": c and un and standing,
            "Reset": c and st in ("FALLEN", "LIMP"),
            "Rest": c and st not in ("FALLEN", "LIMP", "-"),
            "Estop": c,
            "EstopTop": c,
            "Back": False,                   # stretch goal: hidden (SPEC 7.1)
        }

    def batt_warning(self) -> bool:
        return not math.isnan(self.batt) and self.batt < self.BATT_WARN_V

    def batt_critical(self) -> bool:
        return not math.isnan(self.batt) and self.batt < self.BATT_CRIT_V

    def batt_colour(self) -> str:
        """UI-ST-6: normal at 3.50 V and above, caution below 3.50 V, danger below 3.40 V (and in words, batt_text)."""
        return self.C_DANGER if self.batt_critical() else (self.C_CAUTION if self.batt_warning() else self.C_TEXT)

    def batt_text(self) -> str:
        """The top bar's battery label, with which foot the robot stands with ahead."""
        if math.isnan(self.batt):
            s = "battery: -"
        elif self.batt_critical():
            s = "battery critical: %.2f V, stop and charge" % self.batt
        elif self.batt_warning():
            s = "battery low: %.2f V" % self.batt
        else:
            s = "battery: %.2f V" % self.batt
        return s + self.side_text()

    def state_word(self, st: str | None = None) -> str:
        """The Drive screen's state word: "waiting for the robot" before the first telemetry (UI-ST-3)."""
        st = self.robot_state if st is None else st
        return self.WAITING if st == "-" else st

    def tilt_text(self) -> str:
        """Pitch and roll, or nothing while there is no reading (not "nan")."""
        if math.isnan(self.pitch) or math.isnan(self.roll):
            return ""
        return "  pitch %+.1f deg   roll %+.1f deg" % (self.pitch, self.roll)

    def link_text(self, simulated: bool) -> str:
        """UI-SH-3: the simulated robot is named in the link label, so a demo on it is never taken for the robot."""
        return ("CONNECTED" + (" (simulated robot)" if simulated else "")) if self.connected else "NOT CONNECTED"

    def link_colour(self) -> str:
        return self.C_NORMAL if self.connected else self.C_DANGER

    @classmethod
    def reply_words(cls, s: str) -> tuple:
        """UI-SAF-12: (text, refused). A refusal gets its reason in words where one is known. Display only:
        last_reply keeps the robot's own line."""
        s = str(s)
        refused = s.startswith("err ") or s.startswith("no reply")
        if not s.startswith("err "):
            return s, refused
        w = s.split()
        why = cls.REFUSAL_WORDS.get(w[-1]) if w else None
        return s + ("  (refused: %s)" % why if why else "  (refused)"), refused

    def side_text(self) -> str:
        """Which foot the robot stands with ahead by default (and now, if different); "" before the robot has said."""
        if not self.start_side:
            return ""
        w = {"R": "right", "L": "left"}
        s = "     stands %s foot ahead" % w[self.start_side]
        if self.stand_side and self.stand_side != self.start_side:
            s += " (now %s)" % w[self.stand_side]
        return s

    @classmethod
    def state_colour(cls, st: str) -> str:
        """UI_DESIGN_SPEC.md 7.2 (IEC 60073 meanings)."""
        if st in ("FALLEN", "LIMP"):
            return cls.C_DANGER
        if st in ("LOCKED", "HOLD", "CAL"):
            return cls.C_CAUTION
        if st in ("WALKING", "STARTING", "STOPPING", "HOMING"):
            return cls.C_ACTIVE
        if st == "STANDING":
            return cls.C_NORMAL
        return cls.C_NEUTRAL

    def key(self, key: str, drive_tab: bool) -> None:
        """Keys: Esc = E-STOP everywhere; U L W/Up S/Space H R P on the Drive tab only (the others have text boxes)."""
        k = key.lower()
        if k in ("escape", "esc"):
            self.estop()
            return
        if not drive_tab:
            return
        b = self.buttons()
        if k == "p":
            if b["Rest"]:
                self.rest()
            return
        m = {"u": ("u", "Unlock"), "l": ("l", "Lock"), "w": ("w", "Walk"), "uparrow": ("w", "Walk"), "up": ("w", "Walk"),
             "s": ("s", "Stop"), "space": ("s", "Stop"), "h": ("home", "Home"), "r": ("r", "Reset")}
        if k in m and b[m[k][1]]:
            if m[k][0] == "w":
                self.walk()
            elif m[k][0] == "s":
                self.stop_walk()
            else:
                self.send(m[k][0])

    # ================================================================ motors (firmware sa / center)
    def set_motor(self, k: int, deg: float):
        """Motor k (0-3 = left hip, left knee, right hip, right knee) to deg from mid travel (sent within 0.12 s)."""
        with self.lock:
            d = max(-self.MOTOR_MAX_DEG, min(self.MOTOR_MAX_DEG, float(deg)))
            self._motor_want[k] = float(int(math.copysign(math.floor(abs(d) + 0.5), d)))
            self.flush_motors()

    def motor_shown(self, k: int) -> float:
        """The slider / box value of motor k."""
        w = self._motor_want[k]
        if not math.isnan(w):
            return w
        return 0.0 if math.isnan(self.motor_deg[k]) else self.motor_deg[k]

    def home_motor(self, k: int | None):
        """Motor k to the middle of its travel (firmware "center <joint>"); k None: every motor."""
        with self.lock:
            self._motor_want = [NAN] * 4
            if k is None:
                self.send("center")
                self.motor_deg = [0.0] * 4
            else:
                self.send("center %s" % self.JOINT_CODES[k])
                self.motor_deg[k] = 0.0
            self._last_motor_tx = self.now()

    def leave_motors(self):
        with self.lock:
            self.send("h")
            self._motor_want = [NAN] * 4
            self.motor_deg = [NAN] * 4

    def set_reversed(self, k: int, tf: bool):
        with self.lock:
            self.send("pset %s %d" % (self.REV_PARAMS[k], 1 if tf else 0))
            if not math.isnan(self.motor_deg[k]):
                self._motor_want[k] = self.motor_deg[k]
                self.motor_deg[k] = NAN

    def flush_motors(self):
        if not self.connected or all(math.isnan(x) for x in self._motor_want):
            return
        t = self.now()
        if t - self._last_motor_tx < self.MOTOR_TX_S:
            return
        for k in range(4):
            w = self._motor_want[k]
            if math.isnan(w):
                continue
            if w != self.motor_deg[k] or math.isnan(self.motor_deg[k]):
                self.send("sa %s %d" % (self.JOINT_CODES[k], w))
                self.motor_deg[k] = w
            self._motor_want[k] = NAN
        self._last_motor_tx = t

    def open_motors(self):
        if self.connected and not all(self.CONN_PARAMS[k] in self.params and self.REV_PARAMS[k] in self.params for k in range(4)):
            self.send("plist")

    def motor_rows(self) -> dict:
        """What the Motors window shows (refreshMotors)."""
        manual = self.robot_state == "CAL"
        if not manual and self.robot_state != "-" and self.now() - self._last_motor_tx > 1:
            self.motor_deg = [NAN] * 4                 # the robot left motor mode (h, reset, ...)
        rows = []
        for k in range(4):
            c = self.CONN_PARAMS[k]
            r = self.REV_PARAMS[k]
            md = self.motor_deg[k]
            rows.append({
                "label": self.JOINT_LABELS[k],
                "conn": "C%d" % round(self.params[c]) if c in self.params else "-",
                "rev_enabled": self.connected and r in self.params,
                "rev": self.params.get(r, 0) >= 0.5,
                "state": ternary(manual, "limp", "-") if math.isnan(md) else "%+d deg" % round(md),
                "value": self.motor_shown(k),
            })
        if not self.connected:
            st = "not connected"
        elif manual:
            st = "motor mode: robot locked"
        else:
            st = "robot %s (move or center a servo to start)" % self.robot_state
        return {"rows": rows, "status": st, "enabled": self.connected}

    # ================================================================ servo zeros
    def zeros4(self) -> list:
        return [self.params.get(n, NAN) for n in self.ZERO_PARAMS]

    def read_zeros(self):
        self.send("plist")
        if self.fw_version == "":
            self.send_seq(["ver"])

    def open_zeros(self):
        """The Servo zeros screen reads the zeros itself when it opens (it had a Read from robot button; 2026-12-06).
        Called again by the screen refresh, so it also reads them after a connect; at most once every 3 s."""
        if self.connected and any(math.isnan(x) for x in self.zeros4()) and self.now() - self._zero_read_t > 3:
            self._zero_read_t = self.now()
            self.read_zeros()

    def joint_dir(self, k: int) -> int:
        d = self.servo_dir[k]
        if self.params.get(self.REV_PARAMS[k], 0) >= 0.5:
            d = -d
        return d

    def leg_straight(self, side: str):
        """Calibration pose with one leg straight down (q = 0 at its hip and knee): side "L" or "R". The other thigh is
        15 deg away, because the foot tabs collide when both hips are at 0. Hang the robot up or hold it.
        The robot keeps the hips in the order of the stand it is in (cal starts from that rest pose; q refuses a move that
        crosses the hips), so the other thigh goes BACK when the straight leg is the one ahead in that stand and FORWARD
        otherwise. Which foot is ahead is asked first (i -> "start R|L now R|L", firmware 2026-12-05). Waits up to 3 s:
        call it off the UI thread."""
        side = side.upper()
        with self.lock:
            n0 = self.side_n
            self.send("i")
        if self.wait_until(lambda: self.side_n > n0, 3):
            ahead = self.stand_side
        elif self.start_side:          # older firmware: no status line; its start_r (plist) is the best guess
            ahead = self.start_side
            self.log("info", "leg straight: the robot did not say which foot is ahead now; using its default stand (%s)" % ahead)
        else:
            ahead = "L"
            self.log("info", "leg straight: the robot did not say which foot is ahead; assuming the left (the robot refuses a move that crosses the hips)")
        other = -15 if side == ahead else 15       # the other thigh: back if this leg is the one ahead, else forward
        if side == "L":
            cmds = ["cal", "q 2 %g" % other, "q 0 0", "q 1 0"]
        else:
            cmds = ["cal", "q 0 %g" % other, "q 2 0", "q 3 0"]
        self.log("info", "leg straight %s (robot stands %s foot ahead): %s" % (side, ahead, ", ".join(cmds)))
        with self.lock:
            self.send_seq(cmds)

    def set_zero(self, k: int, us: float):
        with self.lock:
            us = int(math.floor(max(600, min(2400, float(us))) + 0.5))
            self.send("pset %s %d" % (self.ZERO_PARAMS[k], us))
            self._zero_sent[k] = us
            self._zero_sent_t[k] = self.now()

    def nudge_zero(self, k: int, deg: float):
        with self.lock:
            z = self.zeros4()
            if self.now() - self._zero_sent_t[k] < 1.5:
                z[k] = self._zero_sent[k]               # a click before the robot's answer
            if math.isnan(z[k]):
                self.set_reply("the zeros are not read yet - they are read from the robot when this screen opens")
                return
            self.set_zero(k, z[k] + self.joint_dir(k) * deg * self.US_PER_DEG)

    def zeros_to_config(self):
        self.send_seq(["pset %s %d" % (self.ZERO_PARAMS[k], round(self.zero_cfg[k])) for k in range(4)])

    def _change_text(self, k, z):
        du = round(z - self.zero_cfg[k])
        if du == 0:
            return None, du, 0.0
        dq = du / (self.joint_dir(k) * self.US_PER_DEG)
        return ("forward" if dq > 0 else "back"), du, dq

    def save_zeros_for_firmware(self, file: str | None = None) -> str:
        """Write the robot's zeros as the config.h line to pc_controller/zeros_for_firmware.txt (or file); the one-line
        request for Claude goes to clipboard_request. Returns the file's text ("" if the zeros are not read yet)."""
        with self.lock:
            if not file:
                file = os.path.join(paths.pc_dir(), self.ZERO_FILE)
            z = self.zeros4()
            if any(math.isnan(x) for x in z):
                self.set_reply("the zeros are not read yet - they are read from the robot when this screen opens")
                return ""
            zi = [int(math.floor(x + 0.5)) for x in z]
            line = "const float SERVO_ZERO_US[4] = {%d, %d, %d, %d};" % tuple(zi)
            chg = []
            for k in range(4):
                way, du, dq = self._change_text(k, z[k])
                if way is None:
                    chg.append("%s unchanged" % self.JOINT_LABELS[k].lower())
                else:
                    chg.append("%s %+d us (%.1f deg %s)" % (self.JOINT_LABELS[k].lower(), du, abs(dq), way))
            txt = "\n".join([
                "# Servo zeros set in the PC app (Servo zeros tab), " + _dt.datetime.now().strftime("%Y-%m-%d %H:%M"),
                "# For firmware/biped_walker/config.h: the pulse [us] at which each joint is straight down.",
                "# Order: left hip, left knee, right hip, right knee.",
                "# Robot firmware when set: " + ("not read" if self.fw_version == "" else self.fw_version),
                "# In config.h before:       {%d, %d, %d, %d}" % tuple(round(x) for x in self.zero_cfg),
                "# Change: " + "; ".join(chg),
                line])
            try:
                with open(file, "w", encoding="utf-8") as f:
                    f.write(txt + "\n")
            except OSError:
                self.set_reply("could not write " + str(file))
                return ""
            msg = "Upload the firmware with these servo zeros as the default (pc_controller/%s): %s" % (self.ZERO_FILE, line)
            self.clipboard_request = msg
            self.add_log("servo zeros written to " + str(file))
            self.set_reply("zeros saved for the firmware: " + line)
            self.zero_out = txt.split("\n") + ["", "On the clipboard, to paste to Claude:", msg]
            return txt

    def zero_rows(self) -> dict:
        """What the Servo zeros tab shows (refreshZeros)."""
        c = self.connected
        z = self.zeros4()
        rows = []
        for k in range(4):
            have = not math.isnan(z[k])
            r = {"label": self.JOINT_LABELS[k], "now": "-", "delta": "", "enabled": c and have, "edit": self.zero_cfg[k]}
            if have:
                r["now"] = "%.0f us" % z[k]
                r["edit"] = self._zero_sent[k] if self.now() - self._zero_sent_t[k] <= 1.5 else max(600, min(2400, z[k]))
                way, du, dq = self._change_text(k, z[k])
                if way is None:
                    r["delta"] = "same (%.0f us)" % self.zero_cfg[k]
                else:
                    r["delta"] = "%+d us = %.1f deg %s (config.h %.0f)" % (du, abs(dq), way, self.zero_cfg[k])
            rows.append(r)
        if not c:
            st = "not connected"
        elif any(math.isnan(x) for x in z):
            st = "reading the zeros from the robot..."
        elif self.robot_state == "CAL":
            st = "calibration pose: robot locked. Nudge until the leg is straight."
        else:
            st = "robot %s: pick a leg to straighten" % self.robot_state
        return {"rows": rows, "status": st, "buttons": c, "save": not any(math.isnan(x) for x in z)}

    def read_firmware_config(self):
        z, d = list(self.ZERO_DEF), list(self.SERVO_DIR_DEF)
        f = paths.config_h()
        if not f or not os.path.isfile(f):
            return z, d
        try:
            txt = open(f, encoding="utf-8", errors="replace").read()
        except OSError:
            return z, d
        m = re.search(r"SERVO_ZERO_US\[4\]\s*=\s*\{([^}]*)\}", txt)
        if m:
            v = [num(x) for x in m.group(1).split(",")]
            if len(v) == 4 and not any(math.isnan(x) for x in v):
                z = v
        m = re.search(r"SERVO_DIR\[4\]\s*=\s*\{([^}]*)\}", txt)
        if m:
            v = [num(x) for x in m.group(1).split(",")]
            if len(v) == 4 and all(abs(x) == 1 for x in v):
                d = [int(x) for x in v]
        return z, d

    # ================================================================ tests (external Python scripts, tests/*.py)
    @staticmethod
    def python_cmd() -> list[str]:
        return [sys.executable] if sys.executable and "python" in os.path.basename(sys.executable).lower() else ["python"]

    def run_test(self, k: int, args: str | None = None) -> bool:
        if args is None:
            args = self.tests[k].args
        if self.is_sim:
            self.set_reply("the tests need the real robot (this is the simulated one)")
            self.test_status = "needs the real robot"
            return False
        if paths.IS_ANDROID:
            self.set_reply("the robot tests run on the PC only (Python scripts in pc_controller/tests)")
            self.test_status = "not possible on the phone"
            return False
        script = os.path.join(paths.tests_dir(), self.tests[k].script)
        if not os.path.isfile(script):
            self.set_reply("test script not found: " + script)
            return False
        return self.run_external(self.tests[k].name, self.python_cmd() + ["-u", script] + args.split())

    def run_external(self, label: str, argv: list[str]) -> bool:
        """Start a command as the running test: its output goes to the Tests tab and to logs/test_<time>.txt."""
        if self.test_running:
            self.set_reply("a test is already running: " + self.test_name)
            return False
        self._test_reconnect = self.connected or self.want_connected
        if self.connected:
            self.disconnect()
            time.sleep(1.5)              # the OS needs a moment to let go of the radio
        self._test_log = os.path.join(self.log_dir, "test_" + _dt.datetime.now().strftime("%Y%m%d_%H%M%S") + ".txt")
        try:
            env = dict(os.environ, PYTHONIOENCODING="utf-8")
            out = open(self._test_log, "w", encoding="utf-8")
            flags = getattr(subprocess, "CREATE_NO_WINDOW", 0)
            p = subprocess.Popen(argv, stdout=out, stderr=subprocess.STDOUT, cwd=paths.tests_dir()
                                 if os.path.isdir(paths.tests_dir()) else None, env=env, creationflags=flags)
            out.close()
        except Exception as e:
            self.set_reply("could not start the test: %s" % e)
            self.test_status = "could not start: %s" % e
            if self._test_reconnect:
                self.want_connected = True
            return False
        with self.lock:
            self._test_proc = p
            self.test_running = True
            self.test_name = label
            self.test_exit = NAN
            self.test_output = ""
            self._test_t0 = self.now()
            self._test_estop = False
            self.log("info", "test started: %s | %s" % (label, " ".join(argv)))
            self.add_log("test started: %s (the app is disconnected while it runs)" % label)
        return True

    def stop_test(self):
        if not self.test_running:
            return
        self._test_estop = True
        self._test_reconnect = True
        self._kill_test()
        self.add_log("test stopped by hand: reconnecting to send E-STOP")
        self.poll_test()

    def _kill_test(self):
        p = self._test_proc
        try:
            if p is not None and p.poll() is None:
                if os.name == "nt":
                    subprocess.run(["taskkill", "/PID", str(p.pid), "/T", "/F"], capture_output=True)   # this test's tree only
                else:
                    p.kill()
                p.wait(5)
        except Exception:
            pass

    def poll_test(self):
        if not self.test_running:
            return
        try:
            with open(self._test_log, encoding="utf-8", errors="replace") as f:
                self.test_output = f.read()
        except OSError:
            pass
        p = self._test_proc
        if p is not None and p.poll() is None:
            self.test_status = "running: %s (%.0f s). The app is disconnected until it ends." % (self.test_name, self.now() - self._test_t0)
            return
        try:
            self.test_exit = float(p.returncode)
        except Exception:
            pass
        stopped = self._test_estop
        self._test_estop = False
        if stopped:
            self.test_exit = NAN
            self._estop_on_connect = True
        self.test_running = False
        self._test_proc = None
        st = "%s: finished after %.0f s" % (self.test_name, self.now() - self._test_t0)
        if stopped:
            st = "%s: STOPPED by hand" % self.test_name
        elif self.test_exit != 0:
            st += " (exit code %g: see the output)" % self.test_exit
        self.test_status = st + ". Output saved in " + self._test_log
        self.add_log(st)
        self.log("info", st)
        if self._test_reconnect:
            time.sleep(1.0)
            threading.Thread(target=self.connect, daemon=True).start()   # (if this fails the timer keeps trying)

    def test_output_lines(self) -> list[str]:
        L = self.test_output.splitlines()
        return L[-self.TEST_OUT_LINES:]

    # ================================================================ tuning (control constants)
    def open_tuning(self):
        self.conn_shown = [NAN] * 4
        if self.connected:
            self.send("plist")

    # constants the Tuning table shows but leaves to their own screen (they have guard rails there; con_* the robot refuses)
    OWN_SCREEN = {**{n: "Servo zeros" for n in ZERO_PARAMS}, **{n: "Motors (Reversed)" for n in REV_PARAMS},
                  **{n: "Tuning's wiring row (Apply wiring)" for n in CONN_PARAMS}}

    def edit_param(self, name: str, value: float) -> bool:
        if name in self.OWN_SCREEN:
            self.set_reply("%s is read-only here: change it on %s" % (name, self.OWN_SCREEN[name]))
            return False
        with self.lock:
            self.edit_vals[name] = float(value)
            if name not in self.edited:
                self.edited.append(name)
        return True

    def send_changes(self):
        for nm in list(self.edited):
            self.send("pset %s %s" % (nm, "%.7g" % self.edit_vals[nm]))

    def apply_wiring(self, conns: list[int] | None = None) -> bool:
        if conns is None:
            conns = list(self.conn_pick)
        ok = len(set(conns)) == 4 and all(c in (1, 2, 3, 4) for c in conns)
        if not ok:
            self.set_reply("wiring not applied: every joint needs its own connector (C1-C4)")
            return False
        cur = [self.params.get(self.CONN_PARAMS[k], NAN) for k in range(4)]
        for k in range(4):
            if cur[k] != conns[k]:
                self.send("map %s %d" % (self.JOINT_CODES[k], conns[k]))
                old = cur[k]
                cur = [old if c == conns[k] else c for c in cur]
                cur[k] = conns[k]
        self.send("plist")
        return True

    def tuning_rows(self) -> list[tuple]:
        """(name, value, 'not sent' or '', description) per constant, in the robot's order."""
        from .params import param_info
        out = []
        for nm in self.param_names:
            ed = nm in self.edited
            v = self.edit_vals[nm] if ed else self.params[nm]
            out.append((nm, v, "not sent" if ed else "", param_info(nm)))
        return out

    def tuning_status(self) -> str:
        n = len(self.param_names)
        st = "no values yet - press Read from robot" if n == 0 else "%d values on the robot" % n
        if self.params_status == "saved":
            st += " - same as saved in its flash"
        elif self.params_status == "unsaved":
            st += " - CHANGED since the last save (Save on robot keeps them after a restart)"
        if self.edited:
            st += " - %d edit(s) not sent" % len(self.edited)
        return st

    def sync_wiring_picks(self):
        """The wiring drop-downs follow the robot's con_* values (unless the user is changing them)."""
        if all(c in self.params for c in self.CONN_PARAMS):
            rc = [round(self.params[c]) for c in self.CONN_PARAMS]
            if rc != self.conn_shown and all(x in (1, 2, 3, 4) for x in rc):
                self.conn_pick = list(rc)
                self.conn_shown = rc

    def tuning_cmd(self, c: str):
        c = c.strip()
        if c:
            self.add_log("> " + c)
            self.send(c)

    def export_config(self, file: str | None = None) -> list[str]:
        lines = config_lines(self.params)
        if file:
            with open(file, "w", encoding="utf-8") as f:
                f.write("\n".join(lines) + "\n")
            self.add_log("config.h lines written to " + str(file))
        return lines

    # ================================================================ firmware update over Bluetooth
    def wait_until(self, f, tmax: float) -> bool:
        t = time.monotonic()
        while time.monotonic() - t < tmax:
            if f():
                return True
            if self._clock is None:
                self.process_inbox()
            time.sleep(0.05)
        return False

    def ota_cmd(self, cmd: str, tmax: float) -> str:
        with self.lock:
            self.ota_reply = ""
            self.send(cmd)
        self.wait_until(lambda: self.ota_reply != "", tmax)
        return self.ota_reply or "no reply"

    def read_version(self) -> str:
        self.fw_version = ""
        for _ in range(3):
            self.send("ver")
            if self.wait_until(lambda: self.fw_version != "", 4):
                break
        return self.fw_version

    def update_firmware(self, bin_file: str, progress=None) -> dict:
        """Install a compiled sketch (.bin) on the robot over Bluetooth (firmware Ota.h) and check it runs.
        Raises RuntimeError (with the robot's reason) if the robot refuses or the image does not check out; the robot
        then keeps its old program. Call it from a worker thread (it waits for the robot)."""
        progress = progress or (lambda f, s: None)
        t0 = time.monotonic()
        with open(bin_file, "rb") as f:
            raw = f.read()
        if len(raw) < 1024:
            raise RuntimeError("%s is not a compiled sketch (%d bytes)" % (bin_file, len(raw)))
        if not self.connected:
            raise RuntimeError("not connected to the robot")
        progress(0, "compressing %d bytes..." % len(raw))
        packed = _ota.lzss_pack(raw)
        rc, cc, n = _ota.crc32(raw), _ota.crc32(packed), len(packed)
        self.log("info", "firmware update: %s, %d bytes, packed %d, crc %08x" % (bin_file, len(raw), n, rc))
        self.send("l")
        self.wait_until(lambda: self.locked, 3)
        r = self.ota_cmd("ota begin %x %x %08x %08x" % (n, len(raw), cc, rc), 5)
        if r != "ok ota":
            raise RuntimeError("the robot refused the update: %s" % r)
        t_send = time.monotonic()
        try:
            for off in range(0, n, self.OTA_CHUNK):
                self.link.write_data(off.to_bytes(4, "little") + packed[off:off + self.OTA_CHUNK])
                self._last_tx = self.now()            # (no keep-alive needed while this runs)
                if (off // self.OTA_CHUNK) % 8 == 0:
                    progress(0.03 + 0.82 * off / n, "sending %d / %d bytes (%.0f s)" % (off, n, time.monotonic() - t_send))
        except Exception:
            try:
                self.send("ota abort")
            except Exception:
                pass
            raise
        progress(0.86, "the robot is checking the image...")
        r = self.ota_cmd("ota end", 60)
        if r == "no reply":                              # "ota ready <n>/<n>" = checked and staged
            self.ota_status = ""
            r2 = self.ota_cmd("ota", 30)
            if r2 == "ok ota" and self.ota_status.startswith("ota ready"):
                r = "ok ota"
        if r != "ok ota":
            raise RuntimeError("the robot rejected the image: %s (its old program keeps running)" % r)
        progress(0.88, "installing: the robot restarts (servos limp)...")
        self.ota_cmd("ota apply", 3)
        self.fw_version = ""
        self.wait_until(lambda: not self.connected, 15)
        progress(0.9, "waiting for the robot to come back...")
        if not self.wait_until(lambda: self.connected, 90):
            raise RuntimeError("the robot did not come back within 90 s after the update (reconnect, then send ver)")
        progress(0.96, "checking the version...")
        f = self.read_version().split()
        ok = len(f) >= 4 and num(f[2]) == len(raw) and f[3].lower() == "%08x" % rc
        info = {"ok": ok, "version": self.fw_version, "seconds": time.monotonic() - t0, "bytes": len(raw), "packed": n,
                "sendSeconds": time.monotonic() - t_send}
        self.log("info", "firmware update finished: %s (%s)" % ("OK" if ok else "VERSION MISMATCH", self.fw_version))
        progress(1, ("done: " if ok else "the robot runs a different program: ") + self.fw_version)
        return info

    # ================================================================ incoming lines
    def on_line(self, line: str):
        line = str(line)
        if line.startswith("T"):
            tel = parse_telemetry(line)
            if tel is not None:
                self.robot_state, self.locked = tel.state, tel.locked
                self.pitch, self.roll, self.batt = tel.pitch, tel.roll, tel.batt
                if self.imu is not None:
                    self.imu.on_tele(self.pitch, self.roll, self.robot_state)
                t = self.now()
                self.hist.append((t, self.pitch, self.roll))
                while self.hist and self.hist[0][0] < t - self.CHART_S:
                    self.hist.pop(0)
            self.log("rx", line)
            if self.seq is not None:
                self.seq.on_line(line)
            return
        q = parse_joints(line) if line.startswith("Q") else None
        if q is not None:
            self.joint_q = q
            self.joint_t = self.now()
            self.log("rx", line)
            return
        self.log("rx", line)
        if self.seq is not None:
            self.seq.on_line(line)
        if self.rec is not None and self.rec.on_line(line):
            return
        if self.imu is not None:
            self.imu.on_line(line)
        if line.startswith("pv "):
            f = line.split()
            if len(f) >= 3:
                nm = f[1]
                if nm not in self.params:
                    self.param_names.append(nm)
                self.params[nm] = num(f[2])
                if nm == "start_r" and not math.isnan(self.params[nm]):
                    self.start_side = "R" if self.params[nm] > 0 else "L"
                if nm in self.edited:
                    self.edited.remove(nm)              # the robot confirmed it
                if nm in self.ZERO_PARAMS:
                    self._zero_sent_t[self.ZERO_PARAMS.index(nm)] = -math.inf
                self.sync_wiring_picks()
            return
        if line.startswith("pend "):
            f = line.split()
            if len(f) >= 3:
                self.params_status = f[2]
                self.set_reply("%s control constants read (%s on the robot)" % (f[1], f[2]))
            return
        if line.startswith("ota "):
            self.ota_status = line
        if line.startswith("ver "):
            self.fw_version = line
        m = re.match(r"start ([RL]) now ([RL])", line)       # firmware 2026-12-05: answer to i / status
        if m:
            self.start_side, self.stand_side = m.group(1), m.group(2)
            self.side_n += 1
        if line.startswith("ok ") or line.startswith("err "):
            parts = line.split()
            cmd = parts[1] if len(parts) > 1 else ""
            if cmd == "ota":
                self.ota_reply = line
            if cmd == self._pending["cmd"]:
                self._pending["cmd"] = ""
            if cmd != "k":
                self.set_reply(line)
            if line == "ok psave":
                self.params_status = "saved"
            if line in ("ok pset", "ok pload", "ok pdef") and self.params_status != "":
                self.params_status = "unsaved"
            if line in ("ok pload", "ok pdef"):
                self.send("plist")
        elif line.startswith("ev "):
            self.last_event = line[3:]
            self.set_reply("robot: " + self.last_event)
        else:
            self.add_log("robot: " + line)

    # ================================================================ the clock (0.25 s)
    def on_timer(self):
        reconnect = False
        with self.lock:
            t = self.now()
            if self.connected and t - self._last_reconnect > 2:
                if not self.link.is_connected():
                    self._misses += 1
                else:
                    self._misses = 0
                if self._misses >= 2:
                    self._misses = 0
                    self.link_lost("link lost")
            self.flush_motors()
            if self._tx_queue:
                if self.connected:
                    self.send(self._tx_queue.pop(0))
                else:
                    self._tx_queue = []
            if self.test_running:
                self.poll_test()
                return
            if self.connected and t - self._last_tx >= self.KEEPALIVE_S:
                self.send("k")
            tmo = self.REPLY_TIMEOUT_S
            if self._pending["cmd"] == "r":
                tmo = 1.5                               # reset re-attaches the servos (~0.7 s)
            if self._pending["cmd"] == "u":
                tmo = self.UNLOCK_REPLY_S               # unlock measures the gyro first (robot, 2026-12-04: ok u after 2.1 s)
            if self._pending["cmd"] in self.SLOW:
                tmo = 3.0
            if self._pending["cmd"] != "" and t - self._pending["t"] > tmo:
                self.set_reply("no reply to '%s'" % self._pending["cmd"])
                self.log("info", "no reply to " + self._pending["cmd"])
                self._pending["cmd"] = ""
            if not self.connected and not self.connecting and self.want_connected and t - self._last_reconnect > 3:
                self._last_reconnect = t
                reconnect = True
            # Robot view: the joint angles come only while asked for (tq toggles the stream)
            if self.connected and t - self._tq_t > 2 and t - self._last_reconnect > 2:
                want = bool(self.view_open())
                have = t - self.joint_t < 1
                if want != have and self.robot_state not in ("-", "CAL"):
                    self._tq_t = t
                    self.send("tq")
            if self.rec is not None:
                self.rec.on_tick()
        if reconnect:
            self.connect()

    def link_lost(self, why: str):
        if not self.connected:
            return
        self.connected = False
        self.robot_state = "-"
        self._pending["cmd"] = ""
        self.log("info", why)
        self.set_status(why + " - reconnecting...")
        self._last_reconnect = self.now()

    # ================================================================ Robot view pose
    def view_pose(self):
        if self.now() - self.joint_t < 1:
            return list(self.joint_q), "Joint angles: live from the robot (commanded angles). Tilt: the robot's IMU."
        q = [7.5, 0, -7.5, 0]
        for k, n in enumerate(["rp_lh", "rp_lk", "rp_rh", "rp_rk"]):
            if n in self.params:
                q[k] = self.params[n]
        if self.stand_side == "R":        # right foot ahead: the rest pose with the legs swapped (firmware holdBlend)
            q = q[2:4] + q[0:2]
        if self.robot_state in ("LOCKED", "HOLD"):
            return q, "Joint angles: the rest pose (the robot is holding it); waiting for the robot's own angles. Tilt: the robot's IMU."
        return q, "Joint angles NOT known yet (drawn in the rest pose): waiting for the robot's own angles. Tilt: the robot's IMU."

    # ================================================================ text out
    def set_status(self, s: str):
        self.status_text = s

    def set_reply(self, s: str):
        self.last_reply = str(s)
        self.log_lines.insert(0, _dt.datetime.now().strftime("%H:%M:%S") + "  " + str(s))
        del self.log_lines[200:]

    def add_log(self, s: str):
        s = _dt.datetime.now().strftime("%H:%M:%S") + "  " + str(s)
        for box in (self.log_lines, self.tune_log):
            box.insert(0, s)
            del box[200:]

    def log(self, d: str, text: str):
        if self._fid:
            self._fid.write('%.3f,%s,"%s"\n' % (self.now(), d, str(text).replace('"', "'")))
            self._fid.flush()

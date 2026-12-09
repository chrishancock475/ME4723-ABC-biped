"""The walking trial as an editable list of commands, run from the app, with a log of every run (WalkSeqTab.m).

THE SEQUENCE LANGUAGE (one command per line, # starts a comment) - the same files as pc_controller/sequences:
  stage <text>                    names what follows; a failure is reported with the stage it happened in
  <robot command>                 any other line goes to the robot as it is and its "ok" is waited for; "err" or no
                                  answer (asked twice; a motion command w / f / s is never sent twice) fails the run
  wait <s> | wait_state <A|B> <timeout> | wait_event <text> <timeout> | wait_still <s> <tol> <timeout> [upright] | wait_lift <deg> <timeout>
  ramp <name> <value> <s> [parts] | autotrim <s> [rate] | contact <mm> [name=value ...] | lean_if_back <pitch> <max>
  after_walk <s> <cmd> [; <cmd>] | on_lift <deg> <cmd> [; <cmd>] | repeat <n> ... end | reboot | camera <s> [index]
  recorder | beep [n]
STEP SEQUENCER (firmware w N, 2026-12-04): "ev seq step <n> <L|R>" counts as a w (triggers, failure report);
"ev seq fail ..." fails the run; wait_event waits for a robot line starting with <text> (e.g. wait_event ev seq done 120).
EVERY RUN writes <log folder>/walkseq_<date>_<time>/ : sequence.txt, run_log.txt, telemetry.csv, recorder.csv,
summary.txt (and video.mp4 with a camera line). A run asked for from outside: <log folder>/walkseq_request.txt
("file=<sequence file>" and / or "runs=<n>"); <log folder>/walkseq_status.txt says what the runner is doing.
"""
from __future__ import annotations

import datetime as _dt
import math
import os
import re
import subprocess
import sys
import time

from . import paths
from .protocol import command_word, num
from .recorder import rows as _rows
from .recorder import summary as _rec_summary

VERBS = ["stage", "wait", "wait_state", "wait_event", "wait_still", "wait_lift", "ramp", "autotrim", "contact", "lean_if_back",
         "after_walk", "on_lift", "repeat", "end", "reboot", "camera", "recorder", "beep"]
MAX_TILT = 45
REPLY_S = 3
REQUEST = "walkseq_request.txt"
STATUS = "walkseq_status.txt"
LAST = "last.txt"
DEFAULT = "two_step.txt"


class Op:
    __slots__ = ("line", "text", "verb", "args")

    def __init__(self, line, text, verb, args):
        self.line, self.text, self.verb, self.args = line, text, verb, args

    def __repr__(self):
        return "Op(%d, %r, %r, %r)" % (self.line, self.text, self.verb, self.args)


def parse(text: str):
    """The sequence text -> (ops, errs): errs has one message per bad line (empty = fine)."""
    ops, errs = [], []
    depth = 0
    for i, raw in enumerate(str(text).splitlines(), start=1):
        s = re.sub(r"#.*$", "", raw).strip()
        if not s:
            continue
        f = s.split()
        v = f[0].lower()
        a = f[1:]
        if v not in VERBS:
            v, a = "send", s
        isnum = lambda k: len(a) >= k and not math.isnan(num(a[k - 1]))
        bad = ""
        if v == "stage":
            if not a:
                bad = "stage needs a name"
            a = " ".join(a)
        elif v == "wait":
            if not isnum(1): bad = "wait <seconds>"
        elif v == "wait_state":
            if len(a) < 2 or not isnum(2): bad = "wait_state <STATE|STATE> <timeout s>"
        elif v == "wait_event":
            if len(a) < 2 or math.isnan(num(a[-1])): bad = "wait_event <text> <timeout s>"
        elif v == "wait_still":
            if not (isnum(1) and isnum(2) and isnum(3)): bad = "wait_still <s> <tol deg> <timeout s> [upright deg]"
        elif v == "wait_lift":
            if not (isnum(1) and isnum(2)): bad = "wait_lift <deg> <timeout s>"
        elif v == "ramp":
            if len(a) < 3 or not (isnum(2) and isnum(3)): bad = "ramp <name> <value> <seconds> [parts]"
        elif v == "autotrim":
            if not isnum(1): bad = "autotrim <seconds> [rate]"
        elif v == "contact":
            if not isnum(1): bad = "contact <mm> [name=value ...]"
        elif v == "lean_if_back":
            if not (isnum(1) and isnum(2)): bad = "lean_if_back <pitch deg> <max lean deg>"
        elif v in ("after_walk", "on_lift"):
            if not isnum(1) or len(a) < 2:
                bad = v + " <number> <robot command> [; <robot command>]"
            if not bad:
                a = [a[0]] + [c.strip() for c in " ".join(a[1:]).split(";")]
        elif v == "repeat":
            if not isnum(1) or num(a[0]) < 1:
                bad = "repeat <n>"
            depth += 1
        elif v == "end":
            depth -= 1
            if depth < 0:
                bad = "end without repeat"
                depth = 0
        elif v == "camera":
            if not isnum(1): bad = "camera <seconds> [camera index]"
        if bad:
            errs.append("line %d: %s   (%s)" % (i, bad, s))
        ops.append(Op(i, s, v, a))
    if depth > 0:
        errs.append("a repeat has no end")
    return ops, errs


def fall_way(hist) -> str:
    """Which way it went, from the run's tilt history [(t, pitch, roll)]: the first of pitch / roll to pass 12 deg."""
    for t, p, r in hist:
        if abs(p) > 12 or abs(r) > 12:
            if abs(r) > abs(p):
                return "sideways (roll %+.0f deg first)" % r
            if p > 0:
                return "forward (pitch %+.0f deg first)" % p
            return "backward (pitch %+.0f deg first)" % p
    return "unknown direction"


def check_text(text: str):
    """What the Check button shows: (ok, status, lines)."""
    ops, errs = parse(text)
    if not errs:
        lines = ["line %3d   %-12s %s" % (o.line, o.verb, o.args if isinstance(o.args, str) else " ".join(o.args)) for o in ops]
        return True, "The sequence reads fine: %d commands." % len(ops), lines
    return False, "%d mistake(s) in the sequence." % len(errs), errs


def _beep():
    try:
        if os.name == "nt":
            import winsound
            winsound.Beep(1000, 150)
        else:
            sys.stdout.write("\a")
            sys.stdout.flush()
    except Exception:
        pass


class WalkSeqRunner:
    """The runner (WalkSeqTab's clock, without the UI). The editor's text lives in self.editor_text; the UI shows
    status_text / status_bad / log / tally and calls start(), abort(), open / save. tick() runs every 50 ms on the
    controller's clock (under its lock); on_line() gets every robot line."""

    def __init__(self, app, seq_dir: str | None = None, beep=_beep):
        self.app = app
        self.seq_dir = seq_dir or paths.seq_dir()
        self.beep = beep
        self.running = False
        self.run_dir = ""
        self.result = ""
        self.line = 0
        self.stage = ""
        self.done = 0
        self.good = 0
        self.want = 1
        self.status_text = "Edit the sequence on the left, then Run. The robot must stand on the floor, switched on and connected."
        self.status_bad = False
        self.log: list[str] = []
        self.editor_text = ""
        self.repeat_mode = False
        self.repeat_runs = 5
        self._ops: list[Op] = []
        self._text = ""
        self._pc = 0
        self._t0 = None
        self._op_t = 0.0
        self._op_stage = 0
        self._op_new = True
        self._op_data: dict = {}
        self._tx = {"word": "", "cmd": "", "t": 0.0, "tries": 0, "res": 0, "tmo": 3}
        self._pv: dict = {}
        self._loops: list[list[int]] = []
        self._trig: list[dict] = []
        self._trig_out: list[str] = []
        self._t_walk = None
        self._roll_walk = 0.0
        self._t_stage = 0.0
        self._unlocked = False
        self.up_s = math.nan          # seconds the robot says it has been up (its last "ev up"), NaN = not heard since the reboot
        self._own_lock = False
        self._link_ok = False
        self._hist: list[tuple] = []
        self._f_log = None
        self._f_tele = None
        self._failing = ""
        self._evs = []
        self._t_fail = 0.0
        self._cam_stop = ""
        self._t_req = None
        f = os.path.join(self.seq_dir, LAST)
        if not os.path.isfile(f):
            f = os.path.join(self.seq_dir, DEFAULT)
        if not os.path.isfile(f):
            f = os.path.join(paths.bundled_sequences_dir(), DEFAULT)
        if os.path.isfile(f):
            with open(f, encoding="utf-8", errors="replace") as fh:
                self.editor_text = fh.read()

    # ------------------------------------------------------------ public
    def start(self, text: str | None = None, runs: int | None = None) -> bool:
        if self.running:
            return False
        if not text or not str(text).strip():
            text = self.editor_text
        if runs is None:
            runs = self.repeat_runs if self.repeat_mode else 1
        text = str(text)
        o, errs = parse(text)
        if errs:
            self._status("Not started: " + errs[0], True)
            self.log = ["The sequence has mistakes:"] + errs
            return False
        if not o:
            self._status("Not started: the sequence is empty.", True)
            return False
        if not self.app.connected:
            self._status("Not started: the robot is not connected.", True)
            return False
        if self.app.test_running:
            self._status("Not started: a test from the Tests tab is running.", True)
            return False
        self._ops, self._text = o, text
        self.want = max(1, int(round(runs)))
        self.done = self.good = 0
        try:
            os.makedirs(self.seq_dir, exist_ok=True)
            self._write_text(os.path.join(self.seq_dir, LAST), text)
        except OSError:
            pass
        self._begin_run()
        return True

    def abort(self, why: str):
        if not self.running:
            return
        self._own_lock = True
        try:
            self.app.send("l")
        except Exception:
            pass
        self.want = self.done + 1
        self._end_run("FAILED: " + str(why) + self._where())

    def cancel(self, why: str):
        """End the sequence WITHOUT locking the robot (the Drive tab's Stop, pressed before its Walk has sent w)."""
        if not self.running:
            return
        self.want = self.done + 1
        self._end_run("stopped: " + str(why) + self._where())

    def walked(self) -> bool:
        """True once the running sequence has sent a walk command (w, w N or wc)."""
        return self._t_walk is not None

    def tally(self) -> str:
        return "%d of %d runs completed" % (self.good, self.done) if self.done > 0 else ""

    def close(self):
        self._close_files()

    def on_line(self, line: str):
        if not self.running:
            return
        t = self._elapsed()
        if line.startswith("#"):
            return
        if line.startswith("T"):
            a = self.app      # (the app has already read this line: its tilt and state are this line's)
            if not math.isnan(a.pitch):
                self._hist.append((t, a.pitch, a.roll))
            if self._f_tele:
                self._f_tele.write('%.2f,%s,%d,%.1f,%.1f,%.2f,%d,"%s"\n' % (t, a.robot_state, 1 if a.locked else 0,
                                                                          a.pitch, a.roll, a.batt, self.line, self.stage))
            return
        if line.startswith("Q"):
            return
        self._note("< " + line)
        if line.startswith("pv "):
            f = line.split()
            if len(f) >= 3:
                self._pv[f[1]] = num(f[2])
        elif line.startswith("ok ") or line.startswith("err "):
            f = line.split()
            if self._tx["word"] and self._tx["res"] == 0 and len(f) > 1 and f[1] == self._tx["word"]:
                if f[0] == "ok":
                    self._tx["res"] = 1
                else:
                    self._tx["res"] = -1
                    self._tx["cmd"] = "the robot refused: " + line
        elif line.startswith("ev up "):                  # ev up <seconds since the robot started> <cause>
            f = line.split()
            if len(f) >= 3:
                self.up_s = num(f[2])
        if line.startswith("ev "):
            self._evs.append((t, line))                     # robot event lines of the run, for wait_event
            if line.startswith("ev seq step "):            # the firmware's step sequencer started a step: as a w
                self._t_walk = time.monotonic()
                self._roll_walk = self.app.roll
                for g in self._trig:
                    g["armed"] = g["kind"] != "done"
            elif line.startswith("ev seq fail") and not self._failing:
                why = "the robot did not settle before the next step" if "settle" in line else "stopped, locked or fallen"
                self._fail("the step sequence ended after " + line.split()[-1] + " step(s): " + why)
            elif line.startswith("ev locked") and self._unlocked and not self._own_lock and not self._failing:
                if "fall" not in line:
                    self._fail("the robot locked itself (" + line[3:] + ")")

    # ------------------------------------------------------------ one run
    def _begin_run(self):
        a = self.app
        stamp = _dt.datetime.now().strftime("%Y%m%d_%H%M%S")
        d = os.path.join(str(a.log_dir), "walkseq_" + stamp)
        k = 1
        while os.path.exists(d):            # two runs in the same second (MATLAB would reuse the folder)
            d = os.path.join(str(a.log_dir), "walkseq_%s_%d" % (stamp, k))
            k += 1
        self.run_dir = d
        os.makedirs(d)
        self._write_text(os.path.join(d, "sequence.txt"), self._text)
        self._f_log = open(os.path.join(d, "run_log.txt"), "w", encoding="utf-8")
        self._f_tele = open(os.path.join(d, "telemetry.csv"), "w", encoding="utf-8", newline="")
        self._f_tele.write("t_s,state,locked,pitch_deg,roll_deg,battery_V,line,stage\n")
        now = time.monotonic()
        self.running = True
        self.result = ""
        self._pc = 0
        self._t0 = now
        self._op_t = now
        self._op_stage = 0
        self._op_new = True
        self._op_data = {}
        self._t_stage = now
        self._tx["word"] = ""
        self._tx["res"] = 0
        self._pv = {}
        self._loops = []
        self._trig = []
        self._trig_out = []
        self._t_walk = None
        self._unlocked = self._own_lock = self._link_ok = False
        self._hist = []
        self._failing = ""
        self._cam_stop = ""
        self._evs = []
        self.line = 0
        self.stage = "start"
        self.log = []
        self._note("run %d of %d started: %s   (program on the robot: %s; battery %.2f V)" % (
            self.done + 1, self.want, d, a.fw_version, a.batt))
        self._write_status("running " + d)

    def _end_run(self, result: str):
        if not self.running:
            return
        self.running = False
        self.result = str(result)
        self.done += 1
        good = self.result.startswith("completed")
        self.good += good
        if self._cam_stop:
            try:
                self._write_text(self._cam_stop, "stop")
            except OSError:
                pass
        a = self.app
        h = self._hist
        S = [self.result, "run folder: %s" % self.run_dir,
             "ended %.1f s after the start; tilt at the end: pitch %+.1f, roll %+.1f deg; battery %.2f V" % (
                 self._elapsed(), a.pitch, a.roll, a.batt)]
        if h:
            P = [x[1] for x in h]
            R = [x[2] for x in h]
            S.append("tilt over the run: pitch %+.1f to %+.1f, roll %+.1f to %+.1f deg" % (min(P), max(P), min(R), max(R)))
        if not good and len(h) > 3:
            last = [x for x in h if x[0] >= h[-1][0] - 3]
            S.append("the last 3 s (time: pitch / roll):")
            S.append("   ".join("%.1f: %+.1f / %+.1f" % x for x in last))
        S.append("NOT known to the app: whether a hand touched the robot. Add the run to the Trial log tab with what you saw.")
        for s in S:
            self._note(s)
        try:
            self._write_text(os.path.join(self.run_dir, "summary.txt"), "\n".join(S))
        except OSError:
            pass
        self._close_files()
        self._write_status("done run %d of %d: %s | %s" % (self.done, self.want, self.result, self.run_dir))
        self._status("Run %d of %d: %s" % (self.done, self.want, self.result), not good)
        if good and self.done < self.want:
            self._begin_run()

    def _fail(self, why: str):
        if self._failing or not self.running:
            return
        self._failing = "FAILED: " + str(why) + self._where()
        self._t_fail = time.monotonic()
        self._trig = []
        self._trig_out = []
        self._tx["word"] = ""
        self._note(self._failing)
        self._status(self._failing + "  (fetching the flight recorder...)", True)

    def _where(self) -> str:
        s = ""
        if 0 <= self._pc < len(self._ops):
            o = self._ops[self._pc]
            s = " at line %d `%s`" % (o.line, o.text)
        s += " (stage: %s), %.1f s into the stage" % (self.stage, time.monotonic() - self._t_stage)
        if self._t_walk is not None:
            s += ", %.1f s after the last w" % (time.monotonic() - self._t_walk)
        return s

    # ------------------------------------------------------------ the clock
    def tick(self):
        try:
            if not self.running:
                if self._t_req is None or time.monotonic() - self._t_req > 1:
                    self._t_req = time.monotonic()
                    self._poll_request()
                return
            a = self.app
            if self._failing:
                self._tick_failing()
                return
            if not a.connected and not self._link_ok:
                self._op_data.setdefault("lost", time.monotonic())
                if time.monotonic() - self._op_data["lost"] > 4:
                    self._fail("the Bluetooth link was lost")
                    return
            elif "lost" in self._op_data:
                del self._op_data["lost"]
            if self._unlocked:
                if a.robot_state in ("FALLEN", "LIMP"):
                    self._fail("the robot fell " + fall_way(self._hist))
                    return
                if abs(a.pitch) > MAX_TILT or abs(a.roll) > MAX_TILT:
                    self._own_lock = True
                    a.estop()
                    self._fail("tilt past %d deg, E-STOP sent: the robot fell " % MAX_TILT + fall_way(self._hist))
                    return
            self._tick_triggers()
            n = 0
            while self.running and not self._failing and n < 10 and self._step_op():
                n += 1
            self._refresh_status()
        except Exception as e:
            print("WalkSeq: %r" % e, file=sys.stderr)
            if self.running:
                try:
                    self.abort("error in the app: %s" % e)
                except Exception:
                    self.running = False

    def _tick_failing(self):
        a = self.app
        r = a.rec
        d = self._op_data
        if "rec_asked" not in d:
            if a.connected and a.locked and time.monotonic() - self._t_fail > 1.5 and r is not None and r.fetch():
                self._op_data["rec_asked"] = time.monotonic()
                self._note("fetching the flight recorder (the last 2.56 s before the robot stopped balancing)")
            elif time.monotonic() - self._t_fail > 6:
                self._note("flight recorder not fetched (the robot is not locked or not connected)")
                self._end_run(self._failing)
            return
        if not r.busy or time.monotonic() - d["rec_asked"] > 90:
            self._save_recorder()
            self._end_run(self._failing)

    def _save_recorder(self):
        r = self.app.rec
        try:
            if r is not None and _rows(r.data) > 0:
                r.save_file(os.path.join(self.run_dir, "recorder.csv"))
                for s in _rec_summary(r.data):
                    self._note("recorder: " + s)
                self._note("recorder saved: recorder.csv (plotted on the Recorder tab)")
            else:
                self._note("the recorder gave nothing")
        except Exception as e:
            self._note("recorder not saved: %s" % e)

    def _tick_triggers(self):
        if self._trig_out:
            self._send_now(self._trig_out.pop(0))
            return
        if self._t_walk is None:
            return
        tw = time.monotonic() - self._t_walk
        for g in self._trig:
            if not g["armed"]:
                continue
            fire = (g["kind"] == "after_walk" and tw >= g["x"]) or \
                   (g["kind"] == "on_lift" and (abs(self.app.roll - self._roll_walk) >= g["x"] or tw > 2.5))
            if fire:
                g["armed"] = False
                g["kind_was"] = g["kind"]
                kind = g["kind"]
                g["kind"] = "done"
                self._trig_out += g["cmds"]
                self._note("   [line %d] %s %g fired %.2f s after w (pitch %+.1f, roll %+.1f)" % (
                    g["line"], kind, g["x"], tw, self.app.pitch, self.app.roll))

    # ------------------------------------------------------------ the commands
    def _num(self, args, k, default):
        if isinstance(args, list) and len(args) >= k and not math.isnan(num(args[k - 1])):
            return num(args[k - 1])
        return default

    def _step_op(self) -> bool:
        if self._pc >= len(self._ops):
            self._end_run("completed: every line of the sequence ran")
            return False
        o = self._ops[self._pc]
        a = self.app
        s = self._op_stage
        el = time.monotonic() - self._op_t
        d = self._op_data
        if self._op_new:
            self._op_new = False
            self.line = o.line
            self._link_ok = False
            self._note("[line %d] %s" % (o.line, o.text))
        nm = lambda k, default: self._num(o.args, k, default)
        done = False
        v = o.verb
        if v == "stage":
            self.stage = o.args
            self._t_stage = time.monotonic()
            done = True
        elif v == "send":
            cmd = o.args
            word = command_word(cmd)
            if s == 0:
                if word in ("l", "h", "x", "rest", "hold"):
                    self._own_lock = True
                if word == "u":
                    self._own_lock = False
                self._ask(cmd, 8 if word == "g" else REPLY_S)
                self._op_stage = 1
            elif s % 2 == 0:                          # g was refused: waiting to ask again
                if el >= d["t"]:
                    self._ask(cmd, 8)
                    self._op_stage = s + 1
            else:
                r = self._asked()
                if r == 1:
                    if word in ("w", "wc"):
                        self._t_walk = time.monotonic()
                        self._roll_walk = a.roll
                        for g in self._trig:
                            g["armed"] = g["kind"] != "done"
                    elif word == "u":
                        self._unlocked = True
                    done = True
                elif r < 0 and word == "g" and "moving" in self._tx["cmd"] and s < 7:
                    # the robot moved while it measured the gyro (a hand, a rocking robot): wait 3 s, ask again (3 more times)
                    self._note("   the gyro calibration was refused (the robot moved; pitch %+.1f, roll %+.1f): again in 3 s (try %d of 4)"
                               % (a.pitch, a.roll, (s + 3) // 2))
                    self._op_data["t"] = el + 3
                    self._op_stage = s + 1
                elif r < 0:
                    self._fail(self._tx["cmd"])
        elif v == "wait":
            done = el >= nm(1, 0)
        elif v == "wait_event":
            if s == 0:
                self._op_data["t0"] = self._elapsed()
                self._op_stage = 1
                d = self._op_data
            want = " ".join(o.args[:-1])
            tmo = nm(len(o.args), 30)
            hit = [e for e in self._evs if e[0] >= d["t0"] and e[1].startswith(want)]
            if hit:
                self._note("   seen: " + hit[0][1])
                done = True
            elif el > tmo:
                self._fail("no '%s' from the robot within %g s" % (want, tmo))
        elif v == "wait_state":
            self._link_ok = True
            if a.connected and a.robot_state in o.args[0].upper().split("|"):
                done = True
            elif el > nm(2, 10):
                self._fail("the robot did not reach %s within %g s (it reports %s)" % (o.args[0], nm(2, 10), a.robot_state))
        elif v == "wait_still":
            hold, tol, up = nm(1, 3), nm(2, 0.6), nm(4, 3)
            t = self._elapsed()
            k = [x for x in self._hist if x[0] >= t - hold]
            if el >= hold and len(k) >= 5 * hold and max(x[1] for x in k) - min(x[1] for x in k) < tol and \
                    max(x[2] for x in k) - min(x[2] for x in k) < tol and abs(a.pitch) < up and abs(a.roll) < up + 1.5:
                self._note("   upright and still: pitch %+.1f, roll %+.1f" % (a.pitch, a.roll))
                done = True
            elif el > nm(3, 60):
                self._fail("the robot did not stand upright and still within %g s (pitch %+.1f, roll %+.1f)" % (nm(3, 60), a.pitch, a.roll))
        elif v == "wait_lift":
            if self._t_walk is None:
                self._fail("wait_lift before any w")
            elif abs(a.roll - self._roll_walk) >= nm(1, 3):
                self._note("   lift seen %.2f s after w (roll %+.1f, pitch %+.1f)" % (time.monotonic() - self._t_walk, a.roll, a.pitch))
                done = True
            elif el > nm(2, 2.5):
                self._note("   lift NOT seen in the roll within the time: going on")
                done = True
        elif v == "ramp":
            name, to, T, n = o.args[0], nm(2, 0), nm(3, 1), max(1, int(round(nm(4, 4))))
            if s == 0:
                frm = self._pv.get(name, a.params.get(name, 0.0))
                self._op_data = d = {"from": frm, "k": 0}
            if d["k"] < n and el >= d["k"] * T / n:
                d["k"] += 1
                self._send_now("pset %s %s" % (name, "%.4g" % (d["from"] + (to - d["from"]) * d["k"] / n)))
            self._op_stage = 1
            done = d["k"] >= n and el >= T
        elif v == "autotrim":
            if s == 0:
                self._ask("pset s_trim %g" % nm(2, 0.6), REPLY_S)
                self._op_stage = 1
            elif s == 1:
                if el >= nm(1, 6):
                    self._ask("pset s_trim 0", REPLY_S)
                    self._op_stage = 2
            elif s == 2:
                if self._asked() != 0:
                    self._ask("pget k_trim", REPLY_S)
                    self._op_stage = 3
            elif s == 3:
                if self._asked() != 0:
                    kt = self._pv.get("k_trim", float("nan"))
                    self._note("   auto-trim: knee trim %+.2f deg, pitch now %+.1f" % (kt, a.pitch))
                    done = True
        elif v == "contact":
            done = self._op_contact(o, s)
        elif v == "lean_if_back":
            tgt, mx = nm(1, -1), nm(2, 2.5)
            if s == 0:
                if a.pitch >= tgt - 0.3:
                    self._note("   rests at %+.1f: no lean needed" % a.pitch)
                    done = True
                else:
                    self._op_data = {"ln": min(mx, tgt - a.pitch), "k": 0}
                    self._note("   rests at %+.1f: leaning forward by %.1f deg" % (a.pitch, self._op_data["ln"]))
                    self._op_stage = 1
            else:
                if d["k"] < 3 and el >= 0.3 * d["k"]:
                    d["k"] += 1
                    self._send_now("pset p_trim %s" % ("%.3g" % (d["ln"] * d["k"] / 3)))
                done = el >= 0.9 + 1.5
        elif v in ("after_walk", "on_lift"):
            self._trig.append({"kind": v, "x": num(o.args[0]), "cmds": list(o.args[1:]), "armed": False, "line": o.line})
            done = True
        elif v == "repeat":
            self._loops.append([self._pc, int(round(nm(1, 1)))])
            done = True
        elif v == "end":
            if self._loops:
                self._loops[-1][1] -= 1
                if self._loops[-1][1] > 0:
                    self._pc = self._loops[-1][0]
                else:
                    self._loops.pop()
            done = True
        elif v == "reboot":
            self._link_ok = True
            self._own_lock = True
            if s == 0:
                if a.robot_state in ("FALLEN", "LIMP"):
                    self._send_now("r")
                    self._op_data["t"] = 2
                else:
                    self._op_data["t"] = 0
                self._op_stage = 1
            elif s == 1:
                if el >= d["t"]:
                    self._send_now("l")
                    self._op_stage = 2
                    self._op_data["t"] = el + 0.5
            elif s == 2:
                if el >= d["t"]:
                    self._send_now("reboot")
                    self._op_stage = 3
                    self._op_data["t"] = el + 9
                    self._op_data["ti"] = el + 9
                    self._unlocked = False
                    self.up_s = math.nan
            elif s == 3:
                # Back = the robot itself says how long it has been up ("ev up <s>", its answer to i) and that is less than
                # the time since the reboot was sent. (2026-12-04 09:04, first run from the MATLAB app: Windows kept
                # reporting the old link and the old LOCKED for 10 s after the restart, the op took that for "back" and the
                # next command went into the dead link.)
                if (el >= d["t"] and a.connected and not math.isnan(self.up_s) and self.up_s < el - (d["t"] - 9) + 3
                        and a.robot_state in ("LOCKED", "HOLD")):
                    self._note("   the robot is back (up for %g s)" % self.up_s)
                    done = True
                elif el >= d["ti"] and a.connected:
                    self._op_data["ti"] = el + 3
                    self._send_now("i")                 # ask again every 3 s
                elif el > d["t"] + 60:
                    self._fail("the robot did not come back after the restart")
        elif v == "camera":
            done = True
            self._start_camera(nm(1, 120), nm(2, 1))
        elif v == "recorder":
            r = a.rec
            if s == 0:
                if not a.locked:
                    self._note("   recorder skipped: the robot is not locked")
                    done = True
                elif r is not None and r.fetch():
                    self._op_stage = 1
                elif el > 3:
                    self._note("   recorder: could not start the download")
                    done = True
            elif not r.busy or el > 90:
                self._save_recorder()
                done = True
        elif v == "beep":
            n = max(1, int(round(nm(1, 3))))
            d.setdefault("k", 0)
            if d["k"] < n and el >= 0.6 * d["k"]:
                d["k"] += 1
                self.beep()
            self._op_stage = 1
            done = d["k"] >= n
        if done and self.running and not self._failing:
            self._pc += 1
            self._op_stage = 0
            self._op_new = True
            self._op_t = time.monotonic()
            self._op_data = {}
            self._tx["word"] = ""
        return done

    def _start_camera(self, seconds, index):
        """camera <s> [index]: tests/track_joints.py record into the run folder (desktop only)."""
        try:
            if paths.IS_ANDROID:
                raise RuntimeError("the camera recorder runs on the PC only")
            base = os.path.join(self.run_dir, "video")
            self._cam_stop = base + ".stop_rec"
            from .controller import Controller
            argv = Controller.python_cmd() + ["track_joints.py", "record", "--out", base, "--camera", str(int(round(index))),
                                              "--seconds", str(int(round(seconds)))]
            out = open(base + "_log.txt", "w", encoding="utf-8")
            subprocess.Popen(argv, cwd=paths.tests_dir(), stdout=out, stderr=subprocess.STDOUT,
                             creationflags=getattr(subprocess, "CREATE_NO_WINDOW", 0))
            out.close()
            self._note("   camera started: video.mp4 and video_frames.csv in the run folder")
        except Exception as e:
            self._note("   camera NOT started: %s" % e)

    def _op_contact(self, o, s) -> bool:
        """The standing-contact loop of first_walk.py: c = -3.49 x (qsum + k_trim - pitch) mm; trim the knee until c
        reads the target twice in a row."""
        a = self.app
        d = self._op_data
        el = time.monotonic() - self._op_t
        if s == 0:
            P = {"qsum": 6.16, "gain": 0.6, "maxstep": 0.6, "tol": 0.5, "rounds": 20, "settle": 1.5, "maxpitch": 9}
            for kv in o.args[1:]:
                f = kv.split("=")
                if len(f) == 2 and f[0] in P and not math.isnan(num(f[1])):
                    P[f[0]] = num(f[1])
            self._op_data = {"P": P, "tgt": num(o.args[0]), "it": 0, "ok": 0, "t": 0}
            self._op_stage = 1
            self._ask("pget k_trim", REPLY_S)
            return False
        P = d["P"]
        if s == 1:
            if self._asked() == 0:
                return False
            kt = self._pv.get("k_trim", 0.0)
            c = -3.49 * (P["qsum"] + kt - a.pitch)
            d["it"] += 1
            self._note("   contact while standing %+.1f mm (target %+.1f): knee trim %+.2f, pitch %+.1f" % (c, d["tgt"], kt, a.pitch))
            d["ok"] = d["ok"] + 1 if abs(c - d["tgt"]) < P["tol"] else 0
            if abs(a.pitch) > P["maxpitch"]:
                d["ok"] = 0
                d["it"] = math.inf
            if d["ok"] >= 2:
                return True
            if d["it"] >= P["rounds"]:
                self._own_lock = True
                self._send_now("h")
                self._trig_out.append("l")
                self._fail("the standing contact did not settle (rest pose, lock): set the robot down again")
                return False
            kt = max(-4, min(4, kt + max(-P["maxstep"], min(P["maxstep"], P["gain"] * (c - d["tgt"]) / 3.49))))
            self._ask("pset k_trim %.3f" % kt, REPLY_S)
            d["t"] = el
            self._op_stage = 2
        elif s == 2:
            if el - d["t"] >= P["settle"]:
                self._ask("pget k_trim", REPLY_S)
                self._op_stage = 1
        return False

    # ------------------------------------------------------------ sending
    def _send_now(self, cmd: str):
        self._note("> " + str(cmd))
        self.app.send(cmd)

    def _ask(self, cmd: str, tmo: float):
        word = command_word(cmd)
        if word == "wc":
            word = "w"                       # the robot answers wc (the bare gait clock) with "ok w" / "err w"
        self._tx = {"word": word, "cmd": str(cmd), "t": time.monotonic(), "tries": 1, "res": 0, "tmo": tmo}
        self._send_now(cmd)

    def _asked(self) -> int:
        """0 = still waiting, 1 = ok, -1 = refused or no answer (self._tx['cmd'] then says which)."""
        r = self._tx["res"]
        if r != 0 or self._tx["word"] == "":
            return 1 if self._tx["word"] == "" else r
        if time.monotonic() - self._tx["t"] > self._tx["tmo"]:
            if self._tx["tries"] < 2 and self._tx["word"] not in ("w", "wc", "f", "s"):     # a motion command is never sent twice
                self._tx["tries"] = 2
                self._tx["t"] = time.monotonic()
                self._send_now(self._tx["cmd"])
            else:
                self._tx["cmd"] = "the robot did not answer '%s'" % self._tx["cmd"]
                self._tx["res"] = -1
                return -1
        return 0

    # ------------------------------------------------------------ text and files
    def _elapsed(self) -> float:
        return 0.0 if self._t0 is None else time.monotonic() - self._t0

    def _note(self, s: str):
        s = "%7.2f  %s" % (self._elapsed(), s)
        if self._f_log:
            self._f_log.write(s + "\n")
            self._f_log.flush()
        self.log.append(s)
        del self.log[:-401]

    def _status(self, s: str, bad: bool = False):
        self.status_text, self.status_bad = s, bad

    def _refresh_status(self):
        if not self.running or self._failing or self._pc >= len(self._ops):
            return
        o = self._ops[self._pc]
        self._status("Run %d of %d   stage: %s   line %d: %s   (%.0f s)" % (self.done + 1, self.want, self.stage, o.line,
                                                                          o.text, self._elapsed()))

    @staticmethod
    def _write_text(path: str, text: str):
        with open(path, "w", encoding="utf-8", newline="") as f:
            f.write(str(text))

    def _write_status(self, s: str):
        try:
            self._write_text(os.path.join(str(self.app.log_dir), STATUS), _dt.datetime.now().strftime("%Y-%m-%d %H:%M:%S") + " " + s)
        except OSError:
            pass

    def _close_files(self):
        for f in (self._f_log, self._f_tele):
            if f:
                try:
                    f.close()
                except Exception:
                    pass
        self._f_log = self._f_tele = None

    def _poll_request(self):
        f = os.path.join(str(self.app.log_dir), REQUEST)
        if not os.path.isfile(f):
            return
        try:
            with open(f, encoding="utf-8", errors="replace") as fh:
                txt = fh.read()
            os.remove(f)
        except OSError:
            return
        m = re.search(r"file=([^\r\n]+)", txt)
        n = re.search(r"runs=(\d+)", txt)
        runs = int(n.group(1)) if n else 1
        seq = ""
        if m:
            p = m.group(1).strip()
            if not os.path.isfile(p):
                p = os.path.join(self.seq_dir, p)
            if not os.path.isfile(p):
                self._write_status("request refused: no such sequence file " + p)
                return
            with open(p, encoding="utf-8", errors="replace") as fh:
                seq = fh.read()
            self.editor_text = seq
        self._note("run asked for through " + REQUEST)
        if not self.start(seq, runs):
            self._write_status("request refused: " + self.status_text)

    def open_file(self, path: str):
        with open(path, encoding="utf-8", errors="replace") as f:
            self.editor_text = f.read()
        self._status("Opened " + os.path.basename(path))

    def save_file(self, path: str, text: str | None = None):
        try:
            os.makedirs(os.path.dirname(path) or ".", exist_ok=True)
            self._write_text(path, self.editor_text if text is None else text)
            self._status("Saved " + os.path.basename(path))
        except OSError as e:
            self._status("Could not save: %s" % e, True)

    def check(self):
        ok, st, lines = check_text(self.editor_text)
        self._status(st, not ok)
        self.log = lines
        return ok

"""The Toga UI (one codebase: Windows desktop and Android). Everything it shows comes from the Controller and its
helpers (controller.py, recorder.py, walkseq.py, triallog.py, robotview.py, imucal.py); it only draws and forwards
button presses. The MATLAB app's separate Tuning, Motors and IMU calibration windows are tabs here, because a phone
has one window (PARITY.md, rows D1 / T1 / M1 / I1).

Safety: the E-STOP button is in the top bar above the tabs, so it is on every screen; Esc sends E-STOP on the
desktop (Windows: a key hook on the window); the keep-alive runs on the controller's own thread, not the UI's.
"""
from __future__ import annotations

import asyncio
import math
import os
import sys
import threading

import toga
from toga.style import Pack

from .. import imucal, paths, recorder, robotview, triallog, walkseq
from ..core import build, make_link
from ..controller import Controller
from ..simlink import SimLink
from ..testlist import QUICK
from .painter import Painter

def _pad(n, **kw):
    """Toga 0.5 calls it margin, older releases padding."""
    try:
        return Pack(margin=n, **kw)
    except Exception:
        return Pack(padding=n, **kw)


COL = _pad(4, direction="column")
ROW = _pad(2, direction="row")
RED = Controller.C_ESTOP           # (UI_DESIGN_SPEC.md 9.1: red only on buttons that stop the robot)
YELLOW = Controller.C_ESTOP_SURROUND


def _estop_band(button):
    """UI-SAF-2: an E-STOP button sits on a yellow band 4 px wide."""
    button.style.update(**({"margin": 4} if hasattr(button.style, "margin") else {"padding": 4}))
    return toga.Box(children=[button], style=Pack(direction="column", background_color=YELLOW))


def _btn(text, fn, **kw):
    return toga.Button(text, on_press=lambda w: fn(), style=_pad(2), **kw)


def _lbl(text="", **style):
    return toga.Label(text, style=Pack(**style))


PHONE = paths.IS_ANDROID or os.environ.get("BIPED_PHONE_LAYOUT") == "1"     # (the env var: try the phone layout on a PC)
PER_LINE = 2          # on a phone (360 dp wide) a row of widgets is split into lines of this many


def _row(*ws, keep=False):
    """A row of widgets. On a phone a long row is split into several lines (Toga has no wrapping)."""
    ws = list(ws)
    if PHONE:
        for w in ws:                     # drop-downs: take the line's width (else Android cuts them to "Rob..")
            if isinstance(w, toga.Selection):
                w.style.flex = 1
    if PHONE and not keep and len(ws) > PER_LINE:
        lines = [toga.Box(children=ws[i:i + PER_LINE], style=ROW) for i in range(0, len(ws), PER_LINE)]
        return toga.Box(children=lines, style=Pack(direction="column"))
    return toga.Box(children=ws, style=ROW)


def _col(*ws, flex=0):
    b = toga.Box(children=list(ws), style=COL)
    if flex:
        b.style.flex = flex
    return b


def _para(text, height=48):
    """Long, wrapped text (a Toga Label does not wrap)."""
    return toga.MultilineTextInput(value=text, readonly=True, style=Pack(height=height))


def _fit_columns(table):
    """Windows: size the table's columns to their content (WinForms ListView); elsewhere nothing."""
    try:
        from System.Windows.Forms import ColumnHeaderAutoResizeStyle
        table._impl.native.AutoResizeColumns(ColumnHeaderAutoResizeStyle.HeaderSize)
    except Exception:
        pass


def _show(box, on: bool):
    try:
        box.style.display = "pack" if on else "none"
    except Exception:
        pass


def _no_vertical_flex(box, parent_column=True):
    """Phone: inside a scrolling screen, a child that flexes along a column squeezes its fixed-height siblings
    (seen on Android: buttons drawn flat). Keep flex only along rows (widths)."""
    try:
        if parent_column and box.style.flex:
            box.style.flex = 0
    except Exception:
        pass
    try:
        col = box.style.direction == "column"
    except Exception:
        col = True
    for ch in getattr(box, "children", None) or []:
        _no_vertical_flex(ch, col)


def _rgb01(hex_colour: str) -> tuple:
    """"#0072b2" -> (0, 0.447, 0.698), for the painter."""
    return tuple(int(hex_colour[i:i + 2], 16) / 255 for i in (1, 3, 5))


def _set(widget, attr, value):
    """Set a widget property only when it changed (no flicker, no fight with typing)."""
    try:
        if getattr(widget, attr) != value:
            setattr(widget, attr, value)
    except Exception:
        pass


class BipedApp(toga.App):
    def __init__(self, *a, mode="ble", **kw):
        self.mode = mode
        super().__init__(*a, **kw)

    # ================================================================ start-up
    def startup(self):
        if paths.IS_ANDROID:
            try:
                paths.set_data_dir(str(self.paths.data))
            except Exception:
                pass
        self.ctl = build(make_link(self.mode))
        c = self.ctl
        self.view = robotview.ViewState(c)
        self._tab_name = "Drive"     # cached on the UI thread: other threads must never touch a widget
        c.view_open = lambda: self._tab_name == "Robot view" and self.view.is_live()
        self.imu = imucal.ImuCal(c, confirm=lambda msg: True)   # questions are asked by the UI before press()
        self.main_window = toga.MainWindow(size=(400, 860) if PHONE else (1180, 820), title="Biped controller" + (" (simulated robot)" if self.mode == "sim" else ""))
        top = self._build_top()
        self.tabs_order = ["Drive", "Tests", "Servo zeros", "Robot view", "Recorder", "Trial log", "Walk sequence",
                           "Tuning", "Motors", "IMU calibration"]
        builders = [self._build_drive, self._build_tests, self._build_zeros, self._build_view, self._build_recorder,
                    self._build_trials, self._build_walkseq, self._build_tuning, self._build_motors, self._build_imu]
        built = [b() for b in builders]
        if PHONE:
            for w in built:
                _no_vertical_flex(w)
        content = [(name, toga.ScrollContainer(content=w, horizontal=False, style=Pack(flex=1))) for name, w in zip(self.tabs_order, built)]
        if PHONE:
            # Android shows at most 5 tabs: a drop-down picks the screen instead
            self._screens = dict(content)
            self.screen_pick = toga.Selection(items=self.tabs_order, on_change=lambda w: self._on_pick())
            self.screen_box = toga.Box(children=[self._screens["Drive"]], style=Pack(direction="column", flex=1))
            self._picked = "Drive"
            self.tabs = None
            body = [top, _row(_lbl("Screen:"), self.screen_pick, keep=True), self.screen_box]
        else:
            self.tabs = toga.OptionContainer(content=content, style=Pack(flex=1), on_select=self._on_tab)
            body = [top, self.tabs]
        self.main_window.content = toga.Box(children=body, style=Pack(direction="column", flex=1))
        self.main_window.show()
        self._hook_keys()
        if self.mode == "sim":
            threading.Thread(target=c.connect, daemon=True).start()

    async def on_running(self):
        shots = os.environ.get("BIPED_SCREENSHOTS")
        if shots:
            asyncio.ensure_future(self._screenshots(shots))
        n = 0
        while True:
            try:
                self.refresh(n)
            except Exception as e:      # never let the screen loop die
                print("UI refresh: %r" % e)
            n += 1
            await asyncio.sleep(0.2)

    async def _screenshots(self, folder):
        """Self-check: with BIPED_SCREENSHOTS=<folder>, unlock the (simulated) robot, show every tab, save a picture
        of each, then quit. Used to check the screens without a mouse."""
        os.makedirs(folder, exist_ok=True)
        await asyncio.sleep(4)
        self._write_facts(folder)
        self.ctl.send("u")
        await asyncio.sleep(1.5)
        for i, name in enumerate(self.tabs_order):
            self.select_screen(i)
            if name == "Recorder":
                self.ctl.send("l")
                await asyncio.sleep(1)
                self._locked(self.ctl.rec.fetch)
                await asyncio.sleep(14)
            elif name == "Robot view":
                await asyncio.sleep(4)
                self._shot(folder, i, "robot_view_live")
                self.v_source.value = "Gait plan (playback)"
                self.view.set_plan_time(2.0)
                await asyncio.sleep(1)
                self._shot(folder, i, "robot_view_plan")
                self.v_source.value = "Sandbox (set by hand)"
                await asyncio.sleep(1)
                self._shot(folder, i, "robot_view_sandbox")
                self.v_source.value = "Live robot"
                continue
            elif name == "Walk sequence":
                self.w_edit.value = chr(10).join(["stage stand", "u", "wait 1", "stage step", "w", "wait 2", "s", "wait_state STANDING 8", "l"])
                self._locked(self.ctl.seq.start)
                await asyncio.sleep(8)
            else:
                await asyncio.sleep(2)
            self._shot(folder, i, name.replace(" ", "_").lower())
        self.ctl.send("x")
        await asyncio.sleep(0.5)
        self.request_exit()

    def _write_facts(self, folder):
        """Self-check: what the shell and the Drive screen show, as text, for tests/test_ui.py (UI_DESIGN_SPEC.md)."""
        def hexc(v):
            try:
                return "#%02x%02x%02x" % (v.r, v.g, v.b)
            except Exception:
                return str(v)
        lines = ["title=" + self.main_window.title, "link=" + self.l_link.text, "link_colour=" + hexc(self.l_link.style.color),
                 "state=" + self.l_state.text, "state_colour=" + hexc(self.l_state.style.color)]
        for name, b, band in (("estop", self.b_estop, self.estop_band), ("estop_top", self.b_estop_top, self.estop_top_band)):
            m = getattr(b.style, "margin", None) if hasattr(b.style, "margin") else getattr(b.style, "padding", None)
            lines += ["%s_colour=%s" % (name, hexc(b.style.background_color)), "%s_text=%s" % (name, hexc(b.style.color)),
                      "%s_band=%s" % (name, hexc(band.style.background_color)), "%s_margin=%s" % (name, m),
                      "%s_in_band=%s" % (name, b in band.children)]
        with open(os.path.join(folder, "ui_facts.txt"), "w", encoding="utf-8") as f:
            f.write("\n".join(lines) + "\n")

    def _shot(self, folder, i, name):
        path = os.path.join(folder, "tab_%02d_%s.png" % (i, name))
        if sys.platform == "win32":
            # Toga's as_image copies the screen under the window: with another window in front that is what it saves.
            # Pillow (self-check only) asks Windows for the window's own picture, covered or not.
            try:
                from PIL import ImageGrab
                ImageGrab.grab(window=int(self.main_window._impl.native.Handle.ToInt64())).save(path)
                return
            except Exception as e:
                print("screenshot %s by window, falling back: %r" % (name, e))
        try:
            self.main_window.as_image().save(path)
        except Exception as e:
            print("screenshot %s: %r" % (name, e))

    def on_exit(self):
        try:
            self.ctl.close()
        except Exception:
            pass
        return True

    @staticmethod
    def _bg(f, *a):
        """Run f off the UI thread (it waits for the robot's answer)."""
        threading.Thread(target=f, args=a, daemon=True).start()

    def _on_pick(self):
        name = str(self.screen_pick.value)
        if name in self._screens and name != self._picked:
            self.screen_box.remove(self._screens[self._picked])
            self.screen_box.add(self._screens[name])
            self._picked = name
        self._on_tab(None)

    def select_screen(self, i: int):
        if self.tabs is None:
            self.screen_pick.value = self.tabs_order[i]
        else:
            self.tabs.current_tab = i
        self._on_tab(self.tabs)

    def current_tab(self) -> str:
        if self.tabs is None:
            return self._picked
        try:
            t = self.tabs.current_tab
            return getattr(t, "text", None) or str(t)
        except Exception:
            return ""

    def _on_tab(self, widget, **kw):
        name = self.current_tab()
        self._tab_name = name
        if name == "Tuning":
            self.ctl.open_tuning()
        elif name == "Motors":
            self.ctl.open_motors()
        elif name == "IMU calibration":
            self.ctl.imu = self.imu
        if name != "IMU calibration":
            self.ctl.imu = None

    # ================================================================ keys (desktop): Esc everywhere, drive keys on Drive
    def _hook_keys(self):
        try:
            native = self.main_window._impl.native          # WinForms Form (Windows desktop)
            native.KeyPreview = True
            names = {27: "escape", 32: "space", 38: "uparrow"}

            def on_key(sender, e):
                code = int(e.KeyValue)
                k = names.get(code, chr(code).lower() if 65 <= code <= 90 else "")
                if not k:
                    return
                if k == "escape":
                    self.ctl.estop()
                    e.Handled = True
                    return
                if self.current_tab() == "Drive" and not self._typing():
                    self.ctl.key(k, drive_tab=True)
            native.KeyDown += on_key
            self._keys_hooked = True
        except Exception:
            self._keys_hooked = False       # (Android: no keyboard; E-STOP is the top-bar button)

    def _typing(self) -> bool:
        return False                        # the Drive tab has no text boxes

    # ================================================================ top bar (every tab)
    def _build_top(self):
        c = self.ctl
        self.b_connect = _btn("Connect", c.toggle_connect)
        self.l_link = _lbl("NOT CONNECTED", font_weight="bold", font_size=13)
        self.l_status = _lbl(c.status_text) if PHONE else _lbl(c.status_text, flex=1)
        self.l_batt = _lbl("battery: -", font_size=13)
        self.b_estop_top = toga.Button("E-STOP", on_press=lambda w: c.estop(),
                                       style=Pack(background_color=RED, color="white", font_weight="bold", font_size=14, width=120))
        self.estop_top_band = _estop_band(self.b_estop_top)
        self.sw_sim = toga.Switch("Simulated robot", value=self.mode == "sim", on_change=lambda w: self._on_sim(w.value))
        if PHONE:      # link and battery each on their own line, so they never run together (UI-SH-2)
            return _col(_row(self.b_connect, self.estop_top_band, keep=True), self.l_link, self.l_batt,
                        _row(self.sw_sim, keep=True), self.l_status)
        # two rows (UI_DESIGN_SPEC.md 5.2): link, status and the switch above; battery and stand side below, with the whole
        # width to themselves so a long battery warning never pushes anything off; E-STOP spans both rows at the right edge
        rows = toga.Box(children=[toga.Box(children=[self.b_connect, self.l_link, self.l_status, self.sw_sim], style=ROW),
                                  toga.Box(children=[self.l_batt], style=ROW)], style=Pack(direction="column", flex=1))
        return toga.Box(children=[rows, self.estop_top_band], style=ROW)

    def _on_sim(self, on: bool):
        """Swap between the real robot (Bluetooth) and the simulated one; only while not connected."""
        want = "sim" if on else "ble"
        if want == self.mode:
            return
        if self.ctl.connected or self.ctl.test_running:
            self.sw_sim.value = self.mode == "sim"
            self.ctl.set_reply("disconnect first, then switch between the real and the simulated robot")
            return
        self.mode = want
        self.ctl.set_link(make_link(want))

    # ================================================================ Drive
    def _build_drive(self):
        c = self.ctl
        self.l_state = _lbl(Controller.WAITING, font_size=20, font_weight="bold", color=Controller.C_NEUTRAL)
        self.l_lock = _lbl("LOCKED", font_weight="bold")
        self.l_tilt = _lbl("")
        self.b = {
            "Unlock": _btn("Unlock  (U)", lambda: c.send("u")), "Lock": _btn("Lock  (L)", lambda: c.send("l")),
            "Walk": _btn("Walk  (W / Up)", lambda: c.send("w")), "Stop": _btn("Stop  (S / Space)", lambda: c.send("s")),
            "Home": _btn("Home  (H)", lambda: c.send("home")), "Reset": _btn("Reset  (R)", lambda: c.send("r")),
            "Rest": _btn("Rest  (P)", c.rest),
        }
        self.b_estop = toga.Button("E-STOP  (Esc)", on_press=lambda w: c.estop(),
                                   style=Pack(background_color=RED, color="white", font_weight="bold", font_size=18, height=60))
        self.estop_band = _estop_band(self.b_estop)
        self.chart = toga.Canvas(style=Pack(flex=1, height=260))
        self.p_chart = Painter(self.chart, 600, 260)
        self.l_reply = _lbl("last reply: -", font_weight="bold")
        self.t_log = toga.MultilineTextInput(readonly=True, style=Pack(height=140))
        left = _col(self.l_state, _row(self.l_lock, self.l_tilt), _row(self.b["Unlock"], self.b["Lock"]),
                    _row(self.b["Walk"], self.b["Stop"]), _row(self.b["Home"], self.b["Reset"]), self.b["Rest"], self.estop_band)
        chart = _col(_lbl("Torso tilt (last 10 s): pitch (+ forward) blue, roll orange"), self.chart, flex=1)
        top = _col(left, chart) if PHONE else _row(left, chart)
        return _col(top, self.l_reply, self.t_log)

    def _draw_chart(self):
        c = self.ctl
        p = self.p_chart
        p.clear()
        p.world(-c.CHART_S, 0, -45, 45)
        for y in (-30, -15, 0, 15, 30):
            p.line([(-10, y), (0, y)], (0.88, 0.88, 0.88), 1)
            p.text("%+d" % y, (-10, y), (0.5, 0.5, 0.5))
        h = list(c.hist)
        if len(h) > 1:
            t1 = h[-1][0]
            p.line([(t - t1, pi) for t, pi, r in h if not math.isnan(pi)], _rgb01(c.C_PITCH), 1.6)
            p.line([(t - t1, r) for t, pi, r in h if not math.isnan(r)], _rgb01(c.C_ROLL), 1.6)

    # ================================================================ Tests
    def _build_tests(self):
        c = self.ctl
        self.s_test = toga.Selection(items=[t.name for t in c.tests], on_change=lambda w: self._on_test_pick())
        self.t_about = toga.MultilineTextInput(readonly=True, style=Pack(height=120))
        self.i_args = toga.TextInput(style=Pack(flex=1))
        self.b_run = _btn("Run test", self._on_test_run)
        self.b_stop_test = toga.Button("Stop + E-STOP", on_press=lambda w: threading.Thread(target=c.stop_test, daemon=True).start(),
                                       style=Pack(background_color=RED, color="white", font_weight="bold"))
        self.l_test = _lbl("pick a test", font_weight="bold")
        self.t_test = toga.MultilineTextInput(readonly=True, style=Pack(height=260, font_family="monospace"))
        self.b_quick = [_btn(label, (lambda cmd=cmd: c.quick(cmd))) for label, cmd, tip in QUICK]
        self._on_test_pick()
        note = _lbl("The tests are Python scripts in pc_controller/tests: the app disconnects while one runs. PC only."
                    if not paths.IS_ANDROID else "The robot tests run on the PC only (Python scripts in pc_controller/tests). Quick checks work here.")
        return _col(note, self.s_test, self.t_about, _row(_lbl("Options:"), self.i_args, self.b_run, self.b_stop_test),
                    self.l_test, self.t_test, _lbl("Quick checks:", font_weight="bold"), _row(*self.b_quick[:4]), _row(*self.b_quick[4:]))

    def _test_index(self) -> int:
        names = [t.name for t in self.ctl.tests]
        v = self.s_test.value
        return names.index(v) if v in names else 0

    def _on_test_pick(self):
        t = self.ctl.tests[self._test_index()]
        self.t_about.value = "SET-UP: %s\n\n%s\n\nScript: tests/%s" % (t.needs, t.about, t.script)
        self.i_args.value = t.args

    def _on_test_run(self):
        k = self._test_index()
        t = self.ctl.tests[k]

        async def go():
            ok = await self.main_window.dialog(toga.ConfirmDialog("Run test", "%s\n\nSET-UP: %s\n\nThe app disconnects while the test runs and reconnects when it ends." % (t.name, t.needs)))
            if ok:
                self.t_test.value = ""
                args = self.i_args.value
                threading.Thread(target=lambda: self.ctl.run_test(k, args), daemon=True).start()
        asyncio.ensure_future(go())

    # ================================================================ Servo zeros
    def _build_zeros(self):
        c = self.ctl
        self.z_status = _lbl("")
        self.z_now, self.z_delta, self.z_edit, self.z_nudge = [], [], [], []
        rows = []
        labels = ["<< 1 deg", "< 0.2 deg", "0.2 deg >", "1 deg >>"]
        for k in range(4):
            now, delta = _lbl("-", width=70), _lbl("", flex=1)
            ed = toga.NumberInput(min=600, max=2400, step=1, value=int(c.zero_cfg[k]), style=Pack(width=90))
            setb = _btn("Set [us]", (lambda k=k, ed=ed: c.set_zero(k, float(ed.value or 0))))
            nb = [_btn(labels[i], (lambda k=k, d=c.ZERO_NUDGE_DEG[i]: c.nudge_zero(k, d))) for i in range(4)]
            self.z_now.append(now); self.z_delta.append(delta); self.z_edit.append(ed); self.z_nudge.append(nb + [setb])
            rows.append(_row(_lbl(c.JOINT_LABELS[k], font_weight="bold", width=90), now, *nb, ed, setb, delta))
        self.z_out = toga.MultilineTextInput(readonly=True, style=Pack(height=150, font_family="monospace"))
        intro = ("The zero of a joint is the servo pulse at which that part of the leg hangs STRAIGHT DOWN. Hang the robot up or "
                 "hold it, put one leg straight, and nudge its hip and knee until the leg really is straight. The changes act at once "
                 "but are lost when the robot restarts: Save for firmware writes them to a file for the next firmware upload.")
        self.z_btns = [_btn("Left leg straight", lambda: self._bg(c.leg_straight, "L")),
                       _btn("Right leg straight", lambda: self._bg(c.leg_straight, "R")),
                       _btn("Rest pose", lambda: c.send("h")), _btn("Read from robot", c.read_zeros),
                       _btn("Back to config.h", c.zeros_to_config)]
        self.z_save = _btn("Save for firmware", self._on_save_zeros)
        return _col(_para(intro), _row(*self.z_btns[:3], self.z_status), *rows, _row(*self.z_btns[3:], self.z_save), self.z_out)

    def _on_save_zeros(self):
        self.ctl.save_zeros_for_firmware()
        msg = self.ctl.clipboard_request
        if msg and os.name == "nt":                       # (Toga has no clipboard API; Windows: clip.exe)
            try:
                import subprocess
                subprocess.run(["clip"], input=msg.encode("utf-16-le"), check=False, creationflags=getattr(subprocess, "CREATE_NO_WINDOW", 0))
                self.ctl.add_log("the request is on the clipboard")
            except Exception:
                pass
        self.z_out.value = "\n".join(self.ctl.zero_out)

    # ================================================================ Robot view
    def _build_view(self):
        v = self.view
        self.v_source = toga.Selection(items=["Live robot", "Gait plan (playback)", "Sandbox (set by hand)"], on_change=lambda w: self._on_view_source())
        self.v_tab = toga.Selection(items=[t[0] for t in robotview.TABS], on_change=lambda w: v.set_tab(robotview.TABS[[t[0] for t in robotview.TABS].index(w.value)][1]))
        self.v_play = _btn("Play", self._on_play)
        self.v_speed = toga.Selection(items=[s[0] for s in robotview.SPEEDS], value="half speed",
                                      on_change=lambda w: setattr(v, "speed", dict(robotview.SPEEDS)[w.value]))
        self.v_time = toga.Slider(min=0, max=1, value=0, on_change=lambda w: self._on_scrub(w.value))
        self.v_plan = _lbl("no plan loaded")
        self.v_open = _btn("Open plan...", self._on_open_plan)
        self.v_spin = []
        spins = []
        for k, (nm, (lo, hi)) in enumerate(zip(robotview.SANDBOX_NAMES, robotview.SANDBOX_LIMITS)):
            s = toga.NumberInput(min=lo, max=hi, step=1, value=robotview.SANDBOX_DEFAULT[k], style=Pack(width=70),
                                 on_change=lambda w: self._on_spin())
            self.v_spin.append(s)
            spins += [_lbl(nm), s]
        self.v_ikx = toga.NumberInput(min=-200, max=200, value=0, style=Pack(width=70))
        self.v_iky = toga.NumberInput(min=-200, max=200, value=-180, style=Pack(width=70))
        self.v_ikmsg = _lbl("")
        self.v_side = toga.Canvas(style=Pack(flex=2, height=360))
        self.v_front = toga.Canvas(style=Pack(flex=1, height=360))
        self.p_side = Painter(self.v_side, 500, 360)
        self.p_front = Painter(self.v_front, 300, 360)
        self.v_text = toga.MultilineTextInput(readonly=True, style=Pack(height=110))
        self.v_strip_plan = _row(self.v_open, self.v_play, self.v_speed, self.v_plan)
        self.v_strip_time = _row(_lbl("Time in the plan:"), self.v_time)
        self.v_strip_sand = _row(*spins)
        self.v_strip_ik = _row(_lbl("IK: shin end at x"), self.v_ikx, _lbl("y"), self.v_iky,
                               _btn("Left leg", lambda: self._on_ik(1)), _btn("Right leg", lambda: self._on_ik(2)), self.v_ikmsg)
        self.v_strips = toga.Box(style=Pack(direction="column"))      # the current mode's controls only
        self._v_shown = None
        return _col(_row(self.v_source, self.v_tab), self.v_strips, _row(self.v_side, self.v_front), self.v_text)

    def _on_view_source(self):
        m = {"Live robot": "live", "Gait plan (playback)": "plan", "Sandbox (set by hand)": "sandbox"}[self.v_source.value]
        self.view.set_mode(m)
        if m == "plan" and self.view.plan:
            self.v_time.max = self.view.plan["Tc"]

    def _on_play(self):
        if self.view.playing:
            self.view.pause()
        else:
            self.view.play()

    def _on_scrub(self, t):
        if not self.view.playing and self.view.plan and abs(float(t) - self.view.plan_t) > 1e-3:
            self.view.set_plan_time(float(t))

    def _on_spin(self):
        vals = [float(s.value if s.value is not None else 0) for s in self.v_spin]
        self.view.set_sandbox(vals[0], vals[1], vals[2:])

    def _on_ik(self, leg):
        self.view.ik_x = float(self.v_ikx.value or 0)
        self.view.ik_y = float(self.v_iky.value or 0)
        if self.view.sandbox_ik(leg):
            for s, v in zip(self.v_spin, self.view.sandbox):
                s.value = v

    def _on_open_plan(self):
        async def go():
            if paths.IS_ANDROID:
                return
            f = await self.main_window.dialog(toga.OpenFileDialog("Open a gait plan (viewer_data.json)", file_types=["json"]))
            if f:
                try:
                    self.view.open_plan(str(f))
                    self.v_time.max = self.view.plan["Tc"]
                except Exception as e:
                    self.view.text = "could not read the gait plan: %s" % e
        asyncio.ensure_future(go())

    def _draw_view(self):
        s = self.view.last
        ps, pf = self.p_side, self.p_front
        ps.clear(); pf.clear()
        ps.world(-190, 190, -25, 320, equal=True)
        pf.world(-130, 130, -25, 320, equal=True)
        for p in (ps, pf):
            p.poly([(-400, 0), (400, 0), (400, -25), (-400, -25)], fill=(0.8, 0.8, 0.8))
        if s is None:
            return
        ps.poly(s["torso"], fill=(0.75, 0.75, 0.78), stroke=(0.2, 0.2, 0.2))
        ps.line(s["nose"], (0, 0, 0), 3)
        cols = [robotview.COL_L, robotview.COL_R]
        for k in (1, 0):                                   # right leg first: the left is the near one
            ps.line(s["sole"][k], cols[k], 5)
            ps.line(robotview.tab_arc(s, k, self.view.tab), (0.1, 0.1, 0.1), 2.5)
            ps.line([s["hip"][k], s["knee"][k], s["ankle"][k]], cols[k], 4)
            for pt in (s["hip"][k], s["knee"][k], s["ankle"][k]):
                ps.dot(pt, 3, (1, 1, 1))
            if s["on"][k]:
                low = min(s["sole"][k], key=lambda p: p[1])
                ps.poly([(low[0] - 5, -3), (low[0] + 5, -3), (low[0], -12)], fill=cols[k])
        fv = robotview.front_view(s)
        pf.poly(fv["torso"], fill=(0.75, 0.75, 0.78), stroke=(0.2, 0.2, 0.2))
        for k in range(2):
            pf.line(fv["legs"][k], cols[k], 4)
            pf.line(fv["feet"][k], cols[k], 6)

    # ================================================================ Recorder
    def _build_recorder(self):
        r = self.ctl.rec
        self.r_fetch = _btn("Get from robot", lambda: self._locked(r.fetch))
        self.r_open = _btn("Open file...", self._on_rec_open)
        self.r_save = _btn("Save as...", self._on_rec_save)
        self.r_sig = toga.Selection(items=recorder.SIGNAL_NAMES, value="tilt rate",
                                    on_change=lambda w: r.set_signal(recorder.SIGNALS[recorder.SIGNAL_NAMES.index(w.value)]))
        self.r_status = _lbl(r.status_text, font_weight="bold")
        self.r_cv = [toga.Canvas(style=Pack(flex=1, height=200)) for _ in range(5)]
        self.r_p = [Painter(cv, 330, 200) for cv in self.r_cv]
        self.r_text = toga.MultilineTextInput(readonly=True, style=Pack(height=200, flex=1))
        titles = ["Tilt [deg]: pitch blue, roll orange", "Tilt rate [deg/s]", "Frequencies in the chosen signal",
                  "Commanded joint angles [deg]", "Balance corrections [deg]"]
        cells = [_col(_lbl(t), cv, flex=1) for t, cv in zip(titles, self.r_cv)]
        self._rec_drawn = None
        freq = _row(_lbl("Frequencies of:"), self.r_sig, keep=True)          # the label stays with its drop-down
        top = [_row(self.r_fetch, self.r_open, self.r_save), freq] if PHONE else [_row(self.r_fetch, self.r_open, self.r_save, freq)]
        return _col(*top, self.r_status,
                    _row(*cells[:3]), _row(cells[3], cells[4], self.r_text))

    def _locked(self, fn):
        with self.ctl.lock:
            return fn()

    def _on_rec_open(self):
        async def go():
            if paths.IS_ANDROID:
                files = sorted(f for f in os.listdir(self.ctl.log_dir) if f.startswith("bb_") and f.endswith(".csv"))
                if files:
                    self.ctl.rec.open_file(os.path.join(self.ctl.log_dir, files[-1]))      # the newest
                return
            f = await self.main_window.dialog(toga.OpenFileDialog("Open a flight recording (CSV)", file_types=["csv"]))
            if f:
                try:
                    self.ctl.rec.open_file(str(f))
                except Exception as e:
                    self.ctl.rec._status("Could not open it: %s" % e, True)
        asyncio.ensure_future(go())

    def _on_rec_save(self):
        async def go():
            if paths.IS_ANDROID:
                return
            f = await self.main_window.dialog(toga.SaveFileDialog("Save the recording", "recording.csv", file_types=["csv"]))
            if f:
                try:
                    self.ctl.rec.save_file(str(f))
                except Exception as e:
                    self.ctl.rec._status("Could not save: %s" % e, True)
        asyncio.ensure_future(go())

    def _draw_recorder(self):
        r = self.ctl.rec
        T = r.data
        key = (id(T), r.signal, recorder.rows(T))
        if key == self._rec_drawn:
            return
        self._rec_drawn = key
        for p in self.r_p:
            p.clear()
        n = recorder.rows(T)
        if n < 2:
            return
        t = T["t_s"]
        cl = [(0, 0.45, 0.74), (0.85, 0.33, 0.1), (0.93, 0.69, 0.13), (0.49, 0.18, 0.56)]

        def plot(p, series, colours):
            vals = [v for s in series for v in s if not (isinstance(v, float) and math.isnan(v))]
            lo, hi = (min(vals), max(vals)) if vals else (-1, 1)
            if hi - lo < 1e-6:
                lo, hi = lo - 1, hi + 1
            p.world(t[0], t[-1], lo, hi)
            p.line([(t[0], 0), (t[-1], 0)], (0.85, 0.85, 0.85), 1)
            for s, c in zip(series, colours):
                p.line(list(zip(t, s)), c, 1.3)
            p.text("%.1f" % hi, (t[0], hi), (0.4, 0.4, 0.4))
            p.text("%.1f" % lo, (t[0], lo), (0.4, 0.4, 0.4))
        plot(self.r_p[0], [T["pitch_deg"], T["roll_deg"]], cl[:2])
        plot(self.r_p[1], [T["rate_dps"]], [(0.2, 0.2, 0.2)])
        plot(self.r_p[3], [T[k] for k in ("qLh", "qLk", "qRh", "qRk")], cl)
        plot(self.r_p[4], [T[k] for k in ("duLh", "duLk", "duRh", "duRk")], cl)
        f, a = recorder.spectrum(t, T[r.signal])
        if len(f):
            m = f <= 25
            p = self.r_p[2]
            p.world(0, min(25, float(f[-1])), 0, float(a[m].max()) * 1.1 or 1)
            p.line(list(zip(f[m], a[m])), (0.6, 0.1, 0.1), 1.3)
            if not math.isnan(r.peak_hz):
                p.line([(r.peak_hz, 0), (r.peak_hz, float(a[m].max()))], (0.3, 0.3, 0.3), 1)
                p.text("%.2f Hz" % r.peak_hz, (r.peak_hz, float(a[m].max())), (0.3, 0.3, 0.3))

    # ================================================================ Trial log
    def _build_trials(self):
        self.l_test = toga.TextInput(placeholder="what is being tested: the same words for every trial of this test", style=Pack(flex=1))
        self.l_pred = toga.TextInput(placeholder='prediction, with a number: "tilt stays within 2 deg for 10 s"', style=Pack(flex=1))
        self.l_out = toga.Selection(items=["(pick one)"] + triallog.OUTCOMES)
        self.l_touch = toga.Switch("A hand touched the robot during the trial")
        self.l_video = toga.TextInput(placeholder="video file", style=Pack(flex=1))
        self.l_notes = toga.TextInput(placeholder="anything odd", style=Pack(flex=1))
        self.l_auto = _lbl("")
        self.l_tally = _lbl("", font_weight="bold")
        self.l_table = toga.Table(columns=triallog.COLS, data=[], style=Pack(flex=1, height=300))
        self._trial_rows = -1
        return _col(_row(_lbl("Test:"), self.l_test), _row(_lbl("Prediction (before the run):"), self.l_pred),
                    _row(_lbl("Outcome (you saw it):"), self.l_out, self.l_touch), _row(_lbl("Video:"), self.l_video, _lbl("Notes:"), self.l_notes),
                    _row(_btn("Add this trial to the log", self._on_add_trial), self.l_auto), self.l_tally, self.l_table)

    def _on_add_trial(self):
        try:
            if self.l_out.value == "(pick one)":
                raise ValueError("Pick the outcome first: what you saw, not what the numbers say.")
            with self.ctl.lock:
                self.ctl.trials.add(self.l_test.value, self.l_pred.value, self.l_out.value, self.l_touch.value,
                                    self.l_video.value, self.l_notes.value)
            self.l_out.value = "(pick one)"
            self.l_touch.value = False
            self.l_video.value = self.l_notes.value = ""
        except ValueError as e:
            self.l_tally.text = str(e)

    # ================================================================ Walk sequence
    def _build_walkseq(self):
        w = self.ctl.seq
        self.w_edit = toga.MultilineTextInput(value=w.editor_text, style=Pack(flex=1, height=480, font_family="monospace"),
                                              on_change=lambda x: setattr(w, "editor_text", x.value))
        self.w_log = toga.MultilineTextInput(readonly=True, style=Pack(flex=1, height=480, font_family="monospace"))
        self.w_files = toga.Selection(items=self._seq_files())
        self.w_mode = toga.Selection(items=["Run it once", "Repeat it"], on_change=lambda x: setattr(w, "repeat_mode", x.value == "Repeat it"))
        self.w_runs = toga.NumberInput(min=2, max=50, step=1, value=5, style=Pack(width=60), on_change=lambda x: setattr(w, "repeat_runs", int(x.value or 2)))
        self.w_run = toga.Button("Run sequence", on_press=lambda x: self._locked(w.start), style=Pack(background_color="#ccedcc", font_weight="bold"))
        self.w_abort = _btn("Stop sequence (lock)", lambda: self._locked(lambda: w.abort("stopped by the operator")))
        self.w_tally = _lbl("")
        self.w_status = _lbl(w.status_text, font_weight="bold")
        self.w_name = toga.TextInput(value="my_sequence.txt", style=Pack(width=160))
        return _col(_row(self.w_files, _btn("Open", self._on_seq_open), _btn("Save as", self._on_seq_save), self.w_name,
                         _btn("Check", w.check), self.w_mode, self.w_runs, _lbl("x"), self.w_run, self.w_abort, self.w_tally),
                    self.w_status, _row(self.w_edit, self.w_log))

    def _seq_files(self):
        d = self.ctl.seq.seq_dir
        out = []
        for dd in (d, paths.bundled_sequences_dir()):
            if os.path.isdir(dd):
                out += [f for f in sorted(os.listdir(dd)) if f.endswith(".txt") and f not in out]
        return out or ["(none)"]

    def _on_seq_open(self):
        f = self.w_files.value
        for dd in (self.ctl.seq.seq_dir, paths.bundled_sequences_dir()):
            p = os.path.join(dd, str(f))
            if os.path.isfile(p):
                self.ctl.seq.open_file(p)
                self.w_edit.value = self.ctl.seq.editor_text
                return

    def _on_seq_save(self):
        name = os.path.basename(self.w_name.value.strip() or "my_sequence.txt")
        if not name.endswith(".txt"):
            name += ".txt"
        self.ctl.seq.save_file(os.path.join(self.ctl.seq.seq_dir, name), self.w_edit.value)
        self.w_files.items = self._seq_files()

    # ================================================================ Tuning (a window in MATLAB)
    def _build_tuning(self):
        c = self.ctl
        self.tu_status = _lbl("-", font_weight="bold")
        self.tu_table = toga.Table(columns=["Name", "Value", "Changed", "What it is"], data=[], style=Pack(flex=1, height=320),
                                   on_select=lambda w, **kw: self._on_tune_pick())
        self.tu_name = _lbl("(pick a row)", width=90)
        self.tu_val = toga.TextInput(style=Pack(width=110))
        self.tu_btns = {
            "Read": _btn("Read from robot", lambda: c.send("plist")), "Send": _btn("Send changes", c.send_changes),
            "Save": _btn("Save on robot", lambda: c.send("psave")), "Load": _btn("Undo to saved", lambda: c.send("pload")),
            "Def": _btn("config.h values", lambda: c.send("pdef")), "Export": _btn("Export config.h...", self._on_export),
            "Fw": _btn("Update firmware...", self._on_update_fw),
            "MapBtn": _btn("Apply wiring", lambda: c.apply_wiring()), "Center": _btn("Center all", lambda: c.send("center")),
            "Leave": _btn("Leave", lambda: c.send("h")), "CmdBtn": _btn("Send", self._on_tune_cmd)}
        self.tu_conn = [toga.Selection(items=["C1", "C2", "C3", "C4"], value="C%d" % (k + 1),
                                       on_change=(lambda w, k=k: self._on_conn_pick(k, w.value))) for k in range(4)]
        wiring = [_lbl("Wiring:", font_weight="bold")]
        for k in range(4):
            wiring += [_lbl(c.JOINT_LABELS[k]), self.tu_conn[k]]
        self.tu_cmd = toga.TextInput(placeholder="cal | j <joint> <us> | q <joint> <deg> | p | o | g | h", style=Pack(flex=1),
                                     on_confirm=lambda w: self._on_tune_cmd())
        self.tu_log = toga.MultilineTextInput(readonly=True, style=Pack(height=130))
        self.tu_progress = _lbl("")
        self._tune_rows = None
        b = self.tu_btns
        return _col(self.tu_status, self.tu_table, _row(self.tu_name, self.tu_val, _btn("Set value", self._on_tune_edit)),
                    _row(b["Read"], b["Send"], b["Save"], b["Load"], b["Def"], b["Export"], b["Fw"]),
                    *self._wiring_rows(wiring, [b["MapBtn"], b["Center"], b["Leave"]]),
                    _row(_lbl("Calibration command:"), self.tu_cmd, b["CmdBtn"]), self.tu_progress, self.tu_log)

    @staticmethod
    def _wiring_rows(wiring, buttons):
        """On a phone each joint's name stays on the line of its own drop-down (split in twos, a name ended up beside the
        next joint's channel: "Left knee" beside the left hip's C1)."""
        if not PHONE:
            return [_row(*wiring, *buttons)]
        pairs = [_row(wiring[i], wiring[i + 1], keep=True) for i in range(1, len(wiring), 2)]
        for r in pairs:
            r.children[0].style.width = 90
        return [wiring[0], *pairs, _row(*buttons)]

    def _on_conn_pick(self, k, v):
        try:
            self.ctl.conn_pick[k] = int(str(v)[1])
        except (ValueError, IndexError):
            pass

    def _on_tune_pick(self):
        row = self.tu_table.selection
        if row is not None:
            nm = getattr(row, "name", None)
            if nm:
                self.tu_name.text = nm
                self.tu_val.value = str(getattr(row, "value", ""))

    def _on_tune_edit(self):
        nm = self.tu_name.text
        try:
            v = float(self.tu_val.value)
        except ValueError:
            return
        if nm in self.ctl.params:
            self.ctl.edit_param(nm, v)

    def _on_tune_cmd(self):
        self.ctl.tuning_cmd(self.tu_cmd.value)
        self.tu_cmd.value = ""

    def _on_export(self):
        async def go():
            if paths.IS_ANDROID:
                f = os.path.join(self.ctl.log_dir, "config_from_robot.txt")
            else:
                f = await self.main_window.dialog(toga.SaveFileDialog("config.h lines", "config_from_robot.txt", file_types=["txt"]))
            if f:
                self.ctl.export_config(str(f))
        asyncio.ensure_future(go())

    def _on_update_fw(self):
        async def go():
            if paths.IS_ANDROID:
                await self.main_window.dialog(toga.InfoDialog("Update firmware", "Pick a .bin on the PC: the firmware update is not offered on the phone yet (no file picker on Android in Toga)."))
                return
            f = await self.main_window.dialog(toga.OpenFileDialog("Firmware to install on the robot (.ino or .bin)", file_types=["bin", "ino"]))
            if not f:
                return
            f = str(f)
            ok = await self.main_window.dialog(toga.ConfirmDialog("Update firmware", "Install %s on the robot over Bluetooth?\n\nThe robot is locked, its servos go LIMP while the program is rewritten, then it restarts. Lay it down or hold it.\nSaved control constants are kept." % os.path.basename(f)))
            if not ok:
                return
            result = {}

            def work():
                try:
                    b = f
                    if b.lower().endswith(".ino"):
                        from ..ota import build_firmware
                        self.tu_progress.text = "compiling (arduino-cli)..."
                        b = build_firmware(os.path.dirname(f))
                    result["info"] = self.ctl.update_firmware(b, lambda x, s: setattr(self, "_fw_msg", "%3.0f %%  %s" % (100 * x, s)))
                except Exception as e:
                    result["err"] = str(e)
            th = threading.Thread(target=work, daemon=True)
            th.start()
            while th.is_alive():
                self.tu_progress.text = getattr(self, "_fw_msg", "")
                await asyncio.sleep(0.3)
            if "err" in result:
                self.ctl.add_log("firmware update failed: " + result["err"])
                await self.main_window.dialog(toga.ErrorDialog("Firmware update failed", result["err"]))
            else:
                i = result["info"]
                await self.main_window.dialog(toga.InfoDialog("Firmware update", ("The robot runs the new program (%.0f s):\n%s" % (i["seconds"], i["version"]))
                                                              if i["ok"] else "The robot restarted but reports a different program:\n" + i["version"]))
        asyncio.ensure_future(go())

    # ================================================================ Motors (a window in MATLAB)
    def _build_motors(self):
        c = self.ctl
        intro = ("Angle of each servo from the middle of its travel (0 = 1500 us), -85 to +85 deg. + should swing the joint FORWARD. "
                 "If it goes the other way, tick Reversed, then Save on robot. Zeros and joint limits are NOT applied here. A servo "
                 "stays limp until you move or home it. The robot is locked while you do this; Leave goes to the rest pose.")
        self.m_conn, self.m_slider, self.m_val, self.m_rev, self.m_state = [], [], [], [], []
        rows = []
        for k in range(4):
            conn = _lbl("-", width=30)
            sl = toga.Slider(min=-85, max=85, value=0, style=Pack(flex=1), on_change=(lambda w, k=k: self._on_slider(k, w.value)))
            val = _lbl("0 deg", width=60)
            rev = toga.Switch("Reversed", on_change=(lambda w, k=k: self._on_rev(k, w.value)))
            st = _lbl("-", width=70)
            self.m_conn.append(conn); self.m_slider.append(sl); self.m_val.append(val); self.m_rev.append(rev); self.m_state.append(st)
            rows.append(_row(_lbl(c.JOINT_LABELS[k], font_weight="bold", width=90), conn, sl, val, _btn("Home", (lambda k=k: c.home_motor(k))), rev, st))
        self.m_status = _lbl("")
        self._rev_set = [None] * 4
        return _col(_para(intro), *rows, _row(_btn("Home all", lambda: c.home_motor(None)), _btn("Leave (rest pose)", c.leave_motors),
                                                   _btn("Save on robot", lambda: c.send("psave")), self.m_status))

    def _on_slider(self, k, v):
        if getattr(self, "_m_updating", False):
            return
        self.ctl.set_motor(k, float(v))

    def _on_rev(self, k, v):
        if getattr(self, "_m_updating", False) or self._rev_set[k] == bool(v):
            return
        self._rev_set[k] = bool(v)
        self.ctl.set_reversed(k, bool(v))

    # ================================================================ IMU calibration (a window in MATLAB)
    def _build_imu(self):
        w = self.imu
        self.i_steps = [_lbl("%d  %s" % (k + 1, s), flex=1) for k, s in enumerate(imucal.STEPS)]
        self.i_text = _para("", 64)
        self.i_pic = toga.Canvas(style=Pack(flex=1, height=280))
        self.i_bub = toga.Canvas(style=Pack(width=220, height=220))
        self.p_pic = Painter(self.i_pic, 400, 280)
        self.p_bub = Painter(self.i_bub, 220, 220)
        self.i_num = _lbl("pitch -   roll -")
        self.i_still = _lbl("no telemetry yet")
        self.i_note = _lbl("", font_weight="bold", flex=1)
        self.i_back = _btn("< Back", w.back)
        self.i_act = _btn("-", self._on_imu_act)
        self.i_next = _btn("Skip >", w.skip)
        self.i_log = toga.MultilineTextInput(readonly=True, style=Pack(height=100))
        return _col(_row(*self.i_steps), _row(self.i_pic, _col(self.i_bub, self.i_still, self.i_num)), self.i_text,
                    _row(self.i_back, self.i_note, self.i_act, self.i_next), self.i_log)

    def _on_imu_act(self):
        w = self.imu

        async def go():
            q = None
            if w.step == 4 and not w.is_still():
                q = "The robot is moving. Record the upright reading anyway?"
            elif w.step == 5:
                tip = w.tip_angle()
                if not w.is_still():
                    q = "The robot is moving. Record the front-down reading anyway?"
                elif not math.isnan(tip) and tip < imucal.TIP_LO - 5:
                    q = "The robot looks tipped only about %.0f deg. It must lie flat on its front (90). Record it anyway?" % tip
            elif w.step == 3 and w.scale_done() and not w.scale_run:
                q = "Send the new gyro scale? (If it is outside 0.95-1.05 that is unusual.)"
            if q and not await self.main_window.dialog(toga.ConfirmDialog("IMU calibration", q)):
                return
            with self.ctl.lock:
                w.press()
        asyncio.ensure_future(go())

    def _draw_imu(self):
        w = self.imu
        p = self.p_pic
        p.clear()
        p.world(-135, 135, -150, 140, equal=True)
        pitch = w.hist[-1][1] if w.hist else 0.0
        roll = w.hist[-1][2] if w.hist else 0.0
        show = pitch
        if w.step == 5 and not any(math.isnan(x) for x in w.level_ref):
            show = pitch - w.level_ref[0]
        if w.step == 5:
            a0, a1 = math.radians(imucal.TIP_LO), math.radians(imucal.TIP_HI)
            p.poly([(0, 0)] + [(125 * math.sin(a0 + (a1 - a0) * i / 20), 125 * math.cos(a0 + (a1 - a0) * i / 20)) for i in range(21)],
                   fill=(0.85, 0.95, 0.85))
        for ang, col in ((0.0, (0.85, 0.85, 0.85)), (show, None)):
            th = math.radians(-ang)
            rot = lambda x, y: (x * math.cos(th) - y * math.sin(th), x * math.sin(th) + y * math.cos(th))
            p.poly([rot(-45, 0), rot(45, 0), rot(45, 55), rot(-45, 55)], fill=col or (0.93, 0.79, 0.45), stroke=(0.25, 0.25, 0.25))
            for q in (-7.5, 7.5):
                kx, ky = 50 * math.sin(math.radians(q)), -50 * math.cos(math.radians(q))
                p.line([rot(0, 0), rot(kx, ky), rot(kx, ky - 50)], col or (0.35, 0.35, 0.35), 6)
        p.line([(-40, -128), (40, -128)], (0.3, 0.3, 0.3), 1.5)
        p.text("walking direction ->", (-40, -140), (0.3, 0.3, 0.3))
        if w.step == 2 and w.wait_for == "gyro":
            p.text("measuring: %.1f s" % max(0, imucal.GYRO_S * (1 - w.gyro_fraction())), (60, 100), (0.15, 0.45, 0.85))
        if w.step == 3:
            for k in (1, 2, 3):
                r = w.turns_on(k)
                p.text("sensor %s: %d of %d turns  %s" % ("XYZ"[k - 1], len(r), imucal.TURNS_PER_AXIS, " ".join("%.4f" % x for x in r)),
                       (-130, 120 - 16 * k), (0.1, 0.5, 0.2) if len(r) >= imucal.TURNS_PER_AXIS else (0.3, 0.3, 0.3))
        if w.step == 6:
            for k, item in enumerate(["level reads ~0", "forward lean reads +"]):
                p.text(("OK  " if w.checks[k] else "--  ") + item, (-130, 128 - 18 * k), (0, 0.55, 0) if w.checks[k] else (0.5, 0.5, 0.5))
            if w.saved:
                p.text("saved on the robot (ori = 1)", (-60, -135), (0, 0.55, 0))
        b = self.p_bub
        b.clear()
        b.world(-50, 50, -50, 50, equal=True)
        for rr in (10, 20, 30, 40):
            b.line([(rr * math.cos(a / 30 * math.pi), rr * math.sin(a / 30 * math.pi)) for a in range(61)], (0.85, 0.85, 0.85), 1)
        b.text("forward", (-12, 44), (0.3, 0.3, 0.3))
        if w.hist:
            b.dot((max(-45, min(45, -roll)), max(-45, min(45, pitch))), 8, (0.15, 0.45, 0.85))

    # ================================================================ the screen loop
    def refresh(self, n):
        c = self.ctl
        with c.lock:
            b = c.buttons()
            st = c.robot_state
            self.b_connect.text = "Disconnect" if c.connected else "Connect"
            self.b_connect.enabled = b["Connect"]
            # (display only: UI_DESIGN_SPEC.md sections 7 and 9)
            sim = isinstance(c.link, SimLink)                       # UI-SH-3: the simulation is never taken for the robot
            _set(self.l_link, "text", c.link_text(sim))
            _set(self.l_link.style, "color", c.link_colour())
            name = "Biped controller" + (" (simulated robot)" if sim else "")
            if self.main_window.title != name:
                self.main_window.title = name
            _set(self.l_status, "text", c.status_text)
            _set(self.l_batt, "text", c.batt_text())
            _set(self.l_batt.style, "color", c.batt_colour())
            _set(self.l_batt.style, "font_weight", "bold" if c.batt_warning() else "normal")
            self.b_estop_top.enabled = b["EstopTop"]
            tab = self._tab_name = self.current_tab()
            if tab == "Drive":
                _set(self.l_state, "text", c.state_word(st))      # UI-ST-3: "waiting for the robot" before telemetry
                _set(self.l_state.style, "font_size", 20 if st == "-" else 24)
                _set(self.l_state.style, "color", c.state_colour(st))
                _set(self.l_lock, "text", "LOCKED" if c.locked else "UNLOCKED")
                _set(self.l_lock.style, "color", c.C_CAUTION if c.locked else c.C_NORMAL)
                _set(self.l_tilt, "text", c.tilt_text())
                for k, w in self.b.items():
                    w.enabled = b[k]
                self.b_estop.enabled = b["Estop"]
                txt, refused = c.reply_words(c.last_reply or "-")    # UI-SAF-12: a refusal in words, caution colour
                _set(self.l_reply, "text", "last reply: " + txt)
                _set(self.l_reply.style, "color", c.C_CAUTION if refused else c.C_TEXT)
                _set(self.t_log, "value", "\n".join(c.log_lines))
                self._draw_chart()
            elif tab == "Tests":
                self.b_run.enabled = not c.test_running
                self.b_stop_test.enabled = c.test_running
                self.s_test.enabled = not c.test_running
                for q in self.b_quick:
                    q.enabled = c.connected
                _set(self.l_test, "text", c.test_status)
                if c.test_running or n % 5 == 0:
                    _set(self.t_test, "value", "\n".join(c.test_output_lines()) or "\n".join(c.log_lines[:20]))
            elif tab == "Servo zeros":
                z = c.zero_rows()
                _set(self.z_status, "text", z["status"])
                for k, r in enumerate(z["rows"]):
                    _set(self.z_now[k], "text", r["now"])
                    _set(self.z_delta[k], "text", r["delta"])
                    for w in self.z_nudge[k]:
                        w.enabled = r["enabled"]
                    self.z_edit[k].enabled = r["enabled"]
                for w in self.z_btns:
                    w.enabled = z["buttons"]
                self.z_save.enabled = z["save"]
                if c.zero_out:
                    _set(self.z_out, "value", "\n".join(c.zero_out))
            elif tab == "Robot view":
                v = self.view
                if self._v_shown != v.mode:
                    self._v_shown = v.mode
                    for ch in list(self.v_strips.children):
                        self.v_strips.remove(ch)
                    for ch in {"plan": [self.v_strip_plan, self.v_strip_time], "sandbox": [self.v_strip_sand, self.v_strip_ik]}.get(v.mode, []):
                        self.v_strips.add(ch)
                if v.mode == "live" and c.connected:
                    v.update_live()
                if v.mode == "plan":
                    v.on_play_tick()
                    _set(self.v_plan, "text", v.plan_name())
                    self.v_play.text = "Pause" if v.playing else "Play"
                    if v.plan and v.playing:
                        _set(self.v_time, "value", v.plan_t)
                _set(self.v_ikmsg, "text", v.ik_msg)
                _set(self.v_text, "value", v.text)
                self._draw_view()
            elif tab == "Recorder":
                r = c.rec
                _set(self.r_status, "text", r.status_text)
                self.r_status.style.color = "#cc0000" if r.status_bad else "black"
                self.r_fetch.enabled = not r.busy
                self.r_save.enabled = recorder.rows(r.data) > 0
                _set(self.r_text, "value", "\n".join(r.text))
                self._draw_recorder()
            elif tab == "Trial log":
                L = c.trials
                _set(self.l_auto, "text", L.auto_text())
                if not self.l_tally.text.startswith("Pick"):
                    _set(self.l_tally, "text", triallog.tally(L.rows, self.l_test.value)[0])
                if len(L.rows) != self._trial_rows:
                    self._trial_rows = len(L.rows)
                    self.l_table.data = [tuple(r) for r in reversed(L.rows)]
                    _fit_columns(self.l_table)
            elif tab == "Walk sequence":
                w = c.seq
                _set(self.w_status, "text", w.status_text)
                self.w_status.style.color = "#cc0000" if w.status_bad else "black"
                self.w_run.enabled = not w.running
                self.w_abort.enabled = w.running
                self.w_edit.readonly = w.running
                self.w_runs.enabled = not w.running and w.repeat_mode
                _set(self.w_tally, "text", w.tally())
                _set(self.w_log, "value", "\n".join(w.log[-400:]))
                if not w.running and w.editor_text != self.w_edit.value:
                    self.w_edit.value = w.editor_text        # (a request file or Open changed it)
            elif tab == "Tuning":
                _set(self.tu_status, "text", c.tuning_status())
                rows = c.tuning_rows()
                if rows != self._tune_rows:
                    self._tune_rows = rows
                    self.tu_table.data = [{"name": r[0], "value": "%.7g" % r[1], "changed": r[2], "what_it_is": r[3]} for r in rows]
                    _fit_columns(self.tu_table)
                for k, w in self.tu_btns.items():
                    w.enabled = c.connected
                self.tu_btns["Send"].enabled = c.connected and bool(c.edited)
                self.tu_btns["Export"].enabled = bool(c.param_names)
                for k in range(4):
                    _set(self.tu_conn[k], "value", "C%d" % c.conn_pick[k])
                _set(self.tu_log, "value", "\n".join(c.tune_log))
            elif tab == "Motors":
                m = c.motor_rows()
                self._m_updating = True
                try:
                    for k, r in enumerate(m["rows"]):
                        _set(self.m_conn[k], "text", r["conn"])
                        _set(self.m_state[k], "text", r["state"])
                        _set(self.m_val[k], "text", "%+.0f deg" % r["value"])
                        self.m_slider[k].enabled = m["enabled"]
                        self.m_rev[k].enabled = r["rev_enabled"]
                        if r["rev_enabled"]:
                            self._rev_set[k] = r["rev"]
                            _set(self.m_rev[k], "value", r["rev"])
                finally:
                    self._m_updating = False
                _set(self.m_status, "text", m["status"])
            elif tab == "IMU calibration":
                w = self.imu
                for k, l in enumerate(self.i_steps):
                    l.style.color = "#2673d9" if k + 1 == w.step else ("#008c00" if k + 1 < w.step else "#505050")
                    l.style.font_weight = "bold" if k + 1 == w.step else "normal"
                _set(self.i_text, "value", w.text())
                bb = w.buttons()
                self.i_act.text = bb["label"]
                self.i_act.enabled = bb["act"]
                self.i_back.enabled = bb["back"]
                self.i_next.enabled = bb["next"]
                _set(self.i_note, "text", w.note_text)
                self.i_note.style.color = {"good": "#008000", "bad": "#cc0000"}.get(w.note_kind, "#323232")
                _set(self.i_log, "value", "\n".join(w.log))
                if w.stale():
                    _set(self.i_still, "text", "no telemetry")
                else:
                    _set(self.i_num, "text", "pitch %+6.1f  roll %+6.1f" % (w.hist[-1][1], w.hist[-1][2]))
                    _set(self.i_still, "text", "still" if w.is_still() else "moving - hold it still")
                self._draw_imu()
        if c.clipboard_request and not hasattr(self, "_clip_done"):
            pass


def main(mode: str = "ble"):
    icon = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "resources", "biped_app")
    return BipedApp("Biped controller", "edu.teamabc.bipedcontroller", mode=mode, icon=icon)   # the poster's cartoon biped

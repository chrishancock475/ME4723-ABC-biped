"""The Robot view's geometry (RobotView.m, without the drawing): forward kinematics as analysis/foot_contact_fk.py,
inverse kinematics, gait-plan files, the foot-tab margins and the text under the picture.

thigh 100 mm, shin 100 mm, sole R 200 mm centred 200 mm up the shin line, sole arc -46.6 .. +46.6 mm (+ = toe);
q hip and q hip + q knee are the thigh's and the shin's angles from the torso's down axis, + = far end forward;
pitch + = torso top forward; roll - = right side down. On one leg the torso sags toward the lifted side, so that side's
hip is lower by ROLL_LEVER x sin(roll). The lower foot stands; the other foot's height above the floor is its clearance.
"""
from __future__ import annotations

import json
import time
import math
import os

from . import paths

LTH, LSH, R = 100.0, 100.0, 200.0
SOLE = (-46.6, 46.6)
S0 = 1.68
ROLL_LEVER = 60.0
ON_MM = 3.0
HIP_Y = 58.0
TORSO = (-38.0, 38.0, -22.0, 88.0)
COL_L = (0.85, 0.33, 0.10)
COL_R = (0.00, 0.45, 0.74)
TABS = [("Shins on the robot (105-J / 111-A): tab -22.9 .. +18.7 mm", (-22.9, 18.7)),
        ("Shins 105-L / 111-B: tab 4 mm to the heel, -26.9 .. +14.7 mm", (-26.9, 14.7))]
DEFAULT_PLAN = "results_bal_Bd48"
SANDBOX_LIMITS = [(-20, 20), (-15, 15), (-30, 60), (-85, 15), (-30, 60), (-85, 15)]
SANDBOX_NAMES = ["pitch", "roll", "L hip", "L knee", "R hip", "R knee"]
SANDBOX_DEFAULT = [0, 0, 7.5, 0, -7.5, 0]
SPEEDS = [("real speed", 1.0), ("half speed", 0.5), ("1/4 speed", 0.25), ("1/10 speed", 0.1)]


def _linspace(a, b, n):
    return [a + (b - a) * i / (n - 1) for i in range(n)]


def solve(pitch: float, roll: float, q, stance: int = 0) -> dict:
    """Side-view points [mm] (x forward, y up, floor at y = 0) and foot states. stance 1 / 2: the left / right foot is
    the standing one whatever the geometry says (a gait plan names it); 0 = the lowest. k = 0 left, 1 right."""
    d2r = math.pi / 180
    th = pitch * d2r
    g = [(x + S0) / R for x in _linspace(SOLE[0], SOLE[1], 61)]
    rel = []
    depth = [0.0, 0.0]
    cont = [0.0, 0.0]
    for k in range(2):
        a = q[2 * k] * d2r - th
        b = (q[2 * k] + q[2 * k + 1]) * d2r - th
        kn = (LTH * math.sin(a), -LTH * math.cos(a))
        c = (kn[0] + (LSH - R) * math.sin(b), kn[1] - (LSH - R) * math.cos(b))
        so = [(c[0] + R * math.sin(b + gg), c[1] - R * math.cos(b + gg)) for gg in g]
        rel.append({"knee": kn, "ankle": (kn[0] + LSH * math.sin(b), kn[1] - LSH * math.cos(b)), "sole": so, "c": c, "b": b})
        i = min(range(61), key=lambda j: so[j][1])
        depth[k] = -so[i][1]
        cont[k] = g[i] * R - S0
        if 0 < i < 60:                                   # exact: the point under the centre
            cont[k] = -b * R - S0
            depth[k] = R - c[1]
    sag = [ROLL_LEVER / 2 * math.sin(roll * d2r), -ROLL_LEVER / 2 * math.sin(roll * d2r)]
    dadj = [depth[0] + sag[0], depth[1] + sag[1]]
    H = max(dadj)
    forced = stance in (1, 2)
    if forced:
        H = dadj[stance - 1]
    on = [(H - x) < ON_MM for x in dadj]
    if forced:
        on = [stance == 1, stance == 2]
    s = {"hipH": H, "clear": [H - x for x in dadj], "on": on, "contact": cont, "pitch": pitch, "roll": roll,
         "hip": [], "knee": [], "ankle": [], "sole": [], "centre": [], "shin": []}
    for k in range(2):
        hp = (0.0, H - sag[k])
        add = lambda p: (hp[0] + p[0], hp[1] + p[1])
        s["hip"].append(hp)
        s["knee"].append(add(rel[k]["knee"]))
        s["ankle"].append(add(rel[k]["ankle"]))
        s["sole"].append([add(p) for p in rel[k]["sole"]])
        s["centre"].append(add(rel[k]["c"]))
        s["shin"].append(rel[k]["b"])
    s["foot"] = []
    for k in range(2):
        a = q[2 * k] * d2r
        b = (q[2 * k] + q[2 * k + 1]) * d2r
        s["foot"].append((LTH * math.sin(a) + LSH * math.sin(b), -LTH * math.cos(a) - LSH * math.cos(b)))
    T = TORSO
    box = [(T[0], T[2]), (T[1], T[2]), (T[1], T[3]), (T[0], T[3]), (T[0], T[2])]
    rot = lambda p: (p[0] * math.cos(th) - p[1] * math.sin(th), p[0] * math.sin(th) + p[1] * math.cos(th) + H)
    s["torso"] = [rot(p) for p in box]
    s["nose"] = [rot((T[1], 60)), rot((T[1] + 16, 60))]
    return s


def ik(x: float, y: float):
    """Joint angles [deg] that put the end of the shin at (x forward, y up) from the hip [mm], knee as this robot's
    (shin swung back, qk <= 0). Returns (qh, qk, ok)."""
    c = (x * x + y * y - LTH ** 2 - LSH ** 2) / (2 * LTH * LSH)
    if abs(c) > 1:
        return float("nan"), float("nan"), False
    k = -math.acos(c)
    qh = (math.atan2(x, -y) - math.atan2(LSH * math.sin(k), LTH + LSH * math.cos(k))) * 180 / math.pi
    return qh, k * 180 / math.pi, True


def load_plan(file: str) -> dict:
    """A gait plan: viewer_data.json of analysis/make_balanced_gait.m (columns t, supp, qLh .. qRk, pitch_deg)."""
    with open(file, encoding="utf-8") as f:
        d = json.load(f)
    cols = list(d["cols"])
    D = d["data"]
    if D and not isinstance(D[0], list):         # one column per entry (MATLAB jsondecode tolerance)
        D = [list(r) for r in zip(*D)]
    col = lambda n: [row[cols.index(n)] for row in D]
    for n in ("t", "qLh", "qLk", "qRh", "qRk"):
        if n not in cols:
            raise ValueError("not a gait plan: columns t, qLh, qLk, qRh, qRk are needed")
    t = col("t")
    if len(t) <= 2:
        raise ValueError("not a gait plan: too few rows")
    P = {"t": t, "q": [list(r) for r in zip(col("qLh"), col("qLk"), col("qRh"), col("qRk"))],
         "supp": col("supp") if "supp" in cols else [0] * len(t),
         "pitch": col("pitch_deg") if "pitch_deg" in cols else [0.0] * len(t)}
    P["Tc"] = t[-1] + (t[-1] - t[-2])
    P["step"] = float("nan")
    if isinstance(d.get("params"), dict) and "step" in d["params"]:
        P["step"] = 1000 * d["params"]["step"]
    P["name"] = os.path.basename(os.path.dirname(os.path.abspath(file)))
    return P


def default_plan_file() -> str | None:
    r = paths.repo_root()
    if r:
        f = os.path.join(r, "analysis", DEFAULT_PLAN, "viewer_data.json")
        if os.path.isfile(f):
            return f
    f = os.path.join(os.path.dirname(os.path.abspath(__file__)), "resources", DEFAULT_PLAN, "viewer_data.json")
    return f if os.path.isfile(f) else None


def plan_pose(P: dict, t: float):
    """(pitch, q, stance, text) at time t of the plan (linear between rows, as drawPlan)."""
    n = len(P["t"])
    x = t / P["Tc"] * n
    i = min(n, int(math.floor(x)) + 1)
    j = i % n + 1
    f = x - (i - 1)
    q = [(1 - f) * a + f * b for a, b in zip(P["q"][i - 1], P["q"][j - 1])]
    pitch = (1 - f) * P["pitch"][i - 1] + f * P["pitch"][j - 1]
    ph = ["both feet carry the robot", "the plan stands on the LEFT foot", "the plan stands on the RIGHT foot"]
    supp = int(round(P["supp"][i - 1]))
    src = ("GAIT PLAN %s, t = %.2f s of %.2f s (%.0f %%): %s. Ideal geometry, no sideways sag. Nothing is sent to the robot."
           % (P["name"], t, P["Tc"], 100 * t / P["Tc"], ph[min(2, max(0, supp))]))
    return pitch, q, supp, src


def describe(s: dict, q, src: str, tab=(-22.9, 18.7)):
    """Margins to the foot tab and the text under the picture (RobotView.update). Adds rear / front / margin to s;
    returns (text, warn)."""
    s["rear"] = [c - tab[0] for c in s["contact"]]
    s["front"] = [tab[1] - c for c in s["contact"]]
    s["margin"] = [min(a, b) for a, b in zip(s["rear"], s["front"])]
    s["q"] = list(q)
    s["src"] = src
    nm = ["Left foot", "Right foot"]
    one = sum(s["on"]) == 1
    warn = False
    t = []
    for k in range(2):
        if s["on"][k]:
            if s["margin"][k] >= 0:
                m = "on its tab: %.1f mm to the rear end, %.1f mm to the front end" % (s["rear"][k], s["front"][k])
            elif s["rear"][k] < 0:
                m = "%.1f mm BEHIND its tab" % -s["rear"][k]
            else:
                m = "%.1f mm AHEAD of its tab" % -s["front"][k]
            t.append("%s: ON THE GROUND at %+.1f mm along the sole, %s" % (nm[k], s["contact"][k], m))
            if one and s["margin"][k] < 0:
                warn = True
        elif s["clear"][k] < 0:
            t.append("%s: pressing on the floor (%.0f mm under it in this ideal picture; the robot leans sideways instead)" % (nm[k], -s["clear"][k]))
        else:
            t.append("%s: %.0f mm above the ground" % (nm[k], s["clear"][k]))
    if warn:
        note = "ON ONE FOOT AND OFF ITS TAB: the robot tips over sideways from here."
    elif one:
        note = "On one foot: the contact must stay on the tab (black on the sole)."
    else:
        note = "On two feet the tabs do not matter yet: they do the moment one foot lifts."
    text = ("%s\n%s\n%s  pitch %+.1f, roll %+.1f deg, hips %.0f mm up. Joints [deg]: left hip %+.1f, knee %+.1f; right hip "
            "%+.1f, knee %+.1f\n%s" % (t[0], t[1], note, s["pitch"], s["roll"], s["hipH"], q[0], q[1], q[2], q[3], src))
    return text, warn


def tab_arc(s: dict, k: int, tab) -> list:
    """The tab's points on sole k (for the drawing)."""
    gt = [(x + S0) / R for x in _linspace(tab[0], tab[1], 21)]
    c = s["centre"][k]
    b = s["shin"][k]
    return [(c[0] + R * math.sin(b + g), c[1] - R * math.cos(b + g)) for g in gt]


def front_view(s: dict) -> dict:
    """Front view shapes: torso polygon, legs and feet (the robot's left on the picture's right)."""
    r = s["roll"] * math.pi / 180
    sgn = [1, -1]
    hy = [s["hipH"] + sg * (-ROLL_LEVER / 2 * math.sin(r)) for sg in sgn]
    w = 76
    tb = [(-w, -18), (w, -18), (w, 90), (-w, 90), (-w, -18)]
    torso = [(x * math.cos(r) + y * math.sin(r), -x * math.sin(r) + y * math.cos(r) + s["hipH"]) for x, y in tb]
    legs, feet = [], []
    for k in range(2):
        x0 = sgn[k] * HIP_Y
        fx = sgn[k] * 43.5
        legs.append([(x0, hy[k]), (fx, s["clear"][k] + 6)])
        xs = sorted([fx + sgn[k] * -37.5, fx + sgn[k] * 12.5])
        feet.append([(xs[0], s["clear"][k] + 3), (xs[1], s["clear"][k] + 3)])
    return {"torso": torso, "legs": legs, "feet": feet}


class ViewState:
    """The Robot view tab without its drawing (modes live / plan / sandbox, plan playback, sandbox, foot tab).
    app: the Controller (for the live pose). The UI draws self.last (solve output) and shows self.text."""

    def __init__(self, app=None):
        self.app = app
        self.mode = "live"
        self.tab = TABS[0][1]
        self.plan = None
        self.plan_t = 0.0
        self.playing = False
        self.speed = 0.5
        self.sandbox = list(SANDBOX_DEFAULT)
        self.ik_x, self.ik_y = 0.0, -180.0
        self.ik_msg, self.ik_bad = "", False
        self.last = None
        self.text = "no data yet: connect to the robot"
        self.warn = False
        self._t_play = None

    def is_live(self) -> bool:
        return self.mode == "live"

    def set_mode(self, m: str):
        assert m in ("live", "plan", "sandbox")
        self.pause()
        self.mode = m
        if m == "live":
            self.text = "waiting for the robot's readings (connect to the robot)"
        elif m == "plan":
            if self.plan is None:
                f = default_plan_file()
                if f:
                    try:
                        self.open_plan(f)
                    except Exception as e:
                        self.text = "could not read the gait plan: %s" % e
                else:
                    self.text = 'no gait plan loaded: press "Open plan..." and pick a viewer_data.json in analysis/results_bal_*'
            else:
                self.draw_plan()
        else:
            self.draw_sandbox()

    def set_tab(self, tab):
        self.tab = tuple(tab)
        if self.mode == "plan" and self.plan is not None:
            self.draw_plan()
        elif self.mode == "sandbox":
            self.draw_sandbox()
        elif self.last is not None:
            self.update(self.last["pitch"], self.last["roll"], self.last["q"], self.last["src"])

    def open_plan(self, file: str):
        self.pause()
        self.plan = load_plan(file)
        self.plan_t = 0.0
        self.draw_plan()

    def plan_name(self) -> str:
        if self.plan is None:
            return "no plan loaded"
        return "%s: one cycle (two steps) of %.2f s" % (self.plan["name"], self.plan["Tc"])

    def set_plan_time(self, t: float):
        if self.plan is None:
            return
        self.plan_t = t % self.plan["Tc"]
        self.draw_plan()

    def play(self):
        if self.plan is None or self.mode != "plan":
            return
        self.playing = True
        self._t_play = time.monotonic()

    def pause(self):
        self.playing = False

    def on_play_tick(self):
        """Call about every 60 ms while playing."""
        if not self.playing or self.plan is None:
            return
        now = time.monotonic()
        dt = now - self._t_play
        self._t_play = now
        self.plan_t = (self.plan_t + min(dt, 0.3) * self.speed) % self.plan["Tc"]
        self.draw_plan()

    def draw_plan(self):
        if self.plan is None:
            return
        pitch, q, supp, src = plan_pose(self.plan, self.plan_t)
        self.update(pitch, 0, q, src, supp)

    def set_sandbox(self, pitch, roll, q):
        vals = [pitch, roll] + list(q)
        self.sandbox = [min(hi, max(lo, v)) for v, (lo, hi) in zip(vals, SANDBOX_LIMITS)]
        if self.mode == "sandbox":
            self.draw_sandbox()

    def sandbox_ik(self, leg: int) -> bool:
        """leg 1 (left) or 2 (right): put the end of its shin at (ik_x, ik_y)."""
        qh, qk, ok = ik(self.ik_x, self.ik_y)
        if ok:
            lh, lk = SANDBOX_LIMITS[2 * leg], SANDBOX_LIMITS[2 * leg + 1]
            ok = lh[0] <= qh <= lh[1] and lk[0] <= qk <= lk[1]
        if not ok:
            self.ik_msg = "(%.0f, %.0f) mm is out of reach: the leg is 200 mm long and the knee folds one way only" % (self.ik_x, self.ik_y)
            self.ik_bad = True
            return False
        self.sandbox[2 * leg] = round(qh, 1)
        self.sandbox[2 * leg + 1] = round(qk, 1)
        self.draw_sandbox()
        return True

    def draw_sandbox(self):
        p = self.sandbox
        s = solve(p[0], p[1], p[2:6])
        self.ik_bad = False
        self.ik_msg = "Forward kinematics: left (%+.1f, %+.1f), right (%+.1f, %+.1f) mm" % (*s["foot"][0], *s["foot"][1])
        self.update(p[0], p[1], p[2:6], "SANDBOX: angles set by hand. Nothing is sent to the robot.")

    def update(self, pitch, roll, q, src="", stance=0):
        if any(math.isnan(x) for x in [pitch, roll] + list(q)):
            self.text = "no data yet: connect to the robot"
            return None
        s = solve(pitch, roll, q, stance)
        self.text, self.warn = describe(s, q, src, self.tab)
        self.last = s
        return s

    def update_live(self):
        """From the app (at most about 10 times a second, while the tab is shown in Live mode and connected)."""
        a = self.app
        if a is None or self.mode != "live" or not a.connected:
            return
        q, src = a.view_pose()
        self.update(a.pitch, a.roll, q, src)

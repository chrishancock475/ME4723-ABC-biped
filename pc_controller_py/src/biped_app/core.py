"""Put the app together without a UI (what biped_controller.m and ControllerApp's constructor do)."""
from __future__ import annotations

from .controller import Controller
from .recorder import RecorderSession
from .triallog import TrialLog
from .walkseq import WalkSeqRunner


def make_link(mode: str = "ble"):
    if mode == "sim":
        from .simlink import SimLink
        return SimLink()
    from .blelink import BleLink
    return BleLink()


def build(link, log_dir: str | None = None, seq_dir: str | None = None, start_clock: bool = True, beep=None) -> Controller:
    app = Controller(link, log_dir, start_clock=False)
    app.rec = RecorderSession(app)
    app.trials = TrialLog(app)
    kw = {"beep": beep} if beep else {}
    app.seq = WalkSeqRunner(app, seq_dir, **kw)
    if getattr(link, "name", "").endswith("(simulated)"):
        app.robot_name = link.name
    if start_clock:
        import threading
        app._clock = threading.Thread(target=app._clock_loop, name="biped-controller", daemon=True)
        app._clock.start()
    return app

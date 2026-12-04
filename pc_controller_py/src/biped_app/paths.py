"""Where the app's files are. In the repository the Python app shares the MATLAB app's folders, so the files stay
compatible and either app reads what the other wrote: pc_controller/logs (session logs, trial_log.csv, recorder files,
walk-sequence run folders, the request / status files), pc_controller/sequences, pc_controller/zeros_for_firmware.txt,
pc_controller/tests (the robot test scripts) and firmware/biped_walker/config.h.

Outside the repository (the Android app) the folder is the app's own data folder; set BIPED_PC_DIR to override.
"""
from __future__ import annotations

import os
import sys

IS_ANDROID = sys.platform == "android" or "ANDROID_ARGUMENT" in os.environ or "ANDROID_DATA" in os.environ


def _find_repo_pc_dir() -> str | None:
    d = os.path.dirname(os.path.abspath(__file__))
    for _ in range(6):
        cand = os.path.join(d, "pc_controller")
        if os.path.isdir(os.path.join(cand, "+biped")):
            return cand
        d = os.path.dirname(d)
    return None


_data_dir: str | None = None


def set_data_dir(d: str) -> None:
    """The UI sets this on Android (toga App.paths.data) before anything is written."""
    global _data_dir
    _data_dir = d


def pc_dir() -> str:
    env = os.environ.get("BIPED_PC_DIR")
    if env:
        return env
    if not IS_ANDROID:
        r = _find_repo_pc_dir()
        if r:
            return r
    if _data_dir:
        return _data_dir
    return os.path.join(os.path.expanduser("~"), "biped_controller")


def repo_root() -> str | None:
    r = _find_repo_pc_dir()
    return os.path.dirname(r) if r and not IS_ANDROID else None


def log_dir() -> str:
    return os.path.join(pc_dir(), "logs")


def seq_dir() -> str:
    return os.path.join(pc_dir(), "sequences")


def tests_dir() -> str:
    return os.path.join(pc_dir(), "tests")


def bundled_sequences_dir() -> str:
    """Sequences shipped inside the app (copied from pc_controller/sequences at build time) for the phone."""
    return os.path.join(os.path.dirname(os.path.abspath(__file__)), "resources", "sequences")


def config_h() -> str | None:
    r = repo_root()
    return os.path.join(r, "firmware", "biped_walker", "config.h") if r else None

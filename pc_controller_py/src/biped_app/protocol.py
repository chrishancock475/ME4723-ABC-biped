"""The robot's Bluetooth protocol (pc_controller/SPEC.md section 6, BleLink.m, ControllerApp.onLine).

Text lines over the Nordic UART Service. Robot -> PC lines arrive as 20-byte notifications and are re-assembled here.
"""
from __future__ import annotations

import math
import re
from dataclasses import dataclass

SERVICE = "6E400001-B5A3-F393-E0A9-E50E24DCCA9E"
RX = "6E400002-B5A3-F393-E0A9-E50E24DCCA9E"     # PC -> robot (write without response)
TX = "6E400003-B5A3-F393-E0A9-E50E24DCCA9E"     # robot -> PC (notify)
DATA = "6E400004-B5A3-F393-E0A9-E50E24DCCA9E"   # PC -> robot binary, write with response (firmware update)
ROBOT_NAME = "ABC-Biped"

WRITE_SPACING_S = 0.04      # the PC spaces its writes at least 40 ms apart (SPEC 6, link rules)
JUNK_LIMIT = 500            # bytes without a line end: thrown away

# compact telemetry state letters (SPEC 6)
STATE_LETTERS = {"L": "LOCKED", "S": "STANDING", "A": "STARTING", "W": "WALKING", "P": "STOPPING",
                 "H": "HOMING", "F": "FALLEN", "X": "LIMP", "C": "CAL", "O": "HOLD"}
LETTER_OF_STATE = {"STARTING": "A", "STOPPING": "P", "LIMP": "X", "HOLD": "O"}   # the rest: first letter


class LineAssembler:
    """Bytes from the TX notifications -> complete lines (stripped, empty lines dropped), as BleLink.onData."""

    def __init__(self):
        self.buf = ""

    def feed(self, data: bytes | bytearray | str) -> list[str]:
        if isinstance(data, (bytes, bytearray)):
            data = bytes(data).decode("latin-1")
        self.buf += data
        out = []
        while "\n" in self.buf:
            line, self.buf = self.buf.split("\n", 1)
            line = line.strip()
            if line:
                out.append(line)
        if len(self.buf) > JUNK_LIMIT:
            self.buf = ""
        return out


@dataclass
class Telemetry:
    state: str
    locked: bool
    pitch: float
    roll: float
    batt: float      # NaN when the robot reports none


def parse_telemetry(line: str) -> Telemetry | None:
    """T,<ms>,<state>,<locked>,<pitch>,<roll>,<V> (long) or T<letter><locked>,<pitch x10>,<roll x10>,<V x100> (compact)."""
    if not line.startswith("T"):
        return None
    try:
        if line.startswith("T,"):
            f = line.split(",")
            if len(f) >= 7:
                return Telemetry(f[2], f[3] == "1", float(f[4]), float(f[5]), float(f[6]))
            return None
        if len(line) >= 3:
            f = line[3:].split(",")
            if len(f) >= 4:
                c = line[1]
                b = float(f[3])
                return Telemetry(STATE_LETTERS.get(c, c), line[2] == "1", float(f[1]) / 10, float(f[2]) / 10,
                                 float("nan") if b < 0 else b / 100)
    except ValueError:
        return None
    return None


def compact_telemetry(state: str, locked: bool, pitch: float, roll: float, batt: float) -> str:
    """The one-packet telemetry line as the firmware sends it."""
    c = LETTER_OF_STATE.get(state, state[:1])
    return "T%s%d,%d,%d,%d" % (c, 1 if locked else 0, mround(10 * pitch), mround(10 * roll), mround(100 * batt))


_Q_RE = re.compile(r"^Q\d+(,-?\d+){4}")


def parse_joints(line: str) -> list[float] | None:
    """Q<ms>,<qLh x10>,<qLk x10>,<qRh x10>,<qRk x10>,<gait> -> [lh lk rh rk] deg (commanded joint angles, tq stream)."""
    if not _Q_RE.match(line):
        return None
    f = line[1:].split(",")
    return [int(x) / 10 for x in f[1:5]]


def command_word(cmd: str) -> str:
    """Replies name the command word only ("ok pset")."""
    s = cmd.strip().split()
    return s[0].lower() if s else ""


def mround(x: float) -> int:
    """MATLAB round: halves away from zero (Python's round() goes to even)."""
    return int(math.copysign(math.floor(abs(x) + 0.5), x))


def num(s) -> float:
    """MATLAB str2double: NaN for anything that is not a number."""
    try:
        return float(s)
    except (TypeError, ValueError):
        return float("nan")

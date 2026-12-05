"""Checks of the pieces under the app that the MATLAB tests reach only through the app: the line re-assembly from
20-byte packets, the telemetry and joint lines, the real BleLink's write spacing and data writes (with a stand-in for
the bleak client, so no radio is used), CRC-32 and LZSS, the config.h export, the paths shared with the MATLAB app.
Results -> tests/results_units.txt."""
from __future__ import annotations

import asyncio
import math
import os
import random
import time

from _util import Checks, assert_group

from biped_app import ota, paths, protocol
from biped_app.blelink import BleLink
from biped_app.params import config_lines

chk = Checks("units")


def test_protocol():
    n0 = len(chk.lines)
    a = protocol.LineAssembler()
    text = "ok w\nTL1,74,-4,395\npv kp_h -0.100845\nev locked no keep-alive\n"
    got = []
    for i in range(0, len(text), 20):                     # 20-byte notifications
        got += a.feed(text[i:i + 20].encode())
    chk(got == ["ok w", "TL1,74,-4,395", "pv kp_h -0.100845", "ev locked no keep-alive"], "P3 lines re-assembled from 20-byte packets: %s" % got)
    a.feed(b"x" * 600)
    chk(a.buf == "" and a.feed(b"ok k\n") == ["ok k"], "P3b junk without a line end (>500 bytes) is dropped")
    t = protocol.parse_telemetry("TL1,74,-4,395")
    chk(t.state == "LOCKED" and t.locked and t.pitch == 7.4 and t.roll == -0.4 and t.batt == 3.95, "P6 compact telemetry decoded")
    t = protocol.parse_telemetry("TO0,0,0,-1")
    chk(t.state == "HOLD" and not t.locked and math.isnan(t.batt), "P6b state letter O = HOLD, battery -1 = none")
    t = protocol.parse_telemetry("T,12345,WALKING,0,3.5,-1.25,3.81")
    chk(t.state == "WALKING" and not t.locked and t.pitch == 3.5 and t.batt == 3.81, "P7 long telemetry decoded")
    chk(protocol.compact_telemetry("STOPPING", False, -2.35, 0.05, 3.9) == "TP0,-24,1,390", "P6c compact line encoded as the firmware (half away from zero)")
    chk(protocol.parse_joints("Q1234,75,0,-75,-12,S") == [7.5, 0, -7.5, -1.2] and protocol.parse_joints("QX") is None, "P8 joint lines decoded")
    assert_group(chk, n0)


class _FakeChar:
    pass


class _FakeServices:
    def __init__(self, has):
        self.has = has

    def get_characteristic(self, uuid):
        return _FakeChar() if self.has and uuid == protocol.DATA else None


class _FakeClient:
    def __init__(self, has_data=True):
        self.writes = []
        self.is_connected = True
        self.services = _FakeServices(has_data)

    async def write_gatt_char(self, uuid, data, response=False):
        self.writes.append((time.perf_counter(), uuid, bytes(data), response))

    async def disconnect(self):
        self.is_connected = False


def test_blelink_without_radio():
    n0 = len(chk.lines)
    link = BleLink()
    c = _FakeClient()
    link._client = c
    for cmd in ["u", "w", "s", "k"]:
        link.send(cmd)
    gaps = [c.writes[i + 1][0] - c.writes[i][0] for i in range(3)]
    chk(min(gaps) >= 0.039, "P4 writes are spaced at least 40 ms apart (gaps %s ms)" % [round(1000 * g) for g in gaps])
    chk(c.writes[0][1] == protocol.RX and c.writes[0][2] == b"u\n" and c.writes[0][3] is False, "P4b a command is one line + newline, written without response to RX")
    link.write_data(b"\x00\x00\x00\x00abc")
    chk(c.writes[-1][1] == protocol.DATA and c.writes[-1][3] is True, "P5 firmware data goes to the DATA characteristic, with response")
    got = []
    link.line_fcn = got.append
    link._on_data(None, bytearray(b"ok u\nTS0,1"))
    link._on_data(None, bytearray(b"0,2,390\n"))
    chk(got == ["ok u", "TS0,10,2,390"], "P3c the BLE notification handler re-assembles lines")
    got.clear()
    link._on_data(None, bytearray(b"TL1,1,2,390" + bytes([10])))
    link._on_data(None, bytearray(b"TL1,1,2,390" + bytes([10])))          # the same packet again at once: Android's double delivery
    time.sleep(0.08)
    link._on_data(None, bytearray(b"TL1,1,2,390" + bytes([10])))          # 80 ms later: a real repeat (the robot spaces packets >= 70 ms)
    chk(got == ["TL1,1,2,390", "TL1,1,2,390"] and link.dropped_dups == 1,
        "P3d a packet delivered twice at once is taken once; the same packet 80 ms later is kept (%s)" % got)
    link2 = BleLink()
    link2._client = _FakeClient(has_data=False)
    try:
        link2.write_data(b"\x00" * 8)
        msg = ""
    except RuntimeError as e:
        msg = str(e)
    chk("no Bluetooth update channel" in msg, "P5b a firmware without the update channel gives the MATLAB app's message")
    link.disconnect()
    chk(not link.is_connected(), "P14 disconnect: not connected afterwards")
    try:
        link.send("k")
        raised = False
    except ConnectionError:
        raised = True
    chk(raised, "P14b sending while disconnected raises (the app then reports the link lost)")
    link.close(); link2.close()
    assert_group(chk, n0)


def test_ota_pieces():
    n0 = len(chk.lines)
    chk(ota.crc32(b"123456789") == 0xCBF43926, "F10 CRC-32 check value (IEEE 802.3)")
    rnd = random.Random(1)
    data = bytes(rnd.choice(b"ABCDEFGH  \x00\x01") for _ in range(20000)) + bytes(range(256)) * 20
    p = ota.lzss_pack(data)
    chk(ota.lzss_unpack(p, len(data)) == data and len(p) < len(data), "F11 LZSS round trip (%d -> %d bytes)" % (len(data), len(p)))
    p1 = ota.lzss_pack(b"abcabcabcabcabcabcabcabcabc")
    chk(p1 == bytes([0x18, 0x61, 0x62, 0x63, 0x02, 0xF0, 0x02, 0x30]),
        "F12 LZSS output byte for byte as lzssPack.m's format (flag, literals, 2-byte match): %s" % p1.hex())
    try:
        ota.lzss_unpack(bytes([1, 5, 0]))
        bad = False
    except ValueError:
        bad = True
    chk(bad, "F13 a broken stream is refused by the reference decoder")
    assert_group(chk, n0)


def test_config_and_paths():
    n0 = len(chk.lines)
    P = {"kp_h": -0.125, "kp_k": 0.000486, "fall_p": 50, "zero0": 1361, "zero1": 2000, "zero2": 1639, "zero3": 1000,
         "con_lh": 3, "con_lk": 2, "con_rh": 1, "con_rk": 4, "k_scale": 0.75, "ka_ms": 3000}
    L = config_lines(P)
    chk("const float PID_KP[2] = {-0.125f, 0.000486f};" in L and "const float FALL_PITCH_DEG = 50f;" in L and
        "const uint8_t JOINT_CONNECTOR[4] = {3, 2, 1, 4};" in L and
        "// k_scale = 0.75  (LQR: multiply LQR_K in gait_tables.h, or set Balance::kScale in Gait.h)" in L and
        "const uint32_t KEEPALIVE_TIMEOUT_MS = 3000;" in L, "T14 config.h export lines (%d lines)" % len(L))
    chk(os.path.basename(paths.pc_dir()) == "pc_controller" and os.path.isfile(os.path.join(paths.seq_dir(), "two_step.txt")),
        "PATH1 in the repository the Python app uses pc_controller/ (logs, sequences, zeros file) like the MATLAB app")
    chk(paths.config_h() and os.path.isfile(paths.config_h()), "PATH2 firmware/biped_walker/config.h is found")
    assert_group(chk, n0)


def test_bundled_resources_match():
    n0 = len(chk.lines)
    sys_path = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "tools")
    import sys
    sys.path.insert(0, sys_path)
    import sync_resources
    diff = [os.path.basename(a) for a, b in sync_resources.pairs() if not os.path.isfile(b) or open(a, "rb").read() != open(b, "rb").read()]
    keep = {os.path.basename(b) for a, b in sync_resources.pairs()}
    diff += ["extra " + f for f in os.listdir(os.path.join(sync_resources.RES, "sequences")) if f not in keep]
    chk(not diff, "PATH3 the phone app's copies of the sequences and the default gait plan match the repository (run tools/sync_resources.py): %s" % (diff or "all match"))
    assert_group(chk, n0)


def test_one_connect_at_a_time():
    """P13b: a slow connect (a Bluetooth scan) and the auto-reconnect never run at the same time (phone, 2026-12-04)."""
    import tempfile
    import threading
    from biped_app.controller import Controller
    n0 = len(chk.lines)

    class SlowLink:
        line_fcn = None
        rssi = -60
        calls = 0

        def connect(self, name=None):
            SlowLink.calls += 1
            time.sleep(4.0)                      # longer than the 3 s auto-reconnect

        def is_connected(self):
            return True

        def send(self, line):
            pass

        def disconnect(self):
            pass

    c = Controller(SlowLink(), tempfile.mkdtemp(prefix="biped_conn_"))
    threading.Thread(target=c.connect, daemon=True).start()
    time.sleep(0.2)
    c.connect()                                  # a second Connect while the first is scanning: does nothing
    time.sleep(5.0)
    chk(SlowLink.calls == 1 and c.connected, "P13b one connect attempt at a time (link.connect called %d time(s))" % SlowLink.calls)
    c.close()
    assert_group(chk, n0)


def test_slow_unlock_reply():
    """P11b: the real robot answers u after about 2.1 s (it measures the gyro first, 2026-12-04): no false "no reply";
    a command still unanswered after its own time-out is still reported."""
    import tempfile
    import threading
    from biped_app.controller import Controller
    n0 = len(chk.lines)

    class SlowUnlockRobot:
        line_fcn = None
        rssi = -60

        def connect(self, name=None):
            pass

        def is_connected(self):
            return True

        def disconnect(self):
            pass

        def send(self, line):
            if line == "u":
                threading.Timer(2.1, lambda: self.line_fcn("ok u")).start()
            elif line == "k":
                self.line_fcn("ok k")
            # "w": never answered

    c = Controller(SlowUnlockRobot(), tempfile.mkdtemp(prefix="biped_u_"))
    c.connect()
    c.send("u")
    time.sleep(3.0)
    chk(c.last_reply == "ok u" and not any("no reply to 'u'" in s for s in c.log_lines),
        "P11b Unlock answered after 2.1 s: no false 'no reply' (last reply %r)" % c.last_reply)
    c.send("w")
    time.sleep(1.2)
    chk(c.last_reply == "no reply to 'w'", "P11c a command left unanswered is still reported after 0.5 s (%r)" % c.last_reply)
    c.close()
    assert_group(chk, n0)

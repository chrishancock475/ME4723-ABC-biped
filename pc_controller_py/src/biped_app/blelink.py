"""Text-line link to the biped over Bluetooth LE, Nordic UART Service (BleLink.m), with bleak.

bleak is asyncio; this class runs its own event loop on a thread and offers the same blocking interface as the
simulated robot (connect / disconnect / is_connected / send / write_data, line_fcn for every complete line).
On Android (Toga + Briefcase, bleak's Chaquopy backend) the same code is used; bleak asks for the Bluetooth
permissions through the running Toga app. NOT yet tried on a phone (PARITY.md row P2).
"""
from __future__ import annotations

import asyncio
import threading
import time

from . import protocol as P

SCAN_S = 6.0
OP_TIMEOUT_S = 25.0
DUP_S = 0.03            # a packet identical to the last one within this is a double delivery (robot: >= 70 ms apart)


class BleLink:
    def __init__(self, loop: asyncio.AbstractEventLoop | None = None):
        self.line_fcn = None
        self.name = P.ROBOT_NAME
        self.rssi = float("nan")
        self.address = ""               # remembered after the first scan: reconnects skip the scan
        self._client = None
        self._asm = P.LineAssembler()
        self._last_write = 0.0
        self._has_data = None
        self._last_pkt = b""
        self._last_pkt_t = -1.0
        self.dropped_dups = 0
        if loop is None:
            self._loop = asyncio.new_event_loop()
            self._thread = threading.Thread(target=self._loop.run_forever, name="biped-ble", daemon=True)
            self._thread.start()
        else:
            self._loop = loop
            self._thread = None

    def _run(self, coro, timeout=OP_TIMEOUT_S):
        fut = asyncio.run_coroutine_threadsafe(coro, self._loop)
        return fut.result(timeout)

    # ------------------------------------------------------------ interface
    def connect(self, name=None):
        if name:
            self.name = str(name)
        self.disconnect()
        self._run(self._connect(), OP_TIMEOUT_S + SCAN_S + 10)

    async def _connect(self):
        from bleak import BleakClient, BleakScanner
        client = None
        if self.address:                                   # known robot: connect without scanning (2 tries)
            for _ in range(2):
                try:
                    client = BleakClient(self.address, disconnected_callback=self._on_gone)
                    await client.connect(timeout=10)
                    break
                except Exception:
                    client = None
                    await asyncio.sleep(1.0)
        if client is None:
            found = await BleakScanner.discover(timeout=SCAN_S, return_adv=True)
            hit = None
            for dev, adv in found.values():
                if (adv.local_name or dev.name) == self.name:
                    hit = (dev, adv)
                    break
            if hit is None:
                raise ConnectionError('Robot "%s" not found. Is it powered, and is the Bluetooth on?' % self.name)
            self.rssi = float(hit[1].rssi)
            self.address = hit[0].address
            client = BleakClient(hit[0], disconnected_callback=self._on_gone)
            await client.connect(timeout=15)
        self._asm = P.LineAssembler()
        await client.start_notify(P.TX, self._on_data)
        self._client = client
        self._has_data = None

    def _on_gone(self, _client):
        pass                     # the app's link check (is_connected) notices; nothing to do on this thread

    def _on_data(self, _char, data: bytearray):
        # Android (seen on a Galaxy, Android 17, 2026-12-04): bleak handles both of Android's notification callbacks
        # (API <= 32 and >= 33) with one method and this phone calls both, so every packet came twice. The robot
        # sends at most one packet per 70 ms (SPEC.md 6), so the same bytes again within DUP_S are the double.
        now = time.perf_counter()
        b = bytes(data)
        if b == self._last_pkt and now - self._last_pkt_t < DUP_S:
            self.dropped_dups += 1
            return
        self._last_pkt, self._last_pkt_t = b, now
        for line in self._asm.feed(b):
            if self.line_fcn is not None:
                self.line_fcn(line)

    def disconnect(self):
        c, self._client = self._client, None
        if c is not None:
            try:
                self._run(c.disconnect(), 10)
            except Exception:
                pass
            time.sleep(0.5)      # let the OS release it

    def is_connected(self) -> bool:
        c = self._client
        try:
            return c is not None and bool(c.is_connected)
        except Exception:
            return False

    def send(self, line: str):
        c = self._client
        if c is None:
            raise ConnectionError("not connected")
        w = time.perf_counter() - self._last_write            # writes >= 40 ms apart
        if w < P.WRITE_SPACING_S:
            time.sleep(P.WRITE_SPACING_S - w)
        self._run(c.write_gatt_char(P.RX, (str(line) + "\n").encode("latin-1"), response=False), 5)
        self._last_write = time.perf_counter()

    def write_data(self, data: bytes):
        """One binary write to the data characteristic, with response: returns once the robot has taken it."""
        c = self._client
        if c is None:
            raise ConnectionError("not connected")
        if self._has_data is None:
            self._has_data = c.services.get_characteristic(P.DATA) is not None
        if not self._has_data:
            raise RuntimeError("The robot's firmware has no Bluetooth update channel. Upload a firmware with Ota.h once "
                               "over USB. (If it has one, turn the PC's Bluetooth off and on: Windows may remember the old services.)")
        self._run(c.write_gatt_char(P.DATA, bytes(data), response=True), 10)
        self._last_write = time.perf_counter()

    def close(self):
        self.disconnect()
        if self._thread is not None:
            self._loop.call_soon_threadsafe(self._loop.stop)

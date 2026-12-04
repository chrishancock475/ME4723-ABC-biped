"""Firmware update pieces: CRC-32 and the LZSS compressor the robot's Ota.h decodes (lzssPack.m, lzssUnpack.m,
crc32.m), and compiling a sketch with arduino-cli (buildFirmware.m, desktop only)."""
from __future__ import annotations

import os
import subprocess
import tempfile
import zlib

CHUNK = 128   # data bytes per Bluetooth write (+ a 4-byte offset)


def crc32(b: bytes) -> int:
    """CRC-32 (IEEE 802.3, as zlib), the same as the firmware's otaf::crcByte."""
    return zlib.crc32(bytes(b)) & 0xFFFFFFFF


def lzss_pack(data: bytes) -> bytes:
    """A flag byte, then 8 items (fewer at the very end). Flag bit k (LSB first) = 1: a match of 2 bytes b0 b1,
    offset = (b0 + 256*(b1 & 15)) + 1 (1..4096 back), length = (b1 >> 4) + 3 (3..18); bit = 0: one literal byte.
    Greedy matching with hash chains on the next 2 bytes (the same choices as lzssPack.m, so the same output)."""
    d = bytes(data)
    n = len(d)
    WIN, MINM, MAXM, CHAIN = 4096, 3, 18, 48
    head = [0] * 65536          # 1-based positions, 0 = none (as the MATLAB code)
    prev = [0] * (n + 2)
    out = bytearray()
    i = 1
    flag_pos = -1
    bit = 8
    while i <= n:
        if bit == 8:
            flag_pos = len(out)
            out.append(0)
            bit = 0
        best_len = best_off = 0
        max_len = min(MAXM, n - i + 1)
        if max_len >= MINM:
            j = head[d[i - 1] * 256 + d[i]]
            cnt = 0
            while j > 0 and i - j <= WIN and cnt < CHAIN:
                L = 0
                while L < max_len and d[j - 1 + L] == d[i - 1 + L]:
                    L += 1
                if L > best_len:
                    best_len, best_off = L, i - j
                    if L == max_len:
                        break
                j = prev[j]
                cnt += 1
        if best_len >= MINM:
            out[flag_pos] |= 1 << bit
            off = best_off - 1
            out.append(off % 256)
            out.append(off // 256 + 16 * (best_len - 3))
            step = best_len
        else:
            out.append(d[i - 1])
            step = 1
        for p in range(i, i + step):
            if p < n:
                h = d[p - 1] * 256 + d[p]
                prev[p] = head[h]
                head[h] = p
        i += step
        bit += 1
    return bytes(out)


def lzss_unpack(s: bytes, max_out: int | None = None) -> bytes:
    """Reference decoder (the firmware's otaf::decode). Raises ValueError on a broken stream."""
    s = bytes(s)
    n = len(s)
    if max_out is None:
        max_out = 16 * n + 64
    out = bytearray()
    i = 0
    while i < n:
        f = s[i]
        i += 1
        for b in range(8):
            if i >= n:
                break
            if f & (1 << b):
                if i + 1 >= n:
                    raise ValueError("broken stream")
                off = s[i] + 256 * (s[i + 1] & 15) + 1
                ln = (s[i + 1] >> 4) + 3
                i += 2
                if off > len(out):
                    raise ValueError("offset before the start")
                for _ in range(ln):
                    out.append(out[-off])
            else:
                out.append(s[i])
                i += 1
            if len(out) > max_out:
                raise ValueError("too long")
    return bytes(out)


def build_firmware(sketch_dir: str) -> str:
    """Compile a walker sketch folder with arduino-cli; returns the .bin (desktop only: needs arduino-cli)."""
    sketch_dir = sketch_dir.rstrip("\\/")
    name = os.path.basename(sketch_dir)
    out = os.path.join(tempfile.gettempdir(), "biped_build_" + name)
    r = subprocess.run(["arduino-cli", "compile", "--fqbn", "arduino:samd:nano_33_iot", "--output-dir", out, sketch_dir],
                       capture_output=True, text=True)
    if r.returncode != 0:
        raise RuntimeError("compiling %s failed:\n%s%s" % (name, r.stdout, r.stderr))
    b = os.path.join(out, name + ".ino.bin")
    if not os.path.isfile(b):
        raise RuntimeError("no %s after compiling" % b)
    return b

"""Drive the app on a USB-connected phone for checks (adb from Briefcase's Android SDK).

Every tap first checks that the biped app is the window in front, and finds its target by the text on screen
(uiautomator), never by fixed coordinates, so a tap can never land in another app.
    py -3 tools/phone.py shot <file.png>
    py -3 tools/phone.py tap "<text on the button>"      (refuses if the app is not in front or the text is not found)
    py -3 tools/phone.py texts                          (the texts on screen)
    py -3 tools/phone.py tapxy <x> <y>                  (from a fresh screenshot; refuses if the app is not in front)
uiautomator cannot read this app's screen while it redraws (every 0.2 s), so tapxy is what works in practice.
"""
from __future__ import annotations

import os
import re
import subprocess
import sys
import time

ADB = os.path.join(os.environ.get("LOCALAPPDATA", ""), "BeeWare", "briefcase", "Cache", "tools", "android_sdk", "platform-tools", "adb.exe")
APP = "edu.teamabc.biped_app"


def adb(*a, binary=False):
    r = subprocess.run([ADB] + list(a), capture_output=True)
    return r.stdout if binary else r.stdout.decode("utf-8", "replace")


def in_front() -> bool:
    out = adb("shell", "dumpsys", "window")
    m = re.search(r"mCurrentFocus=Window\{[^}]*\}", out)
    a = re.search(r"mFocusedApp=ActivityRecord\{\S+ \S+ (\S+)", out)
    if m and APP in m.group(0):
        return True
    # the app's own drop-down list is a PopupWindow while the app stays the focused activity
    return bool(m) and "PopupWindow" in m.group(0) and bool(a) and a.group(1).startswith(APP + "/")


def nodes():
    adb("shell", "uiautomator", "dump", "/sdcard/biped_ui.xml")
    xml = adb("shell", "cat", "/sdcard/biped_ui.xml")
    out = []
    for m in re.finditer(r'<node [^>]*?text="([^"]*)"[^>]*?package="([^"]*)"[^>]*?bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"', xml):
        t, pkg, x0, y0, x1, y1 = m.groups()
        out.append((t, pkg, (int(x0) + int(x1)) // 2, (int(y0) + int(y1)) // 2))
    return out


def tap(text: str) -> bool:
    if not in_front():
        print("REFUSED: the biped app is not in front")
        return False
    hits = [n for n in nodes() if n[1] == APP and n[0].strip().lower() == text.strip().lower()]
    if not hits:
        print("REFUSED: no '%s' on the app's screen" % text)
        return False
    if not in_front():
        print("REFUSED: the biped app left the front")
        return False
    _, _, x, y = hits[0]
    adb("shell", "input", "tap", str(x), str(y))
    print("tapped '%s' at %d,%d" % (text, x, y))
    time.sleep(0.8)
    return True


if __name__ == "__main__":
    cmd = sys.argv[1]
    if cmd == "shot":
        open(sys.argv[2], "wb").write(adb("exec-out", "screencap", "-p", binary=True))
        print("front:", in_front())
    elif cmd == "tap":
        sys.exit(0 if tap(sys.argv[2]) else 1)
    elif cmd == "tapxy":                 # from a fresh screenshot; still refuses unless the app is in front
        if not in_front():
            print("REFUSED: the biped app is not in front")
            sys.exit(1)
        adb("shell", "input", "tap", sys.argv[2], sys.argv[3])
        print("tapped", sys.argv[2], sys.argv[3])
        time.sleep(0.8)
    elif cmd == "texts":
        print("front:", in_front())
        for n in nodes():
            if n[0]:
                print(n)

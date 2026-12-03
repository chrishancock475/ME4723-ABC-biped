"""first_walk.py [--cycles 3] [--max-tilt 30] [--cycle-s 11.6] [--k-scale 1]  - a short, watched first walk over Bluetooth.

unlock (u: glide to the start pose, balance fades in), wait 3 s watching the tilt, walk (w) for N gait cycles
(--cycle-s each: 11.6 s for table set 3 = gait S13, two 5.8 s steps; 3.2 s for the older sets), stop (s: the robot
finishes the step it is in), rest pose (h), lock (l). E-STOP (x) at once if |pitch| or |roll| passes --max-tilt, the
robot reports a fall, the battery is below 3.4 V, or on Ctrl-C. Keep-alive every second. Prints the tilt as it goes
and logs everything to logs_cam/first_walk_<time>_serial.log (Q lines = commanded joint angles).
2026-11-26: three short beeps before the unlock; the camera records (<base>.mp4, --no-video skips it); afterwards the
robot's flight recorder is downloaded (the last 2.56 s at 100 Hz: the end of the walk or the fall) to <base>_bb.csv
(--no-bb skips it).
"""
import argparse
import asyncio
import os
import re
import subprocess
import sys
import time
import winsound
from pathlib import Path

import bb_fetch
import smv_ble

HERE = Path(__file__).resolve().parent


async def restart_if_same_boot():
    """The firmware carries state from one trial into the next (the chassis-rotation gate, a stale flight recording), so each trial
    needs a freshly started robot. If the robot has not been restarted since the last trial that unlocked (same switch-on
    time as logs_cam/last_trial_boot.txt), restart it here with the firmware's own command (reboot, 2026-12-02) instead of
    asking the operator to switch it off and on. The robot must be standing still: its gyro is calibrated as it starts."""
    here = os.path.dirname(os.path.abspath(__file__)); boot_file = os.path.join(here, "logs_cam", "last_trial_boot.txt")
    try: last_boot = float(open(boot_file).read().split()[0])
    except Exception: return      # noqa: BLE001  (no trial yet)
    R = smv_ble.Robot(os.path.join(here, "logs_cam", "restart_%s_serial.log" % time.strftime("%Y%m%d_%H%M%S")))
    await R.connect()
    try:
        await R.ask("i", r"^(ok i|err i)"); await asyncio.sleep(0.5)
        up = [int(m.group(1)) for _, e in R.events for m in [re.match(r"ev up (\d+)", e)] if m]
        if not up or abs((time.time() - up[-1]) - last_boot) >= 10: return
        print(f"  the robot has not been restarted since the last trial (on for {up[-1]} s): restarting it now. Keep it standing still.", flush=True)
        if R.state in ("LIMP", "FALLEN"):
            print("  r ->", await R.ask("r", r"^(ok r|err r)")); await asyncio.sleep(2.0)
        await R.ask("l", r"^(ok l|err l)"); await asyncio.sleep(0.3)
        print("  reboot ->", await R.ask("reboot", r"^(ok reboot|err reboot)", timeout=3.0), flush=True)
    finally:
        await R.close()
    await asyncio.sleep(9.0)       # start-up: servos, IMU, 2 s of gyro calibration, Bluetooth advertising again


async def run(a):
    base = HERE / "logs_cam" / f"first_walk_{time.strftime('%Y%m%d_%H%M%S')}"
    cam = None
    if not a.no_video:
        cam = subprocess.Popen([sys.executable, str(HERE / "track_joints.py"), "record", "--out", str(base), "--camera", "1",
                                "--seconds", str(int(45 + a.cycle_s * (a.cycles + 0.5)))], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    R = smv_ble.Robot(str(base) + "_serial.log")
    await R.connect()
    ka = asyncio.create_task(R.keepalive())
    stopped = False

    async def estop(why):
        nonlocal stopped
        if not stopped:
            stopped = True
            await R.send("x")
            R.note("E-STOP: " + why)
            print("  *** E-STOP: " + why, flush=True)

    async def watch(seconds, label):
        t0 = time.time()
        peak = 0.0
        while time.time() - t0 < seconds and not stopped:
            peak = max(peak, abs(R.pitch), abs(R.roll))
            if abs(R.pitch) > a.max_tilt or abs(R.roll) > a.max_tilt:
                await estop(f"tilt pitch {R.pitch:+.1f} roll {R.roll:+.1f}")
            elif any("fall" in e for _, e in R.events):
                await estop("robot reported a fall")
            elif R.batt and R.batt[-1] < 3.4:
                await estop(f"battery {R.batt[-1]} V")
            await asyncio.sleep(0.1)
        print(f"  {label}: state {R.state}, pitch {R.pitch:+.1f}, roll {R.roll:+.1f}, peak tilt {peak:.1f} deg", flush=True)

    restore = []
    try:
        await R.ask("i", r"^(ok i|err i)")
        if a.tq:                                   # joint stream on (Q lines, commanded angles at the telemetry rate), into the serial log
            await R.ask("tq", r"^(ok tq|err tq)")
        await asyncio.sleep(0.5)
        if R.state in ("LIMP", "FALLEN"):
            print("  r ->", await R.ask("r", r"^(ok r|err r)"))
            await asyncio.sleep(2.0)
        print(f"  pset k_scale {a.k_scale:g} ->", await R.ask(f"pset k_scale {a.k_scale:g}", r"^(ok pset|err pset)"))
        if a.p_trim is not None:
            print(f"  pset p_trim {a.p_trim:g} ->", await R.ask(f"pset p_trim {a.p_trim:g}", r"^(ok pset|err pset)"))
        for kv in a.pset:                           # extra live parameters for this run only (put back at the end)
            name, val = kv.split("=")
            old = await R.ask(f"pget {name}", rf"^pv {name} ")
            restore.append((name, old.split()[-1] if old else None))
            print(f"  pset {name} {val} (was {restore[-1][1]}) ->", await R.ask(f"pset {name} {val}", r"^(ok pset|err pset)"))
        if a.back_walk is not None or a.back_auto:  # the weight-forward shift comes in after w only: none while standing
            print("  pset hip_back 0 (for the unlock and the standing) ->", await R.ask("pset hip_back 0", r"^(ok pset|err pset)"))
        print(f"  start: battery {R.batt[-1] if R.batt else '?'} V, state {R.state}, pitch {R.pitch:+.1f}", flush=True)
        up = [int(m.group(1)) for _, e in R.events for m in [re.match(r"ev up (\d+)", e)] if m]
        # one power cycle per run, checked by WHEN the robot was switched on (2026-12-02; before: "on for more than 100 s", which
        # also refused a freshly restarted robot that took two minutes to set down): the switch-on time of the last trial that
        # unlocked is kept in logs_cam/last_trial_boot.txt, and a robot switched on at that same time has not been restarted.
        boot_file = os.path.join(os.path.dirname(os.path.abspath(__file__)), "logs_cam", "last_trial_boot.txt")
        boot = time.time() - up[-1] if up else None
        try: last_boot = float(open(boot_file).read().split()[0])
        except Exception: last_boot = None      # noqa: BLE001
        same_boot = boot is not None and last_boot is not None and abs(boot - last_boot) < 10
        if same_boot and not a.no_cycle_check:
            # 2026-12-01 22:45: after a run that fell in the finish move the firmware keeps the chassis-rotation gate (phiGate) where it was;
            # the next unlock then stands with both thighs about 4.6 deg back and falls forward within a second. The recorder is also
            # stale after a start from the right-foot-forward hold. Until the firmware resets both: one power cycle per run.
            print(f"  the robot has not been switched off since the last trial (on for {up[-1]} s): SWITCH IT OFF AND ON, then run again (nothing started). --no-cycle-check skips this.", flush=True)
            stopped = True
        # wait until the robot stands upright and still for 3 s (it may still be lying down or in the operator's hands
        # after the last fall; 2026-11-29: a trial started 10 s after a fall fell again at the unlock)
        # gyro bias FIRST, as soon as the reading is steady, whatever it reads (2026-12-02 19:15: a start-up bias of 1.4 deg/s
        # made a robot resting at 2 deg read 9 deg at acc_tau 5, so the upright check below could never pass)
        g_first = None
        if not stopped and not a.no_gyro_cal:
            tg = time.time(); hg = []
            while time.time() - tg < 40:
                await asyncio.sleep(0.1)
                hg.append((time.time(), R.pitch, R.roll)); hg = [h for h in hg if h[0] > time.time() - 2.0]
                if len(hg) > 14 and max(h[1] for h in hg) - min(h[1] for h in hg) < 0.6 and max(h[2] for h in hg) - min(h[2] for h in hg) < 0.6:
                    before = (R.pitch, R.roll)
                    r = await R.ask("g", r"^(ok|err) g", timeout=6.0); await asyncio.sleep(1.5); g_first = r
                    print(f"  gyro bias (g) -> {r}: pitch {before[0]:+.1f} -> {R.pitch:+.1f}, roll {before[1]:+.1f} -> {R.roll:+.1f}", flush=True)
                    break
        t0 = time.time(); hist = []; ok_since = None
        while not stopped and time.time() - t0 < 180:
            await asyncio.sleep(0.1)
            hist.append((time.time(), R.pitch, R.roll)); hist = [h for h in hist if h[0] > time.time() - 3.0]
            ps = [h[1] for h in hist]; rs = [h[2] for h in hist]
            still = len(hist) > 20 and max(ps) - min(ps) < 0.6 and max(rs) - min(rs) < 0.6 and abs(R.pitch) < a.upright_deg and abs(R.roll) < a.upright_deg + 1.5     # 2.5: unlocked from a rest pose leaning +3.6 deg it fell forward at once (2026-11-30 22:32)
            ok_since = (ok_since or time.time()) if still else None
            if ok_since and time.time() - ok_since > 3.0:
                break
        else:
            print("  the robot did not stand upright and still within 180 s: nothing started", flush=True)
            return
        print(f"  upright and still after {time.time() - t0:.0f} s: pitch {R.pitch:+.1f}, roll {R.roll:+.1f}", flush=True)
        # gyro bias again, now that the robot stands still (2026-12-02): the start-up calibration runs in the 2 s after
        # power-on, when the robot is often still being set down, and a bias b deg/s left over reads as a tilt of
        # b x acc_tau (0.5 deg/s was 2.5 deg of roll at acc_tau 5). g also restarts the tilt from the accelerometer.
        if not a.no_gyro_cal and not (g_first or "").startswith("ok g"):      # only if the first one (above) did not succeed
            r = await R.ask("g", r"^(ok|err) g", timeout=6.0)
            await asyncio.sleep(1.5)
            print(f"  g -> {r}: pitch {R.pitch:+.1f}, roll {R.roll:+.1f}", flush=True)
            if not r or not r.startswith("ok") or abs(R.pitch) >= a.upright_deg or abs(R.roll) >= a.upright_deg + 1.5:
                print("  after the gyro calibration the robot does not read upright (or it moved): nothing started", flush=True)
                return
        for _ in range(3):                       # operator: hands ready
            winsound.Beep(1200, 150)
            await asyncio.sleep(0.6)
        if boot is not None:
            open(boot_file, "w").write(f"{boot:.0f} switch-on time (unix s) of the robot at the last trial that unlocked\n")
        r = await R.ask("u", r"^(ok u|err u)")
        print("  u ->", r, flush=True)
        if r != "ok u":
            return
        await watch(3.0, "standing, balance on")
        if not stopped and a.k_walk is not None:        # unlock at --k-scale, walk at --k-walk
            for k in range(1, 6):                       # in five parts over 2 s (unlocking with the balance off, then bringing it
                v = a.k_scale + (a.k_walk - a.k_scale) * k / 5   # in gently: the fade-in at the unlock tipped it forward 5 times)
                await R.ask(f"pset k_scale {v:g}", r"^(ok pset|err pset)")
                await watch(0.4, f"balance gain {v:g}")
            await watch(1.0, "standing at the walking gain")
        if not stopped and a.trim_walk is not None:     # lean the weight forward before the step (user, 2026-11-29)
            for k in range(1, 5):                       # in four parts over 2 s, so the balance does not get a jolt
                await R.ask(f"pset p_trim {a.trim_walk * k / 4:g}", r"^(ok pset|err pset)")
                await watch(0.5, f"leaning, p_trim {a.trim_walk * k / 4:g}")
            await watch(1.5, f"leaned forward for the step (p_trim {a.trim_walk:g})")
        if not stopped and a.auto_trim > 0:           # firmware s_trim: the knee zeros follow the standing pitch (2026-11-30)
            await watch(a.auto_trim, "standing: auto-trim of the knee zeros")
            r = await R.ask("pget k_trim", r"^pv k_trim ")
            print(f"  auto-trim after {a.auto_trim:g} s of standing: {r}; pitch now {R.pitch:+.1f} deg", flush=True)
        if not stopped and a.contact_target is not None:
            # Set the lean from a measurement instead of a fixed number (2026-12-02). Where the front (left) foot touches while
            # standing: s = -200 mm x (hip q + knee q - pitch) = -3.49 x (STAND_QSUM + k_trim - pitch) mm, with the table's standing
            # pose (hip +1.26, knee +4.82 deg, gait Lt3) and the knee trim the firmware found. Six hands-off lifts of 2026-12-02:
            # s -24, -23.5, -19.3 fell backward; -14.9 held 6.5 s; -12.2, -12.1 fell forward. So lean until s is at the target.
            # CORRECTED 2026-12-02 late: the standing pose's hip + knee is 6.74 deg for Lt3 (1.28 + 5.46, read from the table),
            # not the 6.08 first used here, so every contact printed before this was 2.3 mm too far forward: the runs that
            # held at "-15" stood at -17.3. --stand-qsum is the table's value (Bd48: 6.16).
            STAND_QSUM = a.stand_qsum; lean = a.trim_walk or 0.0; ok = 0
            # ONE loop, not two (2026-12-03): the firmware's knee auto-trim is stopped here (its value stays), so that it no
            # longer answers every lean step; on 2026-12-02 23:33 the two chased each other and the contact never settled.
            print("  knee auto-trim frozen for the lean:", await R.ask("pset s_trim 0", r"^(ok pset|err pset)"), flush=True)
            for it in range(14):
                r = await R.ask("pget k_trim", r"^pv k_trim ")
                kt = float(r.split()[-1]) if r else 0.0
                s_now = -3.49 * (STAND_QSUM + kt - R.pitch)
                print(f"  contact while standing {s_now:+.1f} mm (target {a.contact_target:+.1f}): k_trim {kt:+.2f}, pitch {R.pitch:+.1f}, lean {lean:.2f}", flush=True)
                ok = ok + 1 if abs(s_now - a.contact_target) < a.contact_tol else 0     # (1.0 until 2026-12-02 23:30: set 18 held from -16.6 and fell back from -18.1)
                if ok >= 2 or stopped: break
                # 2026-12-03 00:25: with the auto-trim frozen the lean (p_trim) moved nothing (pitch stayed +0.5 for p_trim +0.5 to
                # -1.0): the knee trim is what moves the robot; the lean only gave its integrator something to follow. So the
                # knee trim is set HERE, directly: one loop. s = -3.49 x (qsum + k_trim - pitch): s too far forward -> k_trim up.
                kt = min(4.0, max(-4.0, kt + 0.6 * (s_now - a.contact_target) / 3.49))
                await R.ask(f"pset k_trim {kt:.3f}", r"^(ok pset|err pset)")
                await watch(1.5, f"knee trim {kt:+.2f}")
            a.trim_walk = lean; a.trim_keep = True      # (the release at the lift, --lean-after, starts from this lean)
            if ok < 2 and not stopped:                  # 2026-12-02 23:33: it stepped from a contact still drifting and fell in the foot-down
                print(f"  the contact did not settle within {a.contact_tol:g} mm of the target: NOT stepping (rest pose, lock). Set it down again.", flush=True)
                await R.send("pset p_trim 0"); await R.send("h"); await asyncio.sleep(2.5); await R.send("l"); await asyncio.sleep(0.5)
                stopped = True
        if a.stand_only and a.stand_max is None:
            a.stand_max = 0.0
        if not stopped and a.stand_max is not None:   # only step off from a level stand: the outcome follows the standing pitch
            ps = []
            for _ in range(10):
                await asyncio.sleep(0.1); ps.append(R.pitch)
            p0 = sum(ps) / len(ps)
            if a.stand_only or abs(p0) > a.stand_max:      # --stand-only: never walk (stand_max 0 alone walked when the pitch read exactly 0.0, 2026-12-01 19:32)
                print(f"  standing pitch {p0:+.1f} deg is outside +-{a.stand_max:g}: NOT walking this time (rest pose, lock). Set it down again.", flush=True)
                await R.send("h"); await asyncio.sleep(2.5); await R.send("l"); await asyncio.sleep(0.5)
                stopped = True
            else:
                print(f"  standing pitch {p0:+.1f} deg: inside +-{a.stand_max:g}, walking", flush=True)
        if not stopped and a.back_auto:
            # the shift follows the standing pitch: the robot stands anywhere within a few degrees, and that is as much as
            # the whole usable range of the shift (2026-11-29: 1.5 deg held from -0.5 deg and fell forward from +2.8)
            ps = []
            for _ in range(10):
                await asyncio.sleep(0.1); ps.append(R.pitch)
            p0 = sum(ps) / len(ps)
            a.back_walk = min(2.5, max(0.0, 1.25 - 0.5 * p0)); a.back_down = a.back_walk + 1.0
            print(f"  standing pitch {p0:+.1f} -> shift {a.back_walk:.2f} deg for the lift, {a.back_down:.2f} while the leg stretches out", flush=True)
        if not stopped and a.knee_walk is not None:   # stand (and trim) at the full knee gain, walk at this one (2026-11-30)
            r = await R.ask(f"pset k_knee {a.knee_walk:g}", r"^(ok pset|err pset)")
            print(f"  pset k_knee {a.knee_walk:g} for the walk -> {r}", flush=True); await watch(1.0, "standing at the walking knee gain")
        if not stopped and a.notch_walk is not None:   # gyro-rate notch moved onto the one-leg shake only from here: the unlock and the
            r = await R.ask(f"pset notch_f {a.notch_walk:g}", r"^(ok pset|err pset)")   # standing keep the firmware's notch (28 Hz). 2026-12-01 22:24:
            print(f"  pset notch_f {a.notch_walk:g} for the step -> {r}", flush=True)      # with 5.45 Hz from the start it fell forward at the unlock
            await watch(0.5, "standing with the notch for the step")
        if not stopped:
            r = await R.ask("w", r"^(ok w|err w)")
            print("  w ->", r, flush=True); t_w = time.time()
            if a.lean_after is not None and a.trim_walk is not None:
                # the forward lean is for reaching the lift only (2026-12-02): on the robot the lift happens 45 to 55 mm behind
                # the planned point on the sole without it, and with it kept (1.5 deg) the robot ran on over the toe within a
                # second. So: take the lean back to lean_after the moment the leg is up. The lift shows in the ROLL, which
                # jumps about 5 deg toward the standing leg (the hips give sideways).
                roll0 = R.roll

                async def release():
                    while time.time() - t_w < 2.5 and abs(R.roll - roll0) < a.lift_roll:
                        await asyncio.sleep(0.02)
                    tl = time.time() - t_w
                    for k in (2, 1, 0):
                        await R.send(f"pset p_trim {a.lean_after + (a.trim_walk - a.lean_after) * k / 3:g}")
                        await asyncio.sleep(0.08)
                    print(f"  lift seen {tl:.2f} s after w (roll {R.roll:+.1f}, pitch {R.pitch:+.1f}): lean {a.trim_walk:g} -> {a.lean_after:g}", flush=True)
                asyncio.create_task(release())
            if a.back_walk is not None and not stopped:   # thighs back in 5 parts over about 1.5 s: the rock before the lift
                for k in range(1, 6):
                    await R.send(f"pset hip_back {a.back_walk * k / 5:g}")
                    await watch(a.back_ramp / 5, f"shift {a.back_walk * k / 5:g} deg")
                if a.back_down is not None and not stopped:   # more shift while the swing leg stretches out to come down
                    sent_s = False
                    async def stop_if_due():                    # stop request at +2.2 s: the robot finishes this one step
                        nonlocal sent_s
                        if not sent_s and time.time() - t_w >= 2.2:
                            await R.send("s"); sent_s = True
                    while time.time() - t_w < a.down_at and not stopped:
                        await watch(0.05, "before the second stage"); await stop_if_due()
                    for k in range(1, 5):
                        v = a.back_walk + (a.back_down - a.back_walk) * k / 4
                        await R.send(f"pset hip_back {v:g}")
                        if a.trim_follow:                     # the balance's level reference moves with the second stage, or the
                            await R.send(f"pset p_trim {a.trim_follow * (v - a.back_walk):g}")   # balance undoes the lean (8 deg did nothing)
                        await watch(0.15, f"shift {v:g} deg"); await stop_if_due()
                    while not sent_s and not stopped:
                        await watch(0.05, "to the stop request"); await stop_if_due()
            if a.walk_s:                            # one step: stop is sent in the first single support, the robot finishes that step
                await watch(a.walk_s, f"walked {a.walk_s:g} s, then stop")
            else:
                await watch(1.0 + a.cycle_s * a.cycles, f"walked {a.cycles} cycles")
        if not stopped and a.pause_s > 0:
            # step, PAUSE with the balance on where the stop landed (firmware stop_ph, inside the loading), then go on to the
            # standing pose with the landed foot AHEAD and lock there: no rest pose, which would put the legs back (2026-11-30)
            await R.send("s")
            t_s = time.time()                 # the pause counts from when the gait has really halted (22:47: f was sent 1.5 s
            while not stopped and time.time() - t_s < 8 and getattr(R, "code", "") != "S":   # after s, the clock was still walking: refused)
                await watch(0.1, "coming to the stop inside the loading")
            if a.knee_land is not None and not stopped:       # both feet are down from here: full knee corrections for the pause and the finish move
                await R.send(f"pset k_knee {a.knee_land:g}")   # (firmware halves them by gait PHASE, lift to end of loading, and the stop is inside the loading)
            if a.lean_hold is not None and not stopped:   # lean brought in once the gait has halted (on one leg with stop_ph in the carry):
                for k in (1, 2, 3, 4):                    # 2026-12-01 22:43 / 22:48 the hands-off hold sat 3 deg back and drifted to -9 .. -14
                    await R.send(f"pset p_trim {a.lean_hold * k / 4:g}")
                    await watch(0.25, f"on one leg, lean coming in, p_trim {a.lean_hold * k / 4:g}")
            if a.trim_walk is not None and not a.trim_keep:   # the forward lean was for the lift only: take it out in the pause, before the
                for k in (3, 2, 1, 0):                       # finish move (21:22 on 2026-12-01: kept, the robot went forward at the end of it)
                    await R.send(f"pset p_trim {a.trim_walk * k / 4:g}")
                    await watch(a.pause_s / 4, f"at the landing, lean back out, p_trim {a.trim_walk * k / 4:g}")
            else:
                await watch(a.pause_s, "stopped at the landing, balancing")
            if not stopped and a.hold_lock:   # measurement: lock while it is still holding where the gait stopped, so that the flight
                await R.send("l")               # recorder (the last 2.55 s at 100 Hz) holds the hold itself. No finish move: HOLD THE ROBOT.
                await asyncio.sleep(0.5); stopped = True
            if not stopped:
                if a.move_level:      # 19:58: with the rotation taken out here the robot fell backward in the move; default: leave it in
                    await R.ask("pset phi_scale 0", r"^(ok pset|err pset)")
                # firmware command f (2026-11-30): one slow move to the next standing pose, its own ramp (fin_s), the rotation
                # going slowly to phi_fin. (w + s was used at 19:58 and 22:03: the stop came too late and it walked on a step.)
                # Landing (2026-12-02): three runs set the foot down leaning 4.6 to 6 deg BACK and then rocked forward through
                # upright at 20 to 30 deg/s (a free rocker's swing from that lean on these soles) and went over. So: come down
                # upright. A forward lean (--lean-fin) is brought in for the foot-down move and taken out again when the foot is
                # on the floor (the roll back within 2 deg of its standing value); --k-land sets the balance gain from here on.
                if a.k_land is not None:
                    await R.send(f"pset k_scale {a.k_land:g}")
                if a.lean_fin is not None:
                    roll_st = locals().get("roll0", 0.0); t_f = time.time()
                    for k in (1, 2, 3):
                        await R.send(f"pset p_trim {a.lean_fin * k / 3:g}"); await asyncio.sleep(0.1)

                    async def land():
                        while time.time() - t_f < 4.0 and (abs(R.roll - roll_st) > 2.0 or time.time() - t_f < 0.6):
                            await asyncio.sleep(0.02)
                        td = time.time() - t_f; p_td = R.pitch
                        for k in (2, 1, 0):
                            await R.send(f"pset p_trim {a.lean_fin * k / 3:g}"); await asyncio.sleep(0.1)
                        print(f"  touch-down seen {td:.2f} s after f (pitch {p_td:+.1f}): lean {a.lean_fin:g} -> 0", flush=True)
                    asyncio.create_task(land())
                r = await R.ask("f", r"^(ok f|err f)")
                print("  on to the standing pose with the landed foot ahead: f ->", r, flush=True)
                await watch(a.fin_wait, "finishing the step: moving to the standing pose, landed foot ahead")
            if not stopped:
                await watch(a.end_s, "standing, landed foot ahead")
                await R.send("l")
        elif not stopped:
            await R.send("s")
            await watch(a.cycle_s / 2 + 1.5, "stopping")      # it finishes the step it is in, then stands
            await R.send("h")
            await asyncio.sleep(2.0)
            await R.send("l")
            await asyncio.sleep(0.5)
            print(f"  end: state {R.state}, pitch {R.pitch:+.1f}", flush=True)
    except (KeyboardInterrupt, asyncio.CancelledError):
        await estop("Ctrl-C")
    finally:
        if not a.no_bb:      # flight recorder: the last 2.56 s (the next unlock clears it)
            try:
                await asyncio.sleep(0.8)
                if not stopped and R.state not in ("LIMP", "FALLEN"):
                    await R.send("l")
                    await asyncio.sleep(0.4)
                info = await bb_fetch.fetch(R)
                bb_fetch.save(info, str(base) + "_bb")
                for ln in info["summary"]:
                    print("  recorder: " + ln, flush=True)
                winsound.Beep(600, 400)        # one long low beep: the recording is on the PC, the robot may be switched off now
                                               # (2026-11-30: two recordings were lost because the robot restarted in mid download)
            except Exception as e:      # noqa: BLE001
                print("  no flight recording:", e, flush=True)
        try:
            await R.ask("pset k_scale 1", r"^(ok pset|err pset)")
            await R.ask("pset p_trim 0", r"^(ok pset|err pset)")
            if a.notch_walk is not None:
                await R.ask("pset notch_f 28", r"^(ok pset|err pset)")   # config.h RATE_NOTCH_HZ
            if a.back_walk is not None or a.back_auto:
                await R.ask("pset hip_back 0", r"^(ok pset|err pset)")
            for name, old in restore:
                if old is not None:
                    await R.ask(f"pset {name} {old}", r"^(ok pset|err pset)")
        except Exception:      # noqa: BLE001
            pass
        ka.cancel()
        evs = [e for _, e in R.events]
        if evs:
            print("  robot events:", evs, flush=True)
        await R.close()
        if cam:
            Path(str(base) + ".stop_rec").write_text("stop")
            try:
                cam.wait(15)
            except subprocess.TimeoutExpired:
                cam.kill()
            print("  video: " + str(base) + ".mp4", flush=True)
        print("  log base: " + str(base), flush=True)


if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("--cycles", type=int, default=3)
    ap.add_argument("--max-tilt", type=float, default=30.0)
    ap.add_argument("--upright-deg", type=float, default=4.0, help="start only when the rest pitch is within +- this [deg] and the roll within this + 1.5 (4.0 since 2026-12-02 on the user's instruction; it was 2.5: from "
                    "+3.6 deg it fell forward at the unlock, 2026-11-30 22:32)")
    ap.add_argument("--stand-only", action="store_true", help="unlock, stand (and trim), go to the rest pose and lock: no walk command, whatever the pitch")
    ap.add_argument("--trim-keep", action="store_true", help="with --trim-walk and --pause-s: keep the forward lean through the finish move (default: taken out during the pause)")
    ap.add_argument("--knee-land", type=float, default=None, help="with --pause-s: firmware k_knee set when the gait has halted at the landing (1 = full knee corrections for the pause and the finish move)")
    ap.add_argument("--hold-lock", action="store_true", help="with --pause-s: lock at the end of the pause, where the gait stopped (no finish move), so the recorder holds the last 2.55 s of the hold. The robot must be held by hand")
    ap.add_argument("--notch-walk", type=float, default=None, help="firmware notch_f [Hz] set just before w (5.45 = on the one-leg shake); put back to 28 at the end")
    ap.add_argument("--no-gyro-cal", action="store_true", help="skip the gyro bias calibration (g) done once the robot stands still, before the unlock")
    ap.add_argument("--no-cycle-check", action="store_true", help="run although the robot was not power-cycled just before (see the note in the code)")
    ap.add_argument("--lean-after", type=float, default=None, help="with --trim-walk (and --trim-keep): the lean [deg] to go to the moment the leg "
                    "lifts (seen in the roll): the --trim-walk lean gets the robot to the lift point, this is what the hold keeps")
    ap.add_argument("--contact-tol", type=float, default=0.5, help="--contact-target: how close the standing contact must read, twice in a row [mm]")
    ap.add_argument("--stand-qsum", type=float, default=6.74, help="--contact-target: hip q + knee q [deg] of the front leg in the table's standing "
                    "pose (Lt3, set 17: 6.74; Bd48, set 18: 6.16). With the corrected 6.74 the target that held on 2026-12-02 is -17.3 mm "
                    "(it was run as -15 with 6.08); -21.6 and behind fell backward, -14.5 fell forward")
    ap.add_argument("--contact-target", type=float, default=None, help="lean the standing robot until its front foot touches at this position "
                    "on the sole [mm, + = toe], worked out from the pitch and the knee trim (-15 held on 2026-12-02; -19 and behind fell "
                    "backward, -12 fell forward). Use with --auto-trim and --lean-after")
    ap.add_argument("--lean-fin", type=float, default=None, help="with --pause-s: forward lean [deg, p_trim] for the foot-down move, taken out at the touch-down "
                    "(the robot came down 4.6 to 6 deg back and rocked over forward, 2026-12-02)")
    ap.add_argument("--k-land", type=float, default=None, help="with --pause-s: balance gain k_scale from the foot-down move on")
    ap.add_argument("--tq", action="store_true", help="switch the robot's joint stream on (Q lines in the serial log: commanded joint angles about 10 times a second)")
    ap.add_argument("--lift-roll", type=float, default=3.0, help="--lean-after: the leg counts as lifted when the roll has moved this far [deg] from its standing value")
    ap.add_argument("--lean-hold", type=float, default=None, help="with --pause-s: forward lean [deg, firmware p_trim] brought in over 1 s once the gait has halted (the hold), kept to the end")
    ap.add_argument("--no-bb", action="store_true", help="skip the flight recorder download")
    ap.add_argument("--no-video", action="store_true", help="do not record the camera")
    ap.add_argument("--k-walk", type=float, default=None, help="balance gain set after the 3 s of standing, for the walk only (unlocking "
                    "at 1.3 fell forward 2 times in 4 on 2026-11-29; at 1.0 it stood 3 times in 3)")
    ap.add_argument("--trim-walk", type=float, default=None, help="pitch trim [deg] brought in over 2 s after the standing, before "
                    "the step: + leans the robot forward (about 3.5 deg of lean per degree of trim on these soles); set back to 0 afterwards")
    ap.add_argument("--back-walk", type=float, default=None, help="weight-forward shift [deg of both thighs back, firmware hip_back] "
                    "brought in over 1.5 s AFTER the walk command; 0 while standing (with it on from the unlock the robot tipped "
                    "forward on two feet, 2026-11-29) and set to 0 again afterwards")
    ap.add_argument("--pause-s", type=float, default=0.0, help="after the stop: balance this long where it landed (use with "
                    "--pset stop_ph=<a phase inside the loading>), then go on to the standing pose with the landed foot ahead and lock there")
    ap.add_argument("--stand-ph", type=float, default=0.318546, help="the table's standing phase STAND_PHASE0 [gait s] (0.318546 for "
                    "K20F51, 0.356659 for K20): stop_ph is put back to it for the move to the standing pose")
    ap.add_argument("--move-level", action="store_true", help="with --pause-s: set phi_scale 0 before the move to the standing pose")
    ap.add_argument("--fin-wait", type=float, default=4.5, help="with --pause-s: seconds allowed for the finish move (firmware fin_s, 3 by default, + 1.5)")
    ap.add_argument("--end-s", type=float, default=4.0, help="with --pause-s: seconds standing at the end before the lock")
    ap.add_argument("--knee-walk", type=float, default=None, help="firmware k_knee set just before w (the robot stands and trims at "
                    "k_knee 1). At 0.5 from the unlock the robot stood leaning 6 deg forward and the trim never started (2026-11-30). "
                    "It stays set afterwards: the next run's unlock should put k_knee back with --pset k_knee=1")
    ap.add_argument("--auto-trim", type=float, default=0.0, help="stand this many extra seconds before w so the firmware's standing "
                    "auto-trim (s_trim, table set 7 build) can settle, then print the knee trim it found (k_trim). 4 is enough in the sim")
    ap.add_argument("--stand-max", type=float, default=None, help="walk only if the standing pitch just before w is within +- this [deg]; "
                    "otherwise go back to the rest pose and lock without walking")
    ap.add_argument("--back-auto", action="store_true", help="set --back-walk from the standing pitch just before w "
                    "(1.25 - 0.5 x pitch, 0..2.5 deg) and --back-down 1 deg above it")
    ap.add_argument("--trim-follow", type=float, default=0.0, help="with --back-down: p_trim = this x (shift above --back-walk), "
                    "so the balance holds the leaned attitude instead of correcting it away (1 = degree for degree)")
    ap.add_argument("--back-ramp", type=float, default=1.5, help="seconds over which --back-walk comes in after w (0.9 for the fast gait F60)")
    ap.add_argument("--back-down", type=float, default=None, help="with --back-walk: the shift is raised to this from --down-at s "
                    "after w, over 0.8 s (the swing leg stretching out to come down); stop is sent at +2.2 s, so it is one step")
    ap.add_argument("--down-at", type=float, default=2.9)
    ap.add_argument("--walk-s", type=float, default=0.0, help="send stop this many seconds after w (0 = walk --cycles). 3 = one step: "
                    "the stop arrives while the first foot is in the air and the robot finishes that step")
    ap.add_argument("--pset", action="append", default=[], help="extra parameter for this run, name=value (repeatable); put back afterwards")
    ap.add_argument("--p-trim", type=float, default=None, help="pitch trim for the balance [deg] (firmware p_trim): the pitch the "
                    "robot reads standing in the start pose with the balance off; not sent when left out")
    ap.add_argument("--k-scale", type=float, default=1.0, help="balance gain for this walk. Gait S13 (table set 3) needs 1: in the "
                    "simulation it falls at 0.5. (0.5 was the default for the short-leg tables of 2026-11-25, which were too strong.)")
    ap.add_argument("--cycle-s", type=float, default=11.6,
                    help="seconds per gait cycle of the tables on the robot: 11.6 for set 3 (gait S13), 3.2 for sets 0 to 2")
    args = ap.parse_args()
    if not args.no_cycle_check:
        asyncio.run(restart_if_same_boot())
    asyncio.run(run(args))

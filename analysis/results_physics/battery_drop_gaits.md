# Gait and controller for each battery drop, rev E chassis (2026-11-18)

**The question:** for each battery drop (the battery centre's distance below the hip), find a gait and controller that walk in the 3D sim without the swing foot's inner tab passing through the 18650 holder.

**What stays fixed:** the current chassis and hip spacing, short legs (75 + 75 mm), the 42 mm tabs, and the current firmware timing (200 Hz control, 50 Hz servo refresh, 0.1° resolution). The command schedule is `[0 0;2 1;10 0;16 1;23 0]` over 29 s.

## Answer

| Battery drop | Clash-free gait? | Best gait + controller | Tests passed (of 6) | Notes |
|---|---|---|---|---|
| 110 mm (current) | **No**: the tab overlaps the holder about 10 mm, 12% of the cycle | ss24 + LQR 3 (firmware now) | 4 (sim ignores the clash) | Fails with faster steps and 8 Hz servos |
| 90–105 mm | **No gait exists**: a swing under the holder scrapes the floor (planner best: −1.4 mm) | — | — | Tab trims and shorter tabs also fail (see below) |
| 80 mm | Yes (t8: 2.0 mm planar, 20.5 mm in 3D) | `results_bg_d80_t8` + LQR 3 | 2 | Marginal: nominal and friction 0.3 only; 574 mm slip on the slippery floor |
| **70 mm** | Yes (bz70: 3.3 mm planar, 20.5 mm in 3D) | **`results_bz_70` + LQR 3** | 3 | **Recommended clash-free option**: least heading drift of any run (−10 to −30°) |
| 70 mm | Yes (t8) | `results_bg_d70_t8` + LQR 3 | 3 | Passes 4.5 Hz servos, but nominal drift is −118° |
| 60 mm | Yes (all gaits, 13 mm planar) | none found | 0 | 0 of 20 combinations walked |

**Tests:** nominal, friction 0.3, 4.5 Hz servos, 8 Hz servos, and step time 1.5 s and 1.7 s (the plan is 1.6 s).

| Design | Nominal | Friction 0.3 | 4.5 Hz servos | 8 Hz servos | 1.5 s step | 1.7 s step |
|---|---|---|---|---|---|---|
| 110 ss24 (clashes) | 759 mm, −54° | 673 mm | 806 mm | Fell 8.9 s | Fell 20.6 s | 771 mm |
| 70 bz70 | 734 mm, −30° | 643 mm | Fell 21.5 s | Fell 7.0 s | Fell 8.7 s | 721 mm, −10° |
| 70 t8 | 558 mm, −118° | 515 mm | 644 mm | Fell 10.3 s | Fell 10.6 s | Fell 15.4 s |
| 80 t8 | 429 mm, −66° | 332 mm | Fell 5.6 s | Fell 5.6 s | Fell 18.3 s | Fell 12.1 s |

## Adopted: rev F, battery 70 mm below the hip (2026-11-18)

**CAD.** `analysis/cad/build_revF.ps1` builds two new files; nothing existing was edited.
- **Bracket:** `new_parts/battery drop bracket v5 70mm.SLDPRT`. It is v4 with 21 mm struts and no strut windows: 9.92 cm³, about 10.3 g at 100% infill.
- **Assembly:** `walker assy revF.SLDASM`, a copy of rev E. The holder and its 2 M3x10 screws and nuts are moved up 40 mm. They are placed in the assembly, not mated, so they don't follow the bracket on their own.
- **Checks:** 0 mate errors. The only interferences are the ones rev E already had: the foot-tab rest overlap, the XT30 plug, and the Nano seat.
- **Print file:** `STL for printing/battery drop bracket v5 70mm (print 1).stl`.

**Sim.** `revE` now uses the v5 volume when the struts are shorter than 40 mm. The 2 g lighter bracket makes LQR 3 FALL in the nominal walk, at 8.9 s, so the controller was retuned.
- **LQR `lqrInDeg` 3.25 (exported):** passes nominal (719 mm), friction 0.3, 4.5 Hz servos, and 1.5 s and 1.7 s steps. Fails 8 Hz servos. That's **5 of 6**, against 4 of 6 for the old 110 mm design.
- **Neighbours:** 3.4 passes; 3.1, 2.75 and 3.0 fall.

**Firmware.**
- `gait_tables.h` was re-exported (results_bz_70, battery 70, LQR 3.25) into both `biped_walker` and `biped_walker_pid`. Both compile: 125 KB and 117 KB.
- The old tables are in `firmware/archive/gait_tables_2026-11-18_revE_110mm/`.
- **Not uploaded to the board.**
- **The PID walker is not tuned for 70 mm:** its PID gains fall in the sim with this gait. Use the LQR walker.

## Rev G (current): Arduino 7 mm lower for USB access (2026-11-20)

The user asked for the smallest drop that keeps the USB plug clear of the hip servo, so rev G was rebuilt with `build_revG.ps1 -DROP 7 -BATT 70`. That replaced the first 15 mm version described further down.

**Design.**
- **Why 7 mm:** the Nano's micro-USB port moves to chassis Y 14.0..16.7, with its axis at Y 15.35.
  - The R hip servo's underside is flat at Y 22.0 over the plug path. That leaves 5.3 mm above the port, room for a plug overmold up to about 13 mm tall.
  - In rev F, with no drop, the port sat at Y 21.0..23.7, right against the servo.
- **Chassis:** `new_parts/arduino chassis revG usb.SLDPRT`.
  - The walls run 7 mm lower, to a new 5 mm floor at Y −12..−7.
  - It keeps the same standoffs, holes, nut pockets, lightening pockets and XT30 opening.
  - No shin-relief notches are needed.
  - Volume 78.47 cm³; rev F was 68.97, and the 15 mm version 89.04.
- **USB hole:** through the −X side wall (R leg side), 12.5 × 9.5 mm, r 2. It spans chassis Y 10.6..20.1 and Z ±6.25, in line with the port. The hole's top edge is 1.9 mm below the servo underside.
- **Bracket:** `battery drop bracket v6 70mm.SLDPRT`, with 14 mm struts and gussets, 9.36 cm³. The battery stays 70 mm below the hip.
- **Assembly:** `walker assy revG.SLDASM`, with the boards, XT30 plug, bracket and screws moved down 7 mm. 0 mate errors; the only interferences are the ones rev F already had.
- **USB hole moved (2026-11-20):** on the real robot the Nano's port faces +X, so chassis 101-H (`build_revH.ps1`) has the same hole on the +X wall instead. The left side mirrors the right: the hip servo underside is at Y 22.0 and the thigh is 9 mm outside the wall. Mass and walking results are unchanged (same volume).
- **Print files (labelled 2026-11-20):** `STL for printing/101-H arduino chassis revH usb (print 1).STL` and `102-F battery drop bracket v6 70mm (print 1).STL`. The part numbers are engraved on the parts; see `analysis/cad/PART_REGISTER.md`.
- **Outside caveat (unchanged):** the right thigh plate sits 9 mm outside the wall and covers the hole at every hip angle within ±60°. Use a slim straight micro-USB cable and bend it fore-aft in the gap.

**Leg clearance (`clearance` mode).** The legs stay at least 9.0 mm from the chassis, and the highest shin point under the footprint is 5.4 mm below the bottom.

**Controller search (gait results_bz_70, 6 robustness tests).** The LQR design model assumes 6 Hz servos (`servoWn`) unless the row says otherwise. Each cell is the distance walked, or when it fell.

| LQR | Nominal | Friction 0.3 | 4.5 Hz servos | 8 Hz servos | 1.5 s step | 1.7 s step | Passed |
|---|---|---|---|---|---|---|---|
| 3.25 | 756 mm | 663 mm | Fell 22.9 s | Fell 7.4 s | 730 mm | 735 mm | 4/6 |
| **3.5 (chosen)** | 725 mm | 655 mm | 676 mm | Fell 5.6 s | 745 mm | 730 mm | **5/6** |
| 3.75 | 723 mm | 653 mm | 669 mm | Fell 5.4 s | 718 mm | Fell 24.2 s | 4/6 |
| 4.0 | 740 mm | 648 mm | 652 mm | Fell 5.7 s | 661 mm | 735 mm | 5/6 |
| 3.5, designed for 7 Hz | Fell 19.8 s | Fell 21.1 s | 661 mm | Fell 5.6 s | Fell 21.4 s | Fell 8.8 s | 1/6 |
| 4.0, designed for 7 Hz | Fell 22.9 s | Fell 21.1 s | 647 mm | Fell 5.8 s | Fell 24.2 s | 697 mm | 2/6 |
| 3.5 / 4.0, designed for 8 Hz | all fell at 3.9–9.1 s | | | | | | 0/6 |

- **Chosen: LQR 3.5 with the 6 Hz design.** It matches rev F's 5 of 6, with tilt under 16° and heading drift of −8° to −30°. LQR 4.0 also passes 5 of 6 but drifts up to −65°.
- **The 8 Hz servo failure is not fixed by redesigning for faster servos.** Moving the design model toward 8 Hz breaks everything else first. Measure the real servo bandwidth on the robot before chasing this further.
- Run folders: `rG7_*`, `rG7w7_*`, `rG7w8_*`.

**Firmware.** The board still runs the rev F export (LQR 3.25). When rev G is built, export its tables:
```
physics_tipover_sim('export', struct(<short-leg opts>,'revC',true,'revCLight',true,'revE',true,'revG',true,'lqrOn',true,'lqrInDeg',3.5,'battDrop',70,'gaitDir','results_bz_70','tag','export_revG'))
```

## Rev G on the Motor Carrier servo headers (2026-11-20)

The servos stay on the carrier's SERVO1–4 headers. The carrier runs custom firmware 0.2u (`firmware/carrier_d11`): servo pulses in whole microseconds (about 0.09°), on the carrier's 21.85 ms (45.8 Hz) pulse frame. The walker sends each servo over I2C, which is not in step with that frame.

The sim models this with `pwmHz` 45.8, `quantDeg` 0.09, and the new `linkHz` (a second sample-and-hold for the I2C send; `linkPhase` sets its offset). Run with `run_revG_sweep.ps1 -PwmHz 45.8 -QuantDeg 0.09 -Extra ",'linkHz',<Hz>"`.

Tests passed out of 6 (nominal, friction 0.3, 4.5 Hz servos, 8 Hz servos, 1.5 s step, 1.7 s step):

| Servo link | LQR 3.25 | LQR 3.5 | LQR 3.75 | LQR 4.0 |
|---|---|---|---|---|
| Direct pins D2–D5 (50 Hz, 0.1°), for reference | 4 | **5** | 4 | **5** |
| Carrier, each servo every 20 ms (firmware as uploaded today) | 0 | 3 | 1 | 2 |
| A: carrier, all servos every 5 ms, 45.8 Hz frame | 4 | 4 | **5** | 4 |
| B: as A with a 100 Hz pulse frame | 4 | 2 (1 run lost) | **5** | 4 |
| D: carrier, each servo every 10 ms | – | 4 | – | 4 |

- **The 20 ms I2C hold is what hurts.** Stacked on the pulse frame, it adds up to about 42 ms of delay, and most runs fall in the second walk (about 21 s).
- **Sending all four servos every control tick (A) gets the robustness back:** LQR 3.75 passes 5/6 (only the 8 Hz servo test fails), the same as the direct pins.
- **A shorter pulse frame (B) adds nothing**, so the carrier's 45.8 Hz frame can stay; that is also easier on analog servos.
- **Hardware for A:**
  - The bus runs at the default 100 kHz and shares the IMU, which is too slow for 4 messages per 5 ms.
  - So: one I2C message per tick with all four pulse widths (a new command in the carrier firmware), and a 400 kHz bus.
  - About 12 bytes per 5 ms at 400 kHz, roughly 0.3 ms per tick.
- **Runs:** `rGcu_*` (20 ms link), `rGcA_*`, `rGcB_*`, `rGcD_*`.

**Synchronised frames (built, carrier firmware 0.3v, 2026-11-20).** The walker sends all four widths in one I2C message every 20 ms. The carrier sets them and restarts its pulse frame, so the delay is just the transfer. Its own period is 40 ms, so a late frame never gives a double pulse.

The sim models this as `pwmHz` 50 or 100, with no `linkHz`.

| Synced frames | LQR 3.25 | LQR 3.5 | LQR 3.75 | LQR 4.0 |
|---|---|---|---|---|
| 50 Hz (as built) | 4 | 4 | **5** | **5** |
| 100 Hz | 4 | 2 | 3 | 2 |

- **50 Hz synced is the best carrier setup:** LQR 3.75 and 4.0 both pass 5/6, failing only the 8 Hz servo test. That is a two-gain plateau, wider than any other setup here. 100 Hz frames are worse.
- **Recommended controller:** LQR 3.75 (its neighbour 4.0 also passes).
- **Hardware bugs found on the way:**
  - 0.3s hung the I2C bus (an unbounded SYNCBUSY.CCB wait), and the carrier needed a power cycle.
  - 0.3t rebooted every ~10 s (the frames hid the keep-alive pings).
  - 0.3u double-pulsed when a frame came late (walker loop overruns), so all servos twitched.
  - 0.3v is steady (user check).
- **Runs:** `rGcS50_*`, `rGcS100_*`.

**PID retune for rev G on the carrier (2026-11-20): no PID walks.** Every run uses the synchronised 50 Hz carrier timing, nominal start/stop, `run_pid_sweep.ps1`:
- **Coarse grid:** 35 points, Kp ×0.6–1.2 by Kd ×0.6–1.4 on the design gains, Ki fixed. All fall. Kd ×1.0 lasts 10–19 s at any Kp; Kd ×0.8 and ×1.2 fall within 4–5 s.
- **Fine grid:** 16 points, Kd ×0.9–1.1, plus Ki ×0, 0.5, 2. All fall within 4–10 s.
- **Redesign:** `pid_design` on rev G models (saved as `lqr_gains_revG`, results in `pid_design_revG`). The best gains are hip Kp +1.50, Kd [−0.45 +0.97]: 0.79× the LQR cost on the linear model, but they saturate at 25° and diverge after a 1 rad/s kick. In the full sim all 4 candidates fall within 4–9 s, including the "all legs on the floor" variant and the half-gain one.
- **Why:** most falls go sideways (30–80° roll, large heading drift). The PID only uses torso pitch, while the LQR also feeds back the joint states.
- **Conclusion:** the PID walker is not a usable backup on rev G. Its gains are left at the old values. It does have the timer-driven control tick, for consistency. Use the LQR walker.
- **Runs:** `rGpid_*`, `rGpid2_*`, `rGpidD_*`.

**Backup controllers (2026-11-20).**
- **Option 1, built: a second LQR table.** `firmware/biped_walker/lqr_alt.h` holds the LQR 4.0 gains (`LQR_K_B`). The gait and every other constant are identical; only the 64 gain rows differ.
  - Pick it with the parameter `k_set`: 0 = main LQR 3.75, 1 = backup LQR 4.0. Use the Tuning window or `pset k_set 1`, then `psave`. It can only change while not balancing.
  - Both pass 5/6 with the carrier synced frames.
  - Switching was checked on the board. The firmware is now 137.8 KB, close to the ~139 KB Bluetooth-update limit, so a third full table would not fit.
- **Option 2, tested in the sim and not used: fixed full-state gains** (new sim option `lqrFixed`). Tests passed out of 6:

| Fixed gains | LQR 3.5 | LQR 3.75 | LQR 4.0 |
|---|---|---|---|
| scheduled (64 phases, reference) | 4 | 5 | 5 |
| `'stance'`: two gains, one per stance leg | 2 | 1 | 3 |
| `'mean'`: one gain for the whole cycle | 1 | 1 | 1 |

  Weaker and erratic: the neighbours of the best point fail even the nominal walk. Runs `rGfxS_*`, `rGfxM_*`.
- **Caveat:** LQR 3.75 is again a narrow point (3.5 and 4.0 pass 4/6), and the I2C phase was only tried at 0.5.

## Rev G, first version: Arduino 15 mm lower (2026-11-19, superseded)

**Why.** With the motors installed the hip servos block the Nano's USB port. Lowering the board stack 15 mm leaves 11.2 mm between the Nano's top and the servo bodies. In rev F they overlapped by 3.8 mm. The USB end faces the −X side wall (the R leg side), 17 mm in from the wall's inner face, at about chassis Y 4–12 mm, below the servo window (Y 22–34.5).

**CAD.** `analysis/cad/build_revG.ps1` writes new files only.
- **Chassis:** `new_parts/arduino chassis revG usb.SLDPRT`, a copy of rev C light.
  - The old floor and standoffs are removed. The walls are extended down 15 mm to a new 5 mm floor at Y −20..−15.
  - The new floor has the same standoffs, holes, nut pockets, lightening pockets and XT30 opening as before, 15 mm lower.
  - Shin relief: stepped notches at the 4 bottom corners, |X| 40..46. They are 6 mm tall for the first 4 mm in from the front/back face, then 3 mm tall from 4 to 8 mm in.
  - Volume 89.71 cm³ (rev F: 68.97), about 16 g more at 75% infill.
  - **USB access hole** (added 2026-11-20): through the −X side wall (R leg side), 13 × 10.5 mm, r 2. It spans chassis Y 2.1..12.6 and Z ±6.5, in line with the Nano's micro-USB (port X −24..−19, Y 6.0..8.7, Z ±3.8; axis Y 7.35, Z 0). Volume after the hole: 89.04 cm³.
    - **Inside:** the path from the port to the wall is clear. Within |Z| < 6, the carrier stays below Y 0.9; the hip servos start at Y 21. The port is 17 mm in from the wall's inner face.
    - **Outside:** the right thigh plate sits 9 mm from the wall (X −55 vs −46). Its hip end covers the hole at every hip angle from −60° to +60°, so a plug can't go in straight from outside. Use a slim micro-USB cable (overmold plus boot no longer than about 20 mm, so it ends in or just past the hole) and bend the cable fore-aft or down in the 9 mm gap. Don't use a right-angle plug: it would turn inside the chassis.
- **Bracket:** `battery drop bracket v6 70mm.SLDPRT`. It is v5 with 6 mm struts and no gussets, 7.68 cm³. The battery stays 70 mm below the hip.
- **Assembly:** `walker assy revG.SLDASM`. The carrier, Nano, XT30 plug, bracket and its floor screws/nuts are moved down 15 mm.
- **Checks:** 0 mate errors. The only interferences are the ones rev F already had.
- **Print files:** `STL for printing/arduino chassis revG usb (print 1).stl` and `battery drop bracket v6 70mm (print 1).stl`.

**Leg clearance (sim option `revG`, `clearance` mode).** Without the notches, the swing shin reaches 2.6 mm into the deeper bottom along the front/back faces under the side walls, at 87% of the cycle. With the stepped notches, the clearance is at least 2.0 mm everywhere. Rev F had 12.4 mm under its shallower bottom.

**Walking (gait results_bz_70, same tests as above):**

| LQR `lqrInDeg` | Nominal | Friction 0.3 | 4.5 Hz servos | 8 Hz servos | 1.5 s step | 1.7 s step | Passed |
|---|---|---|---|---|---|---|---|
| 3.25 | 750 mm | 652 mm | Fell 5.7 s | Fell 18.3 s | 769 mm | 748 mm | 4/6 |
| 3.5 | 759 mm | 647 mm | Fell 5.8 s | Fell 7.4 s | 778 mm | 771 mm | 4/6 |
| **3.75** | 755 mm | 664 mm | 677 mm | Fell 7.0 s | 752 mm | 754 mm | **5/6** |
| **4.0** | 764 mm | 656 mm | 670 mm | Fell 7.0 s | 758 mm | 753 mm | **5/6** |

Rev G with LQR 3.75 matches rev F's 5 of 6, and the nominal walk now survives LQR 3.25 through 4.0 (rev F: 3.25 and 3.4 only).

**Firmware.** The board now runs the rev F export (LQR 3.25), uploaded 2026-11-19. Rev G needs its own export, run only when rev G is built:
```
physics_tipover_sim('export', struct(<short-leg opts>,'revC',true,'revCLight',true,'revE',true,'revG',true,'lqrOn',true,'lqrInDeg',3.75,'battDrop',70,'gaitDir','results_bz_70','tag','export_revG'))
```
The LQR gains are designed from the mass model, so the rev F tables are not the tested rev G controller.

## What was searched (about 100 walking runs)

**Gaits.** `make_batt_gaits.m` runs `biped_rocker_analysis.m` with `battBox = [0.034, (150 − drop − 9.9)/1000]`. There are four step splits, all 50 mm steps:
- t12: T 12 / e 26 (= ss24);
- t10: T 10 / e 30;
- t8: T 8 / e 34;
- t6: T 6 / e 36.

The output folders are `results_bg_d<drop>_<name>`. Every gait for 60–80 mm passes the 3D check (`clearance` mode, 3 mm grid): the shins stay 20.5–22.5 mm to the side, and there is no leg-to-leg overlap.

**Controllers, on every gait:**
- LQR `lqrInDeg` 3, 4, 5;
- on t8 only: LQR 2.5 and 3.5, `lqrPitchDeg` 6 and 15, `Tstep` 1.3 and 2.0, and PID (Kp × 0.9).

LQR 3 is the only setting that ever survives. Every PID run falls within 6 s.

**Other fixes that failed:**
- **Battery at 90–100 mm with ss24:** still overlaps about 10 mm; falls at 7–24 s.
- **Fore-aft tab trim** (new sim option `tabArc`, ±6–21 mm): still overlaps about 10 mm. The middle of the tab is what passes under the holder.
- **Shorter tabs** (`tabOver` −11 / −14 mm, i.e. stopping 11–14 mm short of the midline): clears by 0.5–3.5 mm. All 5 runs fell within 7 s, because the stance tab no longer reaches under the centre of mass.
- **Wider hips** (+10 / +20 mm per side): 10 mm wider still walks but rocks more; 20 mm wider falls at 4.2 s.
- **Battery at 130 mm:** 2 mm overlap, with the holder only 10 mm off the floor.

## Why it is hard

The gait has no sideways weight shift: there are 4 pitch joints and no roll. So in single support, the stance foot's inner tab has to reach under the body's centre of mass. The hanging battery holder sits in that same space, and every swing carries the other foot's tab through it. That leaves three options:
- **Raise the holder above the swing path** (≤ 80 mm drop). This loses torso pendulum: 8.5 g·m drops to 5.7–6.7 g·m, against the legs' 7.1. Below about 70 mm, nothing walks.
- **Shorten the tabs.** The robot then has nothing under its centre of mass.
- **Keep the clash** (the current 110 mm drop).

## Caveats

- **Every survivor is a narrow point.** Neighbouring LQR weights fall, and a 6% change in step time falls for most of them. Treat these as starting points for tuning on the robot, not as margins.
- **8 Hz servos fail for every design, including the current one.** The LQR is designed around a 6 Hz servo model. Measuring the real servo bandwidth and redesigning the LQR with `servoWn` set to it is the next check.
- **The sim lets parts pass through each other.** So the 110 mm result is optimistic until the real robot is checked by hand: move one leg slowly through a swing and look for tab-to-holder contact.
- **The firmware is unchanged** (ss24, 110 mm). Switching to 70 mm + bz70 needs:
  - a 61 → 21 mm strut on the bracket (centre 110 → 70 mm below the hip);
  - re-exporting `gait_tables.h` with `physics_tipover_sim('export', ...)` using `'battDrop',70,'gaitDir','results_bz_70'`.

Run folders: `results_physics/bg_d*`, `rb_*`, `bd*`, `to*`, `wh*`, `clr_*`.

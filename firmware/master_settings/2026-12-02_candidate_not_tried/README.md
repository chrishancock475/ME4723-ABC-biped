# Candidate for 2026-12-02: firmware and shins. NOT TRIED ON THE ROBOT

Prepared overnight (user asleep). Nothing here has run on the robot. The last things that worked are in `../2026-12-01_one_leg_hold/` (hands-off hold, firmware `e7dc0ba7`) and `../2026-12-01_step_with_108D/` (one whole step, firmware `dea0b000`).

## Parts to print

| File in `STL for printing/` | Part | Leg |
|---|---|---|
| `105-L shin and foot left tab 4 mm to heel (print 1).STL` | 105-L | left |
| `111-B shin and foot right tab 4 mm to heel (print 1).STL` | 111-B | right |

They are the current shin (105-J) with the foot tab moved 4 mm toward the heel, nothing else changed; print them as 105-J was printed. Second choice, already built on 2026-11-30: 105-K / 111-A, the same with 8 mm. **Do not print 112-A / 113-A** (nested feet; moved to `superseded/`).

Why 4 mm: on the robot the one-leg contact sat at -4 to -8 mm on the sole in the two hands-off holds (tab: -22.9 to +18.7), and every backward fall was the contact leaving the tab's rear end. 4 mm puts the tab at -26.9 to +14.7, centred on where the robot holds. The sim holds further forward (+6 to +14) and falls forward out of the hold with the tab at 6 mm or more, so 4 mm is the most that is safe in both. Numbers: `analysis/results_physics/tilt_balance_tuning.md`, section 13.

## Firmware

`biped_walker_set17_7a986ef9.bin`: 141,596 bytes, built with `-DGAIT_TABLES=17` (gait `Lt3`) from this commit's sources. USB only. Against `e7dc0ba7`:
- the chassis-rotation gate is cleared at every lock / unlock (the forward fall at the unlock after a run that ended in the finish move);
- `notch2_f`, `notch2_q`: a second gyro-rate notch used only while a step is under way; the 28 Hz notch stays;
- `acc_run`: accelerometer time constant of the angle filter while the robot balances.

All three do nothing until set. The recorder fault after a start from the right-foot-forward hold is not fixed: **one power cycle per run** still.

## First trials, in this order

Camera on, power cycle before each, hands off, catch only if it goes.

1. Stand only, to see that the new firmware stands:

```
py -3 pc_controller/tests/first_walk.py --stand-only --k-scale 0.75 --pset fade=0.15 --pset k_knee=1 --pset s_trim=0.6 --pset tb_kp=0 --pset acc_run=5 --pset notch2_f=5.45 --pset notch2_q=2 --auto-trim 12 --stand-ph 0.331293 --cycle-s 6.96 --max-tilt 45
```

2. The one-leg hold of 2026-12-01 22:43 with the settings now in the firmware (no `--notch-walk`, no `acc_tau`):

```
py -3 pc_controller/tests/first_walk.py --stand-ph 0.331293 --k-scale 0.75 --pset fade=0.15 --pset k_knee=1 --pset s_trim=0.6 --pset tb_kp=0 --pset acc_run=5 --pset notch2_f=5.45 --pset notch2_q=2 --pset phi_scale=1 --pset stop_ph=1.7 --pset phi_out=4 --pset phi_fin=0.5 --auto-trim 8 --walk-s 1.0 --pause-s 4 --end-s 4 --cycle-s 6.96 --max-tilt 45
```

3. If the hold drifts backward again: the same with `--lean-hold 1.5` (a forward lean brought in once it is on one leg).
4. With the new shins fitted: zeros in the app first, then 1 and 2 again.

If anything looks wrong with this firmware, `../2026-12-01_one_leg_hold/biped_walker_e7dc0ba7.bin` and the command in that folder's README are the known state.

## Second candidate (2026-12-02 evening): contact-centring loop and rocking damper. NOT INSTALLED, NOT TRIED

`biped_walker_set17_cc_ld_95508fe7.bin`: 142,700 bytes, `-DGAIT_TABLES=17`, the first candidate's changes plus two loops in `Gait.h` (`Balance::step`). Both are off until set, so with nothing set it behaves as the first candidate.

| Setting | What it does | First value to try |
|---|---|---|
| `cc_t` | Contact-centring on one foot: time constant [s]; 0 = off. The standing hip turns slowly until the standing foot's contact is at `cc_ref` | 1.0 |
| `cc_ref` | Where the standing foot should touch [mm on the sole, + = toe]; the tab is -22.9 to +18.7 | -2 |
| `cc_max` | Limit of that turn [deg] | 6 |
| `cc_s` | The contact the robot works out now [mm]; read with `pget cc_s` | - |
| `ld_k` | Rocking damper on two feet: share of the pitch swing both hips take; 0 = off | 0.5 |
| `ld_tau` | The swing is the pitch minus its mean over this time [s] | 0.3 |
| `ld_max` | Limit [deg] | 8 |

Why: the six hands-off lifts of 2026-12-02 sorted by one number, the standing foot's contact on the sole; and after each touch-down the robot came down about 5 deg back and rocked over forward within a second. Details: `docs/claude_notes/abc-biped-cad-state.md`, entries of 2026-12-02 19:25 to 19:45.

**Test order (a loop that only the simulation has passed was unstable on this robot on 2026-12-01; these have not even been simulated):**
1. Robot HELD, standing on two feet, `ld_k` 0.3 then 0.5: rock it gently by hand. The thighs should go BACK as it tips forward and the rocking should feel damped. If it pushes the way it is tipped or buzzes: `ld_k` 0 and stop.
2. Robot HELD on one leg (`--hold-lock`), `cc_t` 1: `pget cc_s` should settle at `cc_ref` within a few seconds, with no hunting.
3. Only then hands-off: the working hold command of 2026-12-02 19:36 with `ld_k` set, to see the landing.

With `cc_t` set, `p_trim` should be 0: the contact is worked out from the pitch the balance sees.

## Third build (2026-12-02 21:25): `biped_walker_set17_cc_ld_d0c43459.bin`, 143,004 bytes. NOT INSTALLED

Against `95508fe7` (which was installed at about 20:05 and is on the robot):
- **Fault fixed:** the settings table had grown to 71 entries and the store took 62, so the last 9 (`notch_q`, `notch2_f`, `notch2_q` and others) answered `unknown_name`. The table now holds 96; entries past 62 work with `pset` / `pget` and are not saved by `psave`.
- **`cc_ds` 1:** contact centring also while both feet are down: both hips turn together until the FRONT foot's contact is at `cc_ref2` (default -15 mm).

Why `cc_ds`: on 2026-12-02 21:11 an unlock from +3.3 deg crept forward while the balance turned thighs and shins back; that ran both feet's contacts to their toe ends (+68 mm in 0.8 s) and the robot went over its toes. Held test first, as above: tip the standing robot forward by hand with `cc_t` 0.3, `cc_ds` 1: the thighs should come FORWARD under it, slowly, and it should not hunt.

## Gait with a 48 mm step: table set 18 (2026-12-02 late). NOT INSTALLED, NOT TRIED

`biped_walker_set18_Bd48_23df6484.bin`: 143,012 bytes, `-DGAIT_TABLES=18` (gait `Bd48` = `Lt3` with the step cut from 51 to 48 mm, `replan_from('Lt3','Bd48','D',0.048,'toeM',0.004)`), the zeros of 2026-12-02 21:29, the cc / ld loops (off) and the 96-entry settings table. On the robot now: `ed589608` (set 17).

Why: the plan of `Lt3` lifts the leg with the standing foot's contact at -23.0 mm and the tab ends at -22.9 mm. The margin at the lift plus the fore-aft gap between the two tabs is a fixed sum, set by the tab's front end:

| Step | Lift margin, tab as built | Gap between the tabs | Lift margin with 105-L / 111-B (tab 4 mm to the heel) |
|---|---|---|---|
| 51 mm (`Lt3`) | -0.1 mm | 9.4 mm | 3.9 mm |
| 48 mm (`Bd48`) | 2.4 mm | 6.4 mm | 6.4 mm |
| 46 mm | 4.7 mm | 4.4 mm | 8.7 mm |
| 44 mm | 7.1 mm | 2.4 mm | 11.1 mm |

Sim (batches bd1, be1): 44 / 46 / 48 mm all hold on one leg, set the foot down and take two steps; the leg-contact check fails on all of them (tabs through each other 85 to 87 % of the run at 44 / 46 mm, 37 to 69 % at 48 mm; `Lt3` 25 to 37 %, and the robot stands with the tabs clear at 51 mm). So none is a checked pass; 48 mm is the shortest step whose check is near `Lt3`'s.

Trial values for set 18: `--stand-ph 0.353517 --stand-qsum 6.16`, `stop_ph` 1.74 for the hold (lift ends at 1.49 s, carry at 2.03 s of gait time). Start with the tabs watched: stand unlocked and look that they clear, before any step.

**Installed 2026-12-02 about 22:35** (`ver biped_walker 143012 23df6484`, start-up line `tables bal_Bd48 legScale 1.00 lqr 6.00 arc 30`). A first build `8da49368` (142,028 bytes) was WRONG: the guard in `tables.h` (`GAIT_TABLES <= 17`) sent set 18 to the default `gait_tables.h` (`tables bz_70 legScale 0.75`, the sim-only short legs). It was on the Nano for a few minutes on USB only and never ran on the robot; its file is deleted. Check the `tables` line after every install.

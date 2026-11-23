# Rev C (closed-floor chassis, battery screwed under the floor): simulation results, 2026-11-11

**Model** (`physics_tipover_sim` option `revC`):
- chassis `chassis_revC.STL`, 67.6 g (86.69 cm³ ABS at 75% infill);
- Motor Carrier and Nano 4 mm higher on the 6 mm standoffs;
- 18650 holder screwed under the floor centre, 48 g;
- M3 screw and nut, +1.5 g;
- **four servos at 13 g each**: hips on the torso, knees on the thighs, CAD shape and position. The mass can be changed with the `servoMass` option.

**Test:** the full stand → walk → stop → stand → walk → stop → stand sequence, run with the firmware's timing:
- 200 Hz control;
- 50 Hz servo refresh;
- 0.1° servo steps;
- 10 ms IMU filter.

| Legs | Torso / legs pendulum strength (g·m) | Total mass |
|---|---|---|
| As built (100 + 100 mm, gait `results_abs`) | 4.3 / 19.9 | 363 g |
| Short light legs (75 + 75 mm, knee servos at the hip, gait `results_short_ss24`) | 4.3 / 7.1 | 310 g |

The design that walked had a torso pendulum strength of 7.5 g·m, because its battery hung 110 mm below the hip.

## Results: every case falls

| Case | Controller | Result |
|---|---|---|
| As built | PID, walking-design gains | Walks 345 mm, **falls 8.6 s into the first walk** (best) |
| As built | LQR (recomputed for this model) | Drifts while standing, falls 1.4 s into the walk |
| As built | PID retuned on rev C's linear models (4 gain sets) | Falls 1.0–2.9 s into the walk |
| Short legs + rev C torso | PID, walking-design gains | Falls 3.4 s into the walk |
| Short legs + rev C torso | LQR | Falls 3.3 s into the walk |
| Short legs + rev C torso | PID retuned (3 gain sets) | Falls 1.9–3.9 s into the walk |

Most of the retuned cases fall **sideways**. The balance controllers only act fore-aft, so they can't catch a sideways tip.

## Why

With the battery screwed directly under the floor, the heavier closed-floor chassis and the boards 4 mm higher, the torso is a weak pendulum (4.3 g·m). The swinging legs out-pendulum it, so the robot rocks off its feet sideways and fore-aft.

The design that walked depended on the battery hanging 110 mm below the hip. Screwing the battery on a bracket lower down would keep the single centre screw and restore that.

## With the battery on a drop bracket (`battDrop` 110)

The same centre M3 screw holds the holder under a 70 × 22 × 3 mm platform, which hangs on a 20 × 3 mm strut screwed to the floor's centre hole. The battery centre sits 110 mm below the hip and runs fore-aft between the legs. The bracket adds 7.4 g plus 1.5 g for the second screw and nut, and raises the torso pendulum strength from 4.3 to 8.3 g·m.

| Legs | Controller | Result |
|---|---|---|
| Short | PID (walking-design gains) | **Best rev C result.** First walk 330 mm, stops, stands 5 s, then falls **backward** 2.3 s into the second walk (sideways tilt only ±7°) |
| Short | LQR | Walks 335 mm, falls **sideways** 6.6 s into the walk |
| As built (100 mm legs) | PID | Falls **backward** 3 s into the walk (66 mm) |
| As built | LQR | Drifts while standing, falls 1.5 s into the walk |

**Conclusions:**
- With the short legs, the bracket fixes the sideways falls under PID. What's left is the PID's known weak spot: walking off a second time. The same failure happened on the original walking design before the PID was trimmed.
- The as-built 100 mm legs (19.9 g·m) still out-pendulum the torso even with the bracket, and fall front-to-back.

`results_physics/revCbr_*` hold these runs.

## Lightened chassis (rev C light) + drop bracket, short legs

**Mass:** the chassis drops from 67.6 to 54.1 g (total 305 g). The torso pendulum strength is 8.1 g·m.

| Controller | Result |
|---|---|
| **LQR** | **Best rev C result so far.** First walk 373 mm, stops, stands 5 s, walks a second time 329 mm, then falls **sideways** at 23.65 s, about 0.6 s after the second stop command and before it could finish the step. Tilt during the first walk ±16°; the second walk gets wobblier and turns |
| PID (walking-design gains) | Falls **backward** 6.7 s into the first walk (worse than on the heavier chassis) |

Neither controller is consistently better. The PID and the LQR swap places between the heavier and lighter chassis, which is a sign of how close to the edge all these designs are. The lighter chassis needs its own PID gains.

## Retuned for rev C light + drop bracket + short legs

The test is the full stand → walk → stop → stand → walk → stop → stand sequence (`results_physics/light_tune/`).

**LQR weight sweep:**
- **Pass:** `lqrInDeg` 3 and **4**.
- **Fall:** `lqrInDeg` 6 and 7 (within 2 s of walking); `lqrArcMM` 3 (while standing) and 8 (on the second walk-off).

**PID candidates:**
- **Pass:** only **Kp × 0.8** of the walking-design gains: Kp [−0.0896, +0.0004], Ki [−0.0036, −0.0034], Kd [−0.1035, +0.1883].
- **Fall:**
  - the new linear-model designs (moderate and high-gain);
  - Kd ± 10%;
  - the untrimmed and current gains;
  - the moderate design with no integral.

| Full start/stop sequence | LQR lqrInDeg 3 | **LQR lqrInDeg 4** | PID Kp × 0.8 |
|---|---|---|---|
| Nominal | Stays up (392 + 400 mm) | **Stays up** (369 + 395 mm) | Stays up (319 + 333 mm) |
| Slippery floor (friction 0.3) | Falls (sideways, second walk) | **Stays up** | Falls (sideways, second walk-off) |
| Slower servos (4.5 Hz) | Stays up | **Stays up** | Stays up |
| Faster servos (8 Hz) | Falls | Falls | Falls |

**Recommended: LQR with `lqrInDeg` 4.** It is the most robust, and the design is saved in `results_physics/lqr_revC_light_in4`. The PID with Kp × 0.8 is the working PID option.

**Warning:** every controller fails with servos faster than the 6 Hz model, so measure the real servo response.

## Rev D assembly (2026-11-11): lightened chassis + printed drop bracket

**Files:**
- Assembly: `cad/new_parts/walker assy revD.SLDASM` (build script `cad/build_revD.ps1`, picture `cad/new_parts/revD_assembly.png`).
- New parts:
  - `battery drop bracket.SLDPRT` (print file `STL for printing/battery drop bracket (print 1).stl`);
  - `M3x12 pan head screw.SLDPRT`;
  - a second `M3 hex nut`.

**Bracket:** a 20 × 26 × 3 mm flange, two 20 × 2 mm struts 61 mm long (the gap between them leaves room for the nuts) and a 70 × 22 × 3 mm platform. 11.0 cm³, about 8.6 g printed.

**Joints:**
- **Top:** an M3 × 12 pan head from inside the chassis, through the floor centre hole and the flange, with a nut under it.
- **Bottom:** the holder, turned fore-aft, screwed up through the platform with its countersunk M3 × 10, with a nut on top.

**Checks:**
- Battery centre: 110.0 mm below the hip.
- Interference: only the pre-existing feet overlap and the Nano socket seat. Mate errors: 0.

**Simulation with the as-built bracket (`revD` option, short legs, LQR `lqrInDeg` 4):**
- **Nominal:** the full sequence **stays up** (370 + 386 mm, tilt within ±20°).
- **Friction 0.3:** falls sideways 5.2 s into the second walk.
  - With the 7.4 g single-strut bracket the same case stayed up, so the slippery-floor margin is thin.

## Files

- `results_physics/revC_full_pid`, `revC_short_pid`, `revC_full_lqr`, `revC_short_lqr`: plots and animation of each run.
- `results_physics/pid/revC_F1..F4`, `revC_S1..S3`: the retuned PID runs.
- `results_physics/pid_design_revC_full`, `pid_design_revC_short`: the retuning on the linear models.
- `results_physics/lqr_revC_full`, `lqr_revC_short`: saved LQR models and gains.

# Robot as built (100 mm legs): model match and first gain sweeps (2026-11-26)

Spec: `docs/SPEC_floor_balance_and_walk_validation.md`, Phase M (test M6) and a first pass at Phase C.
Runs: `analysis/run_asbuilt.ps1` (new). Sim changes: `physics_tipover_sim.m` options `ctrlFrom`, `fwStart`, `restQ`,
`imuOffDeg`, `zeroErrDeg`, a firmware-fall-limit line in the summary and a 100 Hz `trace.csv` per run.

**Model used ("as built"):** legs 100 + 100 mm, R200 soles, knee servos on the thighs, rev G chassis, battery 70 mm below
the hip, servos at the measured 7 Hz, control 200 Hz, 50 Hz servo frames, 0.09° steps. Masses are the sim's defaults
(thigh 17.3 g, shin 44.7 g, total 371.1 g): **nobody has weighed the real parts yet.** Every run starts the way the
firmware does on Unlock: rest pose ±7.5° for 0.5 s, glide 1 s to the standing pose, balance fades in over 0.5 s.

## 1. M6: the robot's installed tables on the as-built model

Controller = the short-leg design in the firmware (`results_bz_70`, LQR 3.75, designed for 75 mm legs and 318 g).
Standing only. Folders `m6_*`, `m6b_*` (20 s), `m6c_*` (20 s, IMU reading 7.5° low).

| `k_scale` | 6 s | 20 s | 20 s with the IMU offset |
|---|---|---|---|
| 0 | stands; rocks 2.4° peak to peak at 1 Hz and never settles | | |
| 0.5 | stands; rocking gone in 3 s | stands | stands |
| 0.75 | stands | stands | stands |
| 1.0 | stands, but the rocking **grows** (2.3° → 7.9° in 4 s; one foot unloads each swing) | still up, pitch −5.7..+13.2°, turned 19° | stands, calm |

**Gate G1 is not met.** The robot fell backward about 0.7 s after the balance came on. The sim does not: the wrong-leg
tables make the balance weak (a growing wobble at full gain), but they do not reproduce a fast backward fall.

What does match the robot:
- Balance off, rest pose → start pose raises the pitch by 4.5° on the robot (IMU −7.6° → −3.1°, logs `stand_k0*`) and
  by about 4° in the sim (−0.4° → +3.5°).
- The robot rocks at about 1 Hz when put down (log `stand_k0.5_20261125_175936`); so does the sim.
- One hardware run at `k_scale` 0.5 stood for 5 s (`stand_k0.5_20261125_174007`), as the sim does. The run that fell
  started while the robot was still rocking ±2°.

What does not match, and is the lead for the next step:
- **The robot's IMU read −7.6° standing in the rest pose; the sim says −0.4°.** Either the chassis really leans back
  about 7° (the torso's centre of mass is further forward than in the model: the user reports the battery sits
  forward), or both hip zeros are about 10° off the chassis (the legs were straightened with the chassis clamped and
  no chassis stickers). The two cases put the feet on different parts of their soles; the second puts the front foot
  well past the end of its rocker in the start pose. Later the same evening the rest pose read −1.7° with the camera
  seeing the left thigh at +9.3° (commanded +7.5°) and the knee 3.6° forward of straight, so the state changed
  between runs.
- The knee sag (3.5–5° under load) is not in the sim: its servos are rigid position sources.
- At full gain the sim's wobble needs 0.16 N·m at the hip, above the 0.12 N·m allowable. The sim has no torque limit.

## 2. Gains designed for the as-built model: standing

LQR designed on the as-built model, `lqrInDeg` swept, two 100 mm-leg gaits (`results_ss24`, `results_light`).
Folders `c1_*` (6 s) and `c2_*` (gain and servo-speed margins).

| `lqrInDeg` | `results_ss24` | `results_light` |
|---|---|---|
| 2 | stands; rocking 1.75° → 0.09° | stands; 0.24° → 0.08° |
| 3 | stands; 1.55° → 0.14° | stands; 0.26° → 0.22° |
| 3.75 | stands; 1.45° → 0.93° (marginal) | stands; 0.50° → 0.46° (marginal) |
| 5 | falls 1.1 s after the balance comes on | up, but 12° swings, corrections at their limit |
| 7 | falls | up, 9–11° swings |
| 10 | falls | falls 0.85 s after the balance comes on |

(rocking = pitch peak to peak at 2–3.5 s → at 4.5–6 s)

Margins for the two usable weights, each at `k_scale` 1, 1.5 and 2 and with the true servos at 4.5, 7 and 10 Hz:

| `lqrInDeg` | Result (18 runs each) |
|---|---|
| **2** | **Stays up in all 18.** At 2× gain a small steady rocking appears (about 1° peak to peak; 4.8° with 4.5 Hz servos on `results_light`). |
| 3 | Fails at 1.5× gain on both gaits (falls or 13° swings) at every servo speed. |

**Standing choice: `lqrInDeg` 2 on `results_light`.** It has about a 2× gain margin and does not care about the servo
speed in this range. `results_light` starts with a smaller pitch swing than `results_ss24` (1.0° against 4.1°).
The installed table's weight (3.75) is too high for these legs: this is the same instability seen in §1.

## 3. Gains for walking: none found

Standard sequence (stand 4 s, walk 8 s, stop, stand 6 s, walk 7 s, stop). Folders `c3_*`, `c3lt_*`, `c3ol_*`.

| Case | Result |
|---|---|
| `results_ss24`, `lqrInDeg` 1, 1.5, 2, 3, 3.75 | all fall 2.5–8 s into the first walk, mostly sideways |
| `results_light`, `lqrInDeg` 1, 1.5, 2, 3, 3.75 | all fall 3–7 s into the first walk, sideways |
| Balance off (`k_scale` 0), both gaits | fall 1.7–1.9 s into the walk |
| Lighter legs (thigh 13 g, shin 25 g; total 323 g), both gaits, `lqrInDeg` 2, 3, 3.75 | all fall 1.8–3.4 s into the walk |
| `results_abs` | same numbers as `results_light`: the two folders hold the same gait |

So the 100 mm robot does not walk in the sim with the 1.6 s gaits, with or without the balance, at any input weight
tried, and lighter legs alone don't change that. This agrees with the project's older result ("on the 100 mm legs the
simulation falls with any controller"). The falls are mostly sideways, which the fore-aft LQR does not control: this is
a gait and mass-distribution problem, not a gain problem. That is the "C3 fails" branch of gate G2 in the spec.

## 4. What this means

1. **Standing with balance on the real robot is plausible** with a table designed for the real legs (`lqrInDeg` 2,
   `results_light`), but the sim is not yet proven against the robot (G1), so its margins are not proven either.
2. **Walking needs a design change or a different gait**, not different gains. Candidates not yet run: slower gaits for
   the 100 mm legs (`biped_rocker_analysis.m` with a longer `Tss` / `Tds`), a wider or longer double-support roll, the
   short legs in CAD, more mass low in the torso.
3. **To close G1 the robot has to be measured**, in this order: weigh the whole robot and one leg (M1); the standing
   pose with two blue chassis stickers so the camera gives the chassis pitch and the leg angles on their own (M4);
   then one recorded fall with the on-robot 100 Hz recorder (spec R1). The −7.6° lean is the first thing to explain.

## 5. Exported, not installed (2026-11-26)

The standing choice of §2 is exported as `firmware/biped_walker/gait_tables_asbuilt.h` (a second table set next to the
installed `gait_tables.h`, which is unchanged). `physics_tipover_sim` has two new export options: `exportTo` (file name)
and `exportStandOnly`.

- Same design as run `c1_light_l200_w70_k100`: slowest closed-loop pole 4.08 1/s, 6 Hz servo model in the observer.
- Standing pose: hips +8.3° / −6.0°, knees straight (the installed set stands at +14.5° / −4.6°).
- The set is marked standing only, so a firmware built with it (`GAIT_TABLES` 1) refuses `w` and `home`.
- Both builds compile and fit the Bluetooth update: 131.9 KB (installed set) and 131.0 KB (this set).
- It has passed C1 and the gain and servo-speed part of C2 only. The rest of C2 (friction, IMU offset, zero errors,
  mass, sag, pushes) is not run, and G1 is not met, so by the spec it is not yet a G2 table.

## 6. The robot fell with the balance OFF (2026-11-26, 20:46)

Hardware run `pc_controller/tests/logs_cam/stand_k0_20261126_204650` (`stand_test.py --k-scale 0`), robot on a lab table,
firmware `17f76920` with the flight recorder. Every balance correction was 0 for the whole recording.

| Time after the glide ends | Robot (recorder, 100 Hz) | Sim, same case (`m6_inst_w70_k000`) |
|---|---|---|
| rest pose | pitch +0.4° | −0.5° |
| during the glide | tips forward to +5.6° | to +3.1° |
| 0 to 0.6 s | rolls back at a steady 9°/s, nothing slows it; through 0° at 0.4 s | rocks between +2.3° and +4.7° |
| 0.7 to 1.3 s | speeds up from −4°, the roll angle grows | keeps rocking |
| 1.37 s | past 45°: fall detected, servos limp (caught by hand) | still up at 6 s |

The video shows the toes lifting and the robot pivoting over the back end of its soles. So the start pose of the installed
gait (hips +14.5° / −4.6°) can fall by itself on this robot, and the falls of 2026-11-25 were not only the controller.
The one balance-off run of 2026-11-25 did not fall, but its pitch swung between −9.6° and +5.1° for all 6 s.

**Sim cases tried for this (M7), balance off, 6 s each, folders `m7_k0_*`:**

| Case | Rest-pose pitch | Pitch after the glide | Result |
|---|---|---|---|
| Floor sloped 3° / 2° / 1° (uphill ahead, `pitchDeg` −3, −2, −1) | +8.5° / +5.6° / +2.6° | up to +13.0° / +9.6° / +6.2° | stays up |
| Level floor | −0.5° | +2.3..+4.7° | stays up |
| Floor sloped 1° / 2° / 3° (downhill ahead, `pitchDeg` 1, 2, 3) | −3.1° / −6.0° / −9.0° | down to −3.7° / −7.4° / −11.0° | stays up |
| Slippery floor, friction 0.3 and 0.2 | −0.5° | as the level floor | stays up |

- **Neither slope nor friction reproduces the fall.** The sim stays up even when it leans 11° back. The model is more
  forgiving than the robot, and what it lacks is not yet found.
- **Slope does explain the wandering rest-pose reading.** One degree of floor slope moves the rest-pose lean by about 2.9°
  (the 200 mm sole radius over the 68 mm the centre of mass sits below the hip). The readings so far (−7.6°, −4.3°, −1.7°,
  +0.4°) would need slopes of 2.4° down to none, which is more than a floor or table usually has, so slope is part of it
  at most. A centre of mass 1 mm further forward or back shifts the lean by about 0.8° in the same way.
- **Next, without risking a fall:** tilt-and-release in the rest pose with the recorder (`bb arm`): the rocking period and
  how fast it dies give the real pendulum strength, to set against the sim (period about 0.95 s). Then the leg angles
  from the camera in the start pose, for sag.

## 7. Rocking test in the rest pose: the robot is much looser than the model (2026-11-26, 22:04)

Robot locked in the rest pose (hips ±7.5°), tipped forward by hand and released; flight recorder at 100 Hz
(`pc_controller/tests/tilt_release.py`, logs `logs_cam/tilt_20261126_220420_*`). Sim: the same pose with a 0.1 s push
of 0.25 to 0.8 N each way (folders `m7_rest_push_*`). Rest reading on the robot +1.8°, in the sim −0.4°.

| Swing | Robot: rocking period | Sim: rocking period |
|---|---|---|
| ±5° | not measured (about 1 s for small rocking, 2026-11-25) | 1.10 s |
| ±9° | 1.34 to 1.44 s, losing about 6 % of the swing per half cycle | 1.10 s |
| ±12° | 1.96 s | 1.10 s |
| released from +15° | swings back to −13°, creeps on to −20°, then goes over backward (caught by hand) | not run at 15°; at ±18° it still comes back, 1.4 s |

- **In the model the restoring force is the same out to ±12.5° and only fades near ±18°. On the robot it has faded
  by ±9° and is gone by about 13° of backward lean.** That is why the start pose, which needs the body within a
  few degrees, falls on the robot and stands in the sim.
- **The sole shape is not the reason.** The print file `105-C shin and foot M2 horn (print 2).STL` has an arc of radius
  199.3 mm covering ±13.5° (93 mm), as the model assumes (spec test M3).
- **What the model lacks, most likely: play and give in the joints.** The fading starts near 6° of lean, which is
  where one foot runs off the end of its arc in the rest pose. The sim then carries the robot on the other foot with
  rigid joints. With a degree or two of play at the hips (3.5 mm at the foot per degree) the unloaded foot stays on
  the floor on its end, and the restoring force is lost. This is a hypothesis: the sim has rigid joints and cannot
  test it yet (spec tool R5, joint sag, is not built), and the play has not been measured.

## 8. Joint play is not the cause; the feet's inward tabs are the lead (2026-11-26, late)

New sim options in `physics_tipover_sim.m`: `jointPlayDeg` (backlash with friction), `jointSagDegNm` (elastic give; not
usable yet, it diverges) and `tabLoad` (share of the modelled contact stiffness that the feet's inward tabs carry).

**Joint play (folders `m8_*`).** The user measured about 2 mm of free movement at the foot. With equal play in the hip
and the knee that is 2 / (200 + 100) rad = 0.38° per joint (0.57° if it were all in the hip).

| Joint play per joint | Rocking period, the two pushes that give ±9° / ±12° without play | Balance-off stand |
|---|---|---|
| none | 1.10 s / 1.10 s | stays up |
| 0.38° (measured) | 1.08 s / 1.09 s | stays up |
| 0.76° | 1.06 s / 1.07 s | stays up |
| 1.5° | 1.01 s (swing ±7.8°) / 1.04 s (±11°) | stays up |
| 3° | 0.90 s (swing ±5.4°) / 0.96 s (±8.6°) | stays up |

Play makes the rocking slightly faster and more damped, never slower. It does not explain the robot (1.34 to 1.96 s).

**Inward tabs carrying nothing (`tabLoad` 0, folders `m9_*`, `m10_*`).** In the print file the tab is flush with the sole
but only spans the middle ±18 mm of the foot (about ±5° of the arc). The model lets it carry load like the rest of the sole.

| Rocking test, rest pose | Robot | Sim, tabs as modelled | Sim, tabs carrying nothing | Sim, tabs at 10 % |
|---|---|---|---|---|
| ±5° | about 1 s | 1.10 s | 1.10 s | 1.10 s |
| ±9° to ±11° | 1.34 to 1.44 s | 1.10 s | 1.42 s (at ±10.7°) | 1.10 s |
| larger | 1.96 s at ±11.6°; over backward from a +15° release | 1.10 s; up at ±18° | falls over (0.60 N and 0.70 N pushes) | 1.2 s at ±15°, up |

| Stand in the start pose, tabs carrying nothing | Rest pitch | Result |
|---|---|---|
| Level floor, balance off | −0.5° | stays up, rocks +2.3..+4.7° |
| Level floor, balance on at 0.5 / 0.75 / 1.0 | −0.5° | stays up, calm |
| Floor rising ahead 0.3° / 1°, balance off | +0.7° / +2.7° | stays up |
| Floor falling ahead 0.5°, balance off | −1.7° | stays up, rocks +1..+4° |
| **Floor falling ahead 1°, balance off** | −3.1° | **falls backward 1.13 s after the glide ends**, roll growing to +21° |
| **Floor falling ahead 2°, balance off** | −6.1° | **falls backward 0.80 s after the glide ends** |

- **The rocking test is reproduced** by a model whose tabs give no support: same period at small swings, the same
  slowing near ±10°, and a fall at larger swings. This test does not depend on floor slope or IMU offsets.
- **The backward fall in the start pose is reproduced when the robot leans back about 3° or more at rest**, with the
  robot's signature (steady roll-back, then speeding up, the roll angle growing). On 2026-11-25 the robot's rest
  reading was −7.6° and it fell about 0.7 s after the balance came on; the sim at −6.1° falls after 0.8 s with the balance off.
- **Not explained yet:** today's fall started from a rest reading of +0.4°, where this sim stands. Either the IMU reading
  is off by a few degrees (the Nano was re-seated today), or something else adds to it. Stickers on the chassis and the
  camera would settle that. Gate G1 is not formally met.
- **Why the tabs would not carry is not known.** The tab is a thin cantilever, and the model's legs are rigid sideways.
  Check on the robot: put its weight on one foot and see whether the tab stays flat on the table.
- A tab at 10 % of the modelled stiffness still behaves like a rigid one, so "soft" is not enough: the real tabs would
  have to carry almost nothing.

## 9. Measured: the legs give 7.5° sideways under single-foot load (2026-11-26, 23:00)

Robot stood on its left foot by hand (left leg held straight with `sa`, right leg limp and folded), tab flat on the table.

| | IMU roll |
|---|---|
| Standing on both feet, rest pose | −1.2° to −2.0° |
| Standing on the left foot only, steady for 18 s | −9.3° |

- **The chassis rolls about 7.5° toward the lifted leg.** A photo from the front shows the same: the standing leg is
  close to upright and the chassis box is tilted. The tab sits flat and carries the load, so section 8's "tabs carrying
  nothing" is not what physically happens.
- **The load doing this is small:** the torso (221 g at 43.5 mm) and the other leg (75 g at 87 mm) give about 0.16 N·m
  about the standing hip. That is roughly 0.02 N·m per degree. Where it gives (hip servo shaft, horn, the thin thigh
  plate, the knee mount) is not yet known.
- **Why it matters for the rocking test:** when one foot runs off the end of its arc, the model lifts it (at most 1.4 mm
  at 12.7° of lean). The real body only has to roll 0.9° to keep that foot on the floor, which takes almost no force at
  this stiffness. So both feet stay down, the foot that ran off its arc keeps carrying load on its end, and the
  restoring force fades from about 6°. Removing the tab support in the sim (section 8) has a similar effect, which is
  why that sim matched. **The model's legs are rigid sideways; this is the missing physics.** Not yet modelled.
- **Why it matters for walking:** in single support the lifted side drops by about 87 mm × sin 7.5° = 11 mm. The swing
  foot's ground clearance in the gaits has to be checked against that.

## 10. The sideways give in the sim (2026-11-26, about 23:45)

New option `hipRollDegNm`: each leg turns about the fore-aft axis through its hip joint by (load moment) × this value
(a spring with a 50 ms lag and a 10 ms filter on the load; without the filter it diverges). Folders `m11_*`, `m12_*`.

**Calibration, standing on one foot** (`standpose`, pose `[0 0 20 -75]`):

| `hipRollDegNm` | Chassis roll on one foot |
|---|---|
| 0 (rigid, the model so far) | 0.0° |
| 12 | 2.4° |
| 25 | 4.9° |
| **47** | **7.4°** (robot: 7.5°) |

On both feet in the rest pose the sim stands the same at every value.

**Rocking test in the rest pose with 47° per N·m, nothing else changed:**

| Swing | Robot | Sim, rigid legs | Sim, legs give sideways |
|---|---|---|---|
| ±5° | about 1 s | 1.10 s | 1.10 s |
| ±9° to ±11° | 1.34 to 1.44 s at ±9°; 1.96 s at ±11.6° | 1.10 s | 1.46 to 1.54 s at ±10° to ±11° |
| ±13° to ±17° | goes over from a +15° release | 1.10 s at ±12.5° | 1.68 to 1.84 s |
| largest push (0.70 N) | | still up at ±18° | falls over |

The measured give alone moves the sim most of the way to the robot: unchanged at small swings, slow near ±10°, and
falling at large ones. The robot is still somewhat softer (1.96 s at ±11.6° against about 1.5 s).

**Stand in the start pose with 47° per N·m:**

| Case | Result |
|---|---|
| Level floor, balance off and at 0.5 / 0.75 / 1.0 | stays up |
| Floor falling ahead 1° (rest −3.1°), balance off | rolls back to −11°, then stays leaning at about −10°; no fall |
| Floor falling ahead 2° (rest −6.1°), balance off | rolls back to −17°, then stays at about −14°; no fall |

- **Gate G1 is still not met:** the falls in the start pose are not reproduced by the linear spring (the tab-less
  sim of section 8 did fall in the sloped cases, but that is not the real mechanism).
- **Likely reason, untested:** the spring is fitted at the full one-foot load. If part of the 7.5° is free slop, the
  real leg turns more easily at small loads than this spring does, which is where the rocking and the start pose live.
  A roll-against-load measurement on the robot (one foot, with part of the weight carried by hand or a scale) would show it.
- The sim's legs were rigid sideways in every earlier study, including the walking ones. Those results need
  re-checking with this option before they are trusted for the real robot.

## 11. Supported walk on the robot: the balance loop oscillates at 30 Hz (2026-11-26, 23:44)

`first_walk.py --cycles 2 --k-scale 0.5`, robot on the table with the operator's hands around it, installed tables,
firmware `17f76920`. Logs `pc_controller/tests/logs_cam/first_walk_20261126_234440*` (video, Bluetooth log, recorder).

- **Standing, balance on at 0.5, 3 s:** stayed up (largest tilt 6.9°).
- **Walk:** fell backward and toward the lifting (right) leg 2.1 s after `w`, as the right foot came off the floor;
  fall detected at pitch −63°, roll −52°, servos limp.

What the recorder shows in the last 1.2 s before the walk got going (100 Hz):

| Signal | Size | Strongest frequency |
|---|---|---|
| Pitch rate (gyro) | ±190°/s (sd 100) | 29.8 Hz |
| Correction, left knee | −18°..+16° (sd 8.5) | 29.8 Hz |
| Correction, left hip | ±11° (sd 5.9) | 29.8 Hz |
| Corrections, right leg | under 0.6° | |
| Body pitch | −1.7°..+3.1° | 0.8 Hz |

- **The balance controller was shaking the left leg at 30 Hz while the robot "stood".** It feeds the gyro's pitch rate
  into the joint commands, and at 30 Hz that loop sustains itself. During the walk the left knee sat on its +15° limit
  and the corrections on their 25° limit.
- With the balance off (`stand_k0_20261126_204650`) the same pose showed no 30 Hz motion, so this needs the loop closed.
  The frequency is close to the 27 Hz of the unexplained servo shake seen with constant commands the same evening.
- The sim cannot show this: its body, legs and servos have no fast mode, so its balance looks calm at the same gain.
- **This, not only the tables' leg length, is a likely reason the balance has failed on the robot.** To test next:
  the same stand with the recorder at `k_scale` 0.25 and 0.5 from a quiet start, then a slower filter on the rate
  signal (`IMU_TAU` is 10 ms) or a smaller rate gain, redesigned in the sim with that filter.

## 12. The 30 Hz shake: what it is and the fix that is now installed (2026-11-27, 00:05)

**Every recording of 2026-11-26, strongest line of the gyro pitch rate between 20 and 40 Hz:**

| Situation | 20 to 40 Hz line | Corrections on the left knee (sd) |
|---|---|---|
| Rest pose, constant commands, quiet (five recordings) | 0.0 to 1.3°/s | 0 |
| Balance off, robot gliding and falling (`stand_k0_...204650`) | 9°/s at 26 to 31 Hz | 0 |
| Rest pose, constant commands, "shaking" state, held in the air | 8°/s at 32 Hz | 0 |
| Rest pose, constant commands, "shaking" state, on the table | 101°/s at 27.0 Hz | 0 |
| Balance on at 0.5, standing then walking (`first_walk_...234440`) | 68 to 89°/s at 30 Hz | 8.5 to 10.9° |

- **There is one lightly damped mode near 27 to 30 Hz in the servos and legs.** Motion excites it a little; once, it
  sustained itself with constant commands (cause still unknown, cured by a power cycle); and the balance loop drives it hard.
- **The left-leg commands at 30 Hz are the controller's own rate feedback.** The installed table's rate gains at the
  standing phase are +0.210 s (left hip) and −0.290 s (left knee). Through the 10 ms filter and `k_scale` 0.5 that
  predicts 0.049 and 0.068° per °/s; the recording gives 0.059 and 0.084. The right leg's gains are 30 times smaller,
  as recorded.

**Fix: a filter on the gyro pitch rate before the controller** (`firmware/biped_walker/RateFilter.h`; parameters
`rate_lp` 8 Hz, `notch_f` 28 Hz, `notch_q` 2.5, all live over Bluetooth, 0 = off):

| Frequency | Rate signal reaching the controller, before | With the filter | Extra lag |
|---|---|---|---|
| 1 Hz | 1.00 | 1.00 | 11° |
| 2 Hz | 0.99 | 0.99 | 22° |
| 27 Hz | 0.51 | 0.008 | |
| 28 Hz | 0.49 | 0.000 | |
| 30 Hz | 0.47 | 0.011 | |

Sim check of the lag (`rateLpHz`, `rateNotchHz`, `rateNotchQ`; folders `m13_*`; standing 8 s with a 0.35 N push at 4.5 s;
the sim has no 30 Hz mode, so this only shows the slow balance is not harmed):

| Case | No filter | 8 Hz + notch 28 Hz | 12 Hz + notch | 6 Hz only |
|---|---|---|---|---|
| Installed tables, `k_scale` 0.5: swing after the push | −7.4..+8.8° | −7.7..+9.0° | stays up | −7.9..+9.3° |
| As-built tables, `k_scale` 1 | −3.7..+6.7° | −4.3..+7.0° | stays up | −4.5..+7.1° |
| As-built tables, `k_scale` 2 | −3.1..+6.7° | −3.9..+7.1° | stays up | −4.2..+7.2° |

**Installed** over Bluetooth at 00:03: `ver biped_walker 132820 6ebace65`, same tables as before; `rate_lp 8`,
`notch_f 28`, `notch_q 2.5` read back. Rest pose after the restart: quiet (pitch-rate sd 0.22°/s), worst control tick
2.92 ms, no overruns. **Not yet tested with the balance on.** The filter does not address the shake with constant
commands; that one never involved the controller.

## 13. First stand with the filter: the shake is gone, the start pose still falls (2026-11-27, 00:06)

`stand_test.py --k-scale 0.5 --seconds 3`, firmware `6ebace65` (rate filter on), installed tables, robot on the table,
hands ready but not touching. Logs `pc_controller/tests/logs_cam/stand_k0.5_20261127_000608*`.

| Balance on at 0.5 | Before the filter (23:44) | With the filter (00:06) |
|---|---|---|
| Strongest pitch-rate line, 20 to 40 Hz | 86.6°/s at 29.8 Hz | 11.8°/s at 21.7 Hz |
| Left-knee correction | jumping ±16° at 30 Hz | smooth: 0.3, 0.9, 1.6, 1.9, 2.6, 3.1° ... |

**The filter does its job: the 30 Hz is out of the commands.** The robot still fell backward, 0.69 s after the balance
began to fade in. The recording shows why, and it is not the controller:

| Time | Pitch | Pitch rate | Balance |
|---|---|---|---|
| 0.00 s (rest pose) | −1.0° | 0 | off |
| 0.65 s (glide) | +0.7° (the peak) | −13°/s | off |
| 0.95 s (glide ends) | −1.2° | −19°/s | off |
| 1.00 s | −2.0° | −13°/s | starts to fade in |
| 1.25 s | −10.6° | −47°/s | corrections 2 to 3° |
| 1.50 s | −22.2° | −73°/s | corrections 5 to 6° |
| 1.69 s | −61° | | fall, limp |

- **The robot was already rolling backward before the balance came on.** It is the same passive fall as the
  balance-off test of section 6. The balance, at half gain and fading in over 0.5 s, was too little and too late.
- **The start pose itself is the problem.** With hips at +14.5° / −4.6° and soles covering ±13.5°, both feet are on
  their arcs only for body pitch between about +1.0° and +8.9°. The glide took the robot from −1.0° to +0.7°: it never
  got into that range, and behind it the support falls away (sections 7 to 10).
- **The standing pose of the as-built tables has far more room:** hips +8.3° / −6.0° give both feet on their arcs from
  about −5.2° to +7.5°, with the sim's rest point (+0.9°) near the middle. That set (`GAIT_TABLES` 1, standing only) is
  built and not installed. It is the next thing to try for standing.

## 14. The robot stands with the balance on (2026-11-27, 00:17 to 00:20)

Firmware `f961f401`: the as-built standing tables (`GAIT_TABLES` 1: gait `results_light`, input weight 2, standing pose
hips +8.3° / −6.0°) with the gyro rate filter (8 Hz low-pass, 28 Hz notch). Robot on the table, hands ready, not touching.
`stand_test.py`; logs `pc_controller/tests/logs_cam/stand_k0_20261127_0017*`, `stand_k0.5_20261127_001855*`, `stand_k1_20261127_001939*`.

| `k_scale` | Time | Result | Pitch while standing | Largest correction | 20 to 40 Hz line |
|---|---|---|---|---|---|
| 0 (balance off) | 4 s | **stands** | +2.0..+2.2° | 0 | not computed |
| 0.5 | 4 s | **stands** | +2.0..+2.5° | 0.5° | 0.6°/s |
| 1.0 | 5 s | **stands** | +2.1..+2.6° | 0.4° | 0.1°/s |

- Rest pose +1.5°, standing pose +2.0° to +2.6° (sim: −0.5° and +0.9°). Roll steady at +0.2°.
- With the old tables the same tests fell: balance off (section 6) and at 0.5 (section 13), and at 0.5 the commands
  shook at 30 Hz before the filter (section 11).
- Two changes went in together (pose and gains from the as-built tables; rate filter), so these runs do not say how much
  each contributes. `pset rate_lp 0` and `pset notch_f 0` would show the filter's share on this build.
- **Not yet done:** a 30 s stand, pushes and tilt-and-release with the balance on (spec F4, F5), the stand on the floor,
  and the check that `w` is refused when unlocked. Walking still has no gait for these legs.

## 15. Sim of the robot as it is now (2026-11-27, 00:30)

As-built model with everything that is on the robot or measured on it: tables `results_light` / input weight 2, the rate
filter (8 Hz, notch 28 Hz), 7 Hz servos, and the sideways give at the hips (47° per N·m). Folders `m14_now_*`, 8 s each.

| `k_scale` | Standing | After a 0.35 N push at 4.5 s | Rocking left 2 s later |
|---|---|---|---|
| 0 | stays up, +0.7° | swings −6.8..+7.9°, stays up | 14.3° peak to peak (not damped) |
| 0.5 | stays up, +0.6° | −4.2..+7.8°, stays up | 2.9° |
| 1.0 | stays up, +0.7° | −3.2..+7.9°, stays up | 1.1° |

- Sim: rest −0.5°, standing +0.7°. Robot (section 14): rest +1.5°, standing +2.1° to +2.6°. Same picture, about 2° apart.
- In the sim the balance earns its keep after a push: it damps the rocking, which the bare pose does not.
  That is the next thing to check on the robot (tilt-and-release with the balance on).

## 16. Reproduce

```powershell
cd analysis
& ".\run_asbuilt.ps1" -Installed -Scale 0,0.5,0.75,1 -Prefix m6                        # section 1
& ".\run_asbuilt.ps1" -Installed -Scale 0.5,0.75,1 -TEnd 20 -Prefix m6c -Extra ",'imuOffDeg',-7.5"
& ".\run_asbuilt.ps1" -Gait results_light -LqrIn 2,3,3.75,5,7,10 -Prefix c1            # section 2
& ".\run_asbuilt.ps1" -Gait results_light -LqrIn 2,3 -Scale 1,1.5,2 -TrueHz 4.5,7,10 -Prefix c2
& ".\run_asbuilt.ps1" -Walk -Gait results_light -LqrIn 2,3,3.75 -Prefix c3             # section 3
```

A 6 s run takes about 65 s; a walk run 3–6 min; up to 10 run in parallel. One run (`c2_light_l200_w70_k100`) produced
no summary (MATLAB did not start); the same case is `c1_light_l200_w70_k100`.

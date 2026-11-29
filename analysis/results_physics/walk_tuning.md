# Walking on the robot as built: what the sim says (2026-11-27)

**Status (afternoon): the loose-hip model walks in the physics sim.** Gait `S13` walks about 4.9 steps (216 mm in
30 s), stops and stands, with the balance on. It keeps walking with the hip give at 35 and 60 °/N·m, friction 0.4,
double gyro noise and servos at 5.5 or 9 Hz. Section 8 has the three changes that got there. Sections 1 to 6 are the
morning's record, when nothing walked. Nothing here was tried on the robot, and nothing was installed.

Model used everywhere: as built (100 + 100 mm legs, R200 soles, battery 70 mm below the hip, 371 g), servos 7 Hz,
rate filter 8 Hz + notch 28 Hz, gyro noise 0.25 °/s, firmware start sequence, and the sideways give at the hips
(47 °/N·m) unless a run says "rigid hips". Script `analysis/run_tune_walk.ps1`, scores from `analysis/score_walk.py`.

## 1. Why the gaits we had fall

1. **The weight is not over the foot.** `biped_rocker_analysis.m` plans the legs and then reports where the weight
   ends up ("Sagittal balance" line of each `results_*/results_summary.txt`). For every gait on the 100 mm legs the
   weight is 10 to 32 mm from the contact point during the swing, so the robot has to rock 9 to 27° on its sole. The
   inward tab only covers about ±21 mm of sole (±6°). The contact leaves the tab and the robot falls sideways. No
   controller setting changes that.
2. **The sideways give at the hips is not the main cause.** Batch `w5g0`: four gaits (`results_light`, `wk_b32c15`,
   `wk_b32p0`, `wk_L32`) with rigid hips, balance off and at two controller settings. All 12 fell, 1.7 to 4.6 s into
   the walk.
3. **The "roll off the toe" swing (batch `w4`, gaits `wk_L24`, `wk_L32`, `wk_E32`)** fell at the first lift-off in all
   12 runs. The lifting foot rolls onto its toe 23 mm ahead of the hip while it still carries about 60 % of the
   weight, and that tips the robot backward.

## 2. The new generator: `analysis/make_balanced_gait.m`

It plans the weight first. The planar model (masses, centres of mass, knee, sole arcs, tab extent) is exported from
the physics sim, so both use the same numbers:

```
physics_tipover_sim('modelout', tuneOpts({'revC',true,'revCLight',true,'revE',true,'revG',true,'battDrop',70}, {}, 'model_asbuilt'))
make_balanced_gait('c13L6', 'Tload',0.8,'Trock',1.2,'Tlift',0.6,'Tcarry',0.9,'Tdown',0.8,'toeM',0.005,'sag',0.013)
```

One step is: **rock** (both feet roll, half the weight on each, the weight over the middle of the two contacts),
**lift** (the rear knee folds, its floor point does not slide), **carry**, **down**, **load** (the landing foot takes
half the weight). In single support the stance leg bends a few degrees so the weight stays over its contact. The plan
allows for the drop of the unloaded side (`sag`). Output: `results_bal_<name>/viewer_data.json` (the file the sim
reads), `gait_summary.txt`, `gait.png`. Run the sim with `'standFrac', 0.5` (the standing pose is the middle of the
rock).

Typical numbers (gait `c13L6`): step 44 mm in 4.3 s, peak joint speed 253 °/s (the 0.6 s knee fold), knees −82° to
about +10° (the stance knee bends **forward** up to about 8°, which the old gaits never did; the servo allows +15°),
swing foot 7 mm above the floor after the side drop.

## 3. What the balanced gaits did in the sim

| Batch | Change | Result |
|---|---|---|
| `b1` (8 runs) | first version; rear foot leaves from the very end of its sole; knee fold 1.0 to 1.2 s | all fell forward 1.6 to 2.0 s into the walk, before the lift, with the balance off and on, and with rigid hips |
| `b2` (8) | weight shift stops 5 or 12 mm before the toe end; knee fold 0.4 or 0.6 s | balance off: fell at 2.1 to 2.3 s. Balance on: three of four gaits lift the foot and stand on one leg, then fall backward at the landing, 4.1 to 4.2 s |
| `b3` (8) | planned side drop 12, 13, 14 mm (the sim shows about 13); fold 0.4 to 0.8 s; three controller settings | all fell backward at the landing, 4.4 to 4.9 s |
| `b4` (8) | step reordered so the controller's stance leg is right during the load transfer | all fell backward at the landing, 4.5 to 5.3 s |
| `b5` (8) | planned drop 15 and 16 mm with a 4 mm heel margin; and rigid hips (planned drop 3 and 4 mm) | as built: fell backward at the landing, 4.5 to 4.7 s. Rigid hips: fell sideways at 2.0 s with the balance on (corrections up to 25°), backward at 3.8 s with it off |

## 4. What limits it

These come from reading the traces (`motion.csv`, `trace.csv`) and from a small-angle model of the legs. The limits in
(b) and (c) are my estimates from that model and from the generator's printed numbers, not separate measurements.

- **(a) A foot standing on the END of its sole cannot roll.** With both feet rolling on their arcs the robot is a
  rocking chair and settles (the weight hangs about 72 mm below the arc centre). A foot on its toe end or heel end is a
  fixed point instead. With the soft hips it keeps pushing with nearly the same force as the robot pitches, and once it
  carries more than about a third of the weight (72 mm / 200 mm) the pitch runs away. `b1` fell this way at the toe
  end, `b4` at the heel end.
- **(b) The feet leave almost no room.** The tabs overlap sideways and are 42 mm long, so the feet must be at least
  43 mm apart. With the weight balanced, the two contacts are then about 58 mm apart along the soles. The sole is
  93 mm long and the tab covers 42 mm of it. That leaves about 10 mm at lift-off and about 7 mm at landing, to share
  between "stance contact inside its tab" and "other foot inside its sole end". That is 2 to 3° of pitch.
- **(c) The side drop makes the landing early and far ahead.** A foot that must be 11 to 15 mm "short" can only be
  so with its contact 22 to 43 mm ahead of the stance contact (it comes down kneeling and rolls back to its heel).
  In the sim it touches when the plan still has it about 15 mm up. A 2 mm error in that height gave 2 to 2.5° of
  pitch, which already uses up the margin in (b).
- **(d) The balance controller is designed for one stance leg.** It keeps single support steady (pitch ±3°), and
  with it off every run falls in single support. It has no model of the two-foot phases, where the falls now happen.

## 5. Not checked

- Everything is simulation. The sideways give is a linear spring fitted to one measurement (7.5° on one foot); the
  robot may have slop instead.
- The forward knee bend of up to 8° on the stance leg has not been tried on the robot.
- The rigid-hip result in `b5` is one gait at two controller settings; the large corrections suggest the controller
  weights are wrong for that case, so it does not yet say whether stiff hips alone would be enough.

## 6. Ways forward

1. **Hardware, most effect:** shorter tabs (or longer soles). With 30 mm tabs the feet can be 32 mm apart and the
   margin in (b) grows from 7 to about 20 mm. Stiffer hips sideways remove (c).
2. **Software, uncertain:** give the lift and landing more sole margin and let the stance contact leave the tab only
   while the other foot carries more than about 40 %; plan with the accelerations (the plan is static, and the rock
   takes about as long as the robot's own rocking period); a controller designed for the two-foot phases.
3. **Before any floor walk on the robot:** none of these gaits should be installed. The standing tables
   (`GAIT_TABLES` 1, or 2 = `stand_tuning.md`) refuse `w`, and that stays right.

## 8. It walks on the loose model (batches b6 to b9, afternoon)

> **Corrected the same evening, see section 9.** The simulation lets the legs pass through each other, and in these
> walks they do: with the loose hips the swing foot goes through the standing foot's tab. The numbers below are what
> the simulation gave; they do not describe a walk the robot can do.

The sim now writes, in `motion.csv`, where each foot touches along its sole, how much of the load is on the tab, and
the floor forces on each foot. Those columns showed each of the three failures below.

| Batch | Change in `make_balanced_gait.m` | Result (balance on, `lqrInDeg` 3, `lqrArcMM` 20) |
|---|---|---|
| `b6` (8 runs) | **Landing.** The foot first touches near its heel (`touchM`), stays there while it takes load, and the loading ends 12 mm inside the heel end (`endM`). Before, its contact ran to the heel end within 0.3 s and the stance contact drifted off the back of its tab. | gets through the first landing; 7 of 8 walk 52 to 71 mm and fall sideways in the second step at 6.3 s |
| `b7` (8) | **Timing.** The two-foot part (loading, then rock) is one smooth run of the hip, not two stop-and-go moves. Peak hip acceleration 0.09 to 0.03 m/s² instead of about 0.3. | pitch stays inside about 3° (it swung ±4° before); still falls sideways at the second lift |
| `b8` (8) | **Lift.** Two speeds (`liftSplit`): the first 60 % of the knee fold quickly, the rest slowly. | **7 of 8 walk about 4.9 steps and stop standing** |
| `b9` (8) | robustness of `S13` | walks with hip give 35 and 60 °/N·m, friction 0.4, gyro noise 0.5 °/s, servos 5.5 and 9 Hz; falls with the balance at half strength (8.7 s) and off (2.2 s) |

Why the second lift tipped over in `b7` (read from one trace): the first swing foot lands about 20 mm inboard, because
the leg hangs from the leaning body. After the load transfer both legs are sprung about 3° at the hips, the feet push
sideways on the floor with about 7 % of the weight each, and both stand on their outer edges with the tabs in the air.
A lift in 0.6 s then lets the body roll toward the lifted leg at about 80 °/s, and it goes on past the tab. With the
slow second half of the lift the roll stays at 9°, which is the lean of the loose hips.

**Gait `S13`** (`make_balanced_gait('S13', 'Tcarry',0.9, 'Tdown',0.8, 'toeM',0.005, 'sag',0.015, 'endM',0.012,
'touchM',0.022, 'Tload',1.2, 'Trock',1.6, 'Tlift',1.3, 'liftSplit',[0.25 0.6])`):

- step 44 mm in 5.8 s (7.6 mm/s); peak joint speed 211 °/s; knees −82° to about +10°;
- run `b8_S13`: 216 mm in 30 s, pitch −3.1° to +5.2°, roll ±9°, heading drift 6.6° (4.7° of it in the start glide),
  foot slip 23 mm in total, 0.1° of rocking left after the stop;
- two-minute walk `b11_S13_long`: 898 mm in 123 s (about 21 steps), stays up and stops; pitch and roll the same in
  every 20 s window (−3.2° to +5.3°, ±9°); heading stays between −3.4° and −7.0° (it swings about 2° each step and does
  not build up); 67 mm of sideways drift, which is that heading over 0.9 m; foot slip 83 mm in total;
- thin spot: in single support the stance contact comes within about 1 mm of the back end of its tab;
- video: `unity/ABC_biped_anim/Recordings/sim_walk_loose.mp4`.

**How stiff or loose the hips may be** (batches `b9`, `b10`, `b12`, `b13`; `S13` unchanged, 28 s of walking each):

| Hip give [°/N·m] | 0 (rigid) | 3 | 6 | 12 | 25 | 35 | 47 (measured) | 60 | 80 |
|---|---|---|---|---|---|---|---|---|---|
| Result | walks | walks | walks | walks | walks | walks | walks | walks | falls sideways at the first lift |
| Largest roll [°] | 3.4 | 3.0 | 2.9 | 3.0 | 5.3 | 7.0 | 9.1 | 11.6 | 14.0 |
| Largest pitch [°] | 5.4 | 4.7 | 4.7 | 4.3 | 5.7 | 5.5 | 5.2 | 5.9 | 9.0 |

So the gait planned for the loose hips also walks on stiff ones, and stiffer hips (the outer hip support, 106 to 108)
should not need a new plan. Re-planning for a smaller side drop made it worse, not better: the 8.5 mm plan walks on 6
to 47 °/N·m, the 4.5 mm plan walks roughly on 12 and 25 (pitch 13 to 17°) and falls on 6 and on rigid hips, the 2 mm
plan falls on rigid hips. With a small planned drop the lifting foot presses about 6 mm into the floor while it is
planned to carry almost nothing, and the landing foot comes down almost on its final spot with no room for error.

**Firmware tables (exported; do not run them on the robot, section 9):** `firmware/biped_walker/gait_tables_walk_S13.h`
= `GAIT_TABLES` 3, from `physics_tipover_sim('export', struct(<as-built options>, 'gaitDir','results_bal_S13',
'standFrac',0.5, 'lqrOn',true, 'ctrlMode','none', 'lqrInDeg',3, 'lqrArcMM',20, 'exportTo','gait_tables_walk_S13.h'))`.
Builds to 132,860 bytes with `-DGAIT_TABLES=3`; the default build (set 1) is unchanged at 131,956 bytes. Playback
checked 2026-11-27: the firmware reads 256 samples per cycle (45 ms apart) with a cubic through the samples and
slopes; that stays within 0.19° of the sim's path (640 samples, straight lines), worst at the start of the lift. The
gain table is the same 64 phases in both.

Other gaits of `b8`: lift 1.0 s two-speed walks 245 mm (roll 9.6°); 0.9 s and 1.2 s one-speed walk but roll 12 to 15°;
1.6 s one-speed falls at the first lift (too long on the end of the sole); 2.0 s two-speed walks with 11° of pitch.

## 9. Correction: the legs pass through each other in that walk (evening)

**The simulation does not stop one leg from passing through the other.** Its summary has a line for this
("Side clearance ... leg to leg"), and it read about −37 mm in every balanced-gait run. `score_walk.py` does not read
that line and neither did I, so section 8 reported a walk without checking that the robot's legs could do it. It was
found when the tables were about to be tried on the robot.

**New check: `analysis/check_leg_contact.py <run>`.** It takes the motion the simulation produced (`motion.csv`: joint
angles and the sideways turn of each leg at its hip), places the surface points of both legs
(`results_physics/model_asbuilt/leg_samples.mat`, written by `'modelout'`) and reports the smallest gap and how often
one leg is inside the other. The old summary line uses the planned angles with rigid hips only.

| Run (`S13`, 28 s of walking) | Hip give [°/N·m] | Legs inside each other, one foot off the floor | Both feet loaded |
|---|---|---|---|
| `b13_S13_rigid` | 0 | never | 26 % of that time |
| `b12_S13_give6` | 6 | never | 13 % |
| `b12_S13_give12` | 12 | never | 13 % |
| `b10_S13_give25` | 25 | 29 % of that time | 49 % |
| `b8_S13` | 47 (measured) | 81 % | 92 % |
| `b11_S13_long` (two minutes) | 47 | 81 % | 94 % |

**Why, with the loose hips.** Each foot's inward tab ends 19.4 mm past the body midline; the inner edge of the other
foot is 31 mm from the midline, so tab and foot are 11.6 mm apart sideways when the hips are rigid. In the loose-hip
runs each leg turns inward by up to 9° at its hip (the robot measured 7.5° standing on one foot), which moves a foot
26 mm inward at 7.5°. The standing foot's tab is then under the swing foot, and the swing foot's toe is carried only
3.7 mm above the floor. Picture of one such moment: `results_physics/b8_S13/leg_contact.png`.

**Why, with stiff hips.** Only at the two-foot phases: the step is 44 mm and a tab is 41.6 mm long, so the two tabs
stand nose to tail 2.4 mm apart, and the landing foot comes down that close to the other tab. Landing errors of a few
mm put them into each other.

**What this changes.**

- `S13` is not a gait for the robot as it is. The standing tables are back on the Nano (set 1, `6ad5f570`). Set 3 was
  on it for 15 minutes, locked and out of the carrier; nothing was run.
- The stiffness table in section 8 holds only for the rows without contact: with hips of 12 °/N·m or stiffer the single
  support is clear and only the landings touch. So the outer hip support (106 to 108, 104-D) is needed before any
  walking test, not just helpful. Target: 12 °/N·m or stiffer, which is a lean of 2° or less standing on one foot
  (it was 7.5°). Measure it after fitting.
- A longer step gives the tabs room at the landing but takes it from the lift: the stance contact must still be on its
  tab when the other foot lifts. `make_balanced_gait` with `S13`'s settings: 44 mm leaves 4.6 mm there, 46 mm 1.9 mm,
  47 mm 0.5 mm, 50 mm −3.6 mm. Batch `b14` (below) tries 46 and 47 mm on hips of 0, 6 and 12 °/N·m.
- Shorter tabs (section 6, item 1) would give room at both ends. That is a new shin rev and a team decision.
- Every walking run is now checked with `check_leg_contact.py` before it is called a walk.

**Batch `b14`: 46 and 47 mm steps on stiff hips** (`S13`'s other settings, 28 s of walking, about 4.9 steps). All
six walk and stop standing, and none has one leg inside the other during single support.

| Run | Step [mm] | Hip give [°/N·m] | Distance [mm] | Pitch / roll [°] | Smallest gap between the legs [mm] | Legs inside each other |
|---|---|---|---|---|---|---|
| `b14_d46_rigid` | 46 | 0 | 223 | 5.8 / 3.1 | 1.1 | 2 % of the two-foot time |
| `b14_d46_give6` | 46 | 6 | 236 | 4.7 / 2.7 | 2.1 | never |
| `b14_d46_give12` | 46 | 12 | 237 | 4.2 / 2.8 | 2.1 | never |
| `b14_d47_rigid` | 47 | 0 | 234 | 6.0 / 3.0 | 2.5 | never |
| `b14_d47_give6` | 47 | 6 | 243 | 4.8 / 2.6 | 3.5 | never |
| `b14_d47_give12` | 47 | 12 | 243 | 4.2 / 2.7 | 2.4 | never |

The gaps are still small: the check's points are 3 mm apart, so 2 to 3.5 mm reads as "about touching". The legs are
within 5 mm of each other for about half of each run (the tabs nose to tail in every two-foot phase). So 47 mm is the
better of the two, and it is thin at both ends: 0.5 mm of planned margin on the standing foot's tab at the lift, a
few mm between the tabs at the landing. Hips looser than 12 °/N·m, a two-minute walk and the robustness set of `b9`
were run the next day: section 9.2. Peak servo torque in these runs: hip 0.11 to 0.24 N·m, knee 0.09 to 0.14 N·m.

### 9.1 A step-over gait on the loose hips (user request, evening): it cannot be done with these feet

**Shape first: `analysis/swing_pass_map.py`.** No dynamics and no gait: the robot stands on one leg, leans toward the
lifted leg by a given angle, and the swing leg is put in every hip and knee pose on a 3° grid. For each pose it finds
the gap to the standing leg, the battery with its bracket, the chassis and the floor, then the best route from "swing
foot behind" to "swing foot ahead" (`results_physics/model_asbuilt/swing_pass_map.png`, `..._knee110.png`).

| Lean on one foot [°] | 0 | 1 | 2 | 3 | 4 | 5 | 6 | 7.5 (measured) |
|---|---|---|---|---|---|---|---|---|
| Smallest gap on the best way past [mm] | 13.5 | 10.8 | 8.1 | 5.3 | 2.7 | 0.9 | 0.6 | 0.5 |

- The gap closes by 2.7 mm per degree of lean and is gone at 5°. Five standing-leg poses give the same numbers within
  0.3 mm. Folding the knee to the firmware limit (−110°; the horns as fitted allow −85.5°) changes nothing at 7.5°
  (0.9 mm).
- At a lean of 5° or more there is also no clean place to put the foot down or pick it up nearer than about 57 mm
  behind and 63 mm ahead of the standing foot: closer, the tab of one foot is under the other foot. The balanced
  handover works to about 47 mm.
- What blocks: each tab ends 19.4 mm past the midline so that it reaches under the leaning body, and that is the
  lane the other leg has to swing through. A leg has no sideways joint to go around it.

**Then the attempt, batch `b15`, hips at the measured 47 °/N·m** (knee fold 85°, foot carried 11 mm higher; 28 s):

| Run | Step [mm] | Result | Legs inside each other, one foot off the floor | Both feet loaded |
|---|---|---|---|---|
| `b15_d47` (plain 47 mm gait, for comparison) | 47 | walks 230 mm, stops | 71 % of that time | 91 % |
| `b15_so47` | 47 | walks 231 mm, stops, roll 9° | 43 % | 92 % |
| `b15_so55` | 55 | falls sideways 1.7 s into the walk (first lift) | – | – |
| `b15_so60` | 60 | falls sideways 1.8 s into the walk (first lift) | – | – |

Lifting the foot higher halves the overlap in the air and leaves the rest: the tab still has to pass the standing
shin, and the foot still comes down on the other tab. Steps long enough to land clear of the tab leave the standing
foot's contact 8 to 11 mm off its tab when the other foot lifts, and the robot rolls over. (64 mm does not solve in the
generator.)

**So on the loose hips nothing walks without the legs touching, and the limit is the lean, not the gait.** From the
table: 3° of lean leaves about 5 mm, 2° about 8 mm. With the measured spring that is 19 and 12.5 °/N·m, which agrees
with the simulated walks (12 passes, 25 fails).

**Also seen in the summaries and not examined:** the peak servo torque the `S13` runs needed is 0.25 N·m at the hip
and 0.17 N·m at the knee, against the 0.12 N·m the summary calls allowable.

### 9.2 The 47 mm gait on stiff hips: two-minute walk and robustness set (2026-11-28, user request)

Gait `S13d47` (`S13` with `'D',0.047`), same controller (`lqrInDeg` 3, `lqrArcMM` 20), on rigid hips and on hips of
12 °/N·m. Every run went through `check_leg_contact.py`.

**Two-minute walks (batch `b17`, 122.7 s of walking, about 21 steps).** Both stay up and stop standing.

| Run | Hip give [°/N·m] | Distance [mm] | Sideways drift [mm] | Heading drift [°] | Pitch [°] | Roll [°] | Foot slip [mm] | Smallest gap between the legs [mm] | Legs inside each other |
|---|---|---|---|---|---|---|---|---|---|
| `b17_long_rigid` | 0 | 987 | −86 | −6.3 | −3.1 to +6.1 | ±3.1 | 55 | 2.5 | never |
| `b17_long_give12` | 12 | 1014 | −62 | −3.8 | −3.2 to +4.2 | ±2.7 | 60 | 2.3 | never |

The legs are within 5 mm of each other for 18 % of the rigid run and 45 % of the 12 °/N·m run (the tabs nose to tail
in every two-foot phase).

**Robustness (batch `b16`, 28 s of walking each, about 5 steps).**

| Variation | Rigid hips | Hips of 12 °/N·m |
|---|---|---|
| servos 5.5 Hz | walks 234 mm, pitch 6.1°, roll 3.1°, gap 2.3 mm | walks 243 mm, pitch 4.2°, roll 2.8°, gap 2.6 mm |
| servos 9 Hz | walks 236 mm, 6.2°, 2.9°, gap 2.5 mm | walks 243 mm, 4.2°, 2.7°, gap 2.3 mm |
| floor friction 0.4 | walks 234 mm, 6.1°, 3.0°, gap 2.5 mm | walks 243 mm, 4.2°, 2.7°, gap 2.6 mm |
| gyro noise 0.5 °/s | walks 234 mm, 6.1°, 3.0°, gap 2.4 mm | walks 243 mm, 4.2°, 2.7°, gap 2.5 mm |
| balance at half strength | falls forward 7.3 s into the walk | falls backward 7.8 s into the walk |
| balance off | falls backward 2.5 s into the walk | falls backward 2.6 s into the walk |

In the eight runs that walk the legs are never inside each other (0 shared cells, single and double support). `S13`
on the loose model also fell with the balance at half strength and off (`b9`), so that is the gait family, not the
longer step.

**Looser hips with the 47 mm step (also `b16`).** Both walk and stop, and both fail the contact check:

| Run | Hip give [°/N·m] | Roll [°] | Smallest gap [mm] | Legs inside each other, one foot off the floor | Both feet loaded |
|---|---|---|---|---|---|
| `b16_give18` | 18 | 3.9 | 0.5 | 2 % of that time | 5 % |
| `b16_give25` | 25 | 5.1 | 0.1 | 27 % | 43 % |

So this gait needs hips of about 12 °/N·m or stiffer (a lean of 2° or less standing on one foot).

**Servo torque: the peaks are spikes of a few ms when a foot touches down (examined the same day, below).** Peak
torque the motion needed, as the summaries print it (0.12 N·m allowable; the sim does not limit it):

| | rigid: hip / knee [N·m] | 12 °/N·m: hip / knee [N·m] |
|---|---|---|
| long walk | 0.26 / 0.16 | 0.12 / 0.10 |
| servos 5.5 Hz | 0.20 / 0.14 | 0.11 / 0.08 |
| servos 9 Hz | 0.33 / 0.23 | 0.17 / 0.14 |
| friction 0.4 | 0.18 / 0.12 | 0.10 / 0.10 |
| gyro noise 0.5 °/s | 0.25 / 0.15 | 0.11 / 0.10 |

The `'startstop'` mode now writes `torque.csv` (all four joints at the log's 1 kHz), and
`analysis/check_servo_torque.py <run> [--plot]` reads it. The limits are those of the sizing analysis
(`biped_rocker_analysis.m`): stall 0.275 N·m (2.8 kg·cm, the rating used there, not measured on these servos) and
allowable = stall / 2.28 = 0.120 N·m. Batch `b18`, the 47 mm gait again, 28 s of walking, all walk as before:

| Run | Peak [N·m] | Peak of the 50 ms average | of the 100 ms average | rms over the walk | Time above the allowable | Longest stretch above it | Above stall |
|---|---|---|---|---|---|---|---|
| `b18_rigid` | 0.22 hip, 0.13 knee | 0.080 | 0.076 | 0.029 | 0.1 % | 6 ms | never |
| `b18_rigid_noise0` (no gyro noise) | 0.27 hip, 0.16 knee | 0.083 | 0.076 | 0.029 | 0.1 % | 6 ms | never |
| `b18_rigid_servo9` | 0.33 hip, 0.23 knee | 0.087 | 0.076 | 0.031 | 0.2 % | 7 ms | 5 times, 2 ms at most |
| `b18_give12` | 0.11 hip, 0.10 knee | 0.070 | 0.067 | 0.027 | never | – | never |
| `b18_give12_servo9` | 0.17 hip, 0.14 knee | 0.077 | 0.070 | 0.027 | 0.1 % | 8 ms | never |

- Every stretch above the allowable lasts 1 to 8 ms. With rigid hips they sit within 20 ms of a foot touching down
  (the floor contact in the sim is stiff, and the torque comes from differentiating the logged motion twice). In
  `b18_give12_servo9` they come once a step with both feet loaded, 1.74 s after the landing, in both hips at once.
- Such a spike cannot move a joint: 0.06 N·m over stall for 3 ms on a leg of about 1e-3 kg·m² is 0.03° of joint angle.
- What the servo has to hold: the 100 ms average peaks at 0.076 N·m (63 % of the allowable, 28 % of stall) and the rms
  over the walk is 0.03 N·m (11 % of stall). The largest held load is the standing knee.
- The printed peak scatters between runs on rigid hips with 7 Hz servos: 0.22 (`b18_rigid`), 0.27 (the same without
  gyro noise), 0.18 (`b16_r_mu04`), 0.25 (`b16_r_noise05`), 0.26 (`b17_long_rigid`). The averages do not: the 50 ms
  average peaks at 0.070 to 0.087 N·m in all five `b18` runs.
- The fine ripple in single support is 50 Hz, the servo refresh, 0.02 to 0.05 N·m peak to peak.
- Plot: `results_physics/b18_rigid_servo9/servo_torque.png` (and one in each `b18` folder).

So the torque is not a limit for this gait in the sim. Not covered: the two-minute walks (no `torque.csv`, run before
the change), a servo model with a torque limit, the real servo's stall torque at the carrier's supply voltage.

**Not checked:** anything on the robot; the stiffness the hip supports give; the summary's own
"side clearance, leg to leg" line, which reads either +11 or about −33 mm in runs of the same gait and is not used.
No tables are exported for this gait.

## 10. Gains for the robot with the hip and knee supports (2026-11-28, user request)

**Model.** The supports as point masses (new sim option `addMass`, rows from `analysis/support_masses.m`, written by
`make_support_masses.py` from the trial assembly's part STLs): torso +23.3 g, each thigh +13.4 g, each shin +0.9 g,
371 g -> 423 g. The thighs stay where the old model has them (2 mm further in than on the robot). Gait `S13d47s` =
`S13d47`'s settings planned on that model (`'model','model_supports'`): tab margin at lift-off 3.6 mm (was 0.5).
Runs: `run_tune_walk.ps1 ... -Extra ",'addMass',support_masses()"`, 28 s of walking, hips 12 deg/N m unless said.

**Sweeps `c1`, `c2`: input weight (`lqrInDeg`) x contact weight (`lqrArcMM`).** Largest pitch / largest correction;
"touch" = the foot tabs inside each other for about 1 % of the two-foot time (`check_leg_contact.py`).

| `lqrInDeg` | arc 10 | 20 | 30 | 40 | 50 |
|---|---|---|---|---|---|
| 2 | 4.5 / 5.1 | falls 14 s | falls 20 s | | |
| 3 | 4.0 / 6.3 | 4.1 / 4.8 (used so far) | 4.1 / 4.3 | | |
| 4 | 3.6 / 7.8 | 3.5 / 5.5 | 3.6 / 4.8 | 3.6 / 4.6 | 3.6 / 4.5 |
| 5 | | | **3.1 / 5.7** | 3.1 / 5.2 | 3.1 / 5.1, touch |
| 6 | | | 2.7 / 6.6 | 2.7 / 6.1, touch | 2.7 / 5.8, touch |

The input weight sets how tightly the pitch is held; the contact weight makes the corrections smaller and slower but
the feet land less exactly, so the gap between the tabs shrinks (2.6 mm at 4 / 30, 2.2 at 5 / 30, 1.2 at 6 / 50).

**Margins (`c3`, `c4`).** A = 3 / 20, B = 4 / 30, C = 5 / 30.

| Test | A | B | C |
|---|---|---|---|
| balance x 0.5 | falls 7.6 s | falls 13.8 s | walks, pitch 4.1 |
| balance x 0.75 | walks, 4.4 | walks, 4.0 | walks, 3.5 |
| balance x 1.25 | | | walks, 2.7 |
| balance x 1.5 | walks, 3.5 | walks, 2.9 | walks, 2.4 (corrections 7.3 deg) |
| servos 5.5 Hz / 9 Hz | walks / - | walks / - | walks / walks |
| gyro noise 0.5 deg/s, friction 0.4 | | | walks, walks |
| hips 6 deg/N m | | | walks, pitch 3.6, no contact |
| hips 25 deg/N m | | | walks, but legs inside each other 28 % / 46 % |
| rigid hips | pitch 6.3, touch 1 % | pitch 5.7, touch 2 % | pitch 5.5, touch 5 % |
| balance off | | | falls 3.1 s |
| standing, 0.35 N push | swing 7.7 deg, settles 2.2 s | | swing 4.7 deg, settles 1.0 s |

**Pick: `lqrInDeg` 5, `lqrArcMM` 30** for hips of about 6 to 12 deg/N m. It is the first setting that still walks with
the balance at half strength, holds the pitch tightest and settles a standing push in half the time. Its cost: larger
corrections (5.7 deg against 4.8) and twice the gyro noise passed into the joints standing still (2.4 against 1.2 deg/s
rms).

**What the gains do not fix.** Rigid hips: every setting walks with about 6 deg of pitch and the tabs touching; the gait
plans a 15 mm sag of the unloaded side, which rigid hips do not have, so the gait needs re-planning with a small sag
there. Hips of 25 deg/N m and looser: the legs go through each other, as before (section 9). Which case applies is
decided by the one-foot lean of the robot with all supports fitted (about 2 deg = 12 deg/N m).
Not done: tables exported, anything on the robot, a two-minute walk with C.

## 7. Files

- `analysis/make_balanced_gait.m`, `analysis/run_tune_walk.ps1`, `analysis/score_walk.py`, `analysis/tuneOpts.m`
- `analysis/physics_tipover_sim.m`: new mode `'modelout'` (also writes `leg_samples.mat`)
- `analysis/check_leg_contact.py`: do the legs touch in a simulated walk (section 9)
- `analysis/swing_pass_map.py`: can the swing foot get past the standing leg at all (section 9.1)
- `analysis/check_servo_torque.py`: how large and how long the servo torque peaks are (section 9.2; needs `torque.csv`)
- `analysis/biped_rocker_analysis.m`, `analysis/make_walk_gaits.m`: the "roll off, carry, set down" swing
  (`cfg.swing = 'lift'`), kept for the record; it does not walk
- Gaits: `analysis/results_bal_*` (balanced), `analysis/results_wk_*` (earlier tries)
- Runs: `analysis/results_physics/w1_* … w5g0_*`, `b1_* … b5_*`, each with `physics_summary.txt`, `trace.csv`,
  `motion.csv`

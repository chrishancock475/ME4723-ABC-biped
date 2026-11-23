# Rest pose: lowest-power stable standing pose without interference (2026-11-23)

The pose the robot holds when balance is off (LOCKED at start-up, after Reset, the app's Rest button). The firmware's
`REST_POSE_Q_DEG` in `config.h` (params `rp_lh` .. `rp_rk`). Sim mode `physics_tipover_sim('standpose', ...)`,
sweep script `run_stand_sweep.ps1`. Model: the printed 100 mm legs (104/105), rev G/J chassis, battery 70 mm below the hip.
No balance control: the servos hold fixed angles.

**Chosen: q = [left hip +7.5, left knee 0, right hip -7.5, right knee 0] deg** (straight legs, symmetric split).

## Why it uses so little power
The rocker soles are arcs of radius 200 mm centred on the hip. With straight legs each foot touches the floor right under
the hip, so the ground force passes through the hip axis: almost no hip torque, and the knee only carries
(load x thigh length x sin(split)). Bent knees or bigger splits cost more. Feet side by side (0 deg) would be ~0 torque,
but the feet's inward tabs overlap by 39 mm there.

## Results (holding torque = mean |servo torque| over the last second, standing still)

| Pose (hips, knees 0) | Feet (closest 3D gap) | Holding torque, sum of 4 servos | Stands / fore-aft push / side push (0.1 x weight, 0.1 s) |
|---|---|---|---|
| ±0 | tabs overlap 39 mm | 0.003 N m | up / up / up |
| ±2 .. ±6 | tabs overlap; touch at ±6 (0.2 mm) | 0.017 .. 0.065 | up |
| ±6.5 | 3.5 mm | | |
| ±7 | 6.9 mm | 0.074 | up / up / up |
| **±7.5** | **10.4 mm** | **0.082** | **up (tilt 0.6) / up (7.8 deg) / up** |
| ±8 | 11.4 mm | 0.089 | up |
| ±10 / ±12 | 11+ mm | 0.107 / 0.130 | up |
| walking start pose (+14.5 / −4.6, the old hold pose) | 11.5 mm side gap | 0.103 | up / up (11.2 deg) / up |

±7.5 keeps 10 mm between the tabs, so about 1 deg of servo error per leg still leaves clearance, at 20% less holding torque
than the old hold pose. Leg to battery 30.9 mm, leg to chassis bottom 9 mm.

**Glide between the rest pose and the walking start pose** (1 s, min-jerk, balance off, as the firmware does on Unlock / Rest):
stays up both ways, tilt 4.3 / 3.6 deg, 1.1 mm foot slip, peak torque hip 0.032 / knee 0.045 N m (allowable 0.120).

## CAD check with every screw and nut
`analysis/cad/pose_revJ_rest.ps1` -> `new_parts/walker assy revJ rest pose.SLDASM` (log `pose_revJ_rest_log.txt`): each whole
leg (links, knee servo, horns, horn and tab screws and nuts) turned ±7.5 deg about the hip axis. The 6.6 cm3 foot-tab
overlap of the legs-straight-down assembly is gone; what is left is the expected (horn screws in the solid servo
splines, 0.004 cm3 each) and the known board items (XT30 envelope, Nano header seats).
Gotcha: in the team assembly the right thigh, shin and knee servo are MIRRORED components; they follow the left ones
whatever transform is set, so the script adds free copies for the right leg in the pose file.

## Not covered
The sim-only short legs (75 + 75 mm) were not swept; the pose is for the printed 100 mm legs.

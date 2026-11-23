# Saved LQR design (for later verification)

This is the gain-scheduled LQR that the firmware (`firmware/biped_walker/gait_tables.h`) runs, for the short light-leg design and the `results_short_ss24` gait.

**Regenerate it** from `analysis/` in MATLAB:
```matlab
physics_tipover_sim('savelqr', struct('gaitDir','results_short_ss24','legScale',0.75,'kneeAtHip',true, ...
  'thighMass',0.013,'shinMass',0.0225,'battDrop',110,'ctrlMode','none','lqrOn',true,'lqrInDeg',5, ...
  'ctrlHz',200,'pwmHz',50,'quantDeg',0.1,'tag','lqr_gains'))
```

## Files

| File | Contents |
|---|---|
| `lqr_gains.mat` | Struct `lqr` (see the field table below) |
| `lqr_gains.csv` | The gains as a table: one row per phase and joint, 10 gain columns (64 × 4 rows) |
| `lqr_poles.csv` | Per phase: stance leg, largest closed-loop pole real part, slowest decay rate |
| `gait_tables_snapshot.h` | Copy of the firmware table at the time of saving |
| `physics_summary.txt` | Model report and the mean IMU gains of the stance and swing legs |

Fields of `lqr` in `lqr_gains.mat`:

| Field | Size | Meaning |
|---|---|---|
| `K` | 4 × 10 × 64 | Gains |
| `tau` | 64 | Gait phase time of each gain |
| `A`, `B` | 10 × 10, 10 × 4, per phase | Linearised planar models |
| `Q`, `R` | per phase | LQR weights |
| `closedLoopEig` | per phase | Closed-loop poles |
| `stanceLeg` | per phase | Which leg the model rolls on |
| `d0` | per phase | Affine drift term the LQR design dropped |
| `planThd`, `planThdd` | per phase | Plan joint rates and accelerations |
| `options` | struct | Simulation options that produced the design |
| `law` | text | Control law in words |

## Control law

```
du = -K(:,:,i) * x
x  = [pitch; pitch rate; th - plan (4); thd - plan (4)]
```
- **Units:** radians and rad/s, in the simulation's joint coordinates `th`.
- **Joint order:** Lhip, Lknee, Rhip, Rknee.
- **Sign:** pitch > 0 means the torso leans forward.
- **Joint-convention conversion:** team convention q = TH_CAD − th.
- **Phase selection:** `i` is the nearest of 64 phases over the 3.2 s gait cycle.
- **Limit:** `du` is clamped to ±25°.

## Checks done when saving (2026-11-10)

- **Stability when frozen:** every phase is stable with its phase frozen. The slowest decay is 6.68 1/s and |K| ranges from 1.65 to 2.07.
- **Match with the firmware:** `lqr_gains.csv` matches `firmware/biped_walker/gait_tables.h` to its 5-decimal rounding (max difference 5.0e-6).
- **Linear time-varying check:** in the model that includes the gait's drift, the 50 Hz servo refresh and the firmware's servo observer (`pid_design.m`), the LQR stays bounded. Torso pitch peaks at 14.6°; the full physics simulation gives −21° to +11°.

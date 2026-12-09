# Self-motion predictor for the one-leg shake (2026-12-05)

The standing knee shakes at 4.6 to 7.3 Hz while one foot carries the robot. Notch filters moved the shake and did not
remove it. These scripts find why from the flight recordings and test a model-based fix before it went into the firmware
(`pred_c`, `pred_ms`; `firmware/biped_walker/Gait.h`, `Balance::selfMotion`).

## What the recordings show

| Recording | Leg | Notch | Shake | Robot: pitch rate per degree of knee correction | Controller (rebuilt from the firmware) | Loop gain |
|---|---|---|---|---|---|---|
| 2026-11-30 15:01 | left | 28 Hz | 4.64 Hz | 5.1 /s at +63° | 0.171 s at −63° | 0.87 at 0° |
| 2026-12-01 22:15 | left | 28 Hz | 5.50 Hz | 7.5 /s at +74° | 0.162 s at −75° | 1.21 at −1° |
| 2026-12-03 17:25, 17:27 | left | 5.45 Hz | 6.83 Hz | 10.3 /s at +44° | 0.095 s at −47° | 0.97 at −3° |
| 2026-12-04 09:45, 2026-12-05 18:15, 18:40, 18:45 | right | 5.45 Hz | 7.2 Hz | 9.8 /s at +57° | 0.102 s at −57° | 1.00 at −1° |

- The loop gain is 1 at phase 0 in every case: the shake is the balance loop feeding itself. `k_scale` 0.75 is assumed
  for the two oldest rows.
- The robot's side of the loop is quick. As a pitch angle it is about 0.21 of the knee correction, about 14 ms late,
  from 4.6 to 7.3 Hz. That is the chassis reacting to the moving leg, not the slow rocking (period 1.4 s).
- A notch changes the controller's phase, so the shake moves to the frequency where the phase is 0 again.

## The fix

The firmware predicts the pitch its own correction is about to cause, `pred_c` × (standing knee's correction, `pred_ms`
ago), and takes that and its rate out of the IMU pitch and rate before the filters. The balance then answers only motion
it did not cause.

## Model results (`robustness.py`)

- Robot model: slow rocker plus the fitted quick part, made livelier than fitted (0.25) so that it shakes by itself.
- Without the predictor the knee runs to its limits. With `pred_c` 0.08 to 0.30 and `pred_ms` 0 to 14 the knee stays
  within 1.2° peak to peak (gyro noise 3°/s rms).
- Too late is the bad side: `pred_ms` 30 shakes at every `pred_c`; 20 shakes from `pred_c` 0.25 up.
- It also holds with the notch back at 28 Hz, `k_scale` 1.0, a robot delay of 8 or 25 ms and a quick part of 0.15 to 0.35.
- A 2° push dies out about as fast as now (pitch 0.56° peak to peak after 2 s against 0.47°); `k_knee` 0.5 leaves 1.39°.

## Limits

- The robot model is fitted to four frequencies between 4.6 and 7.3 Hz. Outside that band it is a guess.
- Hip and knee always moved together in the recordings (hip 0.35 of the knee, opposite), so `pred_c` is for the pair.
- Not tried on the robot (2026-12-05).

## Files

- `phasors.py`: amplitude and phase at the shake frequency in one recording.
- `plant_points.py`: the robot's response at the shake frequency, one line per recording with a clear shake.
- `ctrl_resp.py`: the firmware controller rebuilt in Python, its response and the loop gain at those points.
- `loop_sim.py`: the closed loop with the fitted robot model, with and without the predictor.
- `robustness.py`: the predictor with wrong settings and on robots that differ from the fit.

Run from this folder: `python plant_points.py "../../pc_controller/tests/logs_cam/*_bb.csv"`, `python ctrl_resp.py`,
`python robustness.py`.

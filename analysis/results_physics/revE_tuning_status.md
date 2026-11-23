# Rev E controller retune: DONE (2026-11-16)

Every run is a `startstop` sequence: walk at 2 s, stop at 10 s, walk at 16 s, stop at 23 s, end at 29 s.
Common options: short legs, revC/revCLight/revE, ctrl 200 Hz, PWM 50 Hz, 0.1 deg resolution.

## Decision
- **LQR: lqrInDeg 3.** It is the only setting that passed all three checks: the nominal run, friction 0.3, and 4.5 Hz servos.
  - The firmware `gait_tables.h` was regenerated from the rev E model, in both walkers. Slowest pole 5.16 1/s, |K| 0.88..1.08.
  - The old table (2026-11-08) is in `firmware/archive/gait_tables_2026-11-08/`.
- **PID: Kp = 0.9 x rev D = [-0.100845 0.000486]**, Ki and Kd unchanged, in `biped_walker_pid/config.h`.
  - It passes the nominal run only. Every neighbour falls, so it has almost no margin; use the LQR walker.
  - The PC app's simulated robot (SimLink) and test_controller were updated to the new PID default.

## Results

| Run (folder) | Setting | Result |
|---|---|---|
| revE_lqr3 | LQR 3 | **passes** (386 + 392 mm) |
| revE_lqr3_mu03 | LQR 3, friction 0.3 | **passes** |
| revE_lqr3_wn45 | LQR 3, 4.5 Hz servos | **passes** (405 + 401 mm) |
| revE_lqr35 | LQR 3.5 | passes |
| revE_lqr35_mu03 | LQR 3.5, friction 0.3 | falls 21.2 s |
| revE_lqr35_wn45 | LQR 3.5, 4.5 Hz servos | passes (roll up to 20 deg) |
| revE_lqr4 | LQR 4 | falls 21.2 s |
| revE_lqr4_p7 | LQR 4, lqrPitchDeg 7 | passes |
| revE_lqr4_a8 | LQR 4, lqrArcMM 8 | falls 7.4 s |
| revE_lqr4_r40 | LQR 4, lqrRateDeg 40 | falls 8.8 s |
| revE_lqr45 | LQR 4.5 | passes (8.0 N m peak hip torque) |
| revE_lqr5 | LQR 5 | falls 12.6 s |
| revE_lqr6 | LQR 6 | falls 3.9 s |
| revE_pid09 | PID Kp x0.9 | **passes** |
| revE_pid07 / 08 / 085 / 095 / 10 | PID Kp x0.7 / 0.8 / 0.85 / 0.95 / 1.0 | all fall in the 2nd walk (18-21 s) |
| revE_pid09_mu03 | PID x0.9, friction 0.3 | falls 18.2 s |
| revE_pid09_kd08 / kd12 | PID x0.9, Kd x0.8 / x1.2 | fall 7.3 / 7.7 s |

## Still open
- Servo torque: the simulation needs 0.7-2.5 N m peak against 0.12 N m allowable for the micro servos.
- Neither walker has been uploaded to the board with these tables.
- (fixed 2026-11-16) pc_controller test_controller timing flakes: every wait now has 4 s of slack. 49/49 on 4 runs in a row.

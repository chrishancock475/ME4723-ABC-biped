// tables.h - which generated gait plan + LQR gain set this build uses. Pick it with GAIT_TABLES in config.h
// (or -DGAIT_TABLES=1 on the compiler line). Every file here is written by physics_tipover_sim('export', ...).
//   0  gait_tables.h          the set the robot ran from 2026-11-20 to 2026-11-26. DESIGNED FOR THE SIM-ONLY SHORT LEGS (75 mm,
//                             legScale 0.75): on the printed 100 mm legs its balance is too stiff (wobble that grows at
//                             k_scale 1, analysis/results_physics/asbuilt_100mm_legs.md).
//   1  gait_tables_asbuilt.h  DEFAULT, on the robot since 2026-11-27. Designed on the robot as built (100 mm legs, knee servos on the thighs), input weight 2,
//                             gait results_light. STANDING ONLY: no gait walks on these legs in the simulation yet, so
//                             this set makes the firmware refuse w and home (TABLES_STANDING_ONLY).
//   2  gait_tables_asbuilt_smooth.h  the same model and standing pose as 1, gains re-tuned in the simulation for smoother
//                             joint motion (input weight 3, contact weight 20 mm; analysis/results_physics/stand_tuning.md).
//                             Standing only. NOT yet tried on the robot (2026-11-27).
//   3  gait_tables_walk_S13.h  WALKING set for the robot as built: balanced gait S13 (analysis/make_balanced_gait.m, 44 mm steps,
//                             5.8 s each) with gains input weight 3, contact weight 20 mm. DO NOT RUN IT ON THE ROBOT: it walks in
//                             the physics simulation, but that simulation lets the legs pass through each other, and in this walk
//                             the swing foot goes through the standing foot's inward tab when the hips are as loose as measured
//                             (analysis/check_leg_contact.py; analysis/results_physics/walk_tuning.md section 9). The stance knee
//                             bends up to about 10 deg FORWARD in this gait.
//   4  gait_tables_walk_S13d47s.h  WALKING set for the robot WITH the hip and knee supports (423 g model): balanced gait S13d47s
//                             (47 mm steps, 5.8 s each), gains input weight 5, contact weight 30 mm (walk_tuning.md section 10).
//                             In the simulation it walks without the legs touching ONLY on hips that give 6 to 12 deg/N m
//                             (a one-foot lean of about 2 deg or less). The robot leaned 7 deg on 2026-11-29: at that the swing
//                             foot meets the standing foot's tab. Exported 2026-11-29 at the user's request for a watched trial.
//   5  gait_tables_walk_S13d40s.h  as 4 with a 40 mm step (gait S13d40s): the standing foot's contact stays 11.7 mm from the
//                             rear end of its tab at lift-off (set 4: 3.6 mm), which is where the robot fell backward on one leg
//                             (2026-11-29). ITS PLAN HAS THE TWO FOOT TABS OVERLAPPING AT THE LANDING: a one-leg balance trial
//                             at the user's request, not a walking set.
//   6  gait_tables_walk_F60.h  FASTER walking set (2026-11-29, user: "make a faster gait that does not need exact stability"):
//                             gait F60 = set 4's 47 mm step with every phase at 0.6 of its time: 3.48 s per step, 1.8 s on one
//                             leg (set 4: 5.8 / 3.0 s), fastest joint speed 351 deg/s. Same gains (input 5, contact 30). In the
//                             simulation on hips of 25 deg/N m it is the first set that still walks with 3 deg of free play in
//                             every joint (batch f1); it falls on hips of 47 deg/N m. Not checked: the legs touching.
//   7  gait_tables_walk_K20.h  PLANNED-LEAN walking set on the rev K model (104-J, 105-J, supports, hardware; 472 g), 2026-11-30:
//                             gait K20 = F60's timing (3.48 s per step, 47 mm) with the weight carried 20 mm further forward on
//                             the standing foot through the lift and carry; gains input 6, contact 30 (batch g3). Chassis level.
//                             In the simulation (hips 12 deg/N m) it walks with 3 deg of joint play, and with the standing
//                             auto-trim (s_trim) with knee zero errors of 3 and 5 deg back and 3 forward. With joint play its
//                             foot tabs touch while both feet are down (leg-contact check). Not tried on the robot.
//   8  gait_tables_walk_K20Dm18.h  set 7's gait with the CHASSIS ROTATED 18 deg TOP-BACK while the lifted leg stretches out
//                             (user, 2026-11-30: "use the rotation of the chassis to balance out the leg"); it comes in as the knee
//                             unfolds and goes out while the weight settles on two feet. The table carries the planned pitch
//                             (GAIT_PHI) and the balance measures its pitch error from it. In the simulation at k_scale 0.75,
//                             k_knee 0.5 it is the only version that walks on hips as loose as the robot's (47 deg/N m; set 7
//                             falls backward there as the robot did), and it walks on 30 and 12 too. Not tried on the robot.
//   9  gait_tables_walk_K20Cm18.h  as 8 with the rotation EARLIER: it comes in over the carry and is full when the coming-down starts.
//                             With set 8 on the robot (2026-11-30 18:46) the pitch was already running backward when the tilt began
//                             (user: "the tilt came in too late"): the lifted knee does most of its unfolding in the carry. In the
//                             simulation it walks on hips of 12, 30 and 47 deg/N m, with the standing contact off its tab more of
//                             the time than set 8 (0 / 14 / 8 %). Not tried on the robot.
//  10  gait_tables_walk_K20.h + gait_phi_K20R18.h  set 7's level plan with the 18 deg top-back rotation applied BY THE FIRMWARE
//                             (Gait.h, GAIT_PHI_RUNTIME): in over the carry, HELD through the coming-down and the loading, out over
//                             the next step's rock; times the clock speed (standing is level) and parameter phi_scale; phi_ref =
//                             how much of it the balance takes as its pitch reference. Set 9 on the robot (19:04): the foot landed
//                             for the first time, and the robot fell backward while the rotation was going out over the loading.
//  11  gait_tables_walk_K20F51.h + gait_phi_K20F51R18.h  as 10 with the landing foot 4 mm further forward (51 mm step; user after the
//                             19:25 trial, where it fell forward after the landing: "maybe put the foot slightly more forward").
//                             The planner's price: the standing contact starts the lift 1.6 mm BEHIND the rear end of its tab
//                             (47 mm step: 2.8 mm inside). Not simulated with the firmware's rotation; not tried on the robot.
//  12  gait_tables_walk_K20F51s10.h + gait_phi_K20F51s10R18.h  as 11, planned with the unloaded side 10 mm low instead of 15.
//                             The robot leans 5 to 7 deg on one leg now (about 8 to 11 mm); with 15 the landing foot is down before the
//                             plan thinks so, and the rest of the planned coming-down pushed the robot up and backward in the loading
//                             (robot 2026-11-30 19:04, 19:58, 22:35: the landing knee's command ran to its +15 deg limit each time).
//  13  gait_tables_walk_K20F51x80.h + gait_phi_K20F51x80R18.h  as 11 with every phase at 0.8 of its time (2.78 s per step; the knee's
//                             fastest planned move is 434 deg/s). The "balanced" (stability and speed) tuning of
//                             docs/SPEC_tilt_balance_controller.md: with tb_kp 0.75, tb_kd 0.0375, tb_max 4, stop_ph 2.48, no pause,
//                             fin_s 1.5 the sim completed 27 of 30 random error combinations at 7.1 mm/s (set 11, stable sequence:
//                             25 of 30 at 4.6 mm/s). The sim does not predict this robot (gate V1 failed). NOT tried on the robot.
//  14  gait_tables_walk_K20F51s07.h + gait_phi_K20F51s07R18.h  as 11, planned with the unloaded side 7 mm low instead of 15, for the
//                             robot with hip supports 108-D (2026-12-01): it leans 3 to 5 deg on one leg now (5 to 10 before) and
//                             set 11 fell forward in mid step (17:28). Trial values: stop_ph 3.15, --stand-ph 0.380648.
//  15  gait_tables_walk_K20F51s05.h + gait_phi_K20F51s05R18.h  the same with 5 mm. stop_ph 3.17, --stand-ph 0.414630.
//  16  gait_tables_walk_Lt1.h + gait_phi_Lt1R18.h  as 11 with the rock running to 1 mm from the rear foot's toe end (toeM 1 mm, was 5):
//                             the weight starts the lift 1.5 mm INSIDE the rear end of the standing tab (set 11: 1.6 mm behind it);
//                             the landing is unchanged. Made after the robot tipped back over its heel at the lift (2026-12-01 19:41).
//                             Sim (hips 30, 2 deg play, tilt loop off, nine error cases): 7 completed, set 11 three. It loses knees
//                             3 deg forward (falls forward at the unlock). Leg-contact check failed as for set 11. NOT tried on the robot.
//  17  gait_tables_walk_Lt3.h + gait_phi_Lt3R18.h  as 16 with toeM 3 mm (between sets 11 and 16). Made after set 16 fell FORWARD at the
//                             lift on the robot (2026-12-01 21:01) where set 11 had tipped back over the heel (19:41). NOT simulated,
//                             NOT tried on the robot.
#pragma once
#include "config.h"
#if GAIT_TABLES >= 1 && GAIT_TABLES <= 19
#if USE_LQR_BACKUP
#error "lqr_alt.h (USE_LQR_BACKUP 1) belongs to gait_tables.h only: set USE_LQR_BACKUP 0 with GAIT_TABLES 1 to 4"
#endif
#if GAIT_TABLES == 19
#include "gait_tables_walk_Bd48L15.h"   // 2026-12-05: as set 18 (Bd48) with the lift taken in 1.5 s instead of 0.78 s (4.20 s per step; peak joint
#include "gait_phi_Bd48L15R18.h"        // acceleration 6479 deg/s^2 against 11165). For the pitch swing after the lift that runs the standing foot off its tab.
                                        // Sim (batch ls1): about 3 mm more tab margin, leg-contact check failed as for set 18. Trial values: stop_ph 4.10
                                        // (landing), 2.46 (hold in the carry); --stand-ph 0.353517; first_walk.py --cycle-s 8.4.
#elif GAIT_TABLES == 18
#include "gait_tables_walk_Bd48.h"   // 2026-12-02: as Lt3 with the step cut from 51 to 48 mm (lift-off 2.4 mm inside the tab as built, 6.5 mm with the tab 4 mm to the heel)
#include "gait_phi_Bd48R18.h"
#elif GAIT_TABLES == 17
#include "gait_tables_walk_Lt3.h"
#include "gait_phi_Lt3R18.h"
#elif GAIT_TABLES == 16
#include "gait_tables_walk_Lt1.h"
#include "gait_phi_Lt1R18.h"
#elif GAIT_TABLES == 15
#include "gait_tables_walk_K20F51s05.h"
#include "gait_phi_K20F51s05R18.h"
#elif GAIT_TABLES == 14
#include "gait_tables_walk_K20F51s07.h"
#include "gait_phi_K20F51s07R18.h"
#elif GAIT_TABLES == 13
#include "gait_tables_walk_K20F51x80.h"
#include "gait_phi_K20F51x80R18.h"
#elif GAIT_TABLES == 12
#include "gait_tables_walk_K20F51s10.h"
#include "gait_phi_K20F51s10R18.h"
#elif GAIT_TABLES == 11
#include "gait_tables_walk_K20F51.h"
#include "gait_phi_K20F51R18.h"
#elif GAIT_TABLES == 10
#include "gait_tables_walk_K20.h"
#include "gait_phi_K20R18.h"
#elif GAIT_TABLES == 9
#include "gait_tables_walk_K20Cm18.h"
#elif GAIT_TABLES == 8
#include "gait_tables_walk_K20Dm18.h"
#elif GAIT_TABLES == 7
#include "gait_tables_walk_K20.h"
#elif GAIT_TABLES == 6
#include "gait_tables_walk_F60.h"
#elif GAIT_TABLES == 5
#include "gait_tables_walk_S13d40s.h"
#elif GAIT_TABLES == 4
#include "gait_tables_walk_S13d47s.h"
#elif GAIT_TABLES == 3
#include "gait_tables_walk_S13.h"
#elif GAIT_TABLES == 2
#include "gait_tables_asbuilt_smooth.h"
#else
#include "gait_tables_asbuilt.h"
#endif
#else
#include "gait_tables.h"
#endif
#ifndef TABLES_NAME               // files exported before 2026-11-26 carry no name
#define TABLES_NAME "bz_70 legScale 0.75 lqr 3.75"
#endif

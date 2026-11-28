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
#pragma once
#include "config.h"
#if GAIT_TABLES == 1 || GAIT_TABLES == 2 || GAIT_TABLES == 3
#if USE_LQR_BACKUP
#error "lqr_alt.h (USE_LQR_BACKUP 1) belongs to gait_tables.h only: set USE_LQR_BACKUP 0 with GAIT_TABLES 1, 2 or 3"
#endif
#if GAIT_TABLES == 3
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

// tables.h - which generated gait plan + LQR gain set this build uses. Pick it with GAIT_TABLES in config.h
// (or -DGAIT_TABLES=1 on the compiler line). Every file here is written by physics_tipover_sim('export', ...).
//   0  gait_tables.h          the set the robot ran from 2026-11-20 to 2026-11-26. DESIGNED FOR THE SIM-ONLY SHORT LEGS (75 mm,
//                             legScale 0.75): on the printed 100 mm legs its balance is too stiff (wobble that grows at
//                             k_scale 1, analysis/results_physics/asbuilt_100mm_legs.md).
//   1  gait_tables_asbuilt.h  DEFAULT, on the robot since 2026-11-27. Designed on the robot as built (100 mm legs, knee servos on the thighs), input weight 2,
//                             gait results_light. STANDING ONLY: no gait walks on these legs in the simulation yet, so
//                             this set makes the firmware refuse w and home (TABLES_STANDING_ONLY).
#pragma once
#include "config.h"
#if GAIT_TABLES == 1
#if USE_LQR_BACKUP
#error "lqr_alt.h (USE_LQR_BACKUP 1) belongs to gait_tables.h only: set USE_LQR_BACKUP 0 with GAIT_TABLES 1"
#endif
#include "gait_tables_asbuilt.h"
#else
#include "gait_tables.h"
#endif
#ifndef TABLES_NAME               // files exported before 2026-11-26 carry no name
#define TABLES_NAME "bz_70 legScale 0.75 lqr 3.75"
#endif

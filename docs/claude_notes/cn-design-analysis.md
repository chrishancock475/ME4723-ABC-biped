---
name: cn-design-analysis
description: "Teammate Chijindum Nwagwu's (CN) biped design was analysed in designs/CN (flat feet, fails one-foot balance); comparison vs Chris's rocker design"
metadata:
  node_type: memory
  type: project
  originSessionId: e8cc6780-a2f0-4937-9786-2a489f100cde
  modified: 2026-11-08T04:46:08.028Z
---

On 2026-11-07, Chijindum Nwagwu's design (zip ABC_ASSEMBLY_V8_1026_CN, "BIPED ASSEMBLY.SLDASM") was analysed into `designs/CN/` (originals read-only in cad_original, edits only in cad_copy). Key results: 288 g, flat feet with no ankle, cannot balance on one foot (-39 mm; an inward tab only gets to -4.5 mm because flat feet lock the hip in double support), knee torque about 2x Chris's, MG92B recommended, shin bar 3.1 deg sideways flex. Report: designs/CN/report/Team_ABC_CN_Design_Analysis.docx; viewer artifact https://claude.ai/artifact/KBQJcZmePHFWQVp6Ed4hgC.

Stable version (2026-11-07, user chose "rocker sole + tab"): new parts in designs/CN/cad_copy (CN rocker tab foot, CN shin bar stable, Thigh stable, BIPED ASSEMBLY CN stable.SLDASM), analysis cn_rocker_analysis.m / cn_size_parts.m / cn_voxel_fea_opt.m; +15 mm margin, 302 g, tilt 1.05 deg; stable viewer https://claude.ai/artifact/S5LGGqH1BwzjZ7JsFd9A8d. CN's knee fork slot is only 4.8 mm (his 5.1 mm eye didn't fit).

Physics sim (2026-11-07): designs/CN/sim/cn_physics_sim.m (own MATLAB 3D rigid-body sim; no Simscape Multibody/Python on this PC). Stable version stands, holds one foot, survives 15 deg tilt and 0.3 BW pushes, but open-loop gait playback falls at the 1st-2nd lift-off (underdamped rocker rocking, loaded rear rocker toe digs and yaws the robot; also applies to Chris's R = L1+L2 design). Walking needs a sensor-triggered gait controller. Controller built (2026-11-08): sim/cn_walk_ctrl.m + cn_walk_params.m (torso-as-counterweight static-balance feedforward, lift-first swing, load/rate-triggered phases, slow 4.4 s/step timing): 12 steps / 0.68 m in 60 s without a fall, but fragile (0.03 BW fore-aft push or mu 0.4/0.7 falls; heading drifts ~25 deg). Limit = small torso moment vs leg mass (swing clearance needs 29-35 deg torso tilt). Cases in sim/run_walk_case.m, results in sim/results; report Section 13.1. Gotcha: velocity-regularised friction chattered at dt 1e-4; use the bristle (stick-slip spring) model.

**Why:** the team compares the two designs; Chris (the user) is Chris Hancock.
**How to apply:** reuse designs/CN scripts for reruns. Gotchas: CN's assembly has up = -Y, forward = -Z; GetBodies3 returns part-space geometry; voxel FEA needs <= 0.6 mm voxels for the shin and backslash, not chol. See [[team-abc-biped]].

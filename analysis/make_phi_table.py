"""make_phi_table.py [deg=-18] [name=K20R18]  - writes firmware/biped_walker/gait_phi_<name>.h: the chassis-rotation schedule that
the firmware applies itself (GAIT_PHI_RUNTIME), on top of a gait table planned with the chassis level (set 7, K20).

Per step (tl = gait time within the step): 0 through the lift; in over the carry (minimum jerk); held through the
coming-down and the loading; out over the whole rock of the NEXT step. The firmware multiplies it by the clock speed, so
the standing pose (parked in mid rock) stays level and a stop takes the rotation out with the gait. + = top forward.
Timing is read from the K20 table's own gait summary (rock, lift, carry, down, load)."""
import re, sys
from pathlib import Path
import numpy as np
HERE = Path(__file__).resolve().parent
deg = float(sys.argv[1]) if len(sys.argv) > 1 else -18.0
name = sys.argv[2] if len(sys.argv) > 2 else "K20R18"
gait = sys.argv[3] if len(sys.argv) > 3 else "K20"      # the level-chassis gait this schedule goes with
s = (HERE / f"results_bal_{gait}" / "gait_summary.txt").read_text()
m = re.search(r"one step ([\d.]+) s \(rock ([\d.]+), lift ([\d.]+), carry ([\d.]+), down ([\d.]+), load ([\d.]+)\)", s)
Ts, Tds, Tlift, Tcarry, Tdown, Tload = map(float, m.groups())
hdr = (HERE.parent / "firmware" / "biped_walker" / f"gait_tables_walk_{gait}.h").read_text()
Ts = float(re.search(r"GAIT_TS = ([\d.]+)", hdr).group(1)); Tds = float(re.search(r"GAIT_TDS = ([\d.]+)", hdr).group(1))
mj = lambda x: (lambda x: 10 * x**3 - 15 * x**4 + 6 * x**5)(np.clip(x, 0, 1))
N = 128; tau = np.arange(N) * 2 * Ts / N; tl = np.mod(tau, Ts)
w = np.where(tl < Tds, 1 - mj(tl / Tds), np.where(tl < Tds + Tlift, 0.0, mj((tl - Tds - Tlift) / Tcarry)))
phi = np.radians(deg) * w
out = [f"// gait_phi_{name}.h - chassis rotation applied by the firmware on top of gait_tables_walk_{gait}.h (written by analysis/make_phi_table.py).",
       f"// {deg:g} deg (+ = top forward): 0 through the lift, in over the carry, held through the coming-down and the loading, out over",
       "// the next step's rock. Multiplied by the clock speed and by parameter phi_scale in Gait.h, so standing is level.",
       "#pragma once", "#define GAIT_PHI_RUNTIME 1", f"#define GAIT_PHI_N {N}",
       f"const float GAIT_PHI[{N}] = {{" + ", ".join(f"{v:.5f}f" for v in phi) + "};", ""]
(HERE.parent / "firmware" / "biped_walker" / f"gait_phi_{name}.h").write_text("\n".join(out))
print(f"step {Ts} s, rock {Tds}, lift {Tlift}, carry {Tcarry}; table min {np.degrees(phi.min()):.1f} deg; at the standing phase {np.degrees(phi[int(0.356659 / (2 * Ts) * N)]):.1f} deg (before the speed gate)")

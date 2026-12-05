# Printable materials rated for the leg links (2026-12-04)

Made by `analysis/material_ratings.py`. The numbers come from the FEA in `README.md`, scaled per material: in that linear model the stress is the same in every material and the deflection goes as 1/E.

**Material values** are typical data-sheet values for printed, 100 % infill parts (XY along the layers, Z across them); nylons are taken as conditioned (after taking up room moisture), which is how they are in use. They are assumed, not measured on our printer. The printer is a Bambu Lab H2S (checked on Bambu's spec page, 2026-12-04): hardened steel nozzle to 350 °C, bed to 120 °C, active chamber heating to 65 °C. It officially supports PLA, PETG, TPU, ABS, ASA, PC, PA, PET, PPS and their carbon / glass fibre grades, plus PPA-CF. PP is not on the list.

**Scoring:** each criterion gets 0–10, weighted as follows.

| Criterion | Weight |
|---|---|
| Stiffness | 25 % |
| Strength across layers | 20 % |
| Heat and creep near the servos | 15 % |
| Printability on the H2S | 15 % |
| Mass | 10 % |
| Moisture stability | 10 % |
| Cost | 5 % |

## Ranking

| Rank | Material | Score /10 | E [GPa] | Thigh side fall: deflection | Same: safety factor across layers | Stance: knee-end tilt | 4 links, solid | Heat deflection | Needs |
|---|---|---|---|---|---|---|---|---|---|
| 1 | **PPA-CF** | 7.3 | 6.0 | 0.81 mm | 6.0 | 0.030° | 245 g | 220 °C | 300-340 C, hardened nozzle, heated chamber, dry it |
| 2 | **PA12-CF** | 7.2 | 3.8 | 1.28 mm | 6.0 | 0.047° | 222 g | 150 °C | 260-300 C, hardened nozzle, heated chamber, dry it |
| 3 | **PPS-CF** | 7.0 | 7.0 | 0.70 mm | 5.1 | 0.026° | 272 g | 250 °C | 310-340 C, hardened nozzle, heated chamber |
| 4 | **PET-CF** | 6.6 | 4.0 | 1.22 mm | 5.1 | 0.045° | 270 g | 180 °C | 260-290 C, hardened nozzle, dry it |
| 5 | **ASA-CF** | 6.4 | 4.0 | 1.22 mm | 3.4 | 0.045° | 235 g | 100 °C | 250-280 C, hardened nozzle, enclosure |
| 6 | **PC-CF** | 6.3 | 4.5 | 1.08 mm | 5.1 | 0.040° | 252 g | 125 °C | 260-300 C, hardened nozzle, heated chamber |
| 7 | **ABS-CF** | 6.1 | 3.5 | 1.39 mm | 3.1 | 0.051° | 231 g | 95 °C | 250-290 C, hardened nozzle, enclosure |
| 8 | **PLA** | 6.0 | 3.5 | 1.39 mm | 5.1 | 0.051° | 260 g | 55 °C | 200-220 C, open |
| 9 | **PLA-CF** | 5.9 | 4.5 | 1.08 mm | 3.7 | 0.040° | 254 g | 58 °C | 210-230 C, hardened nozzle |
| 10 | **PA6-GF** | 5.7 | 2.8 | 1.74 mm | 6.8 | 0.064° | 272 g | 130 °C | 270-300 C, hardened nozzle, heated chamber, dry it |
| 11 | **PA6-CF** | 5.7 | 3.5 | 1.39 mm | 5.1 | 0.051° | 245 g | 120 °C | 270-300 C, hardened nozzle, heated chamber, dry it |
| 12 | **ASA** | 5.6 | 2.0 | 2.44 mm | 3.7 | 0.090° | 224 g | 95 °C | 240-260 C, enclosure |
| 13 | **PC-ABS** | 5.6 | 2.2 | 2.22 mm | 5.1 | 0.082° | 237 g | 105 °C | 250-280 C, enclosure |
| 14 | **PC** | 5.6 | 2.3 | 2.12 mm | 6.0 | 0.078° | 252 g | 115 °C | 260-300 C, heated chamber |
| 15 | **PETG-CF** | 5.6 | 3.5 | 1.39 mm | 4.3 | 0.051° | 262 g | 75 °C | 240-260 C, hardened nozzle |
| 16 | **ABS** | 5.5 | 2.0 | 2.44 mm | 3.4 | 0.090° | 218 g | 90 °C | 240-260 C, enclosure |
| 17 | **PP-GF** | 5.4 | 2.5 | 1.95 mm | 3.4 | 0.072° | 216 g | 110 °C | 220-250 C, special bed |
| 18 | **PETG** | 5.2 | 2.0 | 2.44 mm | 5.1 | 0.090° | 266 g | 70 °C | 230-250 C, open |

## Bottom line

- **Scores are close, 5.2 to 7.3.** The weights decide the order at the top, so read the reasons, not just the rank.
- **Material changes deflection, not the lean.** On one foot, the thigh's knee end turns 0.03° to 0.09° across all 18 materials, against a measured 7° lean. The lean is play in the servo, horn and support fits.
- **Material does change how much the links flex in a fall:** 0.7 mm (PPS-CF) to 2.4 mm (ABS, ASA, PETG) for a 5W side fall on the thigh.
- **Top two, both carbon-fibre nylons on the H2S's supported list:**
  - **PPA-CF**: very stiff (about 3× ABS), the strongest between layers of the stiff group, heat-proof to about 220 °C, and much less moisture-sensitive than PA6 nylon. Dear, prints at 300–340 °C, needs drying.
  - **PA12-CF**: nearly as light as ABS, about 1.9× as stiff, low moisture uptake, cheaper and easier than PPA-CF.
- **Easiest step up: ASA-CF or ABS-CF.** Prints like ABS. ABS-CF (rev L's pick) is a sound choice; its one weak point is the lowest strength across layers in this list, still a safety factor of 3 in a side fall.
- **Stiffest: PPS-CF.** Best in falls (0.7 mm), but brittle, the most expensive, and close to the 350 °C nozzle limit.
- **Avoid next to the servos: PLA, PLA-CF, PETG-CF.** They soften between 55 and 75 °C and creep under the robot's standing load. PETG and plain ABS / ASA are as flexible as today's parts.
- **PP-GF is not on the H2S's supported list.**

## A note on the support bearings (106 / 107 / 109 / 110 / 108)

A slippery material for the pads and rings (POM, PTFE-filled nylon) would make the joints turn more freely. **That is the opposite of what the servo-shake research recommends**: friction at the joint was its top-ranked fix (`docs/claude_notes/servo-shake-research.md`). Keep the supports in a plain, slightly grippy material (ABS / ASA) unless the shake is solved another way.

## Notes per material

- **PPA-CF** (7.3): high-temperature nylon: much less moisture-sensitive than PA6, very stiff; on the H2S list; dear, needs drying and a hot nozzle.
- **PA12-CF** (7.2): nylon that takes up little water: stiff, strong between layers, light.
- **PPS-CF** (7.0): stiffest and most stable; brittle, expensive, near the H2S's nozzle limit (on its list).
- **PET-CF** (6.6): stiff, keeps its stiffness in humid air; heavy.
- **ASA-CF** (6.4): a slightly stiffer, slightly stronger ABS-CF.
- **PC-CF** (6.3): stiff and tough; warps, needs drying.
- **ABS-CF** (6.1): rev L's choice: 1.75x ABS stiffness for +6 % mass; weakest between layers.
- **PLA** (6.0): stiff and easy, but softens at 55 C and creeps under a standing load; servo cases run warm.
- **PLA-CF** (5.9): stiffer PLA, more brittle; same heat and creep problem.
- **PA6-GF** (5.7): toughest between layers, heavy, softens when humid.
- **PA6-CF** (5.7): 6 GPa dry, about 3.5 once it has taken up moisture.
- **ASA** (5.6): ABS with UV resistance; same stiffness.
- **PC-ABS** (5.6): tougher, hotter ABS; same stiffness.
- **PC** (5.6): very tough, heat-proof, warps; needs drying.
- **PETG-CF** (5.6): stiff as ABS-CF, low warp, heavier, heat limit 75 C.
- **ABS** (5.5): light and heat-proof but the most flexible.
- **PP-GF** (5.4): light and inert; sticks to almost nothing, warps; NOT on the H2S's supported list.
- **PETG** (5.2): tough, good layer bond, but as flexible as ABS and heavier.

Not rated:

- **TPU 95A**: far too flexible for a link (E about 0.03 GPa); good for a grippy sole pad or bumpers.
- **PEEK / PEI (ULTEM)**: need a 400 C nozzle and a 90+ C chamber: beyond the H2S.
- **POM (acetal)**: slippery and wear-proof, but warps badly and bonds poorly; see the note on bearings.

## Scores per criterion

| Material | Stiffness | Z strength | Heat | Print | Mass | Moisture | Cost |
|---|---|---|---|---|---|---|---|
| PPA-CF | 8.6 | 7.8 | 10.0 | 5 | 5.1 | 7 | 2 |
| PA12-CF | 6.4 | 7.8 | 10.0 | 6 | 8.3 | 6 | 5 |
| PPS-CF | 9.4 | 6.7 | 10.0 | 4 | 1.4 | 10 | 1 |
| PET-CF | 6.7 | 6.7 | 10.0 | 6 | 1.7 | 8 | 5 |
| ASA-CF | 6.7 | 4.4 | 5.0 | 8 | 6.6 | 9 | 7 |
| PC-CF | 7.2 | 6.7 | 7.5 | 5 | 4.3 | 6 | 5 |
| ABS-CF | 6.0 | 4.0 | 4.5 | 8 | 7.1 | 8 | 8 |
| PLA | 6.0 | 6.7 | 0.5 | 10 | 3.1 | 8 | 10 |
| PLA-CF | 7.2 | 4.9 | 0.8 | 9 | 4.0 | 8 | 8 |
| PA6-GF | 5.0 | 8.9 | 8.0 | 5 | 1.4 | 3 | 6 |
| PA6-CF | 6.0 | 6.7 | 7.0 | 5 | 5.1 | 3 | 5 |
| ASA | 3.3 | 4.9 | 4.5 | 7 | 8.0 | 9 | 8 |
| PC-ABS | 3.8 | 6.7 | 5.5 | 6 | 6.3 | 7 | 6 |
| PC | 4.0 | 7.8 | 6.5 | 5 | 4.3 | 6 | 6 |
| PETG-CF | 6.0 | 5.6 | 2.5 | 8 | 2.9 | 7 | 8 |
| ABS | 3.3 | 4.4 | 4.0 | 7 | 8.9 | 8 | 9 |
| PP-GF | 4.4 | 4.4 | 6.0 | 2 | 9.1 | 10 | 6 |
| PETG | 3.3 | 6.7 | 2.0 | 9 | 2.3 | 7 | 9 |

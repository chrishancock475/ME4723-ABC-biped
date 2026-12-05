# Print settings: carbon-fibre ABS leg links on the Bambu Lab H2S (2026-12-05)

**Parts:** thigh **104-K** (× 2), left shin **105-M**, right shin **111-C**. Files in `STL for printing/rev L assembly/`.

**Filament:** Inland 1.75 mm ABS-CF (Micro Center SKU 772244). The seller gives only 250–290 °C nozzle and a 60 °C plate.

**Where these settings come from:**
1. **The team's own H2S profile for these shins in plain ABS.** From `105-j printed.gcode.3mf`: Bambu Studio 2.08, "0.20mm Tree120", filament "ABS_120":
   - 0.4 mm hardened nozzle;
   - 270 °C nozzle, 260 °C first layer;
   - 115 °C textured PEI plate, 60 °C chamber;
   - 0.1 mm layers, 2 walls, 5 top / 5 bottom layers, 10 % gyroid;
   - tree supports (auto), no brim;
   - fan 10–60 %, flow ratio 0.95.

   It printed the 105-J shin at 31.5 g.
2. **Bambu Lab's guide for fibre-filled ABS** (ABS-GF; wiki "ABS GF / PA6 GF Glass Fiber Filament Usage Guide", read 2026-12-05). Bambu sells no ABS-CF; its ABS-GF is the closest product it documents.
   - Dry the spool at 80 °C for 8 h.
   - Print on the **smooth PEI plate with Bambu liquid glue**, with a **brim**.
   - **Leave active chamber heating on** (H2 series).
   - Use a hardened steel or tungsten carbide nozzle of **0.4 mm or larger; 0.6 mm recommended**.
   - Fibre-filled ABS has **lower interlayer and impact toughness** than plain ABS: ABS-GF Z impact 5.3 kJ/m² against 7.4 for ABS.
3. **This project's FEA** (`analysis/results_materials/README.md`): the links are stiff enough and far from breaking. What matters is that the **thin bars and the hub rims print solid**, and that the layers bond well.

The numbers below are a starting point. Change one thing at a time after a test print. Bambu Studio's flow-rate and pressure-advance (flow dynamics) calibrations should be run for this spool before the first real part.

## Filament preparation

- **Dry the spool:** 80 °C for 8 h (AMS HT, a dryer, or the heated bed under a box), then print from a dry box or the AMS with fresh desiccant. Wet ABS-CF strings, foams, and loses layer bonding, which is its weak point.
- **Nozzle:** **hardened steel only**. The H2S ships with one. A 0.4 mm nozzle is fine for these parts. A 0.6 mm hardened nozzle (Bambu's recommendation for fibre filaments) gives stronger layers and fewer clogs, but checks a few features worth keeping sharp: the 4.2 mm hex nut wells and pockets and the 7.6 mm hub hole. Try 0.4 first.

## Settings (Bambu Studio)

Start from the team's "ABS_120" filament preset, or Generic ABS @BBL H2S, and save a copy as "Inland ABS-CF H2S".

| Setting | Value | Why |
|---|---|---|
| Printer / nozzle | H2S, **0.4 mm hardened steel** (0.6 optional) | fibres wear brass |
| Nozzle temperature | **265 °C**, first layer 260 °C | middle of the seller's 250–290; the team's ABS ran at 270. Go to 270–275 if layers split, 255–260 if it strings |
| Plate | **Smooth PEI + Bambu liquid glue** (textured PEI also works for the team's ABS) | Bambu's advice for fibre ABS; release is easier on smooth PEI |
| Plate temperature | **100 °C** (first layer 100) | the seller's 60 °C is for open printers; ABS needs 90–110 °C to stay down. The team's ABS ran at 115 on textured PEI |
| Chamber temperature | **60 °C**, active heating on (the H2S's maximum is 65) | the team's value. It is what prevents warping and gives the layer bond |
| Part cooling fan | off for the first 3 layers, then **min 0 %, max 30 %**; overhang fan 60 % | less fan = better layer bonding, the weak direction of ABS-CF |
| Auxiliary / chamber fans | as the ABS profile (exhaust low) | keep the chamber hot |
| Max volumetric speed | **15 mm³/s** (0.6 nozzle: 20) | fibres need a slower melt than plain ABS (the team's profile allowed 20–35) |
| Outer wall / inner wall / infill speed | **120 / 200 / 250 mm/s** | below the team's ABS speeds; the volumetric limit governs anyway |
| Flow ratio | start **0.95**, then calibrate | the team's value |
| Pressure advance | calibrate (flow dynamics) | CF changes it |
| Layer height | **0.20 mm** (thighs), **0.16 mm** (shins) | fewer, stronger layer bonds than 0.1; 0.16 on the shins keeps the rocker sole's outline fine |
| Initial layer height | **0.20 mm** on all three parts (0.30 mm with a 0.6 nozzle) | a thicker first layer forgives small plate unevenness and sticks better; a 0.1 mm first layer (the team's 105-J file) with fibre filament risks the nozzle scraping the plate and poor adhesion |
| Wall loops | **5** (thighs), **4** (shins); wall generator Arachne | the neck bars (5–9.5 mm wide) and hub rims then print solid, which is what the FEA assumed |
| Top / bottom shell layers | **6 / 6** | solid hub faces round the horn pocket and wells |
| Sparse infill | **40 % gyroid** (thighs), **25 % gyroid** (shins) | gives about the masses the sim assumes (85 % and 70 % of solid, by mass) |
| Modifier: hubs solid | box or cylinder modifier over each hub (r 22 mm about the hip / knee axis), **100 % infill**, 6 walls | the horn screws, nut wells and journal take the loads there |
| Seam | **aligned, back** (away from the knee-servo window and the hub) | |
| Supports | **thighs: none**. **Shins: tree (auto)** as before, top Z distance 0.2 mm, 2 interface layers | |
| Brim | **5 mm outer brim** on the thighs; on the shins only if a corner lifts | long thin part, warp risk |
| Ironing | off | |

## Orientation

- **Thigh 104-K:** lies on its **flat inboard face**, the face with the horn pocket and the "104 K" label. The hub rim, journal, nut wells, knee-end rails and the knee-tab nut pockets all face up, so no supports are needed. The horn pocket's floor bridges 2 mm above the plate.
  - Layers run along the whole link, so the sideways bending in a fall pulls along the layers. That is the strong direction.
- **Shins 105-M / 111-C:** **on their side**, as the team printed 105-J, so the rocker sole's outline is in every layer and the sole comes out round. Tree supports under the overhangs. The fibres then run along the leg in the walls.

## Check each print

- **Weigh it:**
  - **Thigh:** about 30–33 g expected; the sim uses 31.6 g.
  - **Shin:** about 50–56 g expected; the sim uses 55 g.
  - Note the result in `PART_REGISTER.md`. The ABS-CF density in the CAD and the sim (1.10 g/cm³) is assumed; a weighed print replaces it.
- **Nut wells and pockets:** drop an M2 nut in; it should fall to the bottom by itself. If it doesn't, the hex is printing undersized: raise the slicer's X-Y hole compensation by 0.05–0.1 mm, or ream lightly.
- **Horn pocket and the 7.6 mm hub hole:** the servo horn and its insert must go in without force. The user has drilled the 7.6 mm hole on earlier prints; check before assembly.
- **Layers:** bend a spare or a test bar by hand. If it splits along a layer at low force, go up 5–10 °C or turn the fan down.

**Safety:** ABS gives off styrene. Keep the door shut while printing and let the chamber fan run before opening it. Carbon fibre dust from sanding or support removal is an irritant: wear gloves and safety glasses.

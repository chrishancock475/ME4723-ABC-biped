# Battery drop bracket v4: sitting-load strength (rev E), 2026-11-15

**Requirement:** the bracket must hold the robot's weight when the robot sits on its battery, with a safety factor of 1.5. It should be as light as possible, and the battery position and screw access must not change.

## Load cases

The design load is 1.5 × the robot's weight: 0.38 kg × 9.81 = 3.73 N, so **5.6 N**. It enters through the battery holder from the ground.
- Straight down, at the middle or at one end of the 68 mm holder.
- Tilted 30° fore-aft, at the middle or at one end. This is the worst case, because it bends the struts in their thin direction.
- Tilted 30° sideways.

## Method

`analysis/bracket_strength.m` builds a 2D frame model:
- the struts as beams, clamped to the long plate (which bears on the chassis floor);
- the small plate as a beam;
- the battery holder as a rigid body screwed on at Z ±18.

The peak stress includes a stress-concentration factor at the strut ends: 2.5 for a sharp corner, 1.3 with a gusset.

Allowables for printed ABS at 100% infill:
- **20 MPa** for stress along the layers;
- **8 MPa** across the layers, if the part is printed upright.

Euler buckling and the screw tension are checked too.

SolidWorks Simulation can't be driven while SolidWorks is hidden, so this is a beam model, not FEA. An FEA of the gusset roots and window corners would confirm the local stresses.

## Results

| | v3 (as built) | **v4 (rev E)** |
|---|---|---|
| Worst stress (30° tilt, contact at one end) | 9.3 MPa at the sharp strut-top corner | **4.4 MPa** at the window edge |
| Safety factor, printed on its side | 3.2 | **6.8** |
| Safety factor, printed upright (across layers) | **1.3: fails 1.5** | **2.7** |
| Buckling (per strut) | 130 N against a 5.6 N load | same |
| Top M3 screws | up to 38 N tension (capacity > 500 N) | same |
| Volume / mass at 100% infill | 11.82 cm³ / 12.3 g | **11.86 cm³ / 12.3 g** |

## What changed from v3

1. **Struts moved in** to Z ±8..10. In v3 they sat at Z 10..12 and half-overhung the 22 mm long plate's edge, right at the most stressed joint.
2. **Long plate** widened to 64 × 24 mm, so the struts sit fully on it.
3. **Gussets:** triangular, at both ends of both struts, across the full 20 mm strut width.
   - Top: 4 mm inner, 2 mm outer (to the plate edge).
   - Bottom: 4 mm inner, 4 mm outer, ending at Z ±14, which leaves 1.2 mm to the battery-screw nuts at Z ±18.
4. **Strut windows:** 10 × 33 mm with 4 mm end radii, in the middle of each strut where the bending is near zero. They win back the gussets' mass.

**Unchanged:** the battery position (centre 110 mm below the hip), all hole positions, the small plate and the screws.

**Fit:** the rev E assembly shows only the pre-existing interferences (feet, Nano socket seat, XT30 plug nesting), and has no mate errors.

## Not covered

- The battery holder (a bought part) and the cell take the ground contact directly. Their own strength isn't analysed.
- Dynamic impact when the robot drops onto the battery is not included: this is the static sitting load × 1.5.

**Print:** `STL for printing/battery drop bracket v4 (print 1).stl`. Print it on its side, struts flat, 100% infill. The design also passes if printed upright.

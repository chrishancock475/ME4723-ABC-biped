# Judges' gift: logo keychain and desk emblem (2026-12-06)

The team logo (`docs/site_slides/assets/logo.png`) is traced by colour onto a gold plate, with the logo standing 0.8 mm proud. The back carries the team's official name, engraved 0.6 mm. Built by `analysis/cad/judges_gift/make_judges_gift.py`; every STL is a closed mesh (each edge used once in each direction, checked by the script).

| Part | What | Size | Back (engraved) |
|---|---|---|---|
| **115-A** | Keychain, with a 5.2 mm hole for a split ring | 66 x 47 mm plate + ring tab, 3.8 mm thick | TEAM AUTONOMOUS / BIPED CONTROLS / G02 · ME 4723 CAPSTONE / 2026 |
| **116-A** | Desk emblem. The front adds "TEAM AUTONOMOUS BIPED CONTROLS" and "Inverted Pendulum Based Balancing Bipedal Robot" under the logo | 120 x 100 mm, 3.8 mm thick | ME 4723 CAPSTONE DESIGN / TEAM ABC · G02 · 2026 / Thank you for judging |
| **118-A** | Small tag: just the robot and "ABC" (the letters moved beside the robot and enlarged 1.4x), with a 3.8 mm hole in a corner. **Black + gold set only.** At this size the legs, eyes and smile are too thin to print as gold inside black, so they are solid black; the head, joints and feet stay gold | 30 x 30 mm, 3.8 mm thick | TEAM ABC / G02 / 2026 |
| **117-A** | Desk stand for 116-A: a wedge with a slot that holds the emblem leaning back 12° (4.15 mm slot for the 3.8 mm plate) | 40 x 16 x 14 mm | — (**print 2** per emblem) |

The part numbers are not engraved on the front, so the gift face stays clean. The back text marks them.

## Three ways to print

**Black + gold (`black + gold (AMS)/`), the team's choice (2026-12-06: AMS loaded with black and gold):**
- **black:** outlines, the "ABC" letters, "Humanoid Robotics", the i-dots and the rim;
- **gold:** the plate. The robot's head, legs, joints and feet are raised in gold inside the black outlines, flush with them, so the robot reads by its black outline and by its relief.

The AMS switches colour only in the top 4 layers. Previews: `... black gold preview.png`.

**4 colour (`4 colour (AMS)/`), one AMS:**
- **gold:** the plate, plus the joints, feet and "C";
- **black:** outlines, "Humanoid Robotics" and the rim;
- **orange:** head, hair and "B";
- **blue:** legs, eyes, smile, "A" and the i-dots.

The colours change only in the top 4 layers (z 3.0–3.8 mm), so purge waste is small.

**2 colour (`2 colour (one filament swap)/`), no AMS:** a gold plate, with the black linework and text raised on it; the coloured fills read as recessed gold. Print in gold and swap to black at z = 3.0 mm. In Bambu Studio, right-click the first layer above 3.0 on the layer slider and choose "Add pause" (or "Change filament").

**To load either set:** select all the STLs of one item (one colour set) and drag them into Bambu Studio together. Answer **Yes** to "load as a single object with multiple parts", then give each part its filament in the object list (the file names end in the colour).

## Settings (Bambu Lab H2S)

These are gifts, not robot parts, so **PLA** is the easy choice: Bambu PLA Basic in Gold, Black, Orange and Blue (or a silk gold for the plate). ABS works too, with the team's ABS profile.
- **Layers:** 0.2 mm, with a 0.2 mm first layer. The logo is then exactly 4 layers.
- **Walls and infill:** 3 walls, 5 top layers, 15 % infill.
- **Plate:** textured PEI, so the back gets the texture and the engraved text reads well.
- **Supports:** none. The back engraving is open to the plate (first 3 layers), with no overhang.
- **Ironing:** optional, top surfaces only, for a smoother logo face.
- **Prime tower:** on for the 4-colour set (Bambu Studio adds it).
- **Stand 117-A:** print it lying as it is in the file (profile on the plate), 2 per emblem; it needs no support.

## Check

- **Black lines:** the thinnest black lines (the robot's outlines) are about 0.5 mm wide on the keychain and 0.8 mm on the emblem. If the slicer preview drops any on the keychain, set "Minimum wall width" lower, or print the emblem scale.
- **Stand fit:** the emblem should slide into the stand slot by hand. If it is tight, sand the slot or scale the stand 102 % in X.

Previews: `115-A ABC logo keychain preview.png` and `116-A ABC logo emblem preview.png` (left: the 4-colour face; right: the back).
**Not printed yet.**

# Servo shake: research for the fix (written 2026-11-29)

Read-only research: the recordings in `pc_controller/tests/logs_cam`, the carrier and Nano firmware, the carrier
schematic, the charger datasheet, and what is published about hobby servos that hunt. Nothing was run on the robot.
Source types are marked **[schematic]**, **[datasheet]**, **[maker page]**, **[forum]**, **[paper]**, **[code]** (read
in this repo or in the core on this PC), **[data]** (my analysis of the recordings) and **[inference]** (my reasoning,
not checked on the robot).

## Summary

**Most likely cause (about 85 %):** a limit cycle of the servo's own position loop through a small gap. The servo is
a digital one with a 4 us dead band and high holding gain; the load is a pure inertia (leg or body) on a joint with
little friction and with slack in it (gear lash plus the play between horn and thigh). Inside the gap the servo gives
no torque, outside it kicks hard, and the leg bounces from side to side. Friction or a steady load on the joint kills
it. This is a known behaviour of digital micro servos on robot hips, and the published cure is friction at the joint.
The recordings fit: the motion is irregular bursts, not a clean tone; the joint moves about +-0.4 to +-1 deg, the
size of dead band plus lash; and it is weak or absent with the robot lying down.

**What is still open (this decides the fix):** why it stays on for many minutes and why a move of 8 deg stops it.
Three readings, in order:

1. Something mechanical changes under an outside load and goes back with travel (about 45 %): the slack or the
   friction in the gear train, the horn on its spline, or the thigh on the horn.
2. Nothing changes; rest and shaking are two stable states of the same joint (about 25 %): a kick from outside starts
   it, and a one-sided drive lasting about half a cycle (8 deg at servo speed) stops it.
3. A latched state inside the servo's electronics (about 15 %): for example a reduced-power mode. It fits "soft by
   hand" and "a restart of Nano and carrier does not help", and the test that seemed to exclude it did not remove the
   servo's power (see below).

The supply and the pulse signal are very unlikely as the cause (under 5 % together).

**Four facts in the brief that are different from what I found:**

- **The servo signal is not 3.3 V.** The carrier has an LSF0204 level translator with 10 k pull-ups to the 5 V rail
  on every servo signal. The pulse at the servo is about 5 V. A released ("limp") output sits at constant HIGH.
- **The charger is a BQ24195L:** boost output rated 1.0 A, and its fault register has no boost-fault bit. "No boost
  fault logged" is therefore no evidence. Four servos starting together can ask for about 2.8 A.
- **`pm b0` (boost off for 3 s) very probably left about 3.1 V on the servo rail** (battery through the chip's
  switch diode). The servos went limp but their electronics stayed alive. That test does not exclude a state
  latched inside the servo.
- **The first "`wig` stops it" trial (00:27) is confounded:** the robot was upright before `wig` and on its back
  after. Lying down alone weakens or stops the shake. The clean trials are the left hip moved in the air (23:39)
  and the automatic settle on the free-standing robot (01:27).

**First three things to do tomorrow:**

1. **Ten minutes with a multimeter and the eyes, robot quiet** (test T0): read the label on the servos (GS-D9025MG
   digital or GS-9025MG analog); measure TP-5V with the servos on and during `pm b0`; measure a servo signal pin
   while it is limp.
2. **Start the shake and run the split test** (T1 to T3, about 30 minutes): `wig auto 0`, one-foot stand, find the
   joint, then (a) tilt the robot until that leg is horizontal and back, (b) switch that servo's pulses off, swing the
   leg 20 deg by hand, switch on again, (c) pull that servo's plug for 10 s without moving the leg. The three
   results tell which of the three readings above is true.
3. **Fit the friction fix on the left hip and take out the horn play** (F1 and F2 below), then repeat the one-foot
   stand five times. Five quiet results out of five, against three shakes out of three without it, is a real result.

---

## 1. Mechanism

### 1.1 What the candidates are

| | Hypothesis | Verdict |
|---|---|---|
| H1 | Limit cycle of the servo loop through dead band + lash + play, inertial load, low friction; two stable states, no hidden change | Likely as the basic mechanism |
| H2 | H1 plus a mechanical state that an outside load changes and travel restores (more slack or less friction) | Most likely full explanation |
| H3 | A latched electronic state in the servo (reduced power, upset after a supply dip) | Possible, not excluded |
| H4 | Supply: boost converter impedance, rail ripple from the servo's own motor | Very unlikely as the cause; possible as a trigger for H3 |
| H5 | Signal: 3.3 V level, pulse jitter, a glitch in the carrier firmware | Excluded (section 2) |
| H6 | Feedback pot with a bad spot at the rest angle | Dead: it hunted at 4.5, 7.5 and 10.5 deg and was quiet again at 7.5 deg |
| H7 | Heat: a servo that hunts until it has cooled | Dead: a move stops it at once |

### 1.2 H1 and H2: limit cycle through a gap

**What the literature says.**

- A position loop with backlash and high gain has a stable limit cycle; whether it exists depends on the gap width
  against the dry friction: enough friction for a given gap removes it.
  [Lichtsinder and Gutman, IFAC 2010](https://www.sciencedirect.com/science/article/pii/S1474667015370117) **[paper,
  abstract only]**; survey: [Nordin and Gutman, Automatica 2002](https://portal.mardi4nfdi.de/wiki/Publication:1858879)
  **[paper, record only]**.
- A system can have a stable rest state and a stable limit cycle together, with an amplitude threshold between them:
  below it motion dies, above it motion grows to the cycle. A relay with a dead zone has zero gain below the
  dead-zone amplitude. [KTH EL2620 lecture 6](https://kth.se/social/upload/4fd0a7d6f276547736000002/lec06.pdf)
  **[lecture notes]**. Applying this to a hobby servo is **[inference]**; I found no paper that states it for one.
- With a high load-to-motor inertia ratio, backlash uncouples and recouples the load and gives a buzz at standstill;
  the frequency changes with the load inertia; a friction load damps it.
  [Machine Design, 2000](https://www.machinedesign.com/automation-iiot/article/21829103/shedding-light-on-load-problems)
  **[trade press]**.
- **Closest published match:** the Vorpal hexapod. Digital MG90S servos on the hips hunt because the leg's inertia
  carries them past a very narrow dead band; the knees do not, because gravity loads them one way; analog servos do
  not hunt. Their cure is a rubber washer or O-ring under the horn, with the horn screw tightened only until the
  hunting stops. [Vorpal wiki](https://vorpalrobotics.com/wiki/index.php/Tower_Pro_MG90S_Vs._Clones) **[maker page,
  opened by me]**.
- RC aircraft, same mechanism on larger digital servos: a mass-balanced elevator on a digital servo that needs a
  small bump to start and then keeps going; analog servos in the same place were steady
  ([RCUniverse](https://www.rcuniverse.com/forum/rc-jets/240444-elevator-servo-bounce-print.html) **[forum]**);
  a digital servo that flutters at neutral and stops under finger pressure
  ([RCUniverse](https://www.rcuniverse.com/forum/rc-radios-transmitters-receivers-servos-gyros-157/893678-help-ive-got-digital-jitters.html)
  **[forum]**); Futaba's distributor blaming high inertia from long arms
  ([RCUniverse](https://www.rcuniverse.com/forum/futaba-radios-direct-support-forum/3959746-9351-servos-print.html)
  **[forum]**).
- Makers treat it as a tuning matter. Futaba's programmable servos have a "damper" setting, and the manual says a
  large load can cause hunting by inertia and the remedy is more damper
  ([Futaba T12K manual, p. 72](https://www.manualslib.com/manual/1376818/Futaba-T12k.html?page=72) **[manual]**).
  Hitec's programmer has a dead-band setting for the same purpose
  ([Hitec HFP-30](https://www.hitecrcd.com/products/servos/programmers/hfp-30/product) **[maker page]**).
- **Sources disagree on widening the dead band:** Hitec offers it as the cure, but two Hitec users report little or
  no effect ([thread 1](https://www.rcuniverse.com/forum/rc-radios-transmitters-receivers-servos-gyros-157/9624029-hitec-7955tg-servo-issue.html),
  [thread 2](https://www.rcuniverse.com/forum/hitec-multiplex-radios-ask-hitec-customer-service-53/10036615-%22jitter-%22contnues.html)
  **[forum]**).

**This servo.** Goteck GS-D9025MG: dead band 4 us, digital amplifier with FET drive, metal gears, one ball bearing,
pot driven indirectly, 2.2 kg.cm at 4.8 V and 2.8 kg.cm at 6.0 V, 0.12 s per 60 deg at 4.8 V, 13 g
([Goteck product page](https://www.goteckrc.com/ProductShow.asp?ID=55) **[maker page, opened by me]**).

- 4 us is 0.36 deg with the firmware's 11.1 us per degree (`SERVO_US_PER_DEG`). Goteck's page lists 60 deg for
  400 us, which would make it 0.6 deg. The two disagree; the firmware figure has been used for the webcam zeros.
- **Gear lash:** not published by Goteck. A reseller listing for a "9025MG" gives backlash of 1 deg or less
  ([DFRobot SER0011](https://www.dfrobot.com/product-121.html) **[reseller, not confirmed to be this part]**).
- **Programmable: no.** No Goteck programmer, no teardown and no control IC found. The dead band and gain cannot be
  changed.
- **Which servo is it?** Arduino's spare-motor kit for the Engineering Kit Rev 2 lists the analog **GS-9025MG**
  (7 us dead band, [Goteck page](https://www.goteckrc.com/ProductShow.asp?ID=13) **[maker page]**;
  [Bot'n Roll listing of AKX00033](https://www.botnroll.com/en/arduino/5044-engineering-kit-motors-backup-arduino-akx00033.html)
  **[reseller]**). This repo says the same in `analysis/cad/fab/make_fab_package.m` line 145. Read the label. The
  frame-period test (no effect at 12.5, 20, 30 ms) argues for a digital servo: an analog one drives its motor once
  per frame, so its gain would change with the frame rate **[inference]**.

**Why the hips, and why standing.** The soles are arcs of 200 mm radius about the hip of a straight leg. A small
hip rotation rolls the foot; it does not lift the body. So a standing hip carries no steady torque: the servo sees
only inertia, like the Vorpal hips. Held in the air the leg hangs straight down: again no steady torque. Lying on
its back the legs are sideways to gravity or rest on the table: a steady load or friction **[inference]**.

**How well H1 / H2 fit each line of the evidence.**

| Evidence | Fit |
|---|---|
| Quiet 0.1 deg/s against 25 to 44 deg/s shaking | Fits: two states. At rest the servo is inside its dead band and static friction holds |
| 18 to 27 Hz on the left hip, higher on the knee | Fits in direction (section 3.5). The knee number is weak |
| Moves between servos; the stiffest joint (left knee) never | Fits: friction against gap is the published condition |
| Starts after an outside disturbance | Fits: needs a kick above a threshold, or (H2) a load that opens the slack |
| 29 tries lying down all failed | Fits, but for a reason not in the notes: **all 29 were with the robot lying**, where the shake hardly exists (section 3.4). They do not show that commanded snaps cannot start it upright |
| Persists indefinitely at a constant pulse | Fits: a stable limit cycle |
| Persists through a restart of Nano and carrier | Fits: the pulse comes back the same |
| Persists through limp and re-power (2026-11-26, twice), yet limp and re-power from quiet stays quiet | **H1 alone does not explain this.** H2 does: the slack is still there when the servo comes back |
| Persists through the boost off for 3 s | Fits either way; the test was not a power cycle (section 1.4) |
| Frame period has no effect | Fits: the loop is inside the servo |
| A move of 8 deg or more stops it, 3 deg does not | H1: an 8 deg move drives one way for 16 to 30 ms, half a cycle or more at 22 Hz, so the alternating kicks stop and the leg lands inside the dead band; a 3 deg move lasts 6 to 10 ms **[inference, not tested]**. H2: travel re-seats the part |
| Softer by hand while shaking | Fits both: inside the gap the servo gives no torque (H1); more slack (H2) |
| Play between horn and thigh | Fits: extra gap outside the servo's own feedback |
| 27 to 30 Hz in the balance loop | Fits: the same joint mode (servo stiffness on leg inertia), driven by the rate feedback |
| Irregular bursts with quiet gaps of up to 90 ms (section 3.2) | Fits a leg bouncing in a gap. Does not fit a linear resonance |

**What H1 / H2 do not explain:** why the snap of a folded leg starts it standing (3 of 3) while every stand-up from
limp, which is also a jump of the legs, leaves it quiet. The foot striking the floor at the end of the snap is my
guess for the difference; not tested.

### 1.3 Dead band too narrow for the load

This is H1 seen from the servo's side, not a separate cause. A digital servo with 1 to 4 us dead band holds 3 to 5
times harder than an analog one with 7 to 8 us
([Hitec, analog against digital](https://assets.horizonhobby.com/on/demandware.static/-/Sites-horizon-master/default/dwbb049258/Manuals/Hitec_Analog_VS_Digital_Servos_EN.pdf)
**[maker page]**), and that is what makes hips hunt. For this servo the dead band is 4 us and cannot be changed.

### 1.4 H3: a state latched inside the servo

No source says the GS-D9025MG has an overload or reduced-power mode. This hypothesis is here because four
observations point at it and the test against it was not valid.

- **For:** softer by hand while shaking; survives a restart of the Nano and the carrier; a real power cycle "cured it
  at once" on 2026-11-26 23:27 (but the robot was handled too); a large commanded move clears it.
- **The 3 s boost-off test did not cut the servo's power [inference from the datasheet's block diagram].** With the
  boost off and no USB, the battery still reaches PMID (the servo rail) through the inductor and the body diode of
  the chip's high-side switch: about battery voltage minus 0.6 V, 3.1 to 3.3 V. Enough to keep a servo's
  microcontroller alive. Check with a meter (T0).
- **Against:** the servo that hunted after the one-foot stand (left hip) was the limp one, not a loaded one, so an
  overload mode has no trigger; a servo mode does not explain why the stiff joint is spared or why lying down stops
  it; nobody reports such a mode for this servo.
- **A possible trigger [inference]:** a dip of the 5 V rail. The boost is rated 1.0 A (section 1.5). `r` after a
  fall and `h` after the one-foot stand make two to four servos jump together.

### 1.5 H4: supply impedance and rail ripple

**What is on the board** ([Nano Motor Carrier schematic ABX00041](https://docs.arduino.cc/resources/schematics/ABX00041-schematics.pdf)
**[schematic, text layer read; the drawing itself was not viewed]**; sheet title "NANOMotorCarrierV0.1", 2020):

- The servo header's power pin is the net +5V = PMID of U9, a **BQ24195L**. No switch, fuse, ferrite or resistor in
  between.
- **Capacitors on +5V: 4 x 100 uF (one per servo header) + 2 x 10 uF at the chip, about 420 uF nominal.** Type and
  ESR are not in the PDF. So "no bulk capacitor at the servo header" is wrong.
- The Nano is fed from a different converter (an MP3428 boost, 220 uF), so it does not share the servo rail, only
  the battery.

**The charger** ([TI BQ24195 / BQ24195L datasheet SLUSB97A](https://www.ti.com/lit/ds/symlink/bq24195l.pdf)
**[datasheet, checked by me in the text]**):

- Boost output 5.1 V typical. **Boost output current: 1.0 A minimum guaranteed for the BQ24195L** (2.1 A is the
  BQ24195). Cycle-by-cycle switch limit 2.76 A minimum, 3.8 A typical, which is about 1.8 A of output from 3.7 V
  **[inference]**.
- Battery must be above 3.0 V for boost. Switching at 1.5 MHz.
- The datasheet says there is no boost current-limit setting when the current is taken from PMID, and describes no
  shutdown or fault flag for a boost overload. **REG09 bit 6 is "Reserved"**: this chip cannot log a boost fault.
- Load transient: one scope plot, no numbers.
- The boost was on during the tests: the register dump in the notes of 2026-11-28 23:11 has REG08 = 0xC0, which
  is "OTG" (boost) in that register.

**Servo current:** Goteck lists 200 mA "idle" and 260 mA running for the GS-D9025MG (the idle figure is identical
on the analog servo's page and looks copied); no stall current. A reseller's "9025MG" lists stall of 700 mA at
4.8 V ([DFRobot](https://www.dfrobot.com/product-121.html) **[reseller]**). Four servos starting together: about
2.8 A, nearly three times the rating.

**Fit as the cause of the hunting: poor.**

- Only one of four servos on the same rail hunts; the other three read 0.1 deg/s.
- At 22 Hz the rail is held by the boost's control loop, not by the capacitors (420 uF is 17 ohm at 22 Hz). One
  servo's 0.3 A of ripple is far inside the 1.0 A rating **[inference]**.
- A supply effect has no reason to be stopped by an 8 deg move of one servo, or to spare the stiff joint.
- The battery read 3.70 to 3.90 V throughout, sampled at 10 Hz. That does not show dips shorter than 0.1 s.
- A forum account of supply-driven jitter (load droops the regulator, the servo relaxes, the voltage recovers)
  exists ([RCGroups](https://www.rcgroups.com/forums/showthread.php?4221183-Servo-Jitters-Question/page2) **[forum,
  search snippet only]**), but it describes all servos on a weak regulator, not one of four.

**Not explained by it:** every line of the evidence except "persists". **Remaining role:** the 1.0 A rating is a
real weakness for walking, and a rail dip is the only trigger I can name for H3.

### 1.6 H5: a 3.3 V signal into a 5.1 V servo

**Not the situation on this board [schematic].** Each SAMD11 servo pin goes to an LSF0204 translator (reference
side 3.3 V); the servo side has a 10 k pull-up to +5V (R39, R42, R46, R49) and goes straight to the header. The
[LSF0204 datasheet](https://www.ti.com/lit/gpn/LSF0204) **[datasheet]** says the far side can be pulled to any
level up to 5.5 V. So the pulse high level is the 5 V rail through 10 k, and the rising edge above about 3 V is an
RC edge of 0.3 to 1 us (10 k x 30 to 100 pF) **[inference]**.

- If the servo's input had a pull-down resistor, the high level would be divided (10 k against it). Goteck
  publishes no input data. One meter reading settles it (T0).
- General guidance for bare 3.3 V signals, for reference: servo inputs generally work from 3.3 V
  ([Pololu](https://www.pololu.com/blog/17) **[vendor blog]**); Hitec asks for 3 to 5 V
  ([Hitec manual](https://people.ece.cornell.edu/land/courses/ece4760/FinalProjects/f2012/jmv87/site/files/Servomanual.pdf)
  **[manual, snippet]**); KST asks for 3.3 V minimum on the X08
  ([KST](https://cdn.shopify.com/s/files/1/0570/1766/3541/files/X08_V6.0_Technical_Specifcation.pdf) **[datasheet]**).
  Sources disagree on whether 3.3 V is marginal; it does not matter here.

**Fit: none.** Level or width noise would act on all four outputs, would follow the frame rate, and would not be
stopped by a move.

### 1.7 Pulse jitter

Excluded; see section 2.

### 1.8 Anything specific to the GS-D9025MG

Nothing found: no hunting report for this servo, for other Goteck micro servos, or for the Engineering Kit; no
jitter report on the Nano or MKR Motor Carrier tied to supply or signal. The only carrier report is the stock
firmware's coarse steps ([ArduinoMotorCarrier issue 26](https://github.com/arduino-libraries/ArduinoMotorCarrier/issues/26)
**[issue]**), which the custom 0.3v firmware already fixes.

---

## 2. The pulse generation in `firmware/carrier_d11`

**What the code does [code: `ServoMotor.cpp`, `D11-Firmware.ino`, Nano `Servos.h`].**

- TCC0 counts at 3 MHz (48 MHz / 16), so the width step is 0.33 us; the Nano sends whole microseconds.
- Every frame the Nano sends one I2C message (0x1D) with four widths. The handler runs with interrupts off: for
  each servo it writes the compare register `CC[ch]` directly (not the buffered `CCB`), waits for the write to
  sync (bounded loop), then issues `CMD_RETRIGGER`, which restarts the counter and starts all four pulses together.
- The timer's own period is 40 ms (`PER` 120000), so if frames stop the last widths repeat at 25 Hz.
- The Nano sends a frame when at least (frame period - 1 ms) has passed, checked on its 5 ms control tick.
- "Off" is `pinMode(pin, INPUT)`. Back on is `pinPeripheral(pin, PIO_TIMER_PWM)` plus the same `CC` write.
- Clock: the core's board entry sets `CLOCKCONFIG_INTERNAL`, and `startup.c` then runs the DFLL48M **open loop**
  on its factory calibration (`Documents/Arduino/hardware/arduino-mc/samd`, `boards.txt` line 800, `startup.c`
  lines 265 to 292). No closed-loop correction steps.

**Can it make the shake?**

| Suspect | Finding |
|---|---|
| Width jitter | The width is a hardware compare on a free-running oscillator. No software timing is in it. Open-loop DFLL has no correction steps; random jitter over 1.5 ms is far below 1 us **[inference]**. The dead band is 4 us |
| Rewriting the same width every frame | The write happens about 20 ms after the frame start (12.5 ms at the shortest test period), when the counter is far above any compare value (7800 at most) and the output is low. No edge can result |
| The retrigger | Changes only when the frame starts, never the width. A late frame gives a longer gap, not a second pulse (that was the 0.3u bug, fixed by the 40 ms period) |
| Slow drift | An open-loop DFLL drifts with temperature. That moves all four commands slowly together; it is not hunting **[inference]** |
| Re-enable after "off" | **One detail worth knowing [schematic + code, inference]:** with the pin released, the 10 k pull-up holds the servo's signal line at constant HIGH, not low. On re-enable the line falls: the servo sees the end of a "pulse" seconds long. A servo that accepted that as a maximum-width pulse would kick toward an end stop for one frame. No such twitch is reported, and off/on did not start the shake in the tests, so this is hygiene, not a suspect |

**Evidence from the robot that agrees:** frame period 12.5 / 20 / 30 ms changes nothing; a restart of the Nano and
of the carrier changes nothing; the other three outputs of the same timer are quiet; the shake has been on two
different outputs (left hip on C2, right knee on C3); swapping the knee plugs changed nothing.

**Verdict: excluded as the cause.** Not checked: the width on a scope (I expect under 1 us of jitter).

---

## 3. The recordings

All files are 2.56 s at 100 Hz (256 samples) of the chassis gyro's pitch rate, sampled every second control tick
without averaging from a gyro running at 416 Hz. Method: FFT with a Hann window, band rms 15 to 45 Hz, envelope and
instantaneous frequency by Hilbert transform, autocorrelation.

**Limit of the method:** a 100 Hz recorder cannot tell f from 100 - f. A true 78 Hz would show as 22 Hz. The
stiffness check in 3.5 makes the low value much more plausible, but it is not proven (T1 checks it).

### 3.1 Numbers

| Recording | State | 15-45 Hz rms, deg/s | Peak, Hz | Share of power within +-1.5 Hz of the peak |
|---|---|---|---|---|
| `shake_20261126_232324` | standing on the table, before the hip supports | 102.6 | 26.9 | 87 % |
| `shake_20261126_232040` | held in the air | 20.4 | 30 to 32 | 15 % |
| `shake_20261128_225909`, `_230001` | standing, locked rest pose | 30.2, 31.1 | 27.0, 22.6 to 28.5 | 23 %, 27 % |
| `stand_k0_20261128_225754` | standing, balance gain 0 | 20.2 | 27.3 | broad |
| `probe_..._233314`, `_233353_frame_*`, `_233541_*`, `_233828` | standing | 19.7 to 23.8 | 21.5 to 25.3 | 26 to 44 % |
| `probe_..._233646_only_lh` | held, left hip only | 21.8 | 21.8 | 56 % |
| `probe_..._233921_lh_at_4.5deg` | held, left hip moved 3 deg | 14.1 | 20.5 | bursts, see 3.2 |
| `probe_..._233921_lh_at_10.5deg` | held, left hip moved 3 deg | 10.2 | 19.5 to 21 | 23 % |
| `probe_..._235314_only_rk` | lying, right knee only | 1.07 | 25 to 45 | 20 %, no clear line |
| `wigshake_..._1_standing_after_one_foot` | standing, still rocking | 17.4 | 18.1 | 25 % |
| `wigshake_..._2_held_before_wig` | held | 22.2 | 21.1 | 44 % |
| `standsettleB_..._1_standing_before` | standing free | 23.1 | 22.8 to 24.6 | 26 % |

### 3.2 Waveform

- **Two different pictures.** On 2026-11-26 23:23 (standing, before the hip supports) it was a clean tone: 135 deg/s
  amplitude at 26.9 Hz, 87 % of the power within +-1.5 Hz, harmonics 2 to 6 % (third and fifth larger than second
  and fourth, the sign of a symmetric nonlinearity), still coherent after 8 periods. Body amplitude +-0.80 deg.
- **Every recording of 2026-11-28 and 29 is irregular.** The power is spread over 6 to 7 Hz rms around 22 to 26 Hz.
  The autocorrelation falls below 0.3 after one or two periods. The envelope swings between near zero and twice
  its mean (standard deviation 30 to 45 % of the mean). The strongest frequency in 0.64 s windows wanders by
  +-3 Hz inside one recording.
- **Bursts with flat gaps.** Raw samples of `only_lh` (deg/s): `... -9 -12 -22 25 13 -1 -4 5 0 1 2 1 2 5 23 -12 -39
  -1 37 9 -23 ...`. Stretches of 60 to 90 ms where the rate stays within +-5 deg/s, then a few cycles, then flat
  again. 12 to 22 % of the samples are in such flats. During a flat no torque passes between leg and chassis: the
  leg is either at rest or coasting across a gap. It then restarts within 0.1 s with no command.
- Harmonic ratios cannot be measured on the irregular recordings; the spectrum is too broad.

**Reading [inference]:** bursts and flats are what a mass rattling in a gap looks like. A linear resonance or a
smooth gain instability would give the clean tone every time. The clean tone of 2026-11-26 is the same loop at
five times the amplitude, where the gap is a small part of the swing.

### 3.3 Stability of frequency and amplitude

- **Frequency:** not stable. Left hip, robot held: 19.5 to 21.8 Hz. Standing: 21.5 to 28.5 Hz from one recording
  to the next within minutes, 18 Hz once while the robot was still rocking (pitch going from 17 to 6 deg in that
  file). Frame period 12.5 / 20 / 30 ms: 22.9 / 21.5 / 22.1 Hz, inside that scatter.
- **Amplitude:** stable between recordings on one night (19.7 to 23.8 deg/s rms over six standing recordings in
  5 minutes), unstable inside each one (the bursts).
- **Standing against held:** the same amplitude within scatter (standing 17 to 31, held 20 to 22 deg/s rms). The
  frequency is 1 to 5 Hz higher standing. Held, the servo swings the leg; standing, it swings the body on the legs.
- **Before against after the hip supports (fitted 2026-11-28):** standing went from 103 deg/s rms and a clean tone
  to 20 to 31 deg/s rms and bursts. One comparison, two days apart, zeros changed in between; a hint that the
  supports already added some damping, not a result.

### 3.4 Pose matters, and three items in the notes need correcting

- **`probe_20261128_235713_05`, `_06`, `_07` are a real shake on an upright, steady robot,** not handling: pitch
  +2.2 to +2.7 deg, roll +0.2 to +0.3 deg, steady within 0.6 deg over each file; 18.4, 18.2 and 23.1 deg/s rms at
  24 to 31 Hz. Files `_01` to `_03` (robot lying) show 1 to 3 deg/s, and `_08`, taken while it was laid down
  again, shows 0 to 4. The notes dismissed this run because the roll read 83 deg before and 108 deg after; the
  robot was stood up in between. Which servo hunted in those three files is not known.
- **So the shake appeared when the robot was stood up and went when it was laid down, within one test run.** In
  `_03` it dies during the recording (rms per 0.16 s: 5, 4, 4, 5, 3, 1, 1, 0, 0) while the roll is still changing.
- **`wigshake_..._3_held_after_wig`: pitch -88 deg.** The robot was upright in file 2 and on its back in file 3.
  That trial cannot separate `wig` from lying down.
- **All 29 failed attempts to start it were made lying down.** They say little about what starts it upright.
- **The settle moves have never been recorded while they stop a shake.** There is no file of the decay. The only
  trace is the firmware meter in `standsettleB_..._serial.log`: 9.9 before; 8.5 at 0.3 s after `ev shake`; 3.5 at
  1.6 s; 1.1 at 2.9 s; 0.4 at 4.3 s; 0.1 at 5.7 s. The meter averages the squared rate with a 0.5 s time constant,
  and the spread move itself takes 0.7 s, so this is consistent with the shake ending during the move and the
  meter draining afterwards. It cannot show the decay time of the shake itself.
- **Clean evidence that a move stops it:** `lh_at_0deg`, `_15deg`, `_7.5deg` (robot upright in the hand, 15 to
  45 Hz content 1.3 to 1.9 deg/s, which is hand tremor level) and `standsettleB` 1 against 2 (standing free, 23.1
  to 0.6 deg/s rms). In the first of these the move to 0 deg alone ended it; it did not need the return.
- **At 3 deg from the rest angle it was half stopped:** `lh_at_4.5deg` is quiet for 60 % of the recording, with one
  flat of 470 ms, and restarts by itself. `lh_at_10.5deg` runs at half amplitude without flats.

### 3.5 Joint motion and stiffness, estimated

Inputs **[inference; nobody has weighed the parts]**: thigh 17 g, knee servo 13 g, shin and foot 45 g (the as-built
model of `asbuilt_100mm_legs.md`). Leg about the hip: roughly 1.2e-3 kg.m^2 (+-30 %). Shin and foot about the knee:
roughly 2.0e-4 kg.m^2. Torso about the hip axis: roughly 0.8e-3 kg.m^2, more with a hand on it.

- **Held, left hip only:** chassis rate 30 deg/s amplitude (bursts to 48) at 21.8 Hz is a chassis swing of
  +-0.22 deg (bursts +-0.35). The leg swings the other way by the inertia ratio. Joint motion: about **+-0.4 to
  +-0.7 deg, bursts to +-1 deg**, so 0.8 to 2 deg peak to peak, or +-1.4 to +-3.5 mm at the foot.
- **Standing, 2026-11-26:** body +-0.80 deg at 26.9 Hz; the joint moved at least that.
- **Against the gap:** dead band 0.36 deg (4 us), gear lash up to about 1 deg (a reseller's figure for a similar
  servo, not this one), plus the horn play (not measured). **The joint motion is the size of the gap.** That is
  what a gap limit cycle looks like; a supply or signal fault has no reason to pick that amplitude.
- **Stiffness check:** an inertia of 1.2e-3 kg.m^2 swinging at 22 Hz needs 23 N.m/rad, 0.40 N.m per degree. The
  servo's stall torque at 5.1 V is about 0.23 N.m, so it saturates at about 0.6 deg of error. A digital servo that
  reaches full power within about a degree is ordinary. Had the true frequency been 78 Hz, the stiffness would be
  12 times higher, more than a 13 g servo's gear train and a printed leg can give. So the low value is the real one
  **[inference]**.
- **Inertia against frequency:** hip inertia is about 6 times the knee's; a spring-and-inertia mode would scale by
  2.4; the measured ratio is 1.7 (37.5 / 22). But the knee value comes from one recording of 1.1 deg/s rms with no
  clear line (power spread from 25 to 45 Hz), lying down. **"Frequency follows the load inertia" rests on that one
  weak recording.**

### 3.6 Other

- `kick_20261129_0033*` (10 deg steps, robot on its back, quiet state): after a left hip step the chassis rate rings
  for about 0.25 s at 11 to 12 Hz with peaks of 40 to 68 deg/s; after a right hip step the peaks are 10 to 35 deg/s
  and gone in 0.15 s. The notes already say the two tests were not alike (other leg placed differently). It agrees
  with the left hip being the least damped joint, no more.
- Battery in the 10 Hz status during shaking: 3.70 to 3.74 V (2026-11-29 01:27), no steps.

---

## 4. Fixes, ranked

Likelihood is my estimate that the fix alone ends the shake, given the evidence. "Check" is the test that shows it.

| # | Fix | What to do | Cost | Likelihood | Risk |
|---|---|---|---|---|---|
| F1 | **Friction at the joint** | Left hip first, then the others. A rubber O-ring or washer between horn and servo case, or a felt or foam washer between thigh and the 108-B hip support, pressed lightly. Tighten until the leg, power off, just stays where it is put. Vorpal's method | under $2, 30 min | 70 to 80 % | More holding current and heat; a little hysteresis in position (about 0.05 to 0.1 deg for 0.02 to 0.03 N.m of friction); changes as it wears |
| F2 | **Take out the horn-to-thigh play** | Tighten or re-seat the M2 horn screws; shim the horn in its pocket or bed it with a drop of glue; check the horn's centre screw. If the 2 mm offset from the hip supports left the horn only partly in its pocket, fix that | $0, 30 min | 35 to 50 % alone; do it with F1 | Harder to take apart |
| F3 | **Elastic preload** | A rubber band or light spring from thigh to chassis giving 0.01 to 0.03 N.m (3 to 10 % of stall; 0.3 to 0.9 N at 30 mm). Keeps the gears on one flank | $0, 15 min | 60 % | Steady servo load; the torque changes with the hip angle during a walk; can snag |
| F4 | **Rest pose with a gravity load** (Nano firmware) | Hold with the knees bent 10 to 15 deg and the hips set to match, so that weight puts a steady torque on knees and hips (with straight legs on the arc soles the hips carry none) | Firmware change, sim check of the pose | 50 % for standing; does nothing while a leg is in the air | Holding current; the pose must be checked for tip-over margin first |
| F5 | **Keep the automatic settle** (installed) | As now. Extend it to act after `h` and to other poses | done | Remedy, not cure: 2 clean trials of 2 | A move at an unwanted moment; none while the balance is on |
| F6 | **Programmable or better-damped servo** | See the table below | $40 to $200 and rework | 80 % if the dead band or damping can be set | Torque, size and supply fit; time |
| F7 | **Analog version of the same servo** (GS-9025MG, 7 us dead band, same case) | Swap one hip. It may already be in the kit box | $0 to $12 | 60 % | Weaker holding (analog servos hold 3 to 5 times softer); response depends on the frame rate |
| F8 | **Bulk capacitor on the 5 V rail** | 470 to 1000 uF low-ESR electrolytic, 10 V or more, across + and GND at the servo headers | $1 | 5 % for the shake | The rail already has about 420 uF. A large capacitor makes the boost start into a heavier load; the datasheet gives a minimum, no maximum. Polarity |
| F9 | **Separate servo supply** | A 5 to 6 V, 3 A regulator from a 2S pack, or a second cell with its own boost; servo + lead off the carrier, grounds joined | $10 to $20, wiring, mass | 5 % for the shake | Worth doing for walking anyway: four servos can ask for 2.8 A from a 1.0 A boost. More voltage means more servo gain, which can make hunting worse |
| F10 | **Carrier firmware: "off" = drive the pin LOW** instead of releasing it | In `setDuty(-1)`: output low, not input. Removes the constant-high idle and the long false pulse at re-enable | Carrier reflash | under 5 % | Small. Hygiene |
| F11 | **Dither or a slow continuous motion** (Nano firmware) | A moving target keeps the servo's error on one side, which is how `wig` stops it | Firmware | 30 %, untested | Disturbs the balance; wears the pot track |
| F12 | Level shifter, series resistor or ferrite on the signal | Nothing to do: a translator to 5 V is already there | - | 0 % | - |

**Order I would take:** F2 and F1 together on the left hip, test; then the other three joints; F3 only if friction
alone is not enough; F4 as a firmware-only fallback; F6 or F7 if a servo has to be bought anyway.

**Friction is already in the plan:** the knee supports 109-B / 110-B and hip support 108-B can be made snug on
purpose. The left knee shows the target: stiffer by hand with the power off, and the only joint that has never
shaken. Measure it (T0) and copy it.

**Servo alternatives** (target 23 x 12.1 x 28.8 mm, 13 g, 0.23 N.m at 5.1 V). All from maker or reseller pages
found by search; prices as listed.

| Servo | Size, mass | Torque | Supply | What can be set | Verdict |
|---|---|---|---|---|---|
| [Hitec HS-5065MG](https://hitecrcd.com/search/product_home/HS-5065MG) **[maker]** | 23.6 x 11.6 x 30.0 mm, 11.9 g | 1.8 kg.cm at 4.8 V | 3.5 to 6.8 V | Dead band and more with the [HFP-30](https://www.hitecrcd.com/products/servos/programmers/hfp-30/product) ($88) | Fits the supply and nearly the pocket; 20 % less torque; $45 each |
| [Feetech SCS0009](https://files.seeedstudio.com/Bazaar/product_pdf/100067882.pdf) **[reseller datasheet]** | 23.2 x 12.1 x 25.3 mm, 13 g | 2.3 kg.cm at 6 V | 4 to 7.4 V | Position P and D, dead zone, torque limit ([memory table](https://docs.waveshare.com/Memory_Map_Explanation/SC_Servo_Memory_Map_Explanation)) | Same size, $9 to $16, and it reports its position. But it is a serial-bus servo: half-duplex UART, a new backend in the Nano firmware, no use of the carrier headers |
| [Dynamixel XL330-M288-T](https://emanual.robotis.com/docs/en/dxl/x/xl330-m288/) **[maker]** | 20 x 34 x 26 mm, 18 g | 0.52 N.m at 5 V | 3.7 to 6 V | Position PID, velocity and current limits | Twice the torque, settable gains, $27; plastic gears; different shape, so new thighs and chassis; serial bus; 1.5 A stall each |
| [KST X08](https://cdn.shopify.com/s/files/1/0570/1766/3541/files/X08_V6.0_Technical_Specifcation.pdf) **[datasheet]** | 23.5 x 8 x 16.8 mm, 8 g | 1.4 kg.cm at 3.8 V, 2.2 at 6 V | 3.8 to 8.4 V | Dead zone, gain, drive strength, soft start with [KST Tool 2](https://www.hyperflight.co.uk/products.asp?code=KST-TOOL2&name=kst-servo-programming-tool-2-usb-interface) ($83) | Wing-servo shape: does not fit the pockets |
| [Futaba S3270SV](https://www.flashrc.com/en/servos/15046-futaba-s3270sv-mg-hv-sbus2-micro-servo-16-2g-3-0kg-cm-4513886025839.html) **[reseller]** | 23 x 11.8 x 28.6 mm, 16.2 g | 2.6 kg.cm at 6.6 V | 6.0 to 7.4 V | Dead band, damper and more over S.Bus | Right size, has the damper setting, wrong voltage for this carrier |

No programmable micro servo from Blue Bird, Savox or JX was found.

---

## 5. Test plan for tomorrow

**Rules for every test.** Send `wig auto 0` after each start of the Nano: the automatic settle is on by default and
would end the shake before it can be studied. `r` runs `wig` by itself (`SETTLE_ON_RESET`), so do not use `r` inside a
test; use `h`, which does not. Keep each shaking spell under 2 minutes (heat). Measure with
`shake_probe.py measure` (shaking is above 5 deg/s standing or held; lying down compare with 0.1). Write down the
robot's attitude for every recording: upright or lying changes the result. The angle in `sa <joint> <deg>` is
measured from the servo's mid travel (1500 us), not from the joint's zero; `shake_probe.py joints` contains the
conversion. From `h`, the first `sa` powers only the joint it names and makes the other three limp; each further
`sa` adds its joint. The manual steps below need a Bluetooth terminal or a short scratch script like the ones of
2026-11-28.

**T0. Robot quiet, 10 minutes. Meter and eyes.**

| Check | Result and meaning |
|---|---|
| Label on the four servos | GS-D9025MG = digital, as assumed. GS-9025MG = analog: tell me, the frame-period reasoning changes |
| TP-5V to GND, servos on | 5.0 to 5.2 V expected |
| TP-5V during `pm b0` (robot lying down: the servos go limp), then `pm b1` | About 3.1 to 3.3 V = the servos never lost power in the 3 s test, H3 stays open. Under 1 V = they did, H3 is much weaker |
| A servo signal pin to GND, that servo limp, plugged in | About 5 V = high level is fine. Much lower (say 2.5 V) = the servo's input pulls down and the pulse level is marginal: reopen H5 |
| The same pin while it holds a pose | About 7.5 % of the high level (0.38 V at 1500 us every 20 ms) |
| Power off: hang a small weight on each foot until the joint turns (or use a letter scale under the foot) | Back-drive torque of each joint. The left knee's value is the friction target for F1 |
| Mark a pen line across horn and thigh on each joint | Makes horn play visible in T1 |

**T1. Start it and identify it.** `wig auto 0`; `one_foot_lean.py --leg R --seconds 60 --lead 25`; `h`; `measure`
standing; then hold the robot upright in the air and run `shake_probe.py joints`.

- Record a phone slow-motion video (240 frames/s if the phone has it) of the hunting leg. Count cycles in 1 s:
  about 22 = the recorder is right; about 78 = it is an alias and section 3.5 is wrong.
- Watch the pen line: horn and thigh moving together = the servo's own lash and dead band; the thigh moving against
  the horn = horn play is in the loop (F2 first).

**T2. Tilt test (does anything stay latched?).** Hunting joint identified, only that joint powered (`h`, then
`sa <joint> <its rest angle>` as `shake_probe.py joints` does), robot held upright and hunting. Turn the robot slowly
until that leg is horizontal, `measure`; turn it slowly back upright, `measure`.

| Result | Meaning |
|---|---|
| Stops when horizontal, **comes back** upright | The joint is unstable at rest when unloaded: something has changed and stays changed. H2 or H3. Go to T3 |
| Stops when horizontal, **stays quiet** upright | Two stable states, nothing latched: H1. Then a steady load or friction is the whole cure; go to the fixes |
| Does not stop when horizontal | Gravity load is not enough: F3 and F4 are weak, F1 (friction) is the candidate. Go to T3 |

The same test by hand: a steady fore-aft push of about 0.5 N at the foot, or a finger rubbing lightly on the thigh.

**T3. What is latched: mechanics or electronics?** Needs the shake to be on and to come back in T2. Robot held
upright the whole time.

| Step | Do | H2 (mechanical) expects | H3 (servo electronics) expects |
|---|---|---|---|
| a | Make the hunting joint limp without moving anything (`h`, then `sa` on another joint only), wait 5 s, power it again in place (`sa <joint> <rest angle>`), `measure` | Shaking again | Shaking again |
| b | The same, but while it is limp swing that leg 20 deg each way by hand three times and bring it back | **Quiet** (travel re-seats it) | **Shaking again** (the servo saw no command change) |
| c | Bring the shake back if needed. Pull that servo's plug from the carrier for 10 s without moving the leg, plug it in, `measure` | **Shaking again** | **Quiet** (its power was really off) |
| d | `wig <joint>` | Quiet (known) | Quiet (known) |

- b quiet and c shaking: mechanical. Spend the day on F1 and F2.
- b shaking and c quiet: the servo latches. Then look for the trigger: a 5 V dip when several servos jump (needs a
  scope, or the fix F9), and consider another servo type.
- Both quiet or both shaking: repeat once; if it holds, the state is lost by any interruption plus motion (H1 with
  a marginal joint) and friction is still the fix.

**T4. Does a commanded snap start it when the robot is upright?** All 29 earlier tries were lying down. Robot held
upright in the air, quiet. Repeat the earlier B and C snaps (hip to 40 deg by `sa`, then `h`; hip 40 and knee -60,
then `h`), three times each, `measure` after each. Then the same with the robot standing on one foot so that the
snapped foot strikes the floor.

- Starts in the air: a commanded snap is enough; the "outside force" idea is wrong and the firmware can avoid
  snaps (slow re-power moves).
- Starts only with the foot strike: a shock through the leg is the trigger; points to H2.
- Never starts: the 60 s of one-foot load matters; repeat the one-foot stand with 10 s and with the left leg limp
  but not folded.

**T5. The fix, as an A/B.** Baseline today is 3 shakes in 3 one-foot stands. Fit F2 + F1 on the left hip only.
Five one-foot stands on the right foot (the left leg is the one that snaps back), `measure` after each.

- 0 of 5 shake: the fix works on that joint (chance of that by luck is 3 % if the true rate were still one in two).
  Fit the other joints. Then five stands on the left foot.
- The shake moves to another joint: fits H1 / H2; fit all four.
- The left hip still shakes: remove F1, try F3 (rubber band), same five stands.

**T6. Free checks while doing the above.**

- Battery status (10 Hz) during `h` after the one-foot stand: a drop of more than 0.3 V from the resting value =
  the battery side sags under the jump. No drop proves little: a dip can be shorter than 0.1 s.
- If a second meter with a MIN/MAX hold is at hand: TP-5V minimum during `h` and during a stand-up from limp. Below
  4.5 V = the boost is overloaded (F9).

**What a scope would add.** (1) The 5 V rail during a four-servo jump: depth and length of the dip, which decides
whether H3's trigger is real. (2) The rail at 22 Hz while one servo hunts: closes H4 with a number. (3) The signal
at the servo plug: high level, edge and width jitter: closes H5 with a number. (4) The hunting servo's current
through a 0.1 ohm resistor in its + lead: on-off-on bursts with dead time between them would show the dead-band
bang-coast-bang directly. None of these is needed to choose the fix; T2 and T3 do that.

**Two cheap improvements to the tools** (firmware edits, not made here): record every control tick (200 Hz for
1.28 s) so that the 50 to 100 Hz band is seen without aliasing; and trigger a recording on the settle move so that
the stop itself is on file.

---

## Could not find

- A Goteck datasheet for the GS-D9025MG beyond the product page: no stall current, input circuit, signal threshold,
  frame-rate range or true motor type. No teardown, control IC or programmer.
- Any report of hunting for this servo, the Engineering Kit, or the Nano / MKR Motor Carrier.
- Any source that describes a servo oscillation stopped by a commanded move and back. The explanation in 1.2 is mine.
- A published relation between hunting frequency and load inertia for hobby servos.
- The value of the BQ24195L's inductor (L2) and the type and ESR of the four 100 uF capacitors.
- Numbers for the BQ24195L's boost load transient or for what it does past its current limit.
- Contact resistance of the 18650 holder.
- Full text of the backlash papers (abstracts and records only).
- In the repo: a recording of the moment a shake starts or stops; which servo hunted in `probe_20261128_235713_05`
  to `_07`; the weight of the real parts.

## Sources not opened by me

The schematic, the TI datasheet, the Goteck page and the Vorpal page were opened and read in this session. All other
links were found and summarised by two research sub-agents and not re-opened; entries marked "snippet" or "abstract
only" were seen as search-result text only.

# BOM price list: one robot built from scratch

Prices checked **2026-12-06** on the seller pages linked below. All prices are US dollars for one piece or one pack as shown. **Shipping and sales tax are not included**: no seller page showed them without a cart, and nothing was added to a cart.

This list prices the robot as if every part were bought on its own, not taken from the Arduino Engineering Kit Rev 2. The quantities are the rev L hardware counts in `analysis/cad/PART_REGISTER.md` (the newest design: 104-K, 105-M, 111-C), with all printed parts in plain ABS: black, except the hip and knee support bodies (106-D, 107-D, 109-D, 110-D), which are yellow. The battery holder is the kit's holder, drilled, not a printed part (user, 2026-12-10).

## Totals

| Total | Amount |
|---|---|
| **What one robot uses** (share of packs and spools) | **$151.80** |
| **Out of pocket** (whole packs and whole spools) | **$180.54** |
| Arduino Engineering Kit Rev 2, for comparison | $231.20 on sale ($289.00 list) |

- The two boards are $105.09 of either total. The Nano Motor Carrier alone is $80.10.
- The kit by itself does not build the robot. It supplies the Nano, the carrier, one servo, the cell and the holder. Three more servos, the fasteners and the filament still have to be bought: about **$282.62** out of pocket by the kit route ($231.20 + 3 × $7.80 + $4.04 + 2 × $11.99 for the black and yellow spools).

## Electronics

| Part | Qty | Seller 1 | Seller 2 | Cost used |
|---|---|---|---|---|
| Arduino Nano 33 IoT with headers (ABX00032) | 1 | [Micro Center, SKU 106807](https://www.microcenter.com/search/search_results.aspx?Ntt=arduino+nano+33+iot): $24.99, ships in 5 to 7 business days | [Arduino store US](https://store-usa.arduino.cc/products/arduino-nano-33-iot-with-headers): $24.90, **sold out** | $24.99 |
| Arduino Nano Motor Carrier (ABX00041) | 1 | [Arduino store US](https://store-usa.arduino.cc/products/arduino-nano-motor-carrier): $80.10, can be added to the cart | none read (see notes) | $80.10 |

## Servos

| Part | Qty | Seller 1 | Seller 2 | Cost used |
|---|---|---|---|---|
| 9025MG metal-gear micro servo, with horns and horn screw (register parts 209 and 210) | 4 | [DFRobot, SKU SER0011](https://www.dfrobot.com/product-121.html): $7.80 each | [RobotShop, SKU RB-Dfr-515](https://www.robotshop.com/products/25kg-goteck-metal-gear-micro-servo) ("2.5kg Goteck Metal Gear Micro Servo", brand DFRobot): $11.98 each, in stock | $31.20 |

## Power

| Part | Qty | Seller 1 | Seller 2 | Cost used | Out of pocket |
|---|---|---|---|---|---|
| 18650 Li-ion cell, 3000 mAh (Samsung 30Q) | 1 | [18650 Battery Store](https://www.18650batterystore.com/products/samsung-30q): $4.99, in stock | [Liion Wholesale](https://liionwholesale.com/search?q=samsung+30q): Vapcell R30 3000 mAh, $5.99 (a different cell of the same size and capacity) | $4.99 | $4.99 |
| 18650 holder, one cell, wire leads | 1 | [SparkFun PRT-12899](https://www.sparkfun.com/battery-holder-1x18650-wire-leads.html): $1.25, in stock | none read | $1.25 | $1.25 |
| XT30 pigtail for the carrier's battery socket | 1 | [GetFPV](https://www.getfpv.com/xt30-lipo-pigtail-16awg-5pcs.html): $9.99 for 5 | none read | $2.00 | $9.99 |

## Fasteners

Bolt Depot sells every size singly, so the cost used and the out-of-pocket cost are the same. All are 18-8 stainless. The per-100 price is given in case a team wants spares.

| No. | Part | Qty | Bolt Depot item | Each | Per 100 | Cost used |
|---|---|---|---|---|---|---|
| 201 | M3 hex nut | 4 | [4773](https://boltdepot.com/BrowseList?Units=Metric&Category=Nuts&F_Diameter=3mm&F_Thread_pitch=0.5mm) | $0.07 | $2.39 | $0.28 |
| 202 | M3 × 8 socket head screw | 2 | [6379](https://boltdepot.com/BrowseList?Units=Metric&Category=Socket_screws&F_Diameter=3mm&F_Thread_pitch=0.5mm&F_Length=8mm) | $0.06 | $4.07 | $0.12 |
| 203 | M3 × 10 flat head screw | 2 | [6865](https://boltdepot.com/BrowseList?Units=Metric&Category=Machine_screws&F_Head_style=Flat&F_Diameter=3mm&F_Thread_pitch=0.5mm&F_Length=10mm) | $0.06 | $4.21 | $0.12 |
| 204 | M2 hex nut | 24 | [7362](https://boltdepot.com/BrowseList?Units=Metric&Category=Nuts&F_Diameter=2mm&F_Thread_pitch=0.4mm) | $0.07 | $2.21 | $1.68 |
| 205 | M2 × 8 pan head screw | 12 | [6814](https://boltdepot.com/BrowseList?Units=Metric&Category=Machine_screws&F_Head_style=Pan&F_Diameter=2mm&F_Thread_pitch=0.4mm) | $0.05 | $3.04 | $0.60 |
| 206 | M2 × 10 pan head screw | 4 | 6815 (same page) | $0.05 | $3.18 | $0.20 |
| 211 | M2 × 12 pan head screw | 8 | 6816 (same page) | $0.05 | $3.59 | $0.40 |
| 207 | M2.5 × 16 pan head screw | 4 | [6825](https://boltdepot.com/BrowseList?Units=Metric&Category=Machine_screws&F_Head_style=Pan&F_Diameter=2.5mm&F_Thread_pitch=0.45mm) | $0.09 | $4.75 | $0.36 |
| 208 | M2.5 hex nut | 4 | [7363](https://boltdepot.com/BrowseList?Units=Metric&Category=Nuts&F_Diameter=2.5mm&F_Thread_pitch=0.45mm) | $0.07 | $2.31 | $0.28 |
| | **Fasteners, 64 pieces** | | | | | **$4.04** |

Parts 209 (M2 × 4 horn screw) and 210 (double-arm horn) come in the servo's bag, per the register.

## Printed material

One set of printed parts is about 352 cm³ solid (372 cm³ less the 20 cm³ holder 103-C, which is not printed: the robot uses the kit's holder, 2026-12-10). Every part is priced in plain ABS (changed 2026-12-06: the register lists the leg links 104-K, 105-M and 111-C in Inland ABS-CF, but this list uses ABS for the whole print). The hip and knee support bodies are yellow, everything else black (2026-12-10).

| Material | Parts | Solid volume | Solid mass | Mass at about 75 % fill | Spool | Cost used | Out of pocket |
|---|---|---|---|---|---|---|---|
| Inland ABS 1.75 mm, black | 101-K, 102-G, 104-K × 2, 105-M, 111-C, 108 × 4 | 325.5 cm³ | 332 g | 249 g | [Micro Center SKU 407593](https://www.microcenter.com/search/search_results.aspx?Ntt=inland+1.75mm+ABS+filament+1kg+black): $11.99 for 1 kg (list $16.99), **shown as buy in store** | **$2.99** | **$11.99** |
| Inland ABS 1.75 mm, yellow | 106-D, 107-D, 109-D, 110-D (hip and knee support bodies) | 26.6 cm³ | 27 g | 20 g | Inland yellow ABS, 1 kg: **price not checked**, taken as the black spool's $11.99 | **$0.24** | **$11.99** |
| **Printed material** | 14 parts | 352.1 cm³ | 359 g | 269 g | | **$3.23** | **$23.98** |

- One 1 kg black spool covers a full set with room for a reprint of the legs. The yellow parts need under 30 g, so most of the yellow spool is left over.
- Printed fully solid the share is $4.31 instead of $3.23.
- The 75 % figure is the brief's "about 290 g at typical infill". Supports, brims and failed prints are not counted. Mass uses the register's ABS density, 1.02 g/cm³.
- Second seller: [Polymaker PolyLite ABS](https://us.polymaker.com/products/polylite-abs), $18.99 for 1 kg, ships.
- For reference, the ABS-CF spool (Micro Center SKU 772244) was $24.99 for 1 kg on the same day; it is not in the totals.

## How the totals add up

| Group | Cost used | Out of pocket |
|---|---|---|
| Electronics | $105.09 | $105.09 |
| Servos | $31.20 | $31.20 |
| Power | $8.24 | $16.23 |
| Fasteners | $4.04 | $4.04 |
| Printed material | $3.23 | $23.98 |
| **Total** | **$151.80** | **$180.54** |

## Notes and flags

- **Nano Motor Carrier is sold separately.** The Arduino US store lists it on its own at $80.10 with an add-to-cart button, so the kit is not needed to get one. It is the only seller whose page could be read: DigiKey and Mouser block automated reading, and Newark timed out.
- **Nano 33 IoT:** the Arduino store was sold out on the day. SparkFun lists it as discontinued at $31.95. Micro Center lists it as shipping.
- **Servo identity is not confirmed.** The robot's servos are Goteck GS-D9025MG. No US seller page for that exact model number could be read (Amazon cannot be opened in this browser, eBay returned an error). The price used is DFRobot's "9025MG Metal Gear Servo", which RobotShop sells under the Goteck name. It is very likely the same servo, but the listing does not print "GS-D9025MG". The only page read with the exact model was [Evelta, India](https://evelta.com/gs-d9025mg-digital-micro-servo-motor-9g-full-metal-gear-for-rc-fixed-wing-helicopter-drone), ₹714.99 including GST, which is not a US seller.
- **Battery holder:** the robot uses the kit's holder with two countersunk M3 holes drilled in its base (fab sheet FAB-103); nothing is printed for it. The kit's holder is not sold on its own, so the SparkFun holder is priced as a stand-in: it has bare leads, the XT30 pigtail has to be soldered to it, and it needs the same two holes. Its fit and the pigtail's gender against the carrier's socket were not checked.
- **Wiring:** the servos plug straight into the carrier, and the carrier charges the cell through the Nano's USB port, so no charger or servo cable is priced. A USB micro-B cable is needed to program and charge ($2.10 at the Arduino store) and is not in the totals.
- **Filament at Micro Center** showed "buy in store" for the spool with no store selected. Whether they ship was not checked.
- **Fasteners** have one seller only. McMaster-Carr returned an empty page to automated reading.
- **Not priced:** the printer, tools, solder, and the trial or gauge parts (112 to 117).

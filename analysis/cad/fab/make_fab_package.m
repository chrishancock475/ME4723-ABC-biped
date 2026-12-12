function make_fab_package(only)
% MAKE_FAB_PACKAGE  ME 4723 Deliverable #2 - Final Drawing and Fabrication Package, Team ABC biped AS BUILT = rev L, the robot at the Expo (2026-12-07).
% One multi-page PDF, every sheet ANSI B (17 x 11 in) with the same border and title block:
%   docs/fabrication_package/ABC_Biped_Fabrication_Package.pdf  (+ PNG previews in docs/fabrication_package/png)
% The robot as built = walker assy revL.SLDASM with support legs 108-D (fab/make_asbuilt_asm.py writes fab/stl_asbuilt
% from cad/renders_revL/stl). Every printed part in plain ABS (the register's ABS-CF for 104-K, 105-M, 111-C was not
% used), every nut in a hex pocket, lightly fused in with a soldering iron. Part views: STLs in part coordinates (fab/stl,
% from fab_geometry.ps1, fab_geometry_asbuilt.ps1 and fab_geometry_revL.ps1); faces white, feature + silhouette edges
% black. Dimensions come from the CAD faces (fab/geometry*.json; fab/geom_summary.py lists them) and the part register.
% The rev J draft of 2026-11-23 is in git (dced1049); the rev K package of 2026-12-07 is in git too.  make_fab_package('FAB-101') rebuilds one sheet (PNG only).
if nargin < 1, only = ''; end
here = fileparts(mfilename('fullpath')); cad = fileparts(here); root = fileparts(fileparts(cad));
out = fullfile(root, 'docs', 'fabrication_package'); if ~exist(fullfile(out, 'png'), 'dir'), mkdir(fullfile(out, 'png')); end
pdf = fullfile(out, 'ABC_Biped_Fabrication_Package.pdf');
if isempty(only)
  if exist(pdf, 'file'), delete(pdf); end
  delete(fullfile(out, 'png', '*.png'));
end
D.part = @(k) stlread(fullfile(here, 'stl', [k '.STL']));
D.asm = loadAsm(fullfile(here, 'stl_asbuilt'));
D.bom = bomTable();
S = sheets(); pg = {}; tmp = tempname; mkdir(tmp);
for i = 1:numel(S)
  if ~isempty(only) && ~strcmp(S(i).no, only), continue, end
  f = newSheet(); S(i).fn(f, D, S(i)); finishSheet(f, S(i));
  titleBlock(f, S(i), i, numel(S));
  if isempty(only), pg{end + 1} = fullfile(tmp, sprintf('%02d.png', i)); exportgraphics(f, pg{end}, 'Resolution', 200); end %#ok<AGROW>
  exportgraphics(f, fullfile(out, 'png', sprintf('%02d_%s.png', i, S(i).no)), 'Resolution', 110);
  close(f); fprintf('sheet %d/%d %s done\n', i, numel(S), S(i).no);
end
if isempty(only)   % exportgraphics' own PDF cut off the bottom of each sheet: pack full-sheet PNGs instead
  [st, msg] = system(sprintf('python "%s" "%s" 200 %s', fullfile(here, 'pngs_to_pdf.py'), pdf, strjoin(strcat('"', pg, '"'), ' ')));
  if st, error('pngs_to_pdf failed: %s', msg); end
  rmdir(tmp, 's'); fprintf('%s', msg);
end
end

%% ================================================================ sheet list
function S = sheets()
R = 'C. HANCOCK';      % team member principally responsible for the design of the part(s) on the sheet
S = struct('no', {}, 'title', {}, 'part', {}, 'rev', {}, 'mat', {}, 'resp', {}, 'fn', {});
add('FAB-000', 'DRAWING INDEX, GENERAL NOTES, PRINT SCHEDULE', '-', 'C', '-', R, @shIndex);
add('FAB-001', 'GENERAL ASSEMBLY, BIPED AS BUILT', 'ASSY', 'L', 'SEE FAB-002', R, @shAssembly);
add('FAB-002', 'BILL OF MATERIALS', 'ASSY', 'L', 'SEE TABLE', R, @shBom);
add('FAB-003', 'EXPLODED VIEW AND ASSEMBLY SEQUENCE', 'ASSY', 'L', 'SEE FAB-002', R, @shExploded);
add('FAB-004', 'HIP JOINT ASSEMBLY (LEFT SHOWN)', 'ASSY', 'L', 'SEE FAB-002', R, @shHip);
add('FAB-005', 'KNEE JOINT ASSEMBLY (LEFT SHOWN)', 'ASSY', 'L', 'SEE FAB-002', R, @shKnee);
add('FAB-006', 'ELECTRONICS AND BATTERY MOUNT ASSEMBLY', 'ASSY', 'L', 'SEE FAB-002', R, @shElec);
add('FAB-007', 'WIRING DIAGRAM', 'ASSY', 'L', '-', R, @shWiring);
add('FAB-101', 'CHASSIS, ARDUINO', '101', 'K', 'ABS BLACK, FDM', R, @sh101);
add('FAB-102', 'BRACKET, BATTERY DROP 70 mm', '102', 'G', 'ABS BLACK, FDM, 100% INFILL', R, @sh102);
add('FAB-103', 'HOLDER, 18650 CELL - SCREW MOUNT', '103', 'C', 'SUPPLIED HOLDER (MODIFIED)', R, @sh103);
add('FAB-104', 'THIGH LINKAGE', '104', 'K', 'ABS BLACK, FDM', R, @sh104);
add('FAB-105', 'SHIN AND FOOT, LEFT (105) AND RIGHT (111)', '105 / 111', 'M / C', 'ABS BLACK, FDM', R, @sh105);
add('FAB-106', 'HIP SUPPORT BODY, LEFT (106) AND RIGHT (107)', '106 / 107', 'D / D', 'ABS YELLOW, FDM', R, @sh106);
add('FAB-108', 'SUPPORT LEG, JOURNAL RING', '108', 'D', 'ABS BLACK, FDM', R, @sh108);
add('FAB-109', 'KNEE SUPPORT BODY, LEFT (109) AND RIGHT (110)', '109 / 110', 'D / D', 'ABS YELLOW, FDM', R, @sh109);
add('FAB-210', 'SERVO HORN, DOUBLE ARM - DRILLING', '210', 'A', 'SUPPLIED WITH SERVO (MODIFIED)', R, @sh210);
  function add(no, t, p, r, m, resp, fn)
    S(end + 1) = struct('no', no, 'title', t, 'part', p, 'rev', r, 'mat', m, 'resp', resp, 'fn', fn);
  end
end

%% ================================================================ BOM data
function B = bomTable()
% item, part no, description, qty, material / spec, vendor, vendor P/N, unit price [USD], drawing
% Prices: docs/BOM_price_list.md, checked 2026-12-06 (USD, before shipping and tax). Quantities: the robot as built (rev L).
% Item 27 (M2 x 10, new in rev L) is added at the end so that items 1 to 26 keep their numbers.
% Printed parts: ABS filament only, solid (100% infill = upper bound): CAD volume x 1.04 g/cm3 x $11.99/kg.
fil = @(v) sprintf('%.2f', v*1.04*11.99/1000); P = 'In-house print'; F = 'Inland ABS black, SKU 407593'; Fy = 'Inland ABS yellow (priced as black)';
B = {
 1, '101-K', 'Chassis, Arduino',                          1, 'ABS, FDM (78.1 cm3)',              P, F, fil(78.09), 'FAB-101'
 2, '102-G', 'Bracket, battery drop 70 mm',               1, 'ABS, FDM, 100% infill (9.6 cm3)',  P, F, fil(9.57),  'FAB-102'
 3, '103-C', 'Holder, 18650 cell, drilled',               1, 'Supplied holder + 2 csk holes',    'SparkFun (or kit)', 'PRT-12899',             '1.25',     'FAB-103'
 4, '104-K', 'Thigh linkage',                             2, 'ABS, FDM (33.8 cm3 ea.)',          P, F, fil(33.79), 'FAB-104'
 5, '105-M', 'Shin and foot, left',                       1, 'ABS, FDM (71.5 cm3)',              P, F, fil(71.47), 'FAB-105'
 6, '111-C', 'Shin and foot, right',                      1, 'ABS, FDM (71.5 cm3)',              P, F, fil(71.48), 'FAB-105'
 7, '106-D', 'Hip support body, left',                    1, 'ABS yellow, FDM (6.1 cm3)',        P, Fy, fil(6.09),  'FAB-106'
 8, '107-D', 'Hip support body, right',                   1, 'ABS yellow, FDM (6.1 cm3)',        P, Fy, fil(6.09),  'FAB-106'
 9, '108-D', 'Support leg, journal ring',                 4, 'ABS, FDM (6.9 cm3 ea.)',           P, F, fil(6.87),  'FAB-108'
10, '109-D', 'Knee support body, left',                   1, 'ABS yellow, FDM (7.2 cm3)',        P, Fy, fil(7.16),  'FAB-109'
11, '110-D', 'Knee support body, right',                  1, 'ABS yellow, FDM (7.2 cm3)',        P, Fy, fil(7.16),  'FAB-109'
12, '-',     'Arduino Nano 33 IoT, with headers',         1, 'Microcontroller board, IMU, BLE',  'Micro Center',      'SKU 106807 (ABX00032)', '24.99', 'FAB-006'
13, '-',     'Arduino Nano Motor Carrier',                1, 'Servo / battery carrier board',    'Arduino (US store)','ABX00041',              '80.10', 'FAB-006'
14, '-',     'Micro servo, Goteck GS-D9025MG',            4, 'Digital, metal gear, 9025 size',   'DFRobot',           'SER0011',               '7.80',  'FAB-004'
15, '210-A', 'Servo horn, double arm (drilled)',          4, 'Supplied with item 14',            'With item 14',      '-',                     '0.00',  'FAB-210'
16, '209-A', 'Screw, servo horn, M2 x 4',                 4, 'Supplied with item 14',            'With item 14',      '-',                     '0.00',  'FAB-004'
17, '205-A', 'Screw, pan head, M2 x 8',                  12, 'ISO 7045, 18-8 stainless',         'Bolt Depot',        '6814',                  '0.05',  'FAB-004'
18, '211-A', 'Screw, pan head, M2 x 12',                  8, 'ISO 7045, 18-8 stainless',         'Bolt Depot',        '6816',                  '0.05',  'FAB-004'
19, '204-A', 'Nut, hex, M2',                             24, 'ISO 4032, 18-8 stainless',         'Bolt Depot',        '7362',                  '0.07',  'FAB-004'
20, '207-A', 'Screw, pan head, M2.5 x 16',                4, 'ISO 7045, 18-8 stainless',         'Bolt Depot',        '6825',                  '0.09',  'FAB-006'
21, '208-A', 'Nut, hex, M2.5',                            4, 'ISO 4032, 18-8 stainless',         'Bolt Depot',        '7363',                  '0.07',  'FAB-006'
22, '202-A', 'Screw, socket head cap, M3 x 8',            2, 'ISO 4762, 18-8 stainless',         'Bolt Depot',        '6379',                  '0.06',  'FAB-006'
23, '203-A', 'Screw, flat (csk) head, M3 x 10',           2, '18-8 stainless, 90 deg head',      'Bolt Depot',        '6865',                  '0.06',  'FAB-006'
24, '201-A', 'Nut, hex, M3',                              4, 'ISO 4032, 18-8 stainless',         'Bolt Depot',        '4773',                  '0.07',  'FAB-006'
25, '-',     'Li-ion cell 18650, Samsung INR18650-30Q',   1, '3000 mAh, flat top, 18.4 x 65.0',  '18650 Battery Store','Samsung 30Q',          '4.99',  'FAB-007'
26, '-',     'Battery lead, XT30 pigtail, 16 AWG',        1, 'Pack of 5 ($9.99); one used',      'GetFPV',            'XT30 pigtail 16AWG',    '2.00',  'FAB-007'
27, '206-A', 'Screw, pan head, M2 x 10',                  4, 'ISO 7045, 18-8 stainless',         'Bolt Depot',        '6815',                  '0.05',  'FAB-004'
};
end

%% ================================================================ sheets
function shIndex(f, ~, ~)
pa = paper(f);
txt(pa, 0.8, 10.2, 'DRAWING INDEX', 14, 'bold');
S = sheets(); rows = cell(numel(S), 5);
for i = 1:numel(S), rows(i, :) = {S(i).no, S(i).title, sprintf('%d', i), partRev(S(i)), S(i).mat}; end
tbl(pa, 0.8, 9.95, [0.8 4.2 0.55 1.25 2.55], {'DWG NO', 'TITLE', 'SHEET', 'PART / REV', 'MATERIAL'}, rows, 0.235, 7.5);
y = 9.95 - 0.235*(numel(S) + 1) - 0.4;
txt(pa, 0.8, y, 'PRINT SCHEDULE (ONE ROBOT: 14 PRINTED PARTS, 10 PART NUMBERS)', 11, 'bold');
P = {
 '101-K', '1', 'Upright, floor on the plate',                         'None: the windows and openings bridge'
 '102-G', '1', 'Long plate on the plate',                             'Under the small plate; 100% infill'
 '104-K', '2', 'Flat inboard (horn pocket) face on the plate',        'None'
 '105-M, 111-C', '1 + 1', 'On its side, plate (horn pocket) face down', 'Tree supports under the foot and tab'
 '106-D, 107-D', '1 + 1', 'Standing on the front face',               'None (pads overhang less than 45 deg)'
 '108-D', '4', 'Lying on the outside face, ring axis upright',        'None'
 '109-D, 110-D', '1 + 1', 'Standing on the end face that points up the thigh', 'None'};
tbl(pa, 0.8, y - 0.2, [1.05 0.6 3.9 3.8], {'PART', 'QTY', 'ORIENTATION ON THE PLATE', 'SUPPORTS'}, P, 0.22, 7.5);
y = y - 0.2 - 0.22*(size(P, 1) + 1) - 0.22;
N = {'Printer and profile used for the robot: Bambu Lab H2S, 0.4 mm nozzle, ABS 1.75 mm, nozzle 270 C, plate 115 C (textured PEI), chamber 60 C,', ...
     '0.10 mm layers, 2 walls, 10% gyroid infill (item 2: 100%). Print files: folder "STL for printing" of the repository (file name = part no - rev).', ...
     'Every printed part is plain ABS: black, except the hip and knee support bodies (items 7, 8, 10, 11), which are yellow.', ...
     'The CAD files of items 4 to 6 carry "CF" in their names and ABS-CF as their material (a design option): print them in ABS.'};
for i = 1:numel(N), txt(pa, 0.8, y - 0.2*(i - 1), N{i}, 7.5); end
txt(pa, 10.6, 10.2, 'GENERAL NOTES (ALL SHEETS)', 12, 'bold');
G = {'1. Dimensions in millimeters. Third-angle projection. Dimensioning and', ...
     '    tolerancing per ASME Y14.5-2018.', ...
     '2. Unless otherwise specified: linear +/-0.2; angles +/-1 deg; printed holes', ...
     '    +0.15/-0.00. Position tolerances apply to the hole axes.', ...
     '3. Printed parts are defined by the CAD model named on each sheet. The', ...
     '    drawings give the functional dimensions to inspect; a profile that is', ...
     '    not dimensioned is basic to the model, profile tolerance 0.4.', ...
     '4. Clearance holes may be printed and drilled to size: 2.2 (M2, horn),', ...
     '    2.4 (M2), 2.9 (M2.5), 3.4 (M3). No screw threads into the plastic:', ...
     '    every screw takes a nut in a hex pocket. Clear supports and stringing', ...
     '    from every hole, pocket and bore.', ...
     '5. Each printed part carries its part number and rev, engraved 0.6 deep.', ...
     '    Check the engraving before assembly: items 5 / 6, 7 / 8 and 10 / 11', ...
     '    are handed pairs.', ...
     '6. Fasteners: metric coarse thread. Tighten by hand until the head seats;', ...
     '    the clamped material is printed ABS. Limits: 0.15 N m (M2), 0.3 N m', ...
     '    (M2.5), 0.5 N m (M3). No thread-locker.', ...
     '    Nut pockets: M2 4.2 A/F, M2.5 5.2 A/F, M3 5.7 A/F. Press each nut', ...
     '    into its pocket and heat it lightly with a soldering iron: the ABS', ...
     '    fuses to the nut so it cannot fall out. Keep the thread clear.', ...
     '7. Purchased items (12 to 14, 25, 26) are not drawn: vendor data apply.', ...
     '    Changes (FAB-007): knee servo leads +120 mm, spliced, under heat-', ...
     '    shrink; the carrier''s XT30 socket moved to the other face.', ...
     '8. Deburr; break sharp edges 0.2 max. Ream or sand the journal bore of', ...
     '    item 9 until the link swings freely on its journal (FAB-108).', ...
     '9. Source CAD: analysis/cad/new_parts (repository ABC-biped); assembly', ...
     '    walker assy revL.SLDASM, with item 9 as 108-D (the assembly has', ...
     '    108-C: the same part with its two holes 2 mm further from face A).', ...
     '10. Item numbers on every sheet are those of FAB-002.'};
for i = 1:numel(G), txt(pa, 10.6, 9.9 - 0.235*(i - 1), G{i}, 8); end
end

function shAssembly(f, D, ~)
pa = paper(f); cx = 687.86;
V1 = asmFit(f, D.asm, [0 0 1], [0 1 0], [1.3 3.7 4.9 9.7], 0.5);
x2 = V1.pos(1) + V1.pos(3) + 1.1; V2 = asmFit(f, D.asm, [1 0 0], [0 1 0], [x2, 3.7, x2 + 3.4, 9.7], V1.sc);
x3 = V2.pos(1) + V2.pos(3) + 1.3; V3 = asmFit(f, D.asm, [-1 0.8 1.1], [0 1 0], [x3, 3.7, 12.2, 9.7], V1.sc);
label(f, V1, 'FRONT'); label(f, V2, 'LEFT SIDE'); label(f, V3, 'ISOMETRIC');
balloons(f, V3, D.asm, [1 2 3 4 5 6 9 13 14]);
dimH(V1, [cx - 76 941.1 1300], [cx + 76 941.1 1300], 5, '152 REF');
dimV(V1, [cx - 76 710.6 1300], [cx - 76 941.1 1300], -7, '230.5 REF');
dimV(V1, [cx + 76 810.61 1300], [cx + 76 910.57 1300], 7, '100');
dimV(V1, [cx + 76 710.6 1300], [cx + 76 810.61 1300], 7, '100');
dimH(V2, [cx 710.6 1252.8], [cx 710.6 1346.4], -6, '93.6 REF');
rows = D.bom(:, [1 2 3 4 9]); rows(:, 1) = cellfun(@num2str, rows(:, 1), 'Uni', 0); rows(:, 4) = cellfun(@num2str, rows(:, 4), 'Uni', 0);
tbl(pa, 12.5, 10.3, [0.35 0.5 2.3 0.3 0.6], {'ITEM', 'PART', 'DESCRIPTION', 'QTY', 'DWG'}, rows, 0.215, 6.5);
n = {'Shown with the legs straight down (hip and knee angles 0). Hip axis to knee axis 100; knee axis to sole 100; sole radius 200.', ...
     'Left = the robot''s left (+X of the CAD). The Nano''s USB socket faces left. Stand pose: one hip +7.5 deg, the other -7.5 deg.', ...
     'Mass with the cell: 0.47 kg (CAD model). Items 7, 8, 10 to 12 and the hardware (15 to 24, 27): see FAB-003 to FAB-006.'};
for i = 1:numel(n), txt(pa, 0.8, 2.9 - 0.24*(i - 1), n{i}, 8); end
end

function shBom(f, D, ~)
pa = paper(f);
txt(pa, 0.8, 10.2, 'BILL OF MATERIALS - BIPED AS BUILT (ONE ROBOT)', 14, 'bold');
rows = D.bom; rows(:, 1) = cellfun(@num2str, rows(:, 1), 'Uni', 0); rows(:, 4) = cellfun(@num2str, rows(:, 4), 'Uni', 0);
ext = cell(size(rows, 1), 1); tot = 0;
for i = 1:size(rows, 1), p = str2double(rows{i, 8}); ext{i} = sprintf('%.2f', p*D.bom{i, 4}); tot = tot + p*D.bom{i, 4}; end
rows = [rows(:, 1:8) ext rows(:, 9)];
rh = 0.232;
tbl(pa, 0.8, 9.95, [0.45 0.65 2.95 0.4 2.45 1.45 1.75 0.7 0.7 0.75], ...
    {'ITEM', 'PART NO', 'DESCRIPTION', 'QTY', 'MATERIAL / SPEC', 'VENDOR', 'VENDOR P/N', 'UNIT $', 'EXT $', 'DWG'}, rows, rh, 7.3);
y = 9.95 - rh*(size(rows, 1) + 1) - 0.25;
txt(pa, 0.8, y, sprintf('TOTAL, items 1 to 27: $%.2f (USD, before shipping and tax; prices checked 2026-12-06)', tot), 10, 'bold');
N = {'Unit price = price for one piece. Printed parts: filament only, priced solid (upper bound): CAD volume x 1.04 g/cm3 x $11.99 per kg (Inland ABS 1.75 mm, Micro Center).', ...
     'Items 3, 12, 13 and 25 are also supplied in the Arduino Engineering Kit Rev 2 (AKX00022), from which the team took them, with one of the four servos.', ...
     'Item 14: the servos on the robot are Goteck GS-D9025MG; DFRobot SER0011 is the 9025MG micro servo. Each comes with items 15 and 16.', ...
     'Item 25: the holder takes an 18.4 x 65 cell. Use an unprotected flat-top cell; a protected button-top cell (about 69 long) does not fit. The carrier charges the cell over the Nano''s USB.', ...
     'Not listed: about 0.25 m of 3-wire servo lead (knee extensions, 120 mm each) and heat-shrink tubing, from shop stock.', ...
     'Fasteners: Bolt Depot item numbers, sold singly. Sources: microcenter.com, store-usa.arduino.cc, dfrobot.com, sparkfun.com, boltdepot.com, 18650batterystore.com, getfpv.com.'};
yy = y - 0.26; for i = 1:numel(N), for ln = wrapText(N{i}, 128), txt(pa, 0.8, yy, ln{1}, 7.3); yy = yy - 0.17; end, end
end

function shExploded(f, D, ~)
pa = paper(f);
E = explode(D.asm);
V = asmFit(f, E, [-1 0.8 1.1], [0 1 0], [1.5 3.4 9.9 10.1], 0.5);
label(f, V, 'EXPLODED ISOMETRIC');
balloons(f, V, E, [1:14 20 22 23 26]);
txt(pa, 11.0, 10.2, 'ASSEMBLY SEQUENCE', 12, 'bold');
st = {'0. Nuts first: press all 32 nuts (19, 21, 24) into their hex pockets and', ...
      '    fuse each lightly with a soldering iron so it cannot fall out', ...
      '    (FAB-000, note 6). Lengthen the knee servo leads (FAB-007).', ...
      '1. Battery mount: holder (3) under the small plate of the bracket (2),', ...
      '    2x M3x10 csk (23) from inside the holder into the M3 nuts (24) in', ...
      '    the two bosses on the small plate.', ...
      '2. Bracket (2) to the chassis floor (1): 2x M3x8 (22) from below into', ...
      '    the M3 nuts (24) in the pockets on the floor top.', ...
      '3. Motor Carrier (13) on the standoffs: 4x M2.5x16 (20) from the top', ...
      '    into the nuts (21) under the floor. Plug the Nano (12) in.', ...
      '4. Hip servos (14) through the side-wall windows, tabs outside. Hip', ...
      '    support body (7 left, 8 right) over the servo case onto its tabs:', ...
      '    2x M2x12 (18) each into the nuts (19) in the wall''s inner face.', ...
      '5. Knee servos (14) through the thigh (4) windows, tabs on the inboard', ...
      '    face. Knee support body (10 left, 11 right) over the case: 2x M2x12', ...
      '    (18) from the body''s foot plate into the nuts in the thigh''s outer face.', ...
      '6. Horns (15, drilled per FAB-210) into the thigh and shin pockets:', ...
      '    2x M2x8 (17) per horn from the horn side into the nuts in the wells.', ...
      '7. Center the servos (app: Motors > Home all). Press each horn onto its', ...
      '    spline with the leg straight down; horn screw (16).', ...
      '8. Support legs (9): ring over the link''s journal, tongue on the body''s', ...
      '    arch. Hips: from outside, 2x M2x10 (27) from the top. Knees: from', ...
      '    the inboard side, 2x M2x8 (17) from the front. Nuts in the arch.', ...
      '9. Cell (25) into the holder; battery lead to the carrier (FAB-007).', ...
      '10. Set the servo zeros in the app (Servo zeros tab), legs straight.', ...
      'Detail: hip FAB-004, knee FAB-005, boards and battery FAB-006.'};
for i = 1:numel(st), txt(pa, 11.0, 9.9 - 0.235*(i - 1), st{i}, 7.8); end
end

function shHip(f, D, ~)
pa = paper(f); A = D.asm;
pick = @(pat) A(cellfun(@(n) ~isempty(regexp(n, pat, 'once')), {A.name}));
H = pick(['(101-K|ServoMotor 2-6$|106-D|104-K thigh linkage nut wells CF-2$|108-D support leg-1$|210-A servo horn double arm drilled-2$|' ...
          '209-A M2x4 servo horn screw-2$|205-A M2x8 pan head screw-(3|4)$|206-A M2x10 pan head screw-(1|2)$|204-A M2 hex nut-(3|4|14|16|17|18)$|211-A M2x12 pan head screw-(2|4)$)']);
H = explodeAxis(H, [1 0 0], {'ServoMotor', 16; '204-A M2 hex nut-(14|16)$', -12; '106-D', 40; '204-A M2 hex nut-(17|18)$', 40; '211-A', 66; ...
                             '205-A M2x8 pan head screw-(3|4)$', 72; '210-A', 86; '104-K', 100; '204-A M2 hex nut-(3|4)$', 122; '209-A', 140; '108-D', 158; '206-A', 158});
H = explodeAxis(H, [0 1 0], {'206-A', 24; '204-A M2 hex nut-(17|18)$', -12});
H = clipY(H, [862 975]);
V1 = asmFit(f, H, [0.55 0.4 1], [0 1 0], [1.3 3.6 10.6 10.0], 0.75);
label(f, V1, 'HIP JOINT (LEFT), EXPLODED ALONG THE HIP AXIS - PARTIAL VIEW OF ITEMS 1 AND 4');
balloons(f, V1, H, [1 4 7 9 14 15 16 17 18 19 27]);
txt(pa, 12.0, 10.2, 'HIP JOINT', 12, 'bold');
n = {'1. Servo (14) through the wall window of the chassis (1), tabs outside.', ...
     '2. Body (7; right side 8) over the servo case onto the tabs: 2x M2x12', ...
     '    (18) through body, tab and wall; nuts (19) in the pockets in the', ...
     '    wall''s inner face.', ...
     '3. Horn (15) in the thigh (4) pocket: 2x M2x8 (17) from the horn side', ...
     '    through horn and thigh at the outer horn holes (13.5 from the', ...
     '    axis) into the nuts (19) in the hex wells of the thigh''s outer face.', ...
     '    Inner horn holes: not used.', ...
     '4. Servo centered (1500 us). Thigh with its horn onto the spline, leg', ...
     '    straight down; horn screw (16) in through the journal bore.', ...
     '5. Support leg (9) from outside: ring over the thigh''s journal, tongue', ...
     '    on the body''s arch; 2x M2x10 (27) from the top through tongue and', ...
     '    arch into the nuts (19) in the pockets under the arch.', ...
     'FITS', ...
     'Journal 12.0 in ring bore 12.3. Ring face 0.3 from the thigh''s rim.', ...
     'Arch 2.5 above the thigh''s round top; pad r 20.2 over the plate''s', ...
     'r 20 top (0.2 play). The thigh must swing freely from -40 to +60 deg', ...
     'with the servo unpowered.', ...
     'Stand pose: hips +7.5 / -7.5 deg; the foot tabs then clear each other.'};
for i = 1:numel(n), w = 'normal'; if strcmp(n{i}, 'FITS'), w = 'bold'; end, txt(pa, 12.0, 9.9 - 0.235*(i - 1), n{i}, 7.8, w); end
end

function shKnee(f, D, ~)
pa = paper(f); A = D.asm;
pick = @(pat) A(cellfun(@(n) ~isempty(regexp(n, pat, 'once')), {A.name}));
K = pick(['(104-K thigh linkage nut wells CF-2$|ServoMotor 2-5$|109-D|211-A M2x12 pan head screw-(7|8)$|204-A M2 hex nut-(7|8|11|12|21|22)$|105-M|' ...
          '210-A servo horn double arm drilled-4$|209-A M2x4 servo horn screw-4$|205-A M2x8 pan head screw-(7|8|15|16)$|108-D support leg-4$)']);
K = explodeAxis(K, [1 0 0], {'204-A M2 hex nut-(11|12)$', 96; '104-K', 70; 'ServoMotor', 42; '109-D', 18; '204-A M2 hex nut-(21|22)$', 6; '211-A', 4; ...
                             '205-A M2x8 pan head screw-(7|8)$', -16; '210-A', -30; '105-M', -44; '204-A M2 hex nut-(7|8)$', -60; '209-A', -76; ...
                             '108-D', -92; '205-A M2x8 pan head screw-(15|16)$', -92});
K = explodeAxis(K, [0 0 1], {'205-A M2x8 pan head screw-(15|16)$', 24});
K = clipY(K, [770 850]);
V2 = asmFit(f, K, [-0.55 0.4 1], [0 1 0], [1.3 3.6 10.6 10.0], 1);
label(f, V2, 'KNEE JOINT (LEFT), EXPLODED ALONG THE KNEE AXIS - PARTIAL VIEW OF ITEMS 4 AND 5');
balloons(f, V2, K, [4 5 9 10 14 15 16 17 18 19]);
txt(pa, 12.0, 10.2, 'KNEE JOINT', 12, 'bold');
n = {'1. Knee servo (14) through the window of the thigh (4), tabs on the', ...
     '    thigh''s inboard face. Its lead lengthened 120 mm (FAB-007).', ...
     '2. Body (10; right knee 11) over the servo case onto the tabs: 2x', ...
     '    M2x12 (18) from the body''s foot plate through foot plate, tab and', ...
     '    thigh into the nuts (19) in the pockets in the thigh''s outer face.', ...
     '3. Horn (15) in the shin (5 left, 6 right) pocket: 2x M2x8 (17) from', ...
     '    the horn side at the outer horn holes into the nuts (19) in the', ...
     '    hex wells of the shin.', ...
     '4. Servo centered. Shin with its horn onto the spline, leg straight;', ...
     '    horn screw (16) in through the journal bore.', ...
     '5. Support leg (9) from the inboard side: ring over the shin''s', ...
     '    journal, tongue on the front of the arch; 2x M2x8 (17) from the', ...
     '    front through tongue and arch into the nuts (19) in the arch.', ...
     'FITS', ...
     'Journal 12.0 in ring bore 12.3; arch 2.5 in front of the shin''s round', ...
     'top; pad r 19.8 under the shin''s collar r 19.6. The shin must swing', ...
     'freely from -70 to +20 deg with the servo unpowered.', ...
     'The shin sits inboard of the thigh; the foot tab points inboard.', ...
     'Left shin = 105 (item 5), right shin = 111 (item 6): not interchangeable.'};
for i = 1:numel(n), w = 'normal'; if strcmp(n{i}, 'FITS'), w = 'bold'; end, txt(pa, 12.0, 9.9 - 0.235*(i - 1), n{i}, 7.8, w); end
end

function shElec(f, D, ~)
pa = paper(f);
A = D.asm;
keep = cellfun(@(n) ~isempty(regexp(n, '(101-K|102-G|103-C|Arduino|XT30|20[1-3]-A|207-A|208-A)', 'once')), {A.name});
E = A(keep);
E = explodeAxis(E, [0 1 0], {'Arduino Nano 33', 40; 'Arduino Nano Motor', 22; '207-A', 45; '208-A', -18; '102-G', -22; '202-A', -34; '201-A M3 hex nut-1[12]$', -8; '103-C', -40; '203-A', -52; '201-A M3 hex nut-1[34]$', -22});
V = asmFit(f, E, [-1 0.35 1], [0 1 0], [1.4 3.5 9.6 10.1], 1);
label(f, V, 'CHASSIS, BOARDS AND BATTERY MOUNT, EXPLODED VERTICALLY');
balloons(f, V, E, [1 2 3 12 13 20 21 22 23 24 26]);
txt(pa, 10.8, 10.2, 'BOARDS AND BATTERY MOUNT', 12, 'bold');
n = {'1. Carrier (13): component side up on the 4 corner standoffs (6 high)', ...
     '    of the chassis (1). Its XT30 battery socket (26 mates with it) is', ...
     '    moved to the other face of the board (FAB-007), so the battery', ...
     '    lead from the cell below plugs straight into it.', ...
     '2. M2.5x16 (20) from the top through carrier and standoff into the', ...
     '    nut (21) in the pocket under the floor.', ...
     '3. Nano 33 IoT (12) plugs into the carrier headers, USB socket toward', ...
     '    the opening in the left wall. No screws.', ...
     '4. Bracket (2): long plate against the floor underside; M3x8 (22) from', ...
     '    below, M3 nuts (24) in the hex pockets on the floor top.', ...
     '5. Holder (3) under the small plate: M3x10 csk (23) from inside the', ...
     '    holder into the nuts (24) in the two bosses on the small plate.', ...
     '6. Cell (25): its center is 70 below the hip axis.', ...
     '7. Servo leads run up through the chassis windows to the carrier''s', ...
     '    SERVO headers (FAB-007). Leave slack for the full swing of each', ...
     '    joint; secure the knee leads along the thigh. The knee leads are', ...
     '    lengthened 120 mm (FAB-007) so that they reach the carrier.'};
for i = 1:numel(n), txt(pa, 10.8, 9.9 - 0.235*(i - 1), n{i}, 7.8); end
end

function shWiring(f, ~, ~)
pa = paper(f);
txt(pa, 0.8, 10.2, 'WIRING DIAGRAM (SCHEMATIC, NOT TO SCALE)', 14, 'bold');
blockBox(pa, 6.6, 5.2, 4.2, 3.7, 'NANO MOTOR CARRIER (ITEM 13)', {'Co-processor (SAMD11) with custom firmware 0.3v,', 'firmware/carrier_d11: one synchronized frame for', 'the 4 servos every 20 ms, 1 us pulse steps.', 'Charges the cell from the Nano''s USB.'});
blockBox(pa, 7.4, 5.5, 3.0, 1.0, 'NANO 33 IoT (ITEM 12)', {'Plugged into the carrier headers.', 'IMU and Bluetooth LE on board.'});
nm = {'SERVO, RIGHT HIP (ITEM 14)', 'SERVO, LEFT HIP (ITEM 14)', 'SERVO, RIGHT KNEE (ITEM 14)', 'SERVO, LEFT KNEE (ITEM 14)'}; jn = {'Joint 2', 'Joint 0', 'Joint 3', 'Joint 1'};
hd = {'SERVO1', 'SERVO2', 'SERVO3', 'SERVO4'}; yb = [8.3 7.25 6.2 5.15]; yh = [8.45 8.0 7.55 7.1];
for k = 1:4
  blockBox(pa, 0.9, yb(k), 3.2, 0.75, nm{k}, jn(k));
  rectangle(pa, 'Position', [5.75 yh(k) - 0.16 0.85 0.32], 'FaceColor', [0.93 0.93 0.93], 'LineWidth', 0.7);
  txt(pa, 5.8, yh(k), hd{k}, 7, 'bold');
  xm = 4.5 + 0.2*k; plot(pa, [4.1 xm xm 5.75], [yb(k) + 0.375, yb(k) + 0.375, yh(k), yh(k)], 'k', 'LineWidth', 1.1);
end
txt(pa, 4.2, 9.2, 'Each servo lead: YELLOW = signal, RED = +5 V, BROWN = ground.', 7, 'bold');
txt(pa, 4.2, 9.0, 'Plug it in with the colors on the header''s S / + / - marking.', 7);
blockBox(pa, 0.9, 3.5, 3.2, 0.95, '18650 CELL IN HOLDER (ITEMS 25, 3)', {'One cell, 3.0 to 4.2 V', 'Holder leads to the XT30 lead (26)'});
rectangle(pa, 'Position', [5.75 5.2 0.85 0.32], 'FaceColor', [0.93 0.93 0.93], 'LineWidth', 0.7); txt(pa, 5.8, 5.36, 'XT30 BATT', 6.5, 'bold');
plot(pa, [4.1 4.9 4.9 5.75], [4.15 4.15 5.42 5.42], 'r', 'LineWidth', 1.3); plot(pa, [4.1 5.1 5.1 5.75], [3.85 3.85 5.3 5.3], 'k', 'LineWidth', 1.3);
txt(pa, 4.2, 4.3, '+ (red)', 7); txt(pa, 4.2, 3.7, '- (black)', 7);
K = {'KNEE LEADS, +120 mm', ...
     'Splice 120 mm of 3-wire into each knee servo lead (all three wires, color to color:', ...
     'yellow signal, red +5 V, brown ground) so that it reaches the carrier from the knee.', ...
     'Heat-shrink tubing over every splice: no bare wire.', ...
     'XT30 SOCKET MOVED', ...
     'On the robot the socket is desoldered and soldered to the other face of the carrier,', ...
     'so the battery lead (26) from the cell goes straight to it. Left as supplied, it still', ...
     'reaches with the lead routed through the window in the chassis.'};
for i = 1:numel(K), w = 'normal'; if any(strcmp(K{i}, {'KNEE LEADS, +120 mm', 'XT30 SOCKET MOVED'})), w = 'bold'; end, txt(pa, 6.6, 4.75 - 0.2*(i - 1), K{i}, 7.3, w); end
blockBox(pa, 12.4, 7.3, 3.6, 1.0, 'PC OR PHONE APP', {'Bluetooth LE: commands and telemetry only.', 'The balance loop runs on the Nano.'});
plot(pa, [10.4 12.4], [6.3 7.6], 'k--', 'LineWidth', 0.9); txt(pa, 11.0, 7.3, 'Bluetooth LE', 7);
blockBox(pa, 12.4, 5.5, 3.6, 1.0, 'USB MICRO-B (ON THE NANO)', {'Programming, and charging the cell.', 'Reached through the left wall opening.'});
plot(pa, [10.4 12.4], [6.0 6.0], 'k', 'LineWidth', 1.1);
txt(pa, 0.8, 2.85, 'CONNECTION TABLE', 9, 'bold');
C = {'SERVO1', 'Right hip servo', 'Joint 2';  'SERVO2', 'Left hip servo', 'Joint 0';  'SERVO3', 'Right knee servo', 'Joint 3';  'SERVO4', 'Left knee servo', 'Joint 1'};
tbl(pa, 0.8, 2.7, [1.0 1.9 1.0], {'HEADER', 'CONNECTS TO', 'FIRMWARE'}, C, 0.21, 7.3);
n = {'Header order as plugged on the robot (firmware JOINT_CONNECTOR = {2, 4, 1, 3}). A lead plugged elsewhere', ...
     'is remapped in the app (Tuning > Wiring), not re-plugged.', ...
     'Nano to carrier: through the headers only (I2C to the co-processor, address 0x66).', ...
     'No other wiring: no separate regulator and no sensor outside the Nano.', ...
     'Check the polarity of the battery lead against the carrier''s + and - pads (not only the socket) before the first power-up.'};
for i = 1:numel(n), txt(pa, 5.0, 2.65 - 0.22*(i - 1), n{i}, 7.5); end
end

function blockBox(pa, x, y, w, h, t, s)
rectangle(pa, 'Position', [x y w h], 'LineWidth', 1.1, 'FaceColor', 'w');
txt(pa, x + 0.08, y + h - 0.16, t, 7.5, 'bold');
for i = 1:numel(s), txt(pa, x + 0.08, y + h - 0.16 - 0.17*i, s{i}, 6.5); end
end

%% ---------------------------------------------------------------- part sheets
function sh101(f, D, s)
T = D.part('101-K');
V = layout(f, T, eye(3), {'F', [0 0 1], [0 1 0], 'front'; 'T', [0 1 0], [0 0 -1], 'above'; 'R', [1 0 0], [0 1 0], 'right'}, 1.5);
F = V.F; Tp = V.T; Rt = V.R; iso(f, T, eye(3));
label(f, F, 'FRONT'); label(f, Tp, 'TOP'); label(f, Rt, 'RIGHT (+X, USB SIDE)');
% front
dimH(F, [-46 42 31], [46 42 31], 8, '92'); dimV(F, [46 -12 31], [46 42 31], 8, '54');
dimV(F, [-46 -12 31], [-46 -7 31], -6, '5');
dimH(F, [10 8 31], [33 8 31], -6, '23'); dimH(F, [-33 36 31], [33 36 31], 3, '66');
dimV(F, [33 -12 31], [33 8 31], 3, '20'); dimV(F, [-33 8 31], [-33 36 31], -4, '28');
note(F, [-21.5 8 31], [-21.5 0], 'Front and back walls: window 23 x 28, corners R3, through (2 places each wall).');
datum(F, [-25 -12 31], [0 -5], 'A');
% right (+X)
dimH(Rt, [46 42 -31], [46 42 31], 14, '62'); dimV(Rt, [46 -12 -31], [46 42 -31], 8, '54');
dimV(Rt, [46 -12 6.3], [46 22 6.3], -7, '34'); dimV(Rt, [46 22 6.3], [46 34.5 6.3], -7, '12.5');
dimH(Rt, [46 34.5 -17.3], [46 34.5 6.3], 4, '23.6');
note(Rt, [46 28.25 -12], [10 0], 'Hip servo window 23.6 x 12.5 through both side walls, 5.5 off center toward the rear (Z -17.3..6.3).');
dimH(Rt, [46 28.1 9], [46 28.1 -20], -20, '29');
note(Rt, [46 28.1 -20], [6 6], '4X D2.4 through both side walls, 40.1 above A, 29 apart (M2x12 servo tab screws); M2 nut pocket 4.2 A/F x 1.8 deep in the wall''s inner face at each (3.2 of wall left). POSITION D0.3 | A | B | C.');
note(Rt, [46 15.35 0], [0 -8], 'USB opening 12.5 x 9.5, corners R2, +X wall only, centered on Z, lower edge 22.6 above A.');
dimV(Rt, [46 -12 -6.25], [46 10.6 -6.25], 4, '22.6');
% top
dimH(Tp, [-37.3 0 -22.3], [37.3 0 -22.3], 8, '74.6'); dimV(Tp, [37.3 0 22.3], [37.3 0 -22.3], 12, '44.6');
note(Tp, [-37.3 0 -22.3], [-6 6], '4X D2.9 through the standoffs (M2.5x16 from the top); M2.5 nut pocket 5.2 A/F x 2.2 deep from the floor underside at each. POSITION D0.3 | A | B | C.');
dimH(Tp, [-20 0 0], [20 0 0], -36, '40');
note(Tp, [20 0 0], [6 4], '2X D3.4 through + hex pocket 5.7 A/F x 2.5 deep from the floor top (M3 nut, bracket screws). POSITION D0.3 | A | B | C.');
note(Tp, [0 0 0], [0 -6], 'D3.4 through, center (spare).');
note(Tp, [-37 0 -12], [8 8], 'Battery-socket opening 7.15 x 12.28 through the floor: X -40.6..-33.45, Z -18.3..-6.02.');
note(Tp, [38 0 22.3], [4 -8], 'Standoffs 4 places: pad |X| 33.6..41 x |Z| 18.6..26, 2 high; raised part |X| 35.3..41, 6 high above the floor top.');
note(Tp, [22 0 15], [-6 -6], 'Floor pockets 4 places, 2.5 deep: |X| 7..38, |Z| 7..23, less the corner |X| > 32.6 and |Z| > 17.6.');
datum(Tp, [-46 0 -10], [-5 0], 'B'); datum(Tp, [10 0 -31], [0 5], 'C');
partNotes(f, s, {'Model: 101-K arduino chassis nut pockets.SLDPRT. Make 1.', ...
  'Print upright, floor (datum A) on the plate; no supports.', ...
  'Walls 5 thick; floor 5 thick. Datum A flat within 0.3.', ...
  'Label "101 K" engraved 0.6 deep on the +Z wall outer face, below the window.', ...
  'Hip axis: 40.1 above A, on the center plane between the front and back walls.'});
end

function sh102(f, D, s)
T = D.part('102-G');
V = layout(f, T, eye(3), {'F', [0 0 1], [0 1 0], 'front'; 'B', [0 -1 0], [0 0 1], 'below'; 'R', [1 0 0], [0 1 0], 'right'}, 2);
F = V.F; Rt = V.R; iso(f, T, eye(3));
label(f, F, 'FRONT'); label(f, V.B, 'BOTTOM'); label(f, Rt, 'RIGHT');
dimH(F, [-32 0 0], [32 0 0], 12, '64'); dimV(F, [32 -3 0], [32 0 0], 4, '3');
dimV(F, [-32 -20 0], [-32 0 0], -6, '20'); dimH(F, [-10 -20 0], [10 -20 0], -4, '20');
dimH(F, [-20 0 0], [20 0 0], 6, '40'); note(F, [20 0 0], [4 6], '2X D3.4 through the long plate (M3x8 to the chassis floor). POSITION D0.3 | A | B.');
datum(F, [-26 0 0], [0 5], 'A');
dimH(Rt, [0 -20 -22.5], [0 -20 22.5], -5, '45'); dimH(Rt, [0 -20 -18], [0 -20 18], -10, '36');
note(Rt, [0 -18.5 18], [-4 -12], '2X D3.4 through the small plate, 36 apart (M3x10 countersunk screws from inside the holder), each in a boss D9.6 x 2.6 high on the plate''s top face with an M3 nut pocket 5.7 A/F x 2.6 deep. POSITION D0.3 | A | B.');
dimH(Rt, [0 0 -12], [0 0 12], 5, '24'); dimH(Rt, [0 -10 8], [0 -10 10], 0, '2');
dimV(Rt, [0 -17 -10], [0 -3 -10], 4, '14');
note(Rt, [0 -6 -9], [-8 3], 'Struts 20 wide x 2 thick at Z +/-8..10; gussets top 4x4 inner, 2x2 outer; bottom 4x4 both sides; 20 wide.');
partNotes(f, s, {'Model: 102-G battery drop bracket nut bosses.SLDPRT. Make 1.', ...
  'Print with the long plate (datum A) on the plate, 100% infill; support under the small plate.', ...
  'Datum A = top face of the long plate (against the chassis floor); B = the 2 holes 40 apart.', ...
  'Label "102 G" engraved 0.6 deep under the long plate, beside the +X hole.', ...
  'Puts the cell center 70 below the hip axis.'});
end

function sh103(f, D, s)
T = D.part('103-C');
V = layout(f, T, eye(3), {'F', [0 0 1], [0 1 0], 'front'; 'T', [0 1 0], [0 0 -1], 'above'; 'R', [1 0 0], [0 1 0], 'right'}, 2);
F = V.F; Tp = V.T; Rt = V.R; iso(f, T, eye(3));
label(f, F, 'FRONT (AFTER DRILLING)'); label(f, Tp, 'TOP (BASE)'); label(f, Rt, 'RIGHT');
dimH(F, [-34 0 0], [34 0 0], 6, '68 REF'); dimV(F, [34 -19.8 0], [34 0 0], 6, '19.8 REF');
dimH(Tp, [-18 0 0], [18 0 0], 16, '36 +/-0.2');
note(Tp, [18 0 0], [6 6], '2X drill D3.4 through the base, 36 apart, on the center line; countersink D6.4 x 90 deg from inside the holder (M3 flat head flush with the cradle). POSITION D0.3 | A.');
note(Tp, [0 0 0], [0 -8], 'Center hole (earlier single-screw mount): not required.');
dimH(Rt, [0 0 -10.5], [0 0 10.5], 6, '21 REF');
note(Rt, [0 -10.65 0], [8 -6], 'Cell cradle for one 18650 cell (D18.4 x 65).');
datum(F, [-20 0 0], [0 5], 'A');
partNotes(f, s, {'Start from the single-cell 18650 holder with wire leads (item 3; the robot uses the Arduino kit''s holder). Make 1.', ...
  'Remove the contacts'' leads from the drilling area; drill from the base (datum A), countersink from inside; deburr.', ...
  'The screw heads must sit below the cradle surface so that the cell seats fully.', ...
  'Mounts base up under the small plate of the bracket (FAB-102, FAB-006).', ...
  'Views show the CAD model 103-C kit 18650 holder screw mount v3.SLDPRT, which carries the label "103 C"; the supplied holder has none. REF dimensions are the holder''s.'});
end

function sh104(f, D, s)
T = D.part('104-K'); R = [-1 0 0; 0 0 1; 0 1 0];  % drawing: X = width, Y = link length (hip at the top), Z = thickness
V = layout(f, T, R, {'F', [0 0 1], [0 1 0], 'front'; 'R', [1 0 0], [0 1 0], 'right'; 'K', [0 0 -1], [0 1 0], 'right2'}, 1);
F = V.F; Rt = V.R; Bk = V.K; iso(f, T, R);
label(f, F, 'FRONT (INBOARD FACE, HORN POCKET)'); label(f, Rt, 'RIGHT'); label(f, Bk, 'REAR (OUTER FACE, RIBS)');
p = @(z, x, y) [-x z y];
dimV(F, p(-20, 20, 5), p(120, 20, 5), -14, '140'); dimV(F, p(0, 20, 5), p(100, 20, 5), -4, '100 +/-0.1');
dimH(F, p(120, 20, 5), p(120, -20, 5), 6, '40'); dimH(F, p(56, 7, 5), p(56, -7, 5), 0, '14');
note(F, p(56, -7, 5), [10 0], 'Neck 14 wide between Z 38 and 74, R8 into the ends (4 places); both ends R20.');
note(F, p(100, 0, 5), [14 4], 'HIP: horn pocket to fit 210-A, arms 2 deep, arm tips R2 at 16.97 / 16.20 from the hip axis; hub hole D7.6 through to the ring well.');
dimV(F, p(86.5, 0, 5), p(113.5, 0, 5), 22, '27');
note(F, p(113.5, 0, 5), [-12 6], '2X D2.2 through at 13.5 each side of the hip axis (M2x8 horn screws, head on the horn, nut in the hex well behind). POSITION D0.2 | A | B. 2X D1.5 at 6 from the axis: not used.');
note(F, p(5.4, -6.4, 5), [12 -4], 'KNEE: servo window 12.8 x 23.6 through (X +/-6.4, 6.4 below to 17.2 above the knee axis).');
dimV(F, p(-9.1, 0, 5), p(19.9, 0, 5), 22, '29'); note(F, p(-9.1, 0, 5), [-12 -6], '2X D2.4 through, 29 apart: 9.1 below and 19.9 above the knee axis (M2x12 servo tab screws); M2 nut pocket 4.2 A/F x 1.8 deep in the outer (rib) face at each (3.2 of plate left). POSITION D0.3 | A | B.');
dimH(Rt, p(120, 0, 0), p(120, 0, 5), 6, '5'); dimH(Rt, p(120, 0, -8), p(120, 0, 0), 6, '8');
dimH(Rt, p(-20, 0, -14), p(-20, 0, 5), -6, '19');
datum(Rt, p(60, 0, 5), [-9 0], 'A');
note(Bk, p(100, 0, -14), [12 10], 'Journal D12.0 +0.00/-0.10, end face 14 from the plate''s outer face; bore D6 through to the horn pocket (horn screw). Datum B = journal axis = hip axis.');
note(Bk, p(110, 14, -8), [14 0], 'Hub rim 8 high: outer wall R16.5 to R19.5, wall R13 round the ring well R10.5, joined by a spine 15 wide; 2X hex wells 4.2 A/F (M2 horn nuts) through the rim to the plate over the horn screws.');
note(Bk, p(56, 0, -8), [16 0], 'Ribs 8 high: center rib 5 wide; outer bars along the neck joined to the cross bar and carried on beside the servo window to the knee end (7 to 9.5 from the center line).');
partNotes(f, s, {'Model: 104-K thigh linkage nut wells CF.SLDPRT, printed in plain ABS (the file''s material is ABS-CF). Make 2 (same part on both legs).', ...
  'Print with the flat inboard face (datum A) on the plate; no supports. A flat within 0.3.', ...
  'Label "104 K" engraved 0.6 deep on the inboard face between the window hole and the neck.', ...
  'The journal must turn freely in the ring of 108 (bore 12.3): sand if needed.'});
end

function sh105(f, D, s)
setappdata(f, 'featPos', 'bottom');
T = D.part('105-M'); R = [-1 0 0; 0 0 1; 0 1 0];  % drawing: X = -foot length, Y = up (knee at 100), Z = plate normal
V = layout(f, T, R, {'F', [0 0 1], [0 1 0], 'front'; 'R', [1 0 0], [0 1 0], 'right'}, 1);
F = V.F; Rt = V.R;
T2 = D.part('111-C');
Bt = viewAxes(f, {struct('F', T.ConnectivityList, 'P', T.Points*R')}, [0 -1 0], [0 0 1], [11.6 7.45], 0.75);
B2 = viewAxes(f, {struct('F', T2.ConnectivityList, 'P', T2.Points*R')}, [0 -1 0], [0 0 1], [11.6 4.05], 0.75);
label(f, F, '105-M: FRONT (HORN POCKET FACE)'); label(f, Rt, '105-M: RIGHT'); label(f, Bt, '105-M (LEFT LEG): BOTTOM'); label(f, B2, '111-C (RIGHT LEG): BOTTOM');
q = @(x, z, y) [-x z y];
dimV(F, q(-46.8, 0, 5), q(-46.8, 120, 5), 6, '120'); dimV(F, q(46.8, 0, 5), q(46.8, 100, 5), -6, '100 +/-0.1');
dimH(F, q(-46.8, 0, 5), q(46.8, 0, 5), -6, '93.6');
note(F, q(0, 100, 5), [-16 24], 'KNEE: horn pocket, hub hole D7.6 and 2X D2.2 through at 13.5 from the knee axis, as FAB-104 notes b and c. POSITION D0.2 | A | B.');
note(F, q(20, 2, 5), [10 -14], 'Rocker sole R200, center on the leg''s center line, 200 above the lowest point. PROFILE 0.4 | A | B.');
note(F, q(7, 56, 5), [10 4], 'Neck 14 wide, R8 (4 places).');
note(F, q(-17, 100, 5), [12 10], 'Collar about the knee axis on this face: R17 to R19.6, 3.8 high, slots 4.8 wide at the pocket tips.');
dimH(Rt, [0 0 -61.12], [0 0 17.02], -6, '78.1'); dimH(Rt, [0 0 -10], [0 0 15], -14, '25');
note(Rt, [0 100 -14], [14 10], 'Journal D12.0 +0.00/-0.10 x 14 long, bore D6 through; hub rim R18 x 8 high, ring well R10.5, 2X hex wells 4.2 A/F (M2 horn nuts) through the rim. Datum B = journal axis.');
datum(Rt, [0 60 5], [-9 0], 'A');
dimH(Bt, [-17 0 -61.12], [25 0 -61.12], -4, '42'); dimH(Bt, [0 0 -61.12], [25 0 -61.12], -12, '25');
dimH(B2, [-25 0 -61.12], [17 0 -61.12], -4, '42'); dimH(B2, [-25 0 -61.12], [0 0 -61.12], -12, '25');
note(Bt, [10 0 -40], [16 8], 'Tab 42 long, 4 thick, on the sole radius, tip 61.1 from the plate''s rear face. 105-M: 17 / 25 about the leg''s center line as shown (4 toward the heel).');
note(B2, [-10 0 -40], [16 8], '111-C: tab mirrored (25 / 17). All else as 105-M.');
partNotes(f, s, {'Models: 105-M shin left nut wells CF.SLDPRT (left leg); 111-C shin right nut wells CF.SLDPRT (right leg). Make 1 each, in plain ABS (the files'' material is ABS-CF).', ...
  'Print on its side, plate face (datum A) down, tree supports under the foot and tab: the sole outline is then in every layer.', ...
  'Sole as printed, supports removed: no steps or blobs on the rolling surface.', ...
  'Labels "105 M" / "111 C" engraved 0.6 deep on the foot''s flat side face. The two are not interchangeable.'});
end

function sh106(f, D, s)
T = D.part('106-D'); R = [0 0 -1; 1 0 0; 0 -1 0];   % drawing: X = -z (fore-aft), Y = x (up from the hip axis), Z = -y (away from the wall)
V = layout(f, T, R, {'F', [0 0 1], [0 1 0], 'front'; 'T', [0 1 0], [0 0 -1], 'above'; 'R', [1 0 0], [0 1 0], 'right'}, 2);
F = V.F; Tp = V.T; Rt = V.R; iso(f, T, R);
label(f, F, '106-D: FRONT (FROM OUTSIDE)'); label(f, Tp, 'TOP'); label(f, Rt, 'RIGHT');
r = @(x, y, z) [-z x -y];
dimH(F, r(-8, 0, -24.5), r(-8, 0, 14), -4, '38.5'); dimV(F, r(-8, 0, -24.5), r(27.5, 0, -24.5), 8, '35.5');
dimH(F, r(0, -5, 9.07), r(0, -5, -19.93), -3, '29');
dimV(F, r(0, 0, 14), r(27.5, 0, 14), -8, '27.5'); dimH(F, r(27.5, 0, -9.5), r(27.5, 0, 14), 5, '23.5');
note(F, r(0, -5, -19.93), [8 -8], '2X D2.4 through the foot plate, 29 apart, on a line through the hip axis (M2x12 servo tab screws). POSITION D0.3 | A.  Datum B = this hole pair.');
note(F, r(0, -2.1, -5), [-10 -8], 'Recess 2.1 deep for the servo tabs and a window 13.2 wide for the servo case, from 22.4 behind to 11.6 ahead of the hip axis.');
note(F, r(17, -5.5, 2), [-14 4], 'Upright 5.5 thick from 6.6 above the hip axis to the arch.');
dimH(Rt, r(27.5, 0, 14), r(27.5, -16, 14), 6, '16'); dimH(Rt, r(-8, 0, 14), r(-8, -5, 14), -6, '5');
dimV(Rt, r(22.5, -16, 14), r(27.5, -16, 14), 6, '5');
datum(Rt, r(10, 0, 14), [9 0], 'A');
dimV(Tp, r(27.5, 0, 0), r(27.5, -7.5, 0), -16, '7.5'); dimV(Tp, r(27.5, -7.5, 0), r(27.5, -13, 0), -16, '5.5');
note(Tp, r(27.5, -13, 0), [10 6], '2X D2.4 through the arch (5), 7.5 and 13.0 from A, in the plane of the hip axis (M2x10 from the top); M2 nut pocket 4.2 A/F cut up into the arch from the bearing-pad side at each, nut 0.6 / 1.0 above the bearing face. POSITION D0.3 | A | B.');
note(Rt, r(21, -13, 14), [10 -8], 'Bearing pads under the arch, concave about the hip axis: R19.8 from 5.5 to 10.4 from A, R20.2 from 10.4 to 16. Arch underside 22.5 above the axis. PROFILE 0.2 | A | B.');
partNotes(f, s, {'Models: 106-D hip support body left nut pockets.SLDPRT (shown); 107-D hip support body right nut pockets.SLDPRT = its mirror image in a plane parallel to A. Make 1 each.', ...
  'Print standing on the front face (the long flat side face); no supports.', ...
  'Datum A = the face against the chassis wall (flat within 0.2).', ...
  'Labels "106 D" / "107 D" engraved 0.6 deep on the front face (the print face).'});
end

function sh108(f, D, s)
T = D.part('108-D'); R = [0 0 1; 1 0 0; 0 1 0];      % drawing: X = z, Y = x (tongue up), Z = y (outside face toward the viewer)
V = layout(f, T, R, {'F', [0 0 1], [0 1 0], 'front'; 'T', [0 1 0], [0 0 -1], 'above'; 'R', [1 0 0], [0 1 0], 'right'}, 2);
F = V.F; Tp = V.T; Rt = V.R; iso(f, T, R);
label(f, F, 'FRONT (OUTSIDE FACE)'); label(f, Tp, 'TOP (TONGUE)'); label(f, Rt, 'RIGHT');
r = @(x, y, z) [z x y];
dimH(F, r(30.5, 0, -13.44), r(30.5, 0, 13.44), 5, '26.9'); dimV(F, r(-9.5, 0, 13.44), r(30.5, 0, 13.44), 8, '40');
dimV(F, r(0, 0, -13.44), r(30.5, 0, -13.44), -8, '30.5');
note(F, r(0, 0, 0), [14 -10], 'Ring bore D12.3 +0.10/-0.00 through, 11.7 long; ring outside D19. Datum B = bore axis. Runs on the journal D12.0 of FAB-104 / FAB-105.');
dimH(Rt, r(30.5, -30, 0), r(30.5, 0, 0), 6, '30'); dimH(Rt, r(-9.5, -11.7, 0), r(-9.5, 0, 0), -6, '11.7');
dimV(Rt, r(27.5, -30, 0), r(30.5, -30, 0), 6, '3');
datum(Rt, r(15, 0, 0), [-9 0], 'A');
note(Rt, r(15, -5, 0), [12 -6], 'Leg plate 5 thick from 8 above the bore axis to the tongue.');
dimV(Tp, r(30.5, 0, 0), r(30.5, -15, 0), -18, '15'); dimV(Tp, r(30.5, -15, 0), r(30.5, -20.5, 0), -18, '5.5');
note(Tp, r(30.5, -20.5, 0), [10 6], '2X D2.4 through the tongue (3 thick), 15.0 and 20.5 from A, on the center plane (M2x10 at the hip, M2x8 at the knee). POSITION D0.3 | A | B.');
partNotes(f, s, {'Model: 108-D support leg round ring screws moved over 2mm.SLDPRT. Make 4 (hip outer leg and knee inner leg, both sides).', ...
  'Print lying on the outside face (datum A), ring axis upright; no supports. A flat within 0.2.', ...
  'The two holes sit 2.0 nearer to A than the holes of the body (FAB-106 / FAB-109) on purpose: tightening the screws', ...
  '    pulls the ring toward the body and takes the sideways play out of the joint.', ...
  'Ream or sand the bore until the link swings freely. Label "108 D" engraved 0.6 deep on the outside face.'});
end

function sh109(f, D, s)
T = D.part('109-D'); R = [1 0 0; 0 0 1; 0 -1 0];     % drawing: X = x (toward the front), Y = z (up the thigh), Z = -y (away from the thigh)
V = layout(f, T, R, {'F', [0 0 1], [0 1 0], 'front'; 'T', [0 1 0], [0 0 -1], 'above'; 'R', [1 0 0], [0 1 0], 'right'}, 2);
F = V.F; Tp = V.T; Rt = V.R; iso(f, T, R);
label(f, F, '109-D: FRONT (FROM THE MIDLINE)'); label(f, Tp, 'TOP'); label(f, Rt, 'RIGHT');
r = @(x, y, z) [x z -y];
dimH(F, r(-8, 0, -24), r(27.5, 0, -24), -6, '35.5'); dimV(F, r(27.5, 0, -24), r(27.5, 0, 24.5), 8, '48.5');
dimV(F, r(0, -5, -9.07), r(0, -5, 19.93), -14, '29'); dimH(F, r(0, 0, 24.5), r(27.5, 0, 24.5), 5, '27.5');
note(F, r(0, -5, 19.93), [-10 8], '2X D2.4 through the foot plate, 29 apart, on a line through the knee axis: 9.07 below and 19.93 above it (M2x12 servo tab screws, heads on this plate, nuts in the thigh). POSITION D0.3 | A.  Datum B = this hole pair.');
note(F, r(0, -2.1, 5), [-12 -4], 'Recess 2.1 deep for the servo tabs and a window 13.2 wide for the servo case.');
note(F, r(0, -8, -21), [12 -6], 'Bearing pad at the foot plate''s lower end (14 to 24 below the knee axis), 5 to 10.4 from A, concave R19.8 about the knee axis (under the shin''s collar R19.6). PROFILE 0.2 | A | B.');
note(F, r(25, -10, 10), [12 4], 'Arch 5 thick, 22.5 in front of the knee axis, from 4 below to 24.5 above it; lower rear corner chamfered 2.');
dimH(Rt, r(27.5, 0, 24.5), r(27.5, -16, 24.5), 6, '16'); dimH(Rt, r(27.5, 0, -24), r(27.5, -5, -24), -6, '5');
datum(Rt, r(27.5, 0, 10), [9 0], 'A');
note(Rt, r(27.5, -13, 0), [-10 -10], '2X D2.4 through the arch (5) from the front, 7.5 and 13.0 from A, at the height of the knee axis (M2x8); M2 nut pocket 4.2 A/F cut into the arch from its inner face (toward the shin) at each, nut 0.4 inside that face. POSITION D0.3 | A | B.');
partNotes(f, s, {'Models: 109-D knee support body left nut pockets.SLDPRT (shown); 110-D knee support body right nut pockets.SLDPRT = its mirror image in a plane parallel to A. Make 1 each.', ...
  'Print standing on the end face that points up the thigh (the top face in the front view); no supports.', ...
  'Datum A = the face against the thigh''s inboard face (flat within 0.2).', ...
  'Labels "109 D" / "110 D" engraved 0.6 deep on the upright''s inboard face.'});
end

function sh210(f, D, s)
T = D.part('210-A'); R = [0 0 1; 1 0 0; 0 1 0];
V = layout(f, T, R, {'F', [0 0 1], [0 1 0], 'front'; 'T', [0 1 0], [0 0 -1], 'above'}, 4);
F = V.F; Tp = V.T; iso(f, T, R);
label(f, F, 'FRONT (AFTER DRILLING)'); label(f, Tp, 'TOP');
dimH(F, [-13.5 0 3], [13.5 0 3], 6, '27 +/-0.1'); dimH(F, [0 0 3], [13.5 0 3], -5, '13.5');
dimH(F, [-18.92 0 3], [18.15 0 3], 10, '37.1 REF');
note(F, [13.5 0 3], [3 -4], '2X drill D2.2 through on the arm center line, 13.5 from the spline center.');
note(F, [0 0 3], [-3 -5], 'Spline bore as supplied.');
dimV(Tp, [18 0 0], [18 0 3], 3, '3 REF');
partNotes(f, s, {'Start from the double-arm horn supplied with each servo (item 14). Make 4.', ...
  'Mark 13.5 from the spline center on both arms, drill D2.2 through, deburr.', ...
  'Reference outline = the horn pocket of the thigh and shin (FAB-104, FAB-105).', ...
  'Before drilling, check that the horn sits flush in the pocket; trim the pocket, not the horn, if it does not.'});
end

%% ================================================================ layout
function V = layout(f, T, R, spec, scMax)
% third-angle layout of part views in the box x 1.0..10.0, y 3.5..10.1 [in] (title block / notes below y 3.2).
% spec rows: {key, camera dir, screen up, where} with where = front / above / below / right / right2.
P = T.Points*R'; scales = [5 4 3 2 1.5 1 0.75 0.5]; scales = scales(scales <= scMax);
box = [1.0 3.75 10.0 9.95]; gx = 1.1; gy = 1.0;
for sc = scales
  sz = zeros(size(spec, 1), 2);
  for k = 1:size(spec, 1), sz(k, :) = viewSize(P, spec{k, 2}, spec{k, 3}, sc); end
  w = @(key) sz(strcmp(spec(:, 4), key), :);
  fr = w('front'); ab = w('above'); be = w('below'); rt = w('right'); r2 = w('right2');
  W = fr(1) + sum([rt(:, 1) + gx; 0]) + sum([r2(:, 1) + gx; 0]);
  H = fr(2) + sum([ab(:, 2) + gy; 0]) + sum([be(:, 2) + gy; 0]);
  H2 = max([fr(2); rt(:, 2); r2(:, 2)]) + sum([ab(:, 2) + gy; 0]) + sum([be(:, 2) + gy; 0]);
  if W <= box(3) - box(1) && max(H, H2) <= box(4) - box(2), break, end
end
x0 = box(1) + 0.2; y0 = box(2) + 0.15 + sum([be(:, 2) + gy; 0]);
V = struct();
for k = 1:size(spec, 1)
  switch spec{k, 4}
    case 'front', ll = [x0, y0];
    case 'above', ll = [x0, y0 + fr(2) + gy];
    case 'below', ll = [x0, y0 - gy - sz(k, 2)];
    case 'right', ll = [x0 + fr(1) + gx, y0];
    case 'right2', ll = [x0 + fr(1) + gx + rt(1) + gx, y0];
  end
  V.(spec{k, 1}) = viewAxes(f, {struct('F', T.ConnectivityList, 'P', P)}, spec{k, 2}, spec{k, 3}, ll, sc);
end
setappdata(f, 'scale', scaleStr(sc));
end

function iso(f, T, R)
% isometric reference view, as large as fits the box x 10.6..16.2, y 3.5..10.1
P = T.Points*R'; c = [-1 0.8 1.1]; up = [0 1 0];
for sc = [4 3 2 1.5 1 0.75 0.5 0.4 1/3]
  sz = viewSize(P, c, up, sc); if sz(1) <= 5.4 && sz(2) <= 3.2, break, end
end
V = viewAxes(f, {struct('F', T.ConnectivityList, 'P', P)}, c, up, [10.7 + (5.4 - sz(1))/2, 6.85 + (3.2 - sz(2))/2], sc);
label(f, V, 'ISOMETRIC (REFERENCE)');
end

function V = asmFit(f, A, c, up, box, scMax)
% assembly view, largest standard scale <= scMax that fits box [x0 y0 x1 y1] (in), placed at the box's lower-left
P = cell2mat(arrayfun(@(a) a.P, A(:), 'Uni', 0));
for sc = [2 1.5 1 0.75 0.5 0.4 1/3 0.25 0.2]
  if sc > scMax, continue, end
  sz = viewSize(P, c, up, sc); if sz(1) <= box(3) - box(1) && sz(2) <= box(4) - box(2), break, end
end
M = arrayfun(@(a) struct('F', a.F, 'P', a.P), A, 'Uni', 0);
V = viewAxes(f, M, c, up, box(1:2), sc);
setappdata(f, 'scale', scaleStr(sc));
end

function sz = viewSize(P, c, up, sc)
Mv = viewMatrix(c, up); Q = P*Mv'; pad = 4;
sz = [(max(Q(:, 1)) - min(Q(:, 1)) + 2*pad), (max(Q(:, 2)) - min(Q(:, 2)) + 2*pad)]*sc/25.4;
end

function Mv = viewMatrix(c, up)
c = c(:)'/norm(c); u = cross(up, c); u = u/norm(u); v = cross(c, u); Mv = [u; v; c];
end

function V = viewAxes(f, Ms, c, up, ll, sc)
Mv = viewMatrix(c, up);
allP = cell2mat(cellfun(@(m) m.P, Ms(:), 'Uni', 0)); Q = allP*Mv';
lo = min(Q, [], 1); hi = max(Q, [], 1); pad = 4;
wIn = (hi(1) - lo(1) + 2*pad)*sc/25.4; hIn = (hi(2) - lo(2) + 2*pad)*sc/25.4;
ax = axes(f, 'Units', 'inches', 'Position', [ll wIn hIn], 'Visible', 'off'); hold(ax, 'on');
for k = 1:numel(Ms)
  m = Ms{k}; Pv = m.P*Mv';
  patch(ax, 'Faces', m.F, 'Vertices', Pv, 'FaceColor', 'w', 'EdgeColor', 'none');
  E = drawEdges(m.F, Pv); if ~isempty(E), plot3(ax, E(:, 1), E(:, 2), E(:, 3) + 0.05, 'k-', 'LineWidth', 0.55); end
end
ax.XLim = [lo(1) - pad, hi(1) + pad]; ax.YLim = [lo(2) - pad, hi(2) + pad]; ax.ZLim = [lo(3) - 50, hi(3) + 60];
ax.DataAspectRatio = [1 1 1]; view(ax, 0, 90); camproj(ax, 'orthographic'); ax.Clipping = 'off';
ax.UserData = struct('minV', lo(2) - pad);
V = struct('ax', ax, 'M', Mv, 'sc', sc, 'top', hi(3) + 20, 'pos', [ll wIn hIn], 'lim', [lo(1) - pad, hi(1) + pad, lo(2) - pad, hi(2) + pad], 'f', f);
end

function E = drawEdges(F, P)
% feature edges (dihedral > 25 deg), silhouette edges (one face toward the viewer, one away) and open boundaries
TR = triangulation(F, P);
ed = edges(TR); att = edgeAttachments(TR, ed);
n = faceNormal(TR);
keep = false(size(ed, 1), 1);
for i = 1:size(ed, 1)
  a = att{i};
  if numel(a) ~= 2, keep(i) = true; continue, end
  n1 = n(a(1), :); n2 = n(a(2), :);
  if dot(n1, n2) < cosd(25) || sign(n1(3)) ~= sign(n2(3)), keep(i) = true; end
end
ed = ed(keep, :);
E = nan(3*size(ed, 1), 3);
E(1:3:end, :) = P(ed(:, 1), :); E(2:3:end, :) = P(ed(:, 2), :);
end

%% ================================================================ annotation
function q = pv(V, p), q = p*V.M'; end
function k = ptmm(V), k = 25.4/72/V.sc; end          % 1 pt on paper, in view mm
function lowMark(V, v), V.ax.UserData.minV = min(V.ax.UserData.minV, v); end

function dimH(V, p1, p2, off, t)
a = pv(V, p1); b = pv(V, p2); k = ptmm(V);
if off >= 0, y = max(a(2), b(2)) + off + 6*k; else, y = min(a(2), b(2)) + off - 6*k; end
dimLine(V, a(1:2), b(1:2), [a(1) y], [b(1) y], t); lowMark(V, y - 10*k);
end

function dimV(V, p1, p2, off, t)
a = pv(V, p1); b = pv(V, p2); k = ptmm(V);
if off >= 0, x = max(a(1), b(1)) + off + 6*k; else, x = min(a(1), b(1)) + off - 6*k; end
dimLine(V, a(1:2), b(1:2), [x a(2)], [x b(2)], t); lowMark(V, min(a(2), b(2)));
end

function dimLine(V, a, b, da, db, t)
ax = V.ax; z = V.top; k = ptmm(V); col = [0 0 0.6];
gap = 1.5*k; ext = 2*k;
for e = {a, da; b, db}'
  p = e{1}; q = e{2}; d = q - p; L = norm(d);
  if L > gap, d = d/L; plot3(ax, [p(1) + gap*d(1), q(1) + ext*d(1)], [p(2) + gap*d(2), q(2) + ext*d(2)], [z z], 'Color', col, 'LineWidth', 0.35); end
end
plot3(ax, [da(1) db(1)], [da(2) db(2)], [z z], 'Color', col, 'LineWidth', 0.45);
d = (db - da)/max(norm(db - da), eps); nrm = [-d(2) d(1)]; L = 6*k; W = 2*k;
for e = {da, d; db, -d}'
  p = e{1}; dd = e{2};
  patch(ax, [p(1), p(1) + L*dd(1) + W*nrm(1), p(1) + L*dd(1) - W*nrm(1)], [p(2), p(2) + L*dd(2) + W*nrm(2), p(2) + L*dd(2) - W*nrm(2)], [z z z], col, 'EdgeColor', 'none');
end
m = (da + db)/2; ang = atan2d(d(2), d(1)); if ang > 90 || ang <= -90, ang = ang + 180; end
text(ax, m(1) - 2*k*sind(ang), m(2) + 2*k*cosd(ang), z, t, 'FontSize', 7.5, 'Rotation', ang, 'HorizontalAlignment', 'center', ...
     'VerticalAlignment', 'bottom', 'Color', col, 'FontName', 'Arial', 'BackgroundColor', 'w', 'Margin', 0.5);
end

function note(V, p, d, t)
% feature note: lettered tag 'd' (paper mm direction/length) from point p, text listed under FEATURE NOTES
ax = V.ax; z = V.top; a = pv(V, p); k = ptmm(V); f = V.f;
L = getappdata(f, 'feat'); if isempty(L), L = {}; end
tag = char('a' + numel(L)); t = regexprep(t, '\<D(\d)', [char(216) '$1']); t = strrep(t, 'POSITION', [char(8982) ' POS']);
L{end + 1} = {tag, t}; setappdata(f, 'feat', L);
dd = d(:)'; if norm(dd) < 1, dd = [6 6]; end
b = a(1:2) + dd/V.sc*1;                 % d is in paper mm
plot3(ax, [a(1) b(1)], [a(2) b(2)], [z z], 'Color', [0 0 0.6], 'LineWidth', 0.4);
plot3(ax, a(1), a(2), z, '.', 'Color', [0 0 0.6], 'MarkerSize', 7);
text(ax, b(1), b(2), z, tag, 'FontSize', 8, 'FontWeight', 'bold', 'Color', [0 0 0.6], 'EdgeColor', [0 0 0.6], 'Margin', 1.2, ...
     'BackgroundColor', 'w', 'HorizontalAlignment', 'center', 'VerticalAlignment', 'middle', 'FontName', 'Arial');
lowMark(V, b(2) - 6*k);
end

function datum(V, p, d, letter)
ax = V.ax; z = V.top; a = pv(V, p); k = ptmm(V); b = a(1:2) + d/V.sc;
plot3(ax, [a(1) b(1)], [a(2) b(2)], [z z], 'k', 'LineWidth', 0.6);
dv = d/norm(d); nv = [-dv(2) dv(1)];
patch(ax, a(1) + [3*nv(1), -3*nv(1), 4*dv(1)]*k, a(2) + [3*nv(2), -3*nv(2), 4*dv(2)]*k, [z z z], 'k');
text(ax, b(1), b(2), z, letter, 'FontSize', 9, 'FontWeight', 'bold', 'EdgeColor', 'k', 'Margin', 1.5, 'BackgroundColor', 'w', ...
     'HorizontalAlignment', 'center', 'VerticalAlignment', 'middle');
lowMark(V, b(2) - 8*k);
end

function fcf(V, at, ~, tol, refs)
% position feature control frame, placed at 'at' = [dx dy] view mm from the view's lower-left corner
t = strjoin([{char(8982)}, {strrep(tol, 'D', char(8960))}, strsplit(refs, '|')], ' | ');
x = V.lim(1) + at(1); y = V.lim(3) + at(2);
text(V.ax, x, y, V.top, t, 'FontSize', 8, 'EdgeColor', 'k', 'Margin', 2, 'BackgroundColor', 'w', ...
     'FontName', 'Segoe UI Symbol', 'VerticalAlignment', 'middle');
lowMark(V, y - 8*ptmm(V));
end

function label(f, V, t)
L = getappdata(f, 'labels'); if isempty(L), L = {}; end
L{end + 1} = {V, t}; setappdata(f, 'labels', L);
end

function finishSheet(f, s)
pa = paper(f);
L = getappdata(f, 'labels'); if isempty(L), L = {}; end
for i = 1:numel(L)
  V = L{i}{1}; [~, py] = v2p(V, 0, V.ax.UserData.minV); y = max(min(V.pos(2), py) - 0.14, 3.42);
  text(pa, V.pos(1) + V.pos(3)/2, y, sprintf('%s   SCALE %s', L{i}{2}, scaleStr(V.sc)), 'FontSize', 8, 'FontWeight', 'bold', ...
       'HorizontalAlignment', 'center', 'VerticalAlignment', 'top', 'FontName', 'Arial');
end
F = getappdata(f, 'feat');
if ~isempty(F)
  if isequal(getappdata(f, 'featPos'), 'bottom'), fx = 5.3; fy = 3.0; nw = 92; else, fx = 10.6; fy = 6.45; nw = 102; end
  txt(pa, fx, fy, 'FEATURE NOTES', 9, 'bold');
  y = fy - 0.22;
  for i = 1:numel(F)
    text(pa, fx + 0.05, y, F{i}{1}, 'FontSize', 7.5, 'FontWeight', 'bold', 'Color', [0 0 0.6], 'EdgeColor', [0 0 0.6], 'Margin', 1, ...
         'HorizontalAlignment', 'center', 'FontName', 'Arial');
    for ln = wrapText(F{i}{2}, nw)
      text(pa, fx + 0.25, y, ln{1}, 'FontSize', 7, 'FontName', 'Segoe UI Symbol', 'VerticalAlignment', 'middle', 'Interpreter', 'none');
      y = y - 0.165;
    end
    y = y - 0.03;
  end
end
if isempty(getappdata(f, 'scale')), setappdata(f, 'scale', 'NONE'); end
end

function L = wrapText(t, n)
% split t into lines of at most n characters at spaces
L = {}; while numel(t) > n, k = find(t(1:n) == ' ', 1, 'last'); if isempty(k), k = n; end, L{end + 1} = t(1:k - 1); t = t(k + 1:end); end
L{end + 1} = t;
end

function partNotes(f, s, N)
pa = paper(f);
if isequal(getappdata(f, 'featPos'), 'bottom'), nw = 70; else, nw = 150; end
txt(pa, 0.8, 3.0, sprintf('NOTES - %s', s.no), 9, 'bold'); y = 2.78;
for i = 1:numel(N)
  L = wrapText(sprintf('%d. %s', i, N{i}), nw);
  for k = 1:numel(L), t = L{k}; if k > 1, t = ['    ' t]; end, txt(pa, 0.8, y, t, 7); y = y - 0.19; end
end
end

function t = partRev(s)
if contains(s.part, '/')
  p = strtrim(strsplit(s.part, '/')); r = strtrim(strsplit(s.rev, '/')); t = sprintf('%s-%s, %s-%s', p{1}, r{1}, p{2}, r{2});
else, t = sprintf('%s / %s', s.part, s.rev);
end
end

%% ================================================================ sheet furniture
function f = newSheet()
f = figure('Visible', 'off', 'Color', 'w', 'Units', 'inches', 'Position', [0.2 0.2 17 11], 'PaperUnits', 'inches', 'PaperSize', [17 11]);
pa = paper(f);
rectangle(pa, 'Position', [0.4 0.4 16.2 10.2], 'LineWidth', 1.6);
rectangle(pa, 'Position', [0.5 0.5 16.0 10.0], 'LineWidth', 0.6);
end

function pa = paper(f)
pa = findobj(f, 'Tag', 'paper');
if isempty(pa)
  pa = axes(f, 'Units', 'inches', 'Position', [0 0 17 11], 'XLim', [0 17], 'YLim', [0 11], 'Tag', 'paper', 'Visible', 'off');
  hold(pa, 'on');
end
end

function titleBlock(f, s, i, n)
pa = paper(f); uistack(pa, 'top');
x0 = 10.4; y0 = 0.5; w = 6.1; h = 2.6; sc = getappdata(f, 'scale');
rectangle(pa, 'Position', [x0 y0 w h], 'LineWidth', 1.2, 'FaceColor', 'w');
L = @(x1, y1, x2, y2) plot(pa, [x1 x2], [y1 y2], 'k', 'LineWidth', 0.6);
for yy = [2.15 1.65 1.25 0.85 0.45], L(x0, y0 + yy, x0 + w, y0 + yy); end
L(x0 + 2.2, y0, x0 + 2.2, y0 + 1.25); L(x0 + 4.1, y0, x0 + 4.1, y0 + 1.25); L(x0 + 3.0, y0 + 1.25, x0 + 3.0, y0 + 1.65);
txt(pa, x0 + 0.08, y0 + 2.45, 'TEAM AUTONOMOUS BIPED CONTROLS (ABC), G02  -  ME 4723 CAPSTONE DESIGN  -  GEORGIA TECH', 7.2, 'bold');
txt(pa, x0 + 0.08, y0 + 2.27, 'Inverted Pendulum Based Balancing Bipedal Robot (4-DOF biped, Arduino Engineering Kit Rev 2)', 7);
txt(pa, x0 + 0.08, y0 + 2.03, 'TITLE', 5.5); txt(pa, x0 + 0.08, y0 + 1.84, s.title, 9.5, 'bold');
txt(pa, x0 + 0.08, y0 + 1.55, 'MATERIAL', 5.5); txt(pa, x0 + 0.08, y0 + 1.38, s.mat, 7.5, 'bold');
txt(pa, x0 + 3.06, y0 + 1.55, 'DESIGN RESPONSIBILITY', 5.5);
txt(pa, x0 + 3.06, y0 + 1.38, s.resp, 7.5, 'bold');
cell6 = {'DWG NO', s.no, 'PART NO / REV', partRev(s), 'SHEET', sprintf('%d OF %d', i, n); ...
         'SCALE', sc, 'UNITS / PROJECTION', 'mm / THIRD ANGLE', 'DATE', '2026-12-10'; ...
         'DRAWN', 'C. HANCOCK', 'CHECKED', ' ', 'APPROVED', ' '};
xs = [x0, x0 + 2.2, x0 + 4.1]; ys = [y0 + 0.85, y0 + 0.45, y0];
for r = 1:3
  for c = 1:3
    txt(pa, xs(c) + 0.06, ys(r) + 0.3, cell6{r, 2*c - 1}, 5.5);
    v = cell6{r, 2*c}; if startsWith(v, '['), ph(pa, xs(c) + 0.06, ys(r) + 0.12, v, 7.5); else, txt(pa, xs(c) + 0.06, ys(r) + 0.12, v, 7.5, 'bold'); end
  end
end
txt(pa, 0.6, 0.6, 'UNLESS OTHERWISE SPECIFIED: mm; LINEAR +/-0.2; ANGLES +/-1 DEG; HOLES +0.15/-0.00. DO NOT SCALE THE PRINT.', 6.5);
end

function s = scaleStr(sc)
if sc >= 1, s = sprintf('%g:1', sc); else, s = sprintf('1:%g', round(1/sc, 2)); end
end

function h = txt(pa, x, y, t, fs, w)
if nargin < 6, w = 'normal'; end
h = text(pa, x, y, t, 'FontSize', fs, 'FontWeight', w, 'FontName', 'Arial', 'VerticalAlignment', 'middle', 'Interpreter', 'none');
end
function ph(pa, x, y, t, fs)
if ~contains(t, '[TBD') && ~startsWith(t, '['), t = ['[TBD] ' t]; end
text(pa, x, y, t, 'FontSize', fs, 'Color', [0.75 0 0], 'BackgroundColor', [1 0.92 0.92], 'Margin', 1, 'FontName', 'Arial', ...
     'VerticalAlignment', 'middle', 'Interpreter', 'none');
end

function tbl(pa, x, y, cw, head, rows, rh, fs)
cx = [x, x + cumsum(cw)]; n = size(rows, 1);
rectangle(pa, 'Position', [x y - rh sum(cw) rh], 'FaceColor', [0.9 0.9 0.9], 'EdgeColor', 'k', 'LineWidth', 0.6);
for r = 0:n, plot(pa, [x x + sum(cw)], [y - rh*(r + 1), y - rh*(r + 1)], 'k', 'LineWidth', 0.4); end
plot(pa, [x x + sum(cw)], [y y], 'k', 'LineWidth', 0.6);
for c = 1:numel(cx), plot(pa, [cx(c) cx(c)], [y y - rh*(n + 1)], 'k', 'LineWidth', 0.4); end
for c = 1:numel(cw), txt(pa, cx(c) + 0.04, y - rh/2, head{c}, fs, 'bold'); end
for r = 1:n
  for c = 1:numel(cw)
    v = rows{r, c}; if isnumeric(v), v = num2str(v); end
    yy = y - rh*(r + 0.5);
    if startsWith(v, '[TBD'), ph(pa, cx(c) + 0.04, yy, v, fs); else, txt(pa, cx(c) + 0.04, yy, v, fs); end
  end
end
end

%% ================================================================ assembly helpers
function A = loadAsm(dir)
L = [dir_(dir, '*.STL'); dir_(dir, '*.stl')]; A = struct('name', {}, 'F', {}, 'P', {}, 'item', {});
for i = 1:numel(L)
  n = erase(L(i).name, {'asm - ', '.STL', '.stl'}); T = stlread(fullfile(dir, L(i).name));
  A(end + 1) = struct('name', n, 'F', T.ConnectivityList, 'P', T.Points, 'item', itemOf(n)); %#ok<AGROW>
end
end
function L = dir_(d, p), L = dir(fullfile(d, p)); end
function it = itemOf(n)
map = {'101-K', 1; '102-G', 2; '103-C', 3; '104-K', 4; '105-M', 5; '111-C', 6; '106-D', 7; '107-D', 8; '108-D', 9; '109-D', 10; '110-D', 11; '206-A', 27; ...
       'Nano 33', 12; 'Motor Carrier', 13; 'ServoMotor', 14; '210-A', 15; '209-A', 16; '205-A', 17; '211-A', 18; '204-A', 19; ...
       '207-A', 20; '208-A', 21; '202-A', 22; '203-A', 23; '201-A', 24; 'XT30', 26};
it = 0; for k = 1:size(map, 1), if contains(n, map{k, 1}), it = map{k, 2}; return, end, end
end

function A = clipY(A, yr)
% keep only the triangles inside the assembly Y range yr (partial views; the cut shows as an open edge)
keep = true(size(A));
for i = 1:numel(A)
  P = A(i).P; inY = P(:, 2) >= yr(1) & P(:, 2) <= yr(2); F = A(i).F(all(inY(A(i).F), 2), :);
  if isempty(F), keep(i) = false; continue, end
  [u, ~, j] = unique(F(:)); A(i).P = P(u, :); A(i).F = reshape(j, size(F));
end
A = A(keep);
end

function balloons(f, V, A, items)
% one balloon per item, stacked in columns left and right of the view, leaders to the item's visible centroid
pa = paper(f); cx = V.pos(1) + V.pos(3)/2;
pts = [];
for it = items
  idx = find([A.item] == it, 1); if isempty(idx), continue, end
  q = mean(A(idx).P, 1)*V.M'; [px, py] = v2p(V, q(1), q(2)); pts(end + 1, :) = [it px py]; %#ok<AGROW>
end
if isempty(pts), return, end
for side = [-1 1]
  S = pts(sign(pts(:, 2) - cx + eps) == side, :); if isempty(S), continue, end
  S = sortrows(S, -3); n = size(S, 1);
  x = cx + side*(V.pos(3)/2 + 0.45); x = min(max(x, 0.8), 16.2);
  ys = S(:, 3); for k = 2:n, ys(k) = min(ys(k), ys(k - 1) - 0.36); end
  ys = min(max(ys, V.pos(2) + 0.1), 10.2);
  for k = 1:n
    plot(pa, [S(k, 2) x - side*0.15], [S(k, 3) ys(k)], 'k', 'LineWidth', 0.5); plot(pa, S(k, 2), S(k, 3), 'k.', 'MarkerSize', 7);
    rectangle(pa, 'Position', [x - 0.15 ys(k) - 0.15 0.3 0.3], 'Curvature', [1 1], 'FaceColor', 'w', 'LineWidth', 0.8);
    text(pa, x, ys(k), num2str(S(k, 1)), 'FontSize', 8, 'FontWeight', 'bold', 'HorizontalAlignment', 'center', 'FontName', 'Arial');
  end
end
end

function [px, py] = v2p(V, u, v)
px = V.pos(1) + (u - V.lim(1))/(V.lim(2) - V.lim(1))*V.pos(3);
py = V.pos(2) + (v - V.lim(3))/(V.lim(4) - V.lim(3))*V.pos(4);
end

function E = explode(A)
% exploded layout: each leg's parts out along the joint axes, shins and knee legs down, boards up, battery mount down.
% Hardware moves with the part it sits on (the joint sheets show it apart).
E = A; cx = 687.86;
for i = 1:numel(E)
  c = mean(E(i).P, 1); s = sign(c(1) - cx); hip = c(2) > 860; dx = abs(c(1) - cx);
  thigh = [s*82 0 0]; shin = [s*30 -110 0]; hipBody = [s*52 0 0]; kneeBody = [s*28 0 0]; legHip = [s*125 0 0]; legKnee = [s*16 -110 0];
  d = [0 0 0];
  switch E(i).item
    case 12, d = [0 95 0];
    case 13, d = [0 55 0];
    case 20, d = [0 125 0];
    case 21, d = [0 -40 0];
    case 2,  d = [0 -55 0];
    case 22, d = [0 -78 0];
    case 3,  d = [0 -105 0];
    case 23, d = [0 -135 0];
    case 24, if c(2) < 865, d = [0 -45 0]; end
    case 26, d = [-45 -25 0];
    case 14, if hip, d = [s*28 0 0]; else, d = [s*50 0 0]; end
    case {7, 8}, d = hipBody;
    case {10, 11}, d = kneeBody;
    case 4, d = thigh;
    case {5, 6}, d = shin;
    case 9, if hip, d = legHip; else, d = legKnee; end
    case {15, 16}, if hip, d = thigh; else, d = shin; end
    case 17
      if hip && c(2) > 935, d = legHip + [0 18 0]; elseif ~hip && c(3) > 1325, d = legKnee + [0 0 18];
      elseif hip, d = thigh; else, d = shin; end
    case 27, d = legHip + [0 18 0];
    case 18, if hip, d = hipBody + [s*10 0 0]; else, d = kneeBody - [s*10 0 0]; end
    case 19
      if hip && dx < 46, d = [0 0 0]; elseif hip && c(2) > 928, d = hipBody; elseif hip, d = thigh;
      elseif c(3) > 1320, d = kneeBody; elseif dx > 55, d = thigh; else, d = shin; end
  end
  E(i).P = E(i).P + d;
end
end

function A = explodeAxis(A, ax, rules)
for i = 1:numel(A)
  for r = 1:size(rules, 1)
    if ~isempty(regexp(A(i).name, rules{r, 1}, 'once')), A(i).P = A(i).P + rules{r, 2}*ax; break, end
  end
end
end

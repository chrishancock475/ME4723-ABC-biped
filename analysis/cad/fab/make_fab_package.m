function make_fab_package(only)
% MAKE_FAB_PACKAGE  ME 4723 Deliverable #2 - Final Drawing and Fabrication Package for the Team ABC biped (rev J).
% One multi-page PDF, every sheet ANSI B (17 x 11 in) with the same border and title block:
%   docs/fabrication_package/ABC_Biped_Fabrication_Package.pdf  (+ PNG previews in docs/fabrication_package/png)
% Line work: hidden-line views made from the CAD (STL exports in part / assembly coordinates: fab_geometry.ps1,
% export_revJ_stls.ps1); faces white, feature + silhouette edges black. Views are laid out automatically (third-angle
% positions, scale stepped down until the views fit). Dimensions come from the CAD geometry (fab/geometry.json) and the
% build scripts. Long feature notes become lettered tags with the text in a FEATURE NOTES list. Anything not finished is
% drawn as a red [TBD ...] placeholder.  make_fab_package('FAB-101') rebuilds one sheet (PNG only) for checking.
if nargin < 1, only = ''; end
here = fileparts(mfilename('fullpath')); cad = fileparts(here); root = fileparts(fileparts(cad));
out = fullfile(root, 'docs', 'fabrication_package'); if ~exist(fullfile(out, 'png'), 'dir'), mkdir(fullfile(out, 'png')); end
pdf = fullfile(out, 'ABC_Biped_Fabrication_Package.pdf');
if isempty(only) && exist(pdf, 'file'), delete(pdf); end
D.part = @(k) stlread(fullfile(here, 'stl', [k '.stl']));
D.asm = loadAsm(fullfile(cad, 'renders_revJ', 'stl_revJ'));
D.bom = bomTable();
S = sheets(); first = true;
for i = 1:numel(S)
  if ~isempty(only) && ~strcmp(S(i).no, only), continue, end
  f = newSheet(); S(i).fn(f, D, S(i)); finishSheet(f, S(i));
  titleBlock(f, S(i), i, numel(S));
  if isempty(only), exportgraphics(f, pdf, 'Append', ~first, 'ContentType', 'image', 'Resolution', 170); first = false; end
  exportgraphics(f, fullfile(out, 'png', sprintf('%02d_%s.png', i, S(i).no)), 'Resolution', 110);
  close(f); fprintf('sheet %d/%d %s done\n', i, numel(S), S(i).no);
end
if isempty(only), fprintf('wrote %s\n', pdf); end
end

%% ================================================================ sheet list
function S = sheets()
R = 'C. Hancock [TBD: confirm]';
S = struct('no', {}, 'title', {}, 'part', {}, 'rev', {}, 'mat', {}, 'resp', {}, 'fn', {}, 'status', {});
add('FAB-000', 'DRAWING INDEX, GENERAL NOTES, OPEN ITEMS', '-', 'A', '-', R, @shIndex, 'Complete');
add('FAB-001', 'GENERAL ASSEMBLY, BIPED REV J', 'ASSY', 'J', 'SEE BOM', R, @shAssembly, 'Complete');
add('FAB-002', 'BILL OF MATERIALS', 'ASSY', 'J', 'SEE BOM', R, @shBom, 'Complete except item 21 (wiring)');
add('FAB-003', 'EXPLODED VIEW, BIPED REV J', 'ASSY', 'J', 'SEE BOM', R, @shExploded, 'Complete');
add('FAB-004', 'LEG AND JOINT ASSEMBLY (HIP, KNEE)', 'ASSY', 'J', 'SEE BOM', R, @shJoints, 'Partial: torque TBD');
add('FAB-005', 'ELECTRONICS AND BATTERY MOUNT ASSEMBLY', 'ASSY', 'J', 'SEE BOM', R, @shElec, 'Partial: cable routing TBD');
add('FAB-006', 'WIRING DIAGRAM', 'ASSY', 'J', '-', '[TBD]', @shWiring, 'PLACEHOLDER');
add('FAB-101', 'CHASSIS, ARDUINO (USB +X, M2/M2.5 HARDWARE)', '101', 'J', 'ABS, FDM', R, @sh101, 'Partial: section view, window GD&T TBD');
add('FAB-102', 'BRACKET, BATTERY DROP 70 mm (v6)', '102', 'F', 'ABS, FDM, 100% INFILL', R, @sh102, 'Complete');
add('FAB-103', 'HOLDER, 18650 CELL, SCREW MOUNT (v3)', '103', 'C', 'ABS, FDM', R, @sh103, 'Partial: clip details TBD');
add('FAB-104', 'THIGH LINKAGE (M2 HORN)', '104', 'C', 'ABS, FDM', R, @sh104, 'Partial: rib / scallop details TBD');
add('FAB-105', 'SHIN AND FOOT (M2 HORN)', '105', 'C', 'ABS, FDM', R, @sh105, 'Partial: foot / tab profile TBD');
add('FAB-210', 'SERVO HORN, DOUBLE ARM - DRILLING', '210', 'A', 'SUPPLIED WITH SERVO (MODIFIED)', R, @sh210, 'Complete');
  function add(no, t, p, r, m, resp, fn, st)
    S(end + 1) = struct('no', no, 'title', t, 'part', p, 'rev', r, 'mat', m, 'resp', resp, 'fn', fn, 'status', st);
  end
end

%% ================================================================ BOM data
function B = bomTable()
% item, part no, description, qty, material / spec, vendor, vendor P/N, unit price [USD], drawing
% Prices checked 2026-11-23 (USD, before shipping and tax), unit price at the quantity bought (Accu: quantity break).
% Printed parts: ABS filament only, solid (100% infill = upper bound): volume x 1.04 g/cm3 x $19.99/kg.
fil = @(v) sprintf('%.2f', v*1.04*19.99/1000);
B = {
 1, '101-J', 'Chassis, Arduino (USB +X)',                 1, 'ABS, FDM (78.3 cm3)',             'In-house print',    'MWVCRU99', fil(78.32), 'FAB-101'
 2, '102-F', 'Bracket, battery drop 70 mm (v6)',          1, 'ABS, FDM, 100% infill (9.4 cm3)', 'In-house print',    'MWVCRU99', fil(9.36),  'FAB-102'
 3, '103-C', 'Holder, 18650 cell, screw mount (v3)',      1, 'ABS, FDM (20.2 cm3)',             'In-house print',    'MWVCRU99', fil(20.17), 'FAB-103'
 4, '104-C', 'Thigh linkage (M2 horn)',                   2, 'ABS, FDM (19.3 cm3 ea.)',         'In-house print',    'MWVCRU99', fil(19.34), 'FAB-104'
 5, '105-C', 'Shin and foot (M2 horn)',                   2, 'ABS, FDM (61.3 cm3 ea.)',         'In-house print',    'MWVCRU99', fil(61.33), 'FAB-105'
 6, '-',     'Arduino Nano 33 IoT',                       1, 'Microcontroller board',           'Arduino (US store)','ABX00027',              '23.90', 'FAB-005'
 7, '-',     'Arduino Nano Motor Carrier',                1, 'Motor / servo carrier board',     'Arduino (US store)','ABX00041',              '80.10', 'FAB-005'
 8, '-',     'Micro servo 9025MG (= kit GS-9025MG)',      4, 'Metal gear, 2.3 kg cm at 4.8 V',  'DFRobot',           'SER0011',               '7.80',  'FAB-004'
 9, '210-A', 'Servo horn, double arm (drilled)',          4, 'Supplied with item 8',            'With item 8',       '-',                     '0.00',  'FAB-210'
10, '209-A', 'Screw, servo horn, M2 x 4',                 4, 'Supplied with item 8',            'With item 8',       '-',                     '0.00',  'FAB-004'
11, '205-A', 'Screw, pan head, M2 x 8',                   8, 'DIN 7985 / ISO 7045, A2 stainless','Accu-Components',  'SIP-M2-8-A2',           '0.32',  'FAB-004'
12, '206-A', 'Screw, pan head, M2 x 10',                  8, 'DIN 7985 / ISO 7045, A2 stainless','Accu-Components',  'SIP-M2-10-A2',          '0.33',  'FAB-004'
13, '204-A', 'Nut, hex, M2',                             16, 'DIN 934, A2 stainless',           'Accu-Components',   'HPN-M2-A2',             '0.25',  'FAB-004'
14, '207-A', 'Screw, pan head, M2.5 x 16',                4, 'DIN 7985 / ISO 7045, A2 stainless','Accu-Components',  'SIP-M2.5-16-A2',        '0.53',  'FAB-005'
15, '208-A', 'Nut, hex, M2.5',                            4, 'DIN 934, A2 stainless',           'Accu-Components',   'HPN-M2.5-A2',           '0.48',  'FAB-005'
16, '202-A', 'Screw, socket head, M3 x 8',                2, 'DIN 912 / ISO 4762, A2 stainless','Accu-Components',   'SSCF-M3-8-A2',          '0.77',  'FAB-005'
17, '203-A', 'Screw, flat (csk) socket, M3 x 10',         2, 'ISO 10642, A2 stainless',         'Accu-Components',   'SSK-M3-10-A2',          '0.74',  'FAB-005'
18, '201-A', 'Nut, hex, M3',                              4, 'DIN 934, A2 stainless',           'Accu-Components',   'HPN-M3-A2',             '0.43',  'FAB-005'
19, '-',     'Li-ion cell 18650, Samsung INR18650-25R',   1, '2500 mAh, flat top, 18.4 x 65.0', '18650BatteryStore', 'Samsung 25R',           '4.99',  'FAB-005'
20, '-',     'Battery lead, XT30U male, 18 AWG pigtail',  1, 'Pack of 3 (one used)',            'GetFPV',            'SKU 16848 (male)',      '9.99',  'FAB-006'
21, '-',     'Wiring, servo extensions, misc.',           1, '[TBD: only if the servo leads do not reach]', '[TBD]', '[TBD]',             '[TBD]', 'FAB-006'
};
end

%% ================================================================ sheets
function shIndex(f, ~, ~)
pa = paper(f);
txt(pa, 0.8, 10.2, 'DRAWING INDEX', 14, 'bold');
S = sheets(); rows = cell(numel(S), 5);
for i = 1:numel(S), rows(i, :) = {S(i).no, S(i).title, sprintf('%d', i), S(i).rev, S(i).status}; end
tbl(pa, 0.8, 9.95, [0.9 4.4 0.55 0.45 2.9], {'DWG NO', 'TITLE', 'SHEET', 'REV', 'STATUS'}, rows, 0.27, 8);
txt(pa, 10.6, 10.2, 'GENERAL NOTES (ALL SHEETS)', 12, 'bold');
N = {'1. Dimensions in millimetres. Third-angle projection. Interpret per ASME Y14.5-2018.', ...
     '2. Unless otherwise specified: linear +/-0.2; angles +/-1 deg; holes +0.15/-0.00.', ...
     '3. Printed parts (items 1-5): FDM, ABS. Item 2 (bracket): 100% infill.', ...
     '4. Clearance holes may be printed and drilled to size: 2.2 (M2, horn), 2.4 (M2),', ...
     '    2.9 (M2.5), 3.4 (M3). Remove support and stringing from holes and pockets.', ...
     '5. Each printed part carries its part number and rev, engraved 0.6 deep', ...
     '    (item 3: 0.4). Register: analysis/cad/PART_REGISTER.md.', ...
     '6. Fasteners: metric coarse, nuts ISO 4032. Tighten until snug; do not crush', ...
     '    the printed parts.', ...
     '7. Purchased items (6-8, 19-21) are not drawn; vendor data apply.', ...
     '8. Source CAD: analysis/cad/new_parts/walker assy revJ.SLDASM (repo ABC-biped).'};
for i = 1:numel(N), txt(pa, 10.6, 9.9 - 0.26*(i - 1), N{i}, 8); end
txt(pa, 10.6, 6.75, 'OPEN ITEMS (RED [TBD] PLACEHOLDERS)', 12, 'bold');
O = {'Item 21 wiring and the cell protection approach (FAB-002).', ...
     'Printer settings: layer height, walls, infill, orientation per part.', ...
     'Fastener torque / thread-locker (FAB-003, FAB-004).', ...
     'Wiring diagram and cable routing (FAB-005, FAB-006).', ...
     'Detail dims: thigh ribs / scallops (FAB-104), foot and tab', ...
     '    profile (FAB-105), holder clips (FAB-103), chassis section (FAB-101).', ...
     'Design-responsibility names, checker and approval.', ...
     'Prices change: re-check FAB-002 before ordering.'};
for i = 1:numel(O), ph(pa, 10.6, 6.45 - 0.26*(i - 1), O{i}, 8); end
end

function shAssembly(f, D, ~)
pa = paper(f);
V1 = asmFit(f, D.asm, [0 0 1], [0 1 0], [0.9 3.5 4.0 10.0], 0.5);
x2 = V1.pos(1) + V1.pos(3) + 1.0; V2 = asmFit(f, D.asm, [1 0 0], [0 1 0], [x2, 3.5, x2 + 3.4, 10.0], V1.sc);
x3 = V2.pos(1) + V2.pos(3) + 1.5; V3 = asmFit(f, D.asm, [-1 0.8 1.1], [0 1 0], [x3, 3.5, 12.3, 10.0], V1.sc);
label(f, V1, 'FRONT'); label(f, V2, 'RIGHT SIDE'); label(f, V3, 'ISOMETRIC');
balloons(f, V3, D.asm, [1 2 3 4 5 7 8 9 11 12 13]);
balloons(f, V1, D.asm, [6 14]);
rows = D.bom(:, [1 2 3 4 9]); rows(:, 1) = cellfun(@num2str, rows(:, 1), 'Uni', 0); rows(:, 4) = cellfun(@num2str, rows(:, 4), 'Uni', 0);
tbl(pa, 12.7, 10.3, [0.35 0.55 1.9 0.3 0.6], {'ITEM', 'PART', 'DESCRIPTION', 'QTY', 'DWG'}, rows, 0.215, 6.5);
txt(pa, 0.8, 2.9, 'Shown with the legs straight down (q = 0). Rest pose: hips +7.5 / -7.5 deg (see FAB-004). Item numbers per FAB-002.', 8);
end

function shBom(f, D, ~)
pa = paper(f);
txt(pa, 0.8, 10.2, 'BILL OF MATERIALS - BIPED REV J (ONE ROBOT)', 14, 'bold');
rows = D.bom; rows(:, 1) = cellfun(@num2str, rows(:, 1), 'Uni', 0); rows(:, 4) = cellfun(@num2str, rows(:, 4), 'Uni', 0);
ext = cell(size(rows, 1), 1);
for i = 1:size(rows, 1)
  p = str2double(rows{i, 8});
  if isnan(p), ext{i} = '[TBD]'; else, ext{i} = sprintf('%.2f', p*D.bom{i, 4}); rows{i, 8} = sprintf('%.2f', p); end
end
rows = [rows(:, 1:8) ext rows(:, 9)];
tbl(pa, 0.8, 9.95, [0.45 0.65 2.9 0.4 2.45 1.4 1.0 0.85 0.85 0.75], ...
    {'ITEM', 'PART NO', 'DESCRIPTION', 'QTY', 'MATERIAL / SPEC', 'VENDOR', 'VENDOR P/N', 'UNIT $', 'EXT $', 'DWG'}, rows, 0.29, 7.5);
y = 9.95 - 0.29*(size(rows, 1) + 1) - 0.3;
tot = 0; for i = 1:size(D.bom, 1), p = str2double(D.bom{i, 8}); if ~isnan(p), tot = tot + p*D.bom{i, 4}; end, end
txt(pa, 0.8, y, sprintf('TOTAL, items 1-20: $%.2f (USD, before shipping and tax; prices checked 2026-11-23)', tot), 10, 'bold');
ph(pa, 9.6, y, 'Item 21 wiring: [TBD]', 9);
N = {'Unit price = price per piece at the quantity bought (Accu-Components quantity breaks). Printed parts: ABS filament only, solid (upper bound): volume x 1.04 g/cm3 x $19.99/kg (MatterHackers MH Build ABS, 1 kg).', ...
     'Item 6: Arduino US store list price $23.90 (a $16.73 sale price was shown but sold out). Item 8: the kit servo is the GS-9025MG; Arduino sells it only in the Engineering Kit Motors Backup (AKX00033, $46.10, one servo + 2 motors).', ...
     'Item 19: the holder bore is 18.4 x 65 - use an unprotected 65 mm flat-top cell (protected button-top cells are ~69 mm and do not fit); the Motor Carrier handles charging.', ...
     'Sources: store-usa.arduino.cc, dfrobot.com, accu-components.com/us, 18650batterystore.com, getfpv.com, matterhackers.com.'};
yy = y - 0.3; for i = 1:numel(N), for ln = wrapText(N{i}, 150), txt(pa, 0.8, yy, ln{1}, 7.5); yy = yy - 0.19; end, end
ph(pa, 0.8, yy - 0.05, '[TBD] confirm the cell protection approach (unprotected cell + carrier charger) with the team', 7.5);
end

function shExploded(f, D, ~)
pa = paper(f);
E = explode(D.asm);
V = asmFit(f, E, [-1 0.8 1.1], [0 1 0], [1.6 3.4 8.0 10.1], 0.5);
label(f, V, 'EXPLODED ISOMETRIC');
balloons(f, V, E, 1:18);
txt(pa, 11.0, 10.1, 'ASSEMBLY SEQUENCE', 12, 'bold');
st = {'1. Battery mount: holder (3) to bracket (2), 2x M3x10 csk (17) + M3 nuts (18).', ...
      '2. Bracket (2) to the chassis floor (1): 2x M3x8 (16) from below; M3 nuts (18)', ...
      '    sit in the hex pockets on the floor top.', ...
      '3. Motor Carrier (7) on the standoffs: 4x M2.5x16 (14) from the top, M2.5', ...
      '    nuts (15) under the floor. Plug the Nano (6) into the carrier.', ...
      '4. Hip servos (8) through the side-wall windows, tabs outside: 4x M2x10 (12),', ...
      '    nuts (13) inside the wall.', ...
      '5. Knee servos (8) through the thigh windows (4): 4x M2x10 (12) + nuts (13).', ...
      '6. Horns (9, drilled per FAB-210) in the thigh and shin pockets: 2x M2x8 (11)', ...
      '    + nuts (13) per horn. Centre the servos first (app: Motors > Home all), press', ...
      '    each horn onto its spline with the leg straight down, then horn screw (10).', ...
      '7. Cell (19) into the holder; XT30 lead (20) to the carrier. Wiring: FAB-006.'};
for i = 1:numel(st), txt(pa, 11.0, 9.8 - 0.26*(i - 1), st{i}, 8); end
ph(pa, 11.0, 9.8 - 0.26*numel(st) - 0.1, 'Torque / thread-locker and cable ties: [TBD]', 8);
end

function shJoints(f, D, ~)
pa = paper(f);
A = D.asm;
pick = @(pat) A(cellfun(@(n) ~isempty(regexp(n, pat, 'once')), {A.name}));
H = pick('(ServoMotor 2-2|104-C thigh linkage M2 horn-1|210-A servo horn double arm drilled-1|209-A M2x4 servo horn screw-1|205-A M2x8 pan head screw-[12]$|204-A M2 hex nut-[12]$)');
H = explodeAxis(H, [1 0 0], {'ServoMotor', 40; '204-A', 14; '210-A', 7; '209-A', -22; '104-C', -6; '205-A', -18});
H = clipY(H, 910.57 + [-55 40]);
V1 = asmFit(f, H, [0.6 0.35 1], [0 1 0], [0.9 3.5 7.0 10.0], 1.5);
label(f, V1, 'HIP JOINT (LEFT), EXPLODED ALONG THE HIP AXIS - PARTIAL VIEW');
balloons(f, V1, H, [4 8 9 10 11 13]);
K = pick('(ServoMotor 2-3|105-C shin and foot M2 horn-1|210-A servo horn double arm drilled-3|209-A M2x4 servo horn screw-3|205-A M2x8 pan head screw-[56]$|204-A M2 hex nut-([56]|9|10)$|206-A M2x10 pan head screw-[12]$|104-C thigh linkage M2 horn-1)');
K = explodeAxis(K, [1 0 0], {'ServoMotor', -16; '204-A M2 hex nut-[56]$', -6; '210-A', -2; '209-A', 30; '105-C', 10; '205-A M2x8', 26; '104-C', -32; '206-A', -48; '204-A M2 hex nut-(9|10)$', -8});
K = clipY(K, 810.61 + [-40 40]);
V2 = asmFit(f, K, [-0.6 0.35 1], [0 1 0], [8.9 3.5 16.2 10.0], V1.sc);
label(f, V2, 'KNEE JOINT (LEFT), EXPLODED ALONG THE KNEE AXIS - PARTIAL VIEW');
balloons(f, V2, K, [4 5 8 9 10 11 12 13]);
n = {'HIP: servo (8) spline -> horn (9) in the thigh (4) pocket, horn screw (10) through the thigh centre hole;', ...
     '2x M2x8 (11) from the outer face through thigh + horn, nuts (13) on the servo side, at the outer horn holes', ...
     '(13.5 from the axis). Inner horn holes: not used.', ...
     'KNEE: knee servo (8) through the thigh window, tabs on the thigh inner face: 2x M2x10 (12) + nuts (13).', ...
     'Horn (9) in the shin (5) pocket as at the hip.', ...
     'Horn timing: servo centred (1500 us) and joint straight (q = 0); then set the zeros in the app (Tuning: zero0..zero3).', ...
     'Rest pose (balance off): legs straight, hips +7.5 / -7.5 deg - the feet tabs clear by 10.4 mm (CAD-checked).'};
for i = 1:numel(n), txt(pa, 0.8, 2.75 - 0.24*(i - 1), n{i}, 8); end
ph(pa, 0.8, 2.75 - 0.24*numel(n), 'Torque for M2 into printed stack-ups: [TBD]; thread-locker on the nuts: [TBD]', 8);
end

function shElec(f, D, ~)
pa = paper(f);
A = D.asm;
keep = cellfun(@(n) ~isempty(regexp(n, '(101-J|102-F|103-C|Arduino|XT30|20[1-3]-A|207-A|208-A)', 'once')), {A.name});
E = A(keep);
E = explodeAxis(E, [0 1 0], {'Arduino Nano 33', 40; 'Arduino Nano Motor', 22; '207-A', 45; '208-A', -18; '102-F', -22; '202-A', -34; '201-A M3 hex nut-1[12]$', -8; '103-C', -40; '203-A', -52; '201-A M3 hex nut-1[34]$', -22});
V = asmFit(f, E, [-1 0.35 1], [0 1 0], [1.4 3.4 9.6 10.1], 1);
label(f, V, 'CHASSIS, BOARDS AND BATTERY MOUNT, EXPLODED VERTICALLY');
balloons(f, V, E, [1 2 3 6 7 14 15 16 17 18]);
n = {'Carrier (7): component side up on the 4 corner standoffs (6 high) of the chassis (1).', ...
     'Its XT30 connector passes through the floor opening at -X.', ...
     'M2.5x16 (14) from the top through carrier and standoff, nut (15) under the floor.', ...
     'Nano 33 IoT (6) plugs into the carrier headers (no screws).', ...
     'Bracket (2): long plate against the floor underside; M3x8 (16) from below, M3 nuts', ...
     '(18) in the hex pockets on the floor top. Holder (3) under the small plate: M3x10 csk', ...
     '(17) from inside the holder, nuts (18) on top of the small plate.', ...
     'Cell (19) centre is 70 mm below the hip axis.'};
for i = 1:numel(n), txt(pa, 10.8, 9.9 - 0.26*(i - 1), n{i}, 8); end
ph(pa, 10.8, 9.9 - 0.26*numel(n) - 0.15, 'Cable routing, strain relief and cell retention: [TBD]', 8);
end

function shWiring(f, ~, ~)
pa = paper(f);
txt(pa, 0.8, 10.2, 'WIRING DIAGRAM', 14, 'bold');
rectangle(pa, 'Position', [0.8 3.3 15.4 6.6], 'EdgeColor', [0.8 0 0], 'LineStyle', '--', 'LineWidth', 1.2);
ph(pa, 5.0, 8.4, '[TBD] WIRING DIAGRAM - TO BE DRAWN', 18);
known = {'Known connections (for the diagram):', ...
  '- Servos plug into the Motor Carrier SERVO1-4 headers: SERVO1 left hip, SERVO2 left knee, SERVO3 right hip, SERVO4 right knee', ...
  '  (default; changeable in the app: Tuning > Wiring). The carrier co-processor runs custom firmware 0.3v (firmware/carrier_d11).', ...
  '- Battery: 18650 cell -> XT30 -> Motor Carrier battery input. USB on the Nano is for programming only.', ...
  '- The Nano 33 IoT plugs into the carrier (I2C to the carrier co-processor at 0x66; the IMU is on the Nano).'};
for i = 1:numel(known), txt(pa, 1.1, 7.4 - 0.32*(i - 1), known{i}, 9); end
end

%% ---------------------------------------------------------------- part sheets
function sh101(f, D, s)
T = D.part('101-J');
V = layout(f, T, eye(3), {'F', [0 0 1], [0 1 0], 'front'; 'T', [0 1 0], [0 0 -1], 'above'; 'R', [1 0 0], [0 1 0], 'right'}, 1.5);
F = V.F; Tp = V.T; Rt = V.R; iso(f, T, eye(3));
label(f, F, 'FRONT'); label(f, Tp, 'TOP'); label(f, Rt, 'RIGHT (+X)');
% front
dimH(F, [-46 42 31], [46 42 31], 8, '92'); dimV(F, [46 -12 31], [46 42 31], 8, '54');
dimV(F, [-46 -12 31], [-46 -7 31], -6, '5');
dimH(F, [10 8 31], [33 8 31], -6, '23'); dimH(F, [-33 36 31], [33 36 31], 3, '66');
dimV(F, [33 -12 31], [33 8 31], 3, '20'); dimV(F, [-33 8 31], [-33 36 31], -4, '28');
note(F, [-21.5 8 31], [-21.5 0], 'Front and back walls: window 23 x 28, corners R3, through (2 places).');
datum(F, [-25 -12 31], [0 -5], 'A');
% right (+X)
dimH(Rt, [46 42 -31], [46 42 31], 14, '62'); dimV(Rt, [46 -12 -31], [46 42 -31], 8, '54');
dimV(Rt, [46 -12 6.3], [46 22 6.3], -7, '34'); dimV(Rt, [46 22 6.3], [46 34.5 6.3], -7, '12.5');
dimH(Rt, [46 34.5 -17.3], [46 34.5 6.3], 4, '23.6');
note(Rt, [46 28.25 -12], [10 0], 'Servo window 23.6 x 12.5 through both side walls, Z -17.3..6.3.');
dimH(Rt, [46 28.1 9], [46 28.1 -20], -20, '29');
note(Rt, [46 28.1 -20], [6 6], '4X D2.4 through both side walls at 40.1 above A (M2 servo tab screws + nuts inside). POSITION D0.3 | A | B | C.');

note(Rt, [46 15.35 0], [0 -8], 'USB opening 12.5 x 9.5, corners R2, +X wall only, centred on Z.');
dimV(Rt, [46 -12 -6.25], [46 10.6 -6.25], 4, '22.6');
% top
dimH(Tp, [-37.3 0 -22.3], [37.3 0 -22.3], 8, '74.6'); dimV(Tp, [37.3 0 22.3], [37.3 0 -22.3], 12, '44.6');
note(Tp, [-37.3 0 -22.3], [-6 6], '4X D2.9 through the standoffs (M2.5 screw from the top, nut under the floor). POSITION D0.3 | A | B | C.');

dimH(Tp, [-20 0 0], [20 0 0], -36, '40');
note(Tp, [20 0 0], [6 4], '2X D3.4 through + hex pocket 5.7 A/F x 2.5 deep from the floor top (M3 nut, bracket screws).');
note(Tp, [0 0 0], [0 -6], 'D3.4 through, centre.');
note(Tp, [-37 0 -12], [8 8], 'XT30 opening 7.15 x 12.28 through: X -40.6..-33.45, Z -18.3..-6.02.');
note(Tp, [38 0 22.3], [4 -8], 'Standoffs 4 places: pad |X| 33.6..41 x |Z| 18.6..26, 2 high; raised |X| 35.3..41, 6 high (above the floor top).');
note(Tp, [22 0 15], [-6 -6], 'Floor pockets 4 places, 2.5 deep: |X| 7..38, |Z| 7..23, less the corner |X| > 32.6 and |Z| > 17.6.');
datum(Tp, [-46 0 -10], [-5 0], 'B'); datum(Tp, [10 0 -31], [0 5], 'C');
partNotes(f, s, {'[TBD: print orientation and supports - top rim down suggested].', ...
  'Label "101 J" engraved 0.6 deep on the +Z wall outer face, below the window.', ...
  'All walls 5 thick; floor 5 thick (Y -12..-7).', ...
  '[TBD: section A-A through the floor and standoffs; GD&T on windows and pockets].'});
end

function sh102(f, D, s)
T = D.part('102-F');
V = layout(f, T, eye(3), {'F', [0 0 1], [0 1 0], 'front'; 'B', [0 -1 0], [0 0 1], 'below'; 'R', [1 0 0], [0 1 0], 'right'}, 2);
F = V.F; Bt = V.B; Rt = V.R; iso(f, T, eye(3));
label(f, F, 'FRONT'); label(f, Bt, 'BOTTOM'); label(f, Rt, 'RIGHT');
dimH(F, [-32 0 0], [32 0 0], 12, '64'); dimV(F, [32 -3 0], [32 0 0], 4, '3');
dimV(F, [-32 -20 0], [-32 0 0], -6, '20'); dimH(F, [-10 -20 0], [10 -20 0], -4, '20');
dimH(F, [-20 0 0], [20 0 0], 6, '40'); note(F, [20 0 0], [4 6], '2X D3.4 through the long plate (M3x8 to the chassis floor). POSITION D0.3 | A | B.');
datum(F, [-26 0 0], [0 5], 'A');
dimH(Rt, [0 -20 -22.5], [0 -20 22.5], -5, '45'); dimH(Rt, [0 -20 -18], [0 -20 18], -10, '36');
note(Rt, [0 -18.5 18], [-4 -12], '2X D3.4 through the small plate (M3x10 countersunk heads from inside the holder).');
dimH(Rt, [0 0 -12], [0 0 12], 5, '24'); dimH(Rt, [0 -10 8], [0 -10 10], 0, '2');
dimV(Rt, [0 -17 -10], [0 -3 -10], 4, '14');
note(Rt, [0 -6 -9], [-8 3], 'Struts 20 wide x 2 thick at Z +/-8..10; gussets top 4x4 inner, 2x2 outer; bottom 4x4 both sides; 20 wide.');
partNotes(f, s, {'100% infill.', '[TBD: print orientation - long plate on the bed suggested].', ...
  'Label "102 F" engraved 0.6 deep under the long plate, beside the +X hole.', ...
  'Strength check: analysis/cad/fea/bracket_v4_strength.md (v4 layout; v6 has 14 mm struts).'});
end

function sh103(f, D, s)
T = D.part('103-C');
V = layout(f, T, eye(3), {'F', [0 0 1], [0 1 0], 'front'; 'T', [0 1 0], [0 0 -1], 'above'; 'R', [1 0 0], [0 1 0], 'right'}, 2);
F = V.F; Tp = V.T; Rt = V.R; iso(f, T, eye(3));
label(f, F, 'FRONT'); label(f, Tp, 'TOP'); label(f, Rt, 'RIGHT');
dimH(F, [-34 0 0], [34 0 0], 6, '68'); dimV(F, [34 -19.8 0], [34 0 0], 6, '19.8');
dimH(Tp, [-18 0 0], [18 0 0], 16, '36');
note(Tp, [18 0 0], [6 6], '3X D3.4 through, countersunk D6.4 x 90 deg from inside (M3 flat head): 2X at 36 apart used in rev J; the centre hole is from the earlier single-screw mount (not used).');
dimH(Rt, [0 0 -10.5], [0 0 10.5], 6, '21');
note(Rt, [0 -10.65 0], [8 -6], 'Cell bore D18.4, 65 long (18650).');
partNotes(f, s, {'Label "103 C" engraved 0.4 deep on the +X end wall (wall 1.5 thick).', ...
  'Base 1.5 thick.', '[TBD: clip / side opening dimensions (kit holder geometry); print orientation].'});
end

function sh104(f, D, s)
T = D.part('104-C'); R = [-1 0 0; 0 0 1; 0 1 0];  % drawing: X = width, Y = link length (hip at the top), Z = thickness
V = layout(f, T, R, {'F', [0 0 1], [0 1 0], 'front'; 'R', [1 0 0], [0 1 0], 'right'; 'K', [0 0 -1], [0 1 0], 'right2'}, 1);
F = V.F; Rt = V.R; Bk = V.K; iso(f, T, R);
label(f, F, 'FRONT (HORN POCKET SIDE)'); label(f, Rt, 'RIGHT'); label(f, Bk, 'REAR (RIB SIDE)');
p = @(z, x, y) [-x z y];
dimV(F, p(-20, 20, 5), p(120, 20, 5), -14, '140'); dimV(F, p(0, 20, 5), p(100, 20, 5), -4, '100 +/-0.1');
dimH(F, p(120, 20, 5), p(120, -20, 5), 6, '40'); dimH(F, p(56, 7, 5), p(56, -7, 5), 0, '14');
note(F, p(56, -7, 5), [10 0], 'Neck 14 wide, Z 38..74, R8 into the ends (4 places); ends R20.');
note(F, p(100, 0, 5), [14 4], 'HIP: horn pocket to fit 210-A - arms 2 deep, hub D7.2 x 3 deep; arm tips R2 at 16.97 / 16.20 from the hip axis; D6 x 2 recess on the axis.');
dimV(F, p(86.5, 0, 5), p(113.5, 0, 5), 22, '27');
note(F, p(113.5, 0, 5), [-12 6], '2X D2.2 through at 13.5 each side of the hip axis (M2 horn screws), POSITION D0.2 | A | B; 2X D1.5 at 6 (not used).');
note(F, p(5.4, -6.4, 5), [12 -4], 'KNEE: servo window 12.8 x 23.6 through (Z -6.4..17.2).');
dimV(F, p(-9.1, 0, 5), p(19.9, 0, 5), 22, '29'); note(F, p(-9.1, 0, 5), [-12 -6], '2X D2.4 through (knee servo tab screws).');
dimH(Rt, p(120, 0, 0), p(120, 0, 5), 6, '5');
datum(F, p(0, 0, 5), [-14 -8], 'A');
partNotes(f, s, {'Make 2 (same part on both legs).', '[TBD: print orientation - pocket side up suggested].', ...
  'Label "104 C" engraved 0.6 deep on the flat face between the window hole and the neck.', ...
  '[TBD: rib (thickness side, -8..0) and scallop dimensions ("Opt ribs" / "Opt scallops")].'});
end

function sh105(f, D, s)
T = D.part('105-C'); R = [-1 0 0; 0 0 1; 0 1 0];  % drawing: X = -foot length, Y = up (knee at 100), Z = plate normal
V = layout(f, T, R, {'F', [0 0 1], [0 1 0], 'front'; 'R', [1 0 0], [0 1 0], 'right'}, 1);
F = V.F; Rt = V.R; iso(f, T, R);
label(f, F, 'FRONT (HORN POCKET SIDE)'); label(f, Rt, 'RIGHT');
q = @(x, z, y) [-x z y];
dimV(F, q(-46.8, 0, 5), q(-46.8, 120, 5), 10, '120'); dimV(F, q(-20, 0, 5), q(-20, 100, 5), 40, '100 +/-0.1');
dimH(F, q(-46.8, 0, 5), q(46.8, 0, 5), -8, '93.6');
note(F, q(0, 100, 5), [-10 22], 'KNEE: horn pocket and holes as FAB-104 (2X D2.2 through at 13.5).');
note(F, q(0, 0, 5), [6 -16], 'Rocker sole R200, centre 200 above the sole (on the hip axis with the leg straight).');
note(F, q(7, 56, 5), [8 4], 'Neck 14 wide, R8 4 places (Z 38..74).');
dimH(Rt, [0 0 -61.12], [0 0 17.02], -8, '78.1');
note(Rt, [0 8 -55], [-4 10], 'Inward tab: tip 19.4 past the robot midline.');
partNotes(f, s, {'Make 2 (same part on both legs).', '[TBD: print orientation - on its side, plate face down suggested].', ...
  'Label "105 C" engraved 0.6 deep on the foot''s flat side face.', ...
  '[TBD: foot and inward-tab profile, fillets (R10, R3)]. Sole: bare ABS.'});
end

function sh210(f, D, s)
T = D.part('210-A'); R = [0 0 1; 1 0 0; 0 1 0];
V = layout(f, T, R, {'F', [0 0 1], [0 1 0], 'front'; 'T', [0 1 0], [0 0 -1], 'above'}, 4);
F = V.F; Tp = V.T; iso(f, T, R);
label(f, F, 'FRONT (AFTER DRILLING)'); label(f, Tp, 'TOP');
dimH(F, [-13.5 0 3], [13.5 0 3], 6, '27 +/-0.1'); dimH(F, [0 0 3], [13.5 0 3], -5, '13.5');
dimH(F, [-18.92 0 3], [18.15 0 3], 10, '37.1 REF');
note(F, [13.5 0 3], [3 -4], '2X drill D2.2 through on the arm centre line.');
note(F, [0 0 3], [-3 -5], 'Spline bore as supplied.');
dimV(Tp, [18 0 0], [18 0 3], 3, '3 REF');
partNotes(f, s, {'Start from the double-arm horn supplied with each servo (item 8). Make 4.', ...
  'Mark 13.5 from the spline centre on both arms, drill D2.2 through, deburr.', ...
  'Reference outline = the thigh / shin horn pocket (FAB-104); the horn must sit flush in it.', ...
  '[TBD: confirm the supplied horn matches the pocket (tip R2, hub D7.2)].'});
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
for sc = [4 3 2 1.5 1 0.75 0.5]
  sz = viewSize(P, c, up, sc); if sz(1) <= 5.4 && sz(2) <= 6.3, break, end
end
V = viewAxes(f, {struct('F', T.ConnectivityList, 'P', P)}, c, up, [10.7 + (5.4 - sz(1))/2, 3.7 + (6.3 - sz(2))/2], sc);
label(f, V, 'ISOMETRIC (REFERENCE)');
end

function V = asmFit(f, A, c, up, box, scMax)
% assembly view, largest standard scale <= scMax that fits box [x0 y0 x1 y1] (in), placed at the box's lower-left
P = cell2mat(arrayfun(@(a) a.P, A(:), 'Uni', 0));
for sc = [2 1.5 1 0.75 0.5 1/3 0.25 0.2]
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
  V = L{i}{1}; [~, py] = v2p(V, 0, V.ax.UserData.minV); y = min(V.pos(2), py) - 0.14;
  text(pa, V.pos(1) + V.pos(3)/2, y, sprintf('%s   SCALE %s', L{i}{2}, scaleStr(V.sc)), 'FontSize', 8, 'FontWeight', 'bold', ...
       'HorizontalAlignment', 'center', 'VerticalAlignment', 'top', 'FontName', 'Arial');
end
F = getappdata(f, 'feat');
if ~isempty(F)
  txt(pa, 5.3, 3.0, 'FEATURE NOTES', 9, 'bold');
  y = 2.78;
  for i = 1:numel(F)
    text(pa, 5.35, y, F{i}{1}, 'FontSize', 7.5, 'FontWeight', 'bold', 'Color', [0 0 0.6], 'EdgeColor', [0 0 0.6], 'Margin', 1, ...
         'HorizontalAlignment', 'center', 'FontName', 'Arial');
    for ln = wrapText(F{i}{2}, 92)
      text(pa, 5.55, y, ln{1}, 'FontSize', 7, 'FontName', 'Segoe UI Symbol', 'VerticalAlignment', 'middle', 'Interpreter', 'none');
      y = y - 0.17;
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
txt(pa, 0.8, 3.0, sprintf('NOTES - %s', s.no), 9, 'bold');
for i = 1:numel(N)
  y = 2.78 - 0.21*(i - 1); t = sprintf('%d. %s', i, N{i});
  if contains(N{i}, '[TBD'), ph(pa, 0.8, y, t, 7); else, txt(pa, 0.8, y, t, 7); end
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
txt(pa, x0 + 0.08, y0 + 2.45, 'TEAM ABC  -  ME 4723 CAPSTONE DESIGN  -  GEORGIA INSTITUTE OF TECHNOLOGY', 7.5, 'bold');
txt(pa, x0 + 0.08, y0 + 2.27, 'Educational 4-DOF biped (Arduino Engineering Kit Rev 2)', 7);
txt(pa, x0 + 0.08, y0 + 2.03, 'TITLE', 5.5); txt(pa, x0 + 0.08, y0 + 1.84, s.title, 9.5, 'bold');
txt(pa, x0 + 0.08, y0 + 1.55, 'MATERIAL', 5.5); txt(pa, x0 + 0.08, y0 + 1.38, s.mat, 7.5, 'bold');
txt(pa, x0 + 3.06, y0 + 1.55, 'DESIGN RESPONSIBILITY', 5.5);
if contains(s.resp, '[TBD'), ph(pa, x0 + 3.06, y0 + 1.38, s.resp, 7); else, txt(pa, x0 + 3.06, y0 + 1.38, s.resp, 7.5, 'bold'); end
cell6 = {'DWG NO', s.no, 'PART NO / REV', sprintf('%s / %s', s.part, s.rev), 'SHEET', sprintf('%d OF %d', i, n); ...
         'SCALE', sc, 'UNITS / PROJECTION', 'mm / THIRD ANGLE', 'DATE', '2026-11-23'; ...
         'DRAWN', 'C. Hancock (w/ Claude Code)', 'CHECKED', '[TBD]', 'APPROVED', '[TBD]'};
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
map = {'101-J', 1; '102-F', 2; '103-C', 3; '104-C', 4; '105-C', 5; 'Nano 33', 6; 'Motor Carrier', 7; 'ServoMotor', 8; ...
       '210-A', 9; '209-A', 10; '205-A', 11; '206-A', 12; '204-A', 13; '207-A', 14; '208-A', 15; '202-A', 16; '203-A', 17; '201-A', 18; 'XT30', 20};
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
% exploded layout: legs out sideways, shins down, boards up, battery mount down, hardware off their parts
E = A; cx = 687.86;
for i = 1:numel(E)
  c = mean(E(i).P, 1); s = sign(c(1) - cx); d = [0 0 0];
  switch E(i).item
    case {4, 9, 10, 11}, d = [s*70 0 0];
    case 5, d = [s*95 -40 0];
    case 8, if c(2) > 860, d = [s*35 0 0]; else, d = [s*45 -20 0]; end
    case 6, d = [0 90 0];
    case 7, d = [0 55 0];
    case 14, d = [0 120 0];
    case 15, d = [0 -45 0];
    case 2, d = [0 -60 0];
    case 3, d = [0 -110 0];
    case {16, 17, 18}, if c(2) > 852, d = [0 -80 0]; else, d = [0 -140 0]; end
    case 20, d = [-40 -20 0];
    case 12, if c(2) > 860, d = [s*20 0 0]; else, d = [s*70 0 0]; end
    case 13, if abs(c(1) - cx) < 45 && c(2) > 860, d = [-s*10 0 0]; else, d = [s*70 0 0]; end
  end
  if E(i).item == 13 && c(2) < 860 && abs(c(2) - 810) < 30 && abs(abs(c(1) - cx) - 47) < 10, d = [s*80 -20 0]; end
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

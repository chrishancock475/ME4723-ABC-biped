%% cn_biped_analysis.m  -  Team ABC (ME 4723): analysis of Chijindum Nwagwu's design (CN, "BIPED ASSEMBLY", V8 10/26)
% Same method, assumptions and pass rules as biped_rocker_analysis.m (Chris's design), adapted to CN's legs:
%   - thigh 92.3 mm hip->knee; shin + foot are ONE rigid part (Foot.SLDASM) with the knee 151.4 mm above the sole
%   - FLAT foot 72.6 x 24.6 mm, no ankle joint: toe 55.0 mm ahead of the shin line, heel 17.6 mm behind
%   - hip servos in the chassis (shaft along the lateral axis); knee servo inside the top of the thigh, above the hip
%     (the linkage from it to the knee is not in the CAD)
% Consequences of a flat foot with no ankle: in stance the shin must stay vertical (foot flat), so the hip moves
% on a circle of radius L1 around the stance knee; with BOTH feet flat the hip is locked (it must be L1 from both
% knees), so double support is a stationary weight shift and the body stops briefly every step (quasi-static walk).
% Lateral: pitch-only joints cannot move the body sideways. The script checks single-support balance with the
% bare feet and with a proposed inward foot tab (same idea as Chris's rocker tab).
% Values marked ASSUMED should be replaced by measurements. Units: SI unless noted.
if ~exist('cfg', 'var'), cfg = struct(); end
clearvars -except cfg; close all; clc;
here = fileparts(mfilename('fullpath'));
if ~isfield(cfg, 'outName'), cfg.outName = 'results'; end
outDir = fullfile(here, cfg.outName); if ~exist(outDir, 'dir'), mkdir(outDir); end
g = 9.81;
fid = fopen(fullfile(outDir, 'results_summary.txt'), 'w');
say = @(varargin) fprintf_both(fid, varargin{:});
say('Team ABC biped - CN design (BIPED ASSEMBLY V8, flat feet) - analysis (%s)\n\n', datestr(now, 'yyyy-mm-dd HH:MM'));

%% ===================== SECTION 1 - PARAMETERS ===========================
% --- Geometry measured from CN's SolidWorks assembly (read-only API, see inspection/) ---
P.L1 = 0.0923;           % hip servo shaft -> knee axle (Thigh / Shin Axle)
P.L2 = 0.1514;           % knee axle -> sole, along the shin (Ankle-Connector + ROBOT_FOOT_1)
P.toe = 0.0550;          % sole reaches this far ahead of the shin line
P.heel = 0.0176;         % ... and this far behind it
P.yIn = 0.0381; P.yOut = 0.0627;   % foot inner / outer edge from the body midline (foot 24.6 mm wide)
P.legY = 0.0496;         % leg centre line from the midline (thigh 47.5, shin 47.9, foot 49.8 mm)
P.hipZ0 = P.L1 + P.L2;   % hip height with straight legs (243.7 mm)
% --- Proposed inward foot tab (NOT in CN's CAD): flat plate under the foot's inner side ---
P.tabOver = 0.025;       % tab reaches this far past the body midline (keeps 13 mm off the other foot)
P.tabGap  = 0.008;       % fore-aft gap between the two tabs in double support (both feet flat)
P.tabThk  = 0.004;
% --- Material: printed ABS (1.04 g/cm3) x the same fill factors as Chris's design ---
rhoMat = 1040;
V.torso = 50.22e-6;  C.torso = [0.01626 -0.02160];   % Chassis + 2 side plates; centroid [fwd up] from the hip
V.thigh = 18.31e-6;  sThigh = 0.0152;                % Thigh printed shells (2 side plates 3.3 mm + horn adapter) +
                                                     % ServO2_Stabilizer; the 7.5 cm3 servo-shaped body inside Thigh.SLDPRT
                                                     % is the KNEE SERVO (26.6 mm above the hip), counted as a servo below
V.shin  = 29.92e-6;  sShin = 0.1190; fShin = 0.0091; % Ankle-Connector + ROBOT_FOOT_1 + fixer; COM below knee / forward
M.chassis = V.torso*rhoMat*0.75;
M.thigh   = V.thigh*rhoMat*0.85;
M.shin    = V.shin*rhoMat*0.70 + 0.0015;             % + 3 mm steel knee pin (ASSUMED)
% --- Arduino Engineering Kit Rev 2 electronics (same masses as Chris's design) ---
M.nano = 0.005; M.carrier = 0.035; M.battery = 0.041 + 0.007; M.bec = 0.005; M.killsw = 0.010; M.misc = 0.015;
% placement [fwd up] from the hip, as built and interference-checked in cad_copy/BIPED ASSEMBLY CN kit electronics:
% the 50 mm Motor Carrier does not fit in CN's 46 mm tray, so the 18650 holder is strapped under the floor and the
% Motor Carrier + Nano hang below it on standoffs (CN's own zero-volume board model sat inside the tray)
E0.carrier = [0.0156 -0.0623]; E0.battery = [0.0156 -0.0441]; E0.misc = C.torso;
if ~isfield(cfg, 'kneeServoS'), cfg.kneeServoS = -0.0266; end   % knee servo along the thigh from the hip: CN placed it in
P.kneeServoS = cfg.kneeServoS;   % the top of the thigh, 26.6 mm ABOVE the hip axis. The drive to the knee (92 mm away) is not
                                 % modelled in the CAD: ASSUMED a 1:1 pushrod/belt with no losses. Variant 0.085 = at the knee.
% --- Gait ---
if ~isfield(cfg, 'S'), cfg.S = 0.050; end
G.S = cfg.S;              % step length
G.Tss = 1.25; G.Tds = 0.35;   % 1.6 s per step; DS = stationary weight shift
G.clearFloor = 0.005; G.clearTab = 0.003; G.pen = 0.002;   % same 2 mm pad allowance as Chris's gait
dt = 0.001;
% --- Electrical / servos (identical to Chris's script) ---
E.Vlogic_W = 0.74; E.etaBEC = 0.80; E.usable = 0.80;
E.batt = struct('name', {'Kit 18650 (1S, 3.6 V, ~10 Wh)', '2S 18650 pack (7.2 V, 2.5 Ah) option', '2S LiPo (7.4 V, 1.0 Ah) option'}, ...
  'V', {3.6, 7.2, 7.4}, 'Ah', {2.78, 2.5, 1.0}, 'Imax', {8, 10, 20});
kgcm = 0.0981;
S = struct( ...
 'name', {'Kit-class micro (GS-D9025MG)', 'MG92B micro', 'MG996R standard', 'DS3218 20 kg', 'STS3215 bus servo', 'DS3235 35 kg'}, ...
 'm',    {0.013, 0.014, 0.055, 0.060, 0.055, 0.068}, ...
 'tau',  {2.8*kgcm, 3.5*kgcm, 11*kgcm, 20*kgcm, 19.5*kgcm, 35*kgcm}, ...
 'V',    {6.0, 6.0, 6.0, 6.0, 7.4, 6.8}, ...
 't60',  {0.09, 0.10, 0.14, 0.15, 0.22, 0.13}, ...
 'Is',   {0.8, 1.0, 2.5, 2.5, 2.7, 3.0}, ...
 'Ii',   {0.010, 0.010, 0.010, 0.010, 0.050, 0.010});
NsGear = 2.28; rmsFrac = 0.30;
% torso = printed body + electronics (+ hip servos, added in analyze)
M.torsoBase = M.chassis + M.nano + M.carrier + M.battery + M.bec + M.killsw + M.misc;
P.torsoCOM0 = (M.chassis*C.torso + (M.nano + M.carrier)*E0.carrier + (M.battery + M.bec)*E0.battery + (M.killsw + M.misc)*E0.misc)/M.torsoBase;
P.hipServoPos = [0.0050 0.0];
P.sThigh = sThigh; P.sShin = sShin; P.fShin = fShin;
P.Ithigh = 0.140^2/12;       % per unit mass: thigh plates span 38 mm above to 102 mm below the hip
P.Ishin  = 0.150^2/12 + 0.03^2;

%% ===================== SECTION 2 - GAIT ==================================
best = []; bestCost = inf; closest = -inf;
for sr = deg2rad(-15:5:15), for sb = deg2rad(-40:10:60), for sk = deg2rad(-90:15:90), for sf = deg2rad(-10:5:20)
  Gt = G; Gt.sw = [sr sb sk sf]; Gt.tw = 0.25;
  gq = genGait(Gt, P, 0.005, []);
  worst = min([gq.minFloor - G.clearFloor, gq.penetration + G.pen]);
  if worst > closest, closest = worst; cl = [Gt.sw gq.minFloor gq.penetration]; end
  if worst >= 0
    cost = max(gq.pkVel/222, gq.pkAcc/1500);
    if cost < bestCost, bestCost = cost; best = Gt.sw; end
  end
end, end, end, end
if isempty(best), error('No swing clears. Closest: %s', mat2str(cl, 3)); end
G.sw = best; G.tw = 0.25;
% proposed tab: length S - gap; slide it fore-aft to maximise the single-support balance margin
gt0 = genGait(G, P, dt, []);
A0 = analyze(gt0, P, M, S(1).m, S(1).m, g);
Lt = G.S - P.tabGap; bestF = -inf;
for f1 = -P.heel:0.001:(P.toe - Lt)
  tab = [f1, f1 + Lt];
  mm = balanceMargins(gt0, A0, P, tab);
  if mm.ssLat > bestF, bestF = mm.ssLat; P.tab = tab; end
end
gt = genGait(G, P, dt, P.tab);                       % recheck clearances with the tab (swing tab over stance tab)
say('Gait: quasi-static flat-foot walk. Swing shape: early thigh %+.0f deg, early knee fold %+.0f deg, mid knee fold %+.0f deg, late reach %+.0f deg\n', rad2deg(G.sw));
say('Step length %.0f mm, %.2f s per step (single support %.2f s + stationary double support %.2f s), %.1f cm/s\n', ...
    1e3*G.S, G.Tss + G.Tds, G.Tss, G.Tds, 100*G.S/(G.Tss + G.Tds));
say('Stance: shin vertical, hip travels %.0f mm over the stance foot (thigh +/-%.1f deg), hip bobs %.1f mm; height with straight legs %.0f mm\n', ...
    1e3*G.S, rad2deg(asin(G.S/2/P.L1)), 1e3*(P.L1 - sqrt(P.L1^2 - (G.S/2)^2)), 1e3*P.hipZ0);
say('Knee: bends forward (normal) when the hip is behind the stance foot and backward ("bird knee") when ahead; straight at mid-stance\n');
say('Swing foot: lowest point %.1f mm (>= -%.1f allowed), mid-swing floor clearance %.1f mm', 1e3*gt.penetration, 1e3*G.pen, 1e3*gt.minFloor);
if ~isnan(gt.minTab), say(', clearance over the other foot''s tab %.1f mm', 1e3*gt.minTab); end
say('\nServo demand: peak joint speed %.0f deg/s, peak acceleration %.0f deg/s^2\n\n', gt.pkVel, gt.pkAcc);

%% ===================== SECTION 3 - SERVO SELECTION ======================
G_brisk = G; G_brisk.Tss = G.Tss*1.3/1.6; G_brisk.Tds = G.Tds*1.3/1.6;
G_long = G; G_long.S = 0.060;
cases = {G, G_brisk, G_long}; caseNames = {'Nominal (1.6 s/step, 50 mm)', 'Brisk (1.3 s/step)', 'Long steps (60 mm)'};
say('Margin = worst of (allowable/peak torque, speed available/needed); >= 1 passes\n');
for Tstep = [2.4 2.0 1.6 1.3 1.0]
  Gf = G; Gf.Tss = G.Tss*Tstep/1.6; Gf.Tds = G.Tds*Tstep/1.6;
  line = sprintf('  %.1f s/step:', Tstep);
  for si = [1 2 3]
    Af = analyze(genGait(Gf, P, dt, []), P, M, S(si).m, S(si).m, g);
    mH = min(S(si).tau/NsGear/max(abs(Af.tH(:))), spdMargin(Af.tH, Af.wH, S(si)));
    mK = min(S(si).tau/NsGear/max(abs(Af.tK(:))), spdMargin(Af.tK, Af.wK, S(si)));
    line = [line sprintf('  %s hip %.2f knee %.2f |', S(si).name, mH, mK)]; %#ok<AGROW>
  end
  say('%s\n', line);
end
nS = numel(S); res = struct([]);
for i = 1:nS
  r = struct('peakHip', 0, 'peakKnee', 0, 'rmsHip', 0, 'rmsKnee', 0, 'spdHip', inf, 'spdKnee', inf, 'mass', 0);
  for c = 1:numel(cases)
    A = analyze(genGait(cases{c}, P, dt, []), P, M, S(i).m, S(i).m, g);
    r.peakHip = max(r.peakHip, max(abs(A.tH(:)))); r.peakKnee = max(r.peakKnee, max(abs(A.tK(:))));
    r.rmsHip = max(r.rmsHip, max(rms(A.tH))); r.rmsKnee = max(r.rmsKnee, max(rms(A.tK)));
    r.spdHip = min(r.spdHip, spdMargin(A.tH, A.wH, S(i))); r.spdKnee = min(r.spdKnee, spdMargin(A.tK, A.wK, S(i)));
    r.mass = A.Mtot;
    if i == 1, pk(c,:) = [max(abs(A.tH(:))) max(abs(A.tK(:)))]; end %#ok<SAGROW>
  end
  r.hipOK  = r.peakHip  <= S(i).tau/NsGear && r.rmsHip  <= rmsFrac*S(i).tau && r.spdHip  >= 1;
  r.kneeOK = r.peakKnee <= S(i).tau/NsGear && r.rmsKnee <= rmsFrac*S(i).tau && r.spdKnee >= 1;
  res = [res; r]; %#ok<AGROW>
end
say('Peak joint torque per load case (kit-class micro servos):\n');
for c = 1:numel(cases), say('  %-30s hip %.3f N m   knee %.3f N m\n', caseNames{c}, pk(c,1), pk(c,2)); end
T_servo = table(string({S.name}'), [S.tau]', [S.tau]'/NsGear, [res.peakHip]', [res.peakKnee]', [res.rmsHip]', [res.rmsKnee]', ...
  [res.spdHip]', [res.spdKnee]', [res.hipOK]', [res.kneeOK]', [res.mass]', 'VariableNames', {'Servo','Stall_Nm','Allowable_peak_Nm', ...
  'Peak_hip_Nm','Peak_knee_Nm','RMS_hip_Nm','RMS_knee_Nm','Speed_margin_hip','Speed_margin_knee','Hip_pass','Knee_pass','Robot_mass_kg'});
writetable(T_servo, fullfile(outDir, 'servo_comparison.csv'));
say('\n=== Servo comparison (same servo at all 4 joints, worst of 3 cases) ===\n%s\n', evalc('disp(T_servo)'));
ok = find([res.hipOK] & [res.kneeOK]);
if isempty(ok)
  sc = arrayfun(@(i) min([S(i).tau/NsGear/res(i).peakHip, S(i).tau/NsGear/res(i).peakKnee, res(i).spdHip, res(i).spdKnee]), 1:nS);
  [~, bs] = max(sc); say('NO servo passes every case; closest is %s (worst ratio %.2f).\n\n', S(bs).name, sc(bs));
else
  [~, k] = min([res(ok).mass]); bs = ok(k);
  say('Recommended: %s at all 4 joints (lightest that passes).\n\n', S(bs).name);
end

%% ===================== SECTION 4 - DETAILED RESULTS =====================
A = analyze(gt, P, M, S(bs).m, S(bs).m, g);
pct = 100*gt.t/gt.Tc;
names = {'L hip','L knee','R hip','R knee'};
tauM = [A.tH(:,1) A.tK(:,1) A.tH(:,2) A.tK(:,2)];  wM = [A.wH(:,1) A.wK(:,1) A.wH(:,2) A.wK(:,2)];
I = S(bs).Ii + (S(bs).Is - S(bs).Ii)*abs(tauM)/S(bs).tau;  Itot = sum(I, 2);
T_motor = table(string(names'), max(abs(tauM))', rms(tauM)', max(abs(wM))', mean(I)', max(I)', ...
  'VariableNames', {'Motor','Peak_torque_Nm','RMS_torque_Nm','Peak_speed_rad_s','Mean_current_A','Peak_current_A'});
writetable(T_motor, fullfile(outDir, 'motor_torque_current.csv'));
zc = mean(A.zcom);
say('Robot mass %.3f kg; COM %.0f mm above floor, %.0f mm below the hip; torso COM %.0f mm ahead of the hip axis\n', ...
    A.Mtot, 1e3*zc, 1e3*(mean(A.hip(:,2)) - zc), 1e3*A.torsoCOM(1));
say('=== Per-motor (nominal gait, %s) ===\n%s\n', S(bs).name, evalc('disp(T_motor)'));
say('Total current: mean %.2f A, peak %.2f A at %.1f V; all 4 stalled %.1f A\n', mean(Itot), max(Itot), S(bs).V, 4*S(bs).Is);
% --- balance (sagittal and frontal) ---
mb = balanceMargins(gt, A, P, []);  mt = balanceMargins(gt, A, P, P.tab);
say('\n=== Balance (ZMP vs support polygon; margin = distance inside, negative = outside) ===\n');
say('Sagittal, single support: ZMP from %.1f to %.1f mm relative to the stance shin line (foot spans -%.1f .. +%.1f)\n', ...
    1e3*mb.zmpRange(1), 1e3*mb.zmpRange(2), 1e3*P.heel, 1e3*P.toe);
say('  fore-aft margin %.1f mm (heel side %.1f, toe side %.1f)\n', 1e3*mb.ssSag, 1e3*mb.heelSide, 1e3*mb.toeSide);
say('Frontal (sideways), single support, bare feet: margin %.1f mm -> the robot CANNOT stand on one foot\n', 1e3*mb.ssLat);
say('  (pitch-only joints cannot move the COM sideways; it stays on the midline, %.1f mm beyond the foot''s inner edge)\n', 1e3*P.yIn);
say('With the proposed inward tab (%.0f mm long, sole positions %+.1f .. %+.1f mm, reaching %.0f mm past the midline):\n', ...
    1e3*diff(P.tab), 1e3*P.tab(1), 1e3*P.tab(2), 1e3*P.tabOver);
say('  single-support margin %.1f mm (worst point of the stance), double support %.1f mm; tab gap with both feet down %.0f mm\n', ...
    1e3*mt.ssLat, 1e3*mt.dsLat, 1e3*P.tabGap);
say('  Limitation: with flat feet the hip cannot move in double support, so the COM sweeps the full step (%.0f mm) over the\n', 1e3*G.S);
say('  stance foot, but each tab must be shorter than the step (%.0f mm) or the two tabs collide when both feet are down.\n', 1e3*G.S);
writetable(struct2table(struct('Case', {"Bare feet"; "With tab"}, 'SS_lateral_margin_mm', {1e3*mb.ssLat; 1e3*mt.ssLat}, ...
  'SS_sagittal_margin_mm', {1e3*mb.ssSag; 1e3*mt.ssSag}, 'DS_margin_mm', {1e3*mb.dsLat; 1e3*mt.dsLat})), fullfile(outDir, 'balance_margins.csv'));

% --- Battery ---
Ist = 4*S(bs).Ii + (S(bs).Is - S(bs).Ii)*sum(abs(staticTorques(P, M, S(bs).m, g)))/S(bs).tau;
Pw = S(bs).V*mean(Itot)/E.etaBEC + E.Vlogic_W;  Ps = S(bs).V*Ist/E.etaBEC + E.Vlogic_W;  Pp = S(bs).V*max(Itot)/E.etaBEC + E.Vlogic_W;
T_batt = table();
for b = 1:numel(E.batt)
  B = E.batt(b); Wh = B.V*B.Ah;
  T_batt = [T_batt; table(string(B.name), Wh, 60*E.usable*Wh/Pw, 60*E.usable*Wh/Ps, Pp/B.V, ...
     'VariableNames', {'Battery','Energy_Wh','Walk_life_min','Stand_life_min','Peak_batt_current_A'})]; %#ok<AGROW>
end
writetable(T_batt, fullfile(outDir, 'battery_life.csv'));
say('\n=== Battery === walking %.2f W, standing %.2f W from the battery (standing current %.2f A)\n%s\n', Pw, Ps, Ist, evalc('disp(T_batt)'));

% --- Disturbance: flat feet tip about the toe / heel / outer edge (rigid robot, no ankle) ---
st = standPose(P, M, S(bs).m);          % standing straight, feet side by side
h = st.zcom; dF = P.toe - st.xcom; dB = P.heel + st.xcom; dL = P.yOut;
tilt = rad2deg(atan([dF dB dL]/h));
vp = sqrt(2*g*(hypot([dF dB dL], h) - h));
w0 = sqrt(g/h); Smax = 0.060; Tstep = 0.30;
v1 = vp + w0*Smax*exp(-w0*Tstep); v1(3) = vp(3);      % no sideways step with pitch-only legs
say('=== Disturbance (standing straight, COM %.0f mm high, %.0f mm ahead of the shin line) ===\n', 1e3*h, 1e3*st.xcom);
say('Tips over when tilted beyond: forward %.1f deg (toe), backward %.1f deg (heel), sideways %.1f deg (outer edge)\n', tilt);
say('Passive push capacity (COM speed): forward %.2f, backward %.2f, sideways %.2f m/s; with one 60 mm step: %.2f / %.2f / %.2f (no side step)\n', vp, v1);
T_dist = table(); dirn = {'fwd','back','side'};
for kk = [0.3 0.45 0.6], for dd = [0.05 0.10]
  dv = kk*g*dd;
  T_dist = [T_dist; table(string(sprintf('%.2f BW, %.0f ms', kk, dd*1e3)), dv, string(strjoin(dirn(dv <= vp), '/')), ...
    string(strjoin(dirn(dv <= v1), '/')), 'VariableNames', {'Push','dV_m_s','Recovers_passively','With_one_step'})]; %#ok<AGROW>
end, end
for th = [8 10 13 15]
  tilt1 = rad2deg(atan(([dF dB] + [Smax*exp(-w0*Tstep) Smax*exp(-w0*Tstep)])/h));
  T_dist = [T_dist; table(string(sprintf('Released from %d deg tilt', th)), 0, string(strjoin(dirn(th <= tilt), '/')), ...
    string(strjoin(dirn(th <= [tilt1 tilt(3)]), '/')), 'VariableNames', T_dist.Properties.VariableNames)]; %#ok<AGROW>
end
writetable(T_dist, fullfile(outDir, 'disturbance_limits.csv'));
say('%s\n', evalc('disp(T_dist)'));
say('Sideways in single support: bare feet already outside (%.0f mm); with the tab margin %.0f mm -> about %.2f m/s\n\n', ...
    1e3*mb.ssLat, 1e3*mt.ssLat, max(0, w0*mt.ssLat));

% --- FEA loads ---
W = A.Mtot*g;
F = table(["LC1 Quiet stand"; "LC2 Single support (gait peak)"; "LC3 Footfall x2"; "LC4 Servo stall into link"; "LC5 Weight on tab tip"; "LC6 Fall onto foot x3"], ...
  [W/2; max(A.Fst); 2*max(A.Fst); NaN; W; 3*W], [NaN; max(abs(A.tK(:))); NaN; S(bs).tau; NaN; NaN], ["3.3";"3.3";"2.0";"1.5";"3.3";"1.2"], ...
  'VariableNames', {'LoadCase','Force_N','Joint_torque_Nm','Target_FoS'});
writetable(F, fullfile(outDir, 'fea_load_cases.csv'));
say('=== FEA load cases (W = %.2f N) ===\n%s\n', W, evalc('disp(F)'));

%% ===================== SECTION 5 - FIGURES ==============================
Cc = [0 114 178; 213 94 0; 0 158 115; 204 121 167]/255;
set(groot, 'defaultAxesFontSize', 10, 'defaultLineLineWidth', 1.5, 'defaultAxesBox', 'off', 'defaultAxesTickDir', 'out');
ls = {'-','--','-','--'}; cj = [1 1 2 2];
f = figure('Position', [100 100 900 380], 'Color', 'w'); hold on; axis equal;
for k = round(linspace(1, numel(gt.t), 13))
  for L = 1:2
    [hx, hz] = deal(A.hip(k,1), A.hip(k,2));
    kn = A.knee(k,:,L); p = A.pitch(k,L); so = kn + P.L2*[sin(p) -cos(p)]; fd = [cos(p) sin(p)];
    plot([hx kn(1) so(1)], [hz kn(2) so(2)], '-', 'Color', [Cc(L,:) 0.6]);
    plot(so(1) + [-P.heel P.toe]*fd(1), so(2) + [-P.heel P.toe]*fd(2), '-', 'Color', [Cc(L,:) 0.6], 'LineWidth', 2.5);
  end
  plot(A.xcom(k), A.zcom(k), 'o', 'MarkerSize', 5, 'MarkerFaceColor', [.3 .3 .3], 'MarkerEdgeColor', 'w');
end
yline(0, 'Color', [.5 .5 .5]); xlabel('x forward [m]'); ylabel('z up [m]'); ylim([-0.005 0.26]);
title('CN design: quasi-static flat-foot gait (one cycle). Dots = COM'); legend({'Left leg','Left foot','Right leg','Right foot'}, 'Location', 'eastoutside');
exportgraphics(f, fullfile(outDir, 'fig1_gait_stick_figure.png'), 'Resolution', 150);

f = figure('Position', [100 100 800 380], 'Color', 'w'); hold on;
ang = rad2deg([A.th1(:,1) A.th2(:,1) A.th1(:,2) A.th2(:,2)]);
for j = 1:4, plot(pct, ang(:,j), ls{j}, 'Color', Cc(cj(j),:)); end
xlabel('Gait cycle [%]'); ylabel('Joint angle from straight leg [deg]'); grid on; legend(names, 'Location', 'eastoutside');
title('Joint trajectories (0 = straight leg, shin vertical)');
exportgraphics(f, fullfile(outDir, 'fig2_joint_angles.png'), 'Resolution', 150);

f = figure('Position', [100 100 820 520], 'Color', 'w');
subplot(2,1,1); hold on; plot(pct, 1e3*mb.sagSeries, '-', 'Color', Cc(1,:)); yline(0, 'k-'); grid on;
ylabel('fore-aft margin [mm]'); title('Sagittal: ZMP distance inside the stance foot (heel..toe)');
subplot(2,1,2); hold on; plot(pct, 1e3*mb.latSeries, '-', 'Color', Cc(2,:)); plot(pct, 1e3*mt.latSeries, '-', 'Color', Cc(3,:)); yline(0, 'k-'); grid on;
xlabel('Gait cycle [%]'); ylabel('margin [mm]'); legend({'bare feet','with proposed tab'}, 'Location', 'eastoutside');
title('Frontal + sagittal: ZMP distance inside the support polygon (negative = falls)');
exportgraphics(f, fullfile(outDir, 'fig3_balance.png'), 'Resolution', 150);

f = figure('Position', [100 100 820 420], 'Color', 'w'); hold on;
for j = 1:4, plot(pct, tauM(:,j), ls{j}, 'Color', Cc(cj(j),:)); end
yline(S(bs).tau/NsGear, '--', 'allowable', 'Color', [.6 .1 .1]); yline(-S(bs).tau/NsGear, '--', 'Color', [.6 .1 .1]);
xlabel('Gait cycle [%]'); ylabel('Servo torque [N m]'); grid on; legend(names, 'Location', 'eastoutside');
title(sprintf('Servo torque, nominal gait (%s)', S(bs).name));
exportgraphics(f, fullfile(outDir, 'fig4_motor_torques.png'), 'Resolution', 150);

f = figure('Position', [100 100 820 420], 'Color', 'w'); hold on;
for j = 1:4, plot(pct, I(:,j), ls{j}, 'Color', Cc(cj(j),:)); end
plot(pct, Itot, '-', 'Color', [.2 .2 .2], 'LineWidth', 2);
xlabel('Gait cycle [%]'); ylabel('Current [A]'); grid on; legend([names {'Total'}], 'Location', 'eastoutside');
title(sprintf('Servo current (mean total %.2f A, peak %.2f A)', mean(Itot), max(Itot)));
exportgraphics(f, fullfile(outDir, 'fig5_currents.png'), 'Resolution', 150);

f = figure('Position', [100 100 900 400], 'Color', 'w');
b = barh(categorical(T_servo.Servo, T_servo.Servo), [T_servo.Peak_hip_Nm T_servo.Peak_knee_Nm], 'grouped', 'EdgeColor', 'none'); hold on;
b(1).FaceColor = Cc(1,:); b(2).FaceColor = Cc(2,:);
plot(T_servo.Allowable_peak_Nm, categorical(T_servo.Servo, T_servo.Servo), 'k|', 'MarkerSize', 18, 'LineWidth', 2);
xlabel('Torque [N m]'); title('Peak required torque vs allowable (stall/2.28)'); legend({'Hip','Knee','Allowable'}, 'Location', 'southeast');
exportgraphics(f, fullfile(outDir, 'fig6_servo_comparison.png'), 'Resolution', 150);

f = figure('Position', [100 100 820 360], 'Color', 'w'); hold on; axis equal;
xs = [0 1 2 3]*G.S; sd = [1 -1 1 -1];
for q = 1:4
  yc = sd(q); c = Cc(1 + (sd(q) < 0), :);
  fill(xs(q) + [-P.heel P.toe P.toe -P.heel], yc*[P.yIn P.yIn P.yOut P.yOut], c, 'FaceAlpha', 0.25, 'EdgeColor', c);
  fill(xs(q) + [P.tab(1) P.tab(2) P.tab(2) P.tab(1)], yc*[P.yIn P.yIn -P.tabOver -P.tabOver], [0.85 0.55 0.15], 'FaceAlpha', 0.4, 'EdgeColor', [0.7 0.4 0.1]);
end
ss = gt.supp > 0; plot(A.xcom(ss), zeros(nnz(ss),1), 'k.', 'MarkerSize', 4);
plot([-0.03 0.2], [0 0], 'k:'); xlabel('x [m]'); ylabel('y [m]');
title('Top view: flat feet (blue/orange) with proposed tabs, COM path in single support (black)');
exportgraphics(f, fullfile(outDir, 'fig7_footprints.png'), 'Resolution', 150);

% viewer data (same columns as Chris's viewer, plus foot pitch/contacts for flat feet)
ds = 1:10:numel(gt.t); r4 = @(x) round(x*1e4)/1e4;
Vw.params = struct('L1', P.L1, 'L2', P.L2, 'toe', P.toe, 'heel', P.heel, 'yIn', P.yIn, 'yOut', P.yOut, 'legY', P.legY, ...
  'tab', P.tab, 'tabOver', P.tabOver, 'tabThk', P.tabThk, 'Tc', gt.Tc, 'step', G.S, 'Tss', G.Tss, 'Tds', G.Tds, ...
  'mass', A.Mtot, 'servo', S(bs).name, 'allow', S(bs).tau/NsGear, 'Vservo', S(bs).V);
Vw.cols = {'t','pct','supp','hipx','hipz','kLx','kLz','sLx','sLz','kRx','kRz','sRx','sRz','pL','pR','xzmp','xcom','zcom','yzmp', ...
  'qLh','qLk','qRh','qRk','tLh','tLk','tRh','tRk','iLh','iLk','iRh','iRk','itot','latBare','latTab'};
Vw.data = r4([gt.t(ds) pct(ds) gt.supp(ds) A.hip(ds,:) A.knee(ds,:,1) A.sole(ds,:,1) A.knee(ds,:,2) A.sole(ds,:,2) ...
  A.pitch(ds,:) A.xzmp(ds) A.xcom(ds) A.zcom(ds) A.yzmp(ds) ang(ds,:) tauM(ds,:) I(ds,:) Itot(ds) mb.latSeries(ds) mt.latSeries(ds)]);
vf = fopen(fullfile(outDir, 'viewer_data.json'), 'w'); fprintf(vf, '%s', jsonencode(Vw)); fclose(vf);
save(fullfile(outDir, 'workspace_summary.mat'), 'P', 'G', 'M', 'T_servo', 'T_motor', 'T_batt', 'T_dist', 'F', 'mb', 'mt', 'bs');
say('Done.\n'); fclose(fid);

%% ===================== LOCAL FUNCTIONS ==================================
function fprintf_both(fid, varargin), fprintf(varargin{:}); fprintf(fid, varargin{:}); end
function s = mj(u), u = min(1, max(0, u)); s = 10*u.^3 - 15*u.^4 + 6*u.^5; end

function gt = genGait(G, P, dt, tab)
% q1 = thigh from the downward vertical (+ = forward), q2 = knee (shin relative to thigh), shin/foot pitch p = q1 + q2.
% Stance: foot flat (p = 0), knee directly above the sole point at the ankle position xa, hip on a circle about the knee.
% Double support: both feet flat, the hip is fixed midway (it must be L1 from both knees): stationary weight shift.
  Sl = G.S; L1 = P.L1; L2 = P.L2; Ts = G.Tss + G.Tds; Tc = 2*Ts; t = (0:dt:Tc-dt)'; n = numel(t);
  qa = asin(Sl/2/L1);                              % thigh angle at the start/end of stance
  uw = [0 G.tw 0.5 1-G.tw 1];
  w1 = [-qa, -qa + G.sw(1), G.sw(3)/2, qa + G.sw(4), qa];
  w2 = [ qa,  qa - G.sw(2), -G.sw(3), -qa - G.sw(4), -qa];
  pp1 = spline(uw, [0 w1 0]); pp2 = spline(uw, [0 w2 0]);    % clamped: zero joint speed at lift-off and touch-down
  q1 = zeros(n,2); q2 = zeros(n,2); hipx = zeros(n,1); hipz = zeros(n,1); supp = zeros(n,1); anc = nan(n,2);
  uSw = zeros(n,1); share = 0.5*ones(n,2);
  for k = 1:n
    step = floor(t(k)/Ts); tl = t(k) - step*Ts; off = step*Sl;
    st = 1 + mod(step, 2); sw = 3 - st;            % step 0: left foot is the front (new stance) foot at x = 0
    if tl < G.Tds
      hx = off - Sl/2;
      q1(k,st) = qa; q2(k,st) = -qa; q1(k,sw) = -qa; q2(k,sw) = qa;
      al = mj(tl/G.Tds); share(k,st) = al; share(k,sw) = 1 - al;
      anc(k,st) = off; anc(k,sw) = off - Sl; supp(k) = 0;
    else
      u = (tl - G.Tds)/G.Tss;
      hx = off - Sl/2 + Sl*mj(u);
      q1(k,st) = asin((off - hx)/L1); q2(k,st) = -q1(k,st);
      q1(k,sw) = ppval(pp1, u); q2(k,sw) = ppval(pp2, u);
      anc(k,st) = off; supp(k) = st; uSw(k) = u;
    end
    hipx(k) = hx; hipz(k) = L2 + L1*cos(q1(k,st));
  end
  gt.t = t; gt.Tc = Tc; gt.dt = dt; gt.vavg = 2*Sl/Tc; gt.q1 = q1; gt.q2 = q2; gt.hipx = hipx; gt.hipz = hipz;
  gt.supp = supp; gt.anc = anc; gt.share = share; gt.S = Sl;
  Q = rad2deg([q1 q2]); Wd = (circshift(Q,-1) - circshift(Q,1))/(2*dt); Ad = (circshift(Wd,-1) - circshift(Wd,1))/(2*dt);
  gt.pkVel = max(abs(Wd(:))); gt.pkAcc = max(abs(Ad(:)));
  % clearances: swing sole (heel..toe) above the floor; swing tab above the stance tab where they overlap fore-aft
  gt.minFloor = inf; gt.penetration = inf; gt.minTab = NaN;
  sp = linspace(-P.heel, P.toe, 15);
  for k = 1:2:n
    if supp(k) == 0, continue; end
    L = 3 - supp(k);
    [~, ~, sx, sz, p] = fk(hipx(k), hipz(k), q1(k,L), q2(k,L), P);
    zz = sz + sp*sin(p); xx = sx + sp*cos(p);
    if uSw(k) > 0.03 && uSw(k) < 0.97, gt.penetration = min(gt.penetration, min(zz)); end
    if uSw(k) > 0.25 && uSw(k) < 0.75, gt.minFloor = min(gt.minFloor, min(zz)); end
    if ~isempty(tab)
      tp = linspace(tab(1), tab(2), 9); tx = sx + tp*cos(p); tz = sz + tp*sin(p);
      xa = anc(k, supp(k)); in = tx >= xa + tab(1) & tx <= xa + tab(2);
      if any(in), gt.minTab = min([gt.minTab, min(tz(in)) - P.tabThk]); end
    end
  end
end

function [kx, kz, sx, sz, p] = fk(hx, hz, q1, q2, P)
  kx = hx + P.L1*sin(q1); kz = hz - P.L1*cos(q1);
  p = q1 + q2;
  sx = kx + P.L2*sin(p); sz = kz - P.L2*cos(p);     % sole point under the shin line
end

function D = pder(x, dt, vavg, per)
  if per, n = size(x,1); tt = (0:n-1)'*dt; y = x - vavg*tt; D = (circshift(y,-1) - circshift(y,1))/(2*dt) + vavg;
  else, D = gradient(x, dt); end
end

function A = analyze(gt, P, M, mHipServo, mKneeServo, g)
  n = numel(gt.t); dt = gt.dt; vv = gt.vavg; gv = [0 -g]; per = true;
  A.th1 = gt.q1; A.th2 = gt.q2; A.hip = [gt.hipx gt.hipz];
  A.knee = zeros(n,2,2); A.sole = zeros(n,2,2); A.pitch = zeros(n,2);
  for L = 1:2
    [kx, kz, sx, sz, p] = fk(gt.hipx, gt.hipz, gt.q1(:,L), gt.q2(:,L), P);
    A.knee(:,:,L) = [kx kz]; A.sole(:,:,L) = [sx sz]; A.pitch(:,L) = p;
  end
  mT = M.torsoBase + 2*mHipServo;
  A.torsoCOM = (M.torsoBase*P.torsoCOM0 + 2*mHipServo*P.hipServoPos)/mT;
  ySide = [P.legY -P.legY];
  B = {}; % {mass, pos, leg, seg(1 thigh, 2 shin), I, angle, lateral y}
  B{end+1} = {mT, A.hip + A.torsoCOM, 0, 0, 0, zeros(n,1), 0};
  for L = 1:2
    u1 = [sin(gt.q1(:,L)) -cos(gt.q1(:,L))]; u2 = [sin(A.pitch(:,L)) -cos(A.pitch(:,L))]; n2 = [cos(A.pitch(:,L)) sin(A.pitch(:,L))];
    B{end+1} = {M.thigh, A.hip + P.sThigh*u1, L, 1, M.thigh*P.Ithigh, gt.q1(:,L), ySide(L)}; %#ok<AGROW>
    B{end+1} = {mKneeServo, A.hip + P.kneeServoS*u1, L, 1, 0, gt.q1(:,L), ySide(L)}; %#ok<AGROW>
    B{end+1} = {M.shin, A.knee(:,:,L) + P.sShin*u2 + P.fShin*n2, L, 2, M.shin*P.Ishin, A.pitch(:,L), ySide(L)}; %#ok<AGROW>
  end
  nb = numel(B); Mt = 0; xc = 0; zc = 0; num = 0; den = 0; numY = 0;
  for b = 1:nb
    m = B{b}{1}; r = B{b}{2};
    a = [pder(pder(r(:,1),dt,vv,per),dt,0,per) pder(pder(r(:,2),dt,0,per),dt,0,per)];
    al = pder(pder(B{b}{6},dt,0,per),dt,0,per);
    B{b}{8} = a; B{b}{9} = al;
    Mt = Mt + m; xc = xc + m*r(:,1); zc = zc + m*r(:,2);
    num = num + m*((a(:,2)+g).*r(:,1) - a(:,1).*r(:,2)) - B{b}{5}*al; den = den + m*(a(:,2)+g);
    numY = numY + m*(a(:,2)+g)*B{b}{7};
  end
  A.Mtot = Mt; A.xcom = xc/Mt; A.zcom = zc/Mt; A.xzmp = num./den; A.yzmp = numY./den; A.Fst = den;
  cr = @(r, f) r(:,1).*f(:,2) - r(:,2).*f(:,1);
  mom = @(b, rj) cr(B{b}{2} - rj, B{b}{1}*(B{b}{8} - gv)) + B{b}{5}*B{b}{9};
  A.tH = zeros(n,2); A.tK = zeros(n,2);
  for L = 1:2
    rh = A.hip; rk = A.knee(:,:,L);
    swingH = zeros(n,1); swingK = zeros(n,1); farH = zeros(n,1); farK = zeros(n,1); torsoH = zeros(n,1); torsoK = zeros(n,1); thK = zeros(n,1);
    for b = 1:nb
      lg = B{b}{3}; sg = B{b}{4};
      if lg == L
        swingH = swingH + mom(b, rh);
        if sg == 2, swingK = swingK + mom(b, rk); else, thK = thK + mom(b, rk); end
      else
        farH = farH + mom(b, rh); farK = farK + mom(b, rk);
        if lg == 0, torsoH = torsoH + mom(b, rh); torsoK = torsoK + mom(b, rk); end
      end
    end
    st = gt.supp == L; sw = gt.supp == 3 - L; ds = gt.supp == 0;
    tH = zeros(n,1); tK = zeros(n,1);
    tH(sw) = swingH(sw); tK(sw) = swingK(sw);
    tH(st) = -farH(st); tK(st) = -(farK(st) + thK(st));
    sh = gt.share(:, L);
    tH(ds) = -sh(ds).*torsoH(ds); tK(ds) = -(sh(ds).*torsoK(ds) + thK(ds));
    A.tH(:,L) = tH; A.tK(:,L) = tK;
  end
  A.wH = [pder(gt.q1(:,1),dt,0,per) pder(gt.q1(:,2),dt,0,per)];
  A.wK = [pder(gt.q2(:,1),dt,0,per) pder(gt.q2(:,2),dt,0,per)];
end

function poly = footPoly(xa, side, P, tab)
% support polygon of one flat foot (+ optional tab) in (x forward, y lateral); side = +1 left, -1 right
  X = xa + [-P.heel P.toe P.toe -P.heel]; Y = side*[P.yIn P.yIn P.yOut P.yOut];
  if ~isempty(tab), X = [X, xa + [tab(1) tab(2) tab(2) tab(1)]]; Y = [Y, side*[P.yIn P.yIn -P.tabOver -P.tabOver]]; end
  poly = [X(:) Y(:)];
end

function d = hullMargin(pt, pts)
% signed distance from pt to the boundary of the convex hull of pts (positive inside)
  k = convhull(pts(:,1), pts(:,2)); H = pts(k,:);
  dm = inf;
  for i = 1:size(H,1)-1
    a = H(i,:); b = H(i+1,:); ab = b - a; tt = max(0, min(1, dot(pt - a, ab)/dot(ab, ab)));
    dm = min(dm, norm(pt - (a + tt*ab)));
  end
  if inpolygon(pt(1), pt(2), H(:,1), H(:,2)), d = dm; else, d = -dm; end
end

function mb = balanceMargins(gt, A, P, tab)
  n = numel(gt.t); side = [1 -1];
  mb.latSeries = nan(n,1); mb.sagSeries = nan(n,1); rel = nan(n,1);
  for k = 1:5:n
    pt = [A.xzmp(k) A.yzmp(k)];
    if gt.supp(k) > 0
      L = gt.supp(k); xa = gt.anc(k, L);
      mb.latSeries(k) = hullMargin(pt, footPoly(xa, side(L), P, tab));
      rel(k) = A.xzmp(k) - xa;
      mb.sagSeries(k) = min(rel(k) + P.heel, P.toe - rel(k));
    else
      pts = [footPoly(gt.anc(k,1), 1, P, tab); footPoly(gt.anc(k,2), -1, P, tab)];
      mb.latSeries(k) = hullMargin(pt, pts);
    end
  end
  mb.latSeries = fillmissing(mb.latSeries, 'previous'); mb.sagSeries = fillmissing(mb.sagSeries, 'previous');
  ss = gt.supp > 0 & ~isnan(rel);
  mb.ssLat = min(mb.latSeries(gt.supp > 0)); mb.dsLat = min(mb.latSeries(gt.supp == 0));
  mb.zmpRange = [min(rel(ss)) max(rel(ss))];
  mb.heelSide = mb.zmpRange(1) + P.heel; mb.toeSide = P.toe - mb.zmpRange(2); mb.ssSag = min(mb.heelSide, mb.toeSide);
end

function st = standPose(P, M, ms)
% straight legs, feet side by side under the hips: COM height and fore-aft offset from the shin line
  mT = M.torsoBase + 2*ms; tc = (M.torsoBase*P.torsoCOM0 + 2*ms*P.hipServoPos)/mT;
  m = [mT, 2*M.thigh, 2*ms, 2*M.shin];
  x = [tc(1), 0, 0, P.fShin];
  z = [P.hipZ0 + tc(2), P.hipZ0 - P.sThigh, P.hipZ0 - P.kneeServoS, P.L2 - P.sShin];
  st.xcom = sum(m.*x)/sum(m); st.zcom = sum(m.*z)/sum(m);
end

function tq = staticTorques(P, M, ms, g)
  t = (0:0.001:0.999)'; n = numel(t);
  st.t = t; st.Tc = 1; st.dt = 0.001; st.vavg = 0; st.q1 = zeros(n,2); st.q2 = zeros(n,2);
  st.hipx = zeros(n,1); st.hipz = P.hipZ0*ones(n,1); st.supp = zeros(n,1); st.share = 0.5*ones(n,2);
  A = analyze(st, P, M, ms, ms, g);
  tq = mean(abs([A.tH(:,1) A.tK(:,1) A.tH(:,2) A.tK(:,2)]));
end

function m = spdMargin(tau, w, s)
  wnl = (pi/3)/s.t60; wav = wnl*max(0, 1 - abs(tau)/s.tau); req = abs(w); ok = req > 1e-3;
  if ~any(ok(:)), m = inf; else, m = min(wav(ok)./req(ok)); end
end

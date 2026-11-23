%% cn_rocker_analysis.m  -  Team ABC (ME 4723): Chijindum Nwagwu's design (CN) made STABLE with rocker feet
% Copy of Chris's biped_rocker_analysis.m with CN's geometry. Changes to CN's design analysed here:
%   - CN's flat ROBOT_FOOT replaced by a new rocker-tab foot: sole radius R = L1 + L2 = 243.7 mm (centre of
%     curvature at the hip when the leg is straight), plus an inward tab reaching 20 mm past the midline
%   - kit electronics moved rearward under the chassis floor so the robot's COM sits under the hip axis
%   - thigh 92.3 mm, knee to sole 151.4 mm (unchanged); knee servo in the top of the thigh, 26.6 mm above the hip
% (the original header of Chris's script follows)
%   - the sole is a ROCKER: with a straight leg the sole's centre of curvature is
%     exactly at the hip joint: the straight leg rolls like a wheel centred on the hip.
%
% Gait used here ("rolling gait", quasi-static):
%   Single support: stance leg straight, rolling on its rocker; the hip moves level.
%   Swing leg: joint-space swing (hip flex + knee flex) from the rear pose to the front pose.
%   Double support: both straight legs roll together for a few mm (both contacts lie under the hip).
%   Lateral: an inward "rocker tab" on each foot (same 200 mm curvature) reaches past the body
%   midline; it covers only the middle of the roll so the two tabs never meet in double support.
%
% Values marked ASSUMED should be replaced by measurements. Units: SI unless noted.
% Outputs: ./results_rocker  (PNG, CSV, results_summary.txt, viewer_data.json)

if ~exist('cfg', 'var'), cfg = struct(); end            % optional overrides set by a calling script
clearvars -except cfg; close all; clc;
here = fileparts(mfilename('fullpath'));
if ~isfield(cfg, 'outName'), cfg.outName = 'results_rocker'; end
outDir = fullfile(here, cfg.outName); if ~exist(outDir, 'dir'), mkdir(outDir); end
g = 9.81;
fid = fopen(fullfile(outDir, 'results_summary.txt'), 'w');
say = @(varargin) fprintf_both(fid, varargin{:});
say('Team ABC biped - CN design with rocker-tab feet (stable version) - analysis (%s)\n\n', datestr(now, 'yyyy-mm-dd HH:MM'));

%% ===================== SECTION 1 - PARAMETERS ===========================
% --- CN geometry (read from CN's assembly, see designs/CN/inspection) ---
P.L1 = 0.0923;           % hip servo shaft -> knee axle
P.L2 = 0.1514;           % knee axle -> lowest point of the sole (unchanged from CN's foot)
P.R  = P.L1 + P.L2;      % NEW rocker sole radius = 243.7 mm
if ~isfield(cfg, 'arcHalf'), cfg.arcHalf = 0.055; end   % 0.046 self-rights only to 10.8 deg; 0.055 -> 12.9 deg
P.arcHalf = cfg.arcHalf; % usable arc half-length (sole 2*arcHalf + 2 mm tip rounds)
P.footL = 2*P.arcHalf + 0.004;
P.footW = 0.0246;        % sole width (as CN's foot)
P.legY  = 0.0496;        % leg centre line -> body midline
P.hipZ0 = P.L1 + P.L2;   % hip height with straight legs
% --- rocker tab (new, on the foot's inner side, same curvature) ---
P.tabT    = 0.021;       % tab covers sole arc positions |a| <= tabT
P.tabOver = 0.020;       % tab reaches this far past the body midline
if ~isfield(cfg, 'tabThk'), cfg.tabThk = 0.004; end
P.tabThk  = cfg.tabThk;
% --- Material: printed ABS (1.04 g/cm3) x the same fill factors as Chris's design ---
rhoMat = 1040;
if ~isfield(cfg, 'Vthigh'), cfg.Vthigh = 18.60e-6; end   % Thigh stable plates + strap rib (voxel 17.3) + horn plate 1.3
if ~isfield(cfg, 'Vshin'),  cfg.Vshin  = 41.2e-6; end    % CN shin bar stable + rocker tab foot incl. tab rib (voxel union)
if ~isfield(cfg, 'Vchassis'), cfg.Vchassis = 50.22e-6; end   % CN chassis tray + 2 side plates
M.chassis = cfg.Vchassis*rhoMat*0.75;
M.thigh   = cfg.Vthigh*rhoMat*0.85;      % 5 mm plate: mostly perimeters
M.shin    = cfg.Vshin*rhoMat*0.70;
% --- Arduino Engineering Kit Rev 2 electronics (masses from listings; weigh to confirm) ---
M.nano = 0.005;          % Arduino Nano 33 IoT
M.carrier = 0.035;       % Nano Motor Carrier (about 80 x 50 mm)
M.battery = 0.041 + 0.007;   % kit 18650 Li-ion cell (~10 Wh) + holder
M.bec = 0.005;           % small 5-6 V boost/regulator for the servo rail
M.killsw = 0.010; M.misc = 0.015;
M.torsoBase = M.chassis + M.nano + M.carrier + M.battery + M.bec + M.killsw + M.misc;
% torso layout [fwd up] from the hip axis (CN CAD): chassis print (16.3, -21.6) mm, misc/kill switch there too,
% hip servos (5.0, 0); 18650 holder (-44.1 up) and Motor Carrier + Nano (-62.3 up) under the floor. With a rocker the
% robot's COM must sit under the hip (the rocker centre) or it rests tilted, so the electronics stack is moved
% rearward by elecShift (CN placed it at fwd +15.6 mm; legs are symmetric about the hip line when straight).
mHipS = 0.013;
xFixed = (M.chassis*0.0163 + (M.killsw + M.misc)*0.0163 + 2*mHipS*0.005);
mEl = M.nano + M.carrier + M.battery + M.bec;
if ~isfield(cfg, 'elecX'), cfg.elecX = -xFixed/mEl; end            % electronics fore-aft position that centres the COM
P.elecShift = cfg.elecX - 0.0156;
zT = (M.chassis*-0.0216 + (M.killsw + M.misc)*-0.0216 + (M.battery + M.bec)*-0.0441 + (M.nano + M.carrier)*-0.0623)/M.torsoBase;
P.torsoCOMz  = zT;
P.torsoCOMx  = (xFixed - 2*mHipS*0.005 + mEl*cfg.elecX)/M.torsoBase;   % hip-servo share handled with the servos
P.thighCOM   = 0.0152/P.L1;   % CN thigh COM 15.2 mm below the hip
P.kneeServoAt = -0.0266/P.L1; % CN knee servo 26.6 mm ABOVE the hip, inside the thigh
if ~isfield(cfg, 'shinCOM'), cfg.shinCOM = 124.7/151.4; end
P.shinCOM    = cfg.shinCOM;   % fraction of L2 below the knee (shin bar + rocker foot; voxel model of the built parts)
% --- Gait ---
% stance roll in single support: sole arc a = -T ... +T. The physics simulation (designs/CN/sim) showed that lifting
% the rear foot exactly when the front contact reaches the tab end (T = tabT) leaves the rear foot loaded; it drags,
% the robot yaws and tips. So single support now stops tabMargin inside each tab end, and double support rolls
% further (step length unchanged: 2*T + e = 50 mm; the two tabs still clear by 2*tabT... gap = step - 2*tabT = 8 mm).
if ~isfield(cfg, 'tabMargin'), cfg.tabMargin = 0.004; end
G.T   = P.tabT - cfg.tabMargin;
G.e   = 0.050 - 2*G.T;   % roll during double support
if ~isfield(cfg, 'Tstep'), cfg.Tstep = 1.6; end
G.Tss = 1.20*cfg.Tstep/1.6; G.Tds = 0.40*cfg.Tstep/1.6;   % slow swing: the knee folds ~60 deg, so speed sets the hip torque
G.sr = deg2rad(5);   % swing: thigh change during toe-off                         } all four are
G.sb = deg2rad(50);  % swing: knee fold at toe-off (foot rolls off its toe)       } chosen in Section 2
G.sk = deg2rad(70);  % swing: knee fold as the foot passes under the body         } as the smallest
G.sf = deg2rad(15);  % swing: extra thigh reach with the foot level at the front  } that clear
if ~isfield(cfg, 'penAllow'), cfg.penAllow = 0.0008; end
G.penAllow = cfg.penAllow;  % swing sole may not go below the floor. (Was 2 mm "pad press": the physics simulation showed
                            % stiff position servos turn 0.8 mm of planned interference into ~2 N on the rear foot at
                            % lift-off, which then drags and spins the robot.)
if ~isfield(cfg, 'smooth'), cfg.smooth = true; end
G.smooth = cfg.smooth;   % true = Gait B (steady roll, blended swing, gradual load transfer); false = Gait A
G.clearFloor = 0.005; G.clearTab = 0.003;   % required clearances [m]
dt = 0.001;
% --- Electrical / servos (same candidates as before; direct drive) ---
E.Vlogic_W = 0.74; E.etaBEC = 0.85; E.usable = 0.80;
E.etaBEC = 0.80;   % kit cell is 3.6 V, so the 6 V servo rail needs a boost converter (~80%)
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

%% ===================== SECTION 2 - GAIT CHECKS ==========================
% Search the swing shape: smallest hip+knee flex (least torque/speed) that clears floor and tab
best = []; bestCost = inf; closest = -inf;
if G.smooth, twSet = [0.15 0.25 0.35]; else, twSet = 0.2; end
if ~isfield(cfg, 'srMin'), cfg.srMin = 0; end   % physics sim: a thigh pushed back at toe-off (sr < 0) drives the planted toe, loads the rear foot and yaws the robot
if ~isfield(cfg, 'sbSet'), cfg.sbSet = 20:10:80; end
for sr = deg2rad(cfg.srMin:5:15), for sb = deg2rad(cfg.sbSet), for sk = deg2rad(40:10:110), for sf = deg2rad(0:5:30), for tw = twSet
  Gt = G; Gt.sr = sr; Gt.sb = sb; Gt.sk = sk; Gt.sf = sf; Gt.tw = tw;
  gq = genGait(Gt, P, 0.005);
  worst = min([gq.minFloor - G.clearFloor, gq.minTab - G.clearTab, gq.penetration + G.penAllow]);
  if worst > closest, closest = worst; cl = [sr sb sk sf gq.penetration gq.minFloor gq.minTab]; end
  if worst >= 0
    if G.smooth
      % Gait B: lowest servo demand = peak joint speed vs 1/3 of micro no-load speed (222 deg/s)
      % and peak joint acceleration vs 1500 deg/s^2, whichever is worse
      cost = max(gq.pkVel/222, gq.pkAcc/1500);
    else
      cost = abs(sr) + sb + sk + sf;           % Gait A: smallest joint excursions
    end
    if cost < bestCost, bestCost = cost; best = [sr sb sk sf tw]; end
  end
end, end, end, end, end
if isempty(best)
  v = num2cell([rad2deg(cl(1:4)) 1e3*cl(5:7)]);
  error('No swing clears. Closest: %.0f/%.0f/%.0f/%.0f deg -> lowest %.1f, mid %.1f, tab %.1f mm', v{:});
end
G.sr = best(1); G.sb = best(2); G.sk = best(3); G.sf = best(4); G.tw = best(5);
say('Gait %s. Swing shape chosen: toe-off thigh %.0f deg, toe-off knee fold %.0f deg, mid knee fold %.0f deg, front reach %.0f deg, waypoint timing %.2f\n', ...
    char('A' + G.smooth), rad2deg(best(1:4)), best(5));
gt = genGait(G, P, dt);
say('Step length %.0f mm (single-support roll %.0f mm + double-support roll %.0f mm), %.1f s per step, %.1f cm/s\n', ...
    1e3*(2*G.T+G.e), 2e3*G.T, 1e3*G.e, G.Tss+G.Tds, 100*(2*G.T+G.e)/(G.Tss+G.Tds));
say('Max stance roll %.1f deg (sole allows %.1f deg)\n', rad2deg((G.T+G.e)/P.R), rad2deg(P.arcHalf/P.R));
say('Swing foot: lowest point %.1f mm (never below floor), mid-swing floor clearance %.1f mm, clearance over the other tab %.1f mm\n', ...
    1e3*gt.penetration, 1e3*gt.minFloor, 1e3*gt.minTab);
say('Tab gap in double support: %.1f mm (must be > 0)\n', 1e3*gt.tabGapDS);
say('Servo demand of the joint trajectories: peak speed %.0f deg/s, peak acceleration %.0f deg/s^2\n\n', gt.pkVel, gt.pkAcc);

%% ===================== SECTION 3 - SERVO SELECTION ======================
G_brisk = G; G_brisk.Tss = 0.96; G_brisk.Tds = 0.32;      % 20% faster, sizing case
G_long = G; G_long.T = 0.026; G_long.e = 0.008;            % 60 mm steps (needs a 52 mm tab)
cases = {G, G_brisk, G_long}; caseNames = {'Nominal (1.6 s/step, 50 mm)', 'Brisk (1.3 s/step)', 'Long steps (60 mm)'};
% informational: torque/speed margin vs step time for the micro and MG996R classes
say('Margin = worst of (allowable/peak torque, speed available/needed); >= 1 passes\n');
for Tstep = [2.4 2.0 1.6 1.3 1.0]
  Gf = G; Gf.Tss = Tstep - G.Tds;
  line = sprintf('  %.1f s/step:', Tstep);
  for si = [1 3]
    Af = analyze(genGait(Gf, P, dt), P, M, S(si).m, S(si).m, g);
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
    A = analyze(genGait(cases{c}, P, dt), P, M, S(i).m, S(i).m, g);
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
say('Robot mass %.3f kg; COM %.0f mm above floor, %.0f mm below the hip (rocker centre)\n', A.Mtot, 1e3*mean(A.zcom), 1e3*(P.hipZ0 - mean(A.zcom)));
say('Electronics stack centre %.1f mm fore-aft of the hip (moved %.1f mm from CN''s layout) so the torso COM is %.1f mm from the hip line\n', ...
    1e3*cfg.elecX, 1e3*P.elecShift, 1e3*P.torsoCOMx);
say('=== Per-motor (nominal gait, %s) ===\n%s\n', S(bs).name, evalc('disp(T_motor)'));
say('Total current: mean %.2f A, peak %.2f A at %.1f V; all 4 stalled %.1f A\n', mean(Itot), max(Itot), S(bs).V, 4*S(bs).Is);
% quasi-static balance: in single support the ground force must pass through the contact point
ss = gt.supp > 0;
imb = A.xzmp - A.xc;
hpend = P.hipZ0 - mean(A.zcom);
say('Sagittal balance: ZMP-to-contact offset max %.1f mm in single support -> robot pitches about %.1f deg on its rocker\n', ...
    1e3*max(abs(imb(ss))), rad2deg(atan(max(abs(imb(ss)))/hpend)));
say('  (corrected by the IMU loop with a small hip offset; the rocker itself is self-righting)\n\n');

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
say('=== Battery === walking %.2f W, standing %.2f W from the battery\n%s\n', Pw, Ps, evalc('disp(T_batt)'));

% --- Disturbance: passive rocker + one recovery step ---
d = hpend; rollMax = P.arcHalf/P.R;
dhMax = d*(1 - cos(rollMax));                     % COM rise before the sole runs out
vPassive = sqrt(2*g*dhMax)*(1);                   % COM speed the rocker alone can absorb
say('=== Disturbance ===\nRocker self-rights up to %.1f deg tilt (sole runs out beyond that).\n', rad2deg(rollMax));
say('Passive push capacity: COM rise %.1f mm -> about %.2f m/s of COM speed without stepping.\n', 1e3*dhMax, vPassive);
w0 = sqrt(g/mean(A.zcom)); Smax = 0.060; Tstep = 0.30;
v1 = vPassive + w0*Smax*exp(-w0*Tstep);
say('With one 60 mm recovery step (0.3 s): about %.2f m/s.\n', v1);
T_dist = table(); for kk = [0.3 0.45 0.6], for dd = [0.05 0.10]
  dv = kk*g*dd; T_dist = [T_dist; table(string(sprintf('%.2f BW, %.0f ms', kk, dd*1e3)), dv, dv <= vPassive, dv <= v1, ...
    'VariableNames', {'Push','dV_m_s','Rocks_back','With_one_step'})]; end, end %#ok<AGROW>
tiltStep = rollMax + atan(Smax*exp(-w0*Tstep)/mean(A.zcom));   % beyond the sole tip, one step can still catch it
for th = [8 10 13 15], T_dist = [T_dist; table(string(sprintf('Released from %d deg tilt', th)), 0, deg2rad(th) <= rollMax, ...
    deg2rad(th) <= tiltStep, 'VariableNames', T_dist.Properties.VariableNames)]; end %#ok<AGROW>
writetable(T_dist, fullfile(outDir, 'disturbance_limits.csv'));
say('%s\nLateral (single support, rocker tab): margin %.0f mm -> about %.2f m/s sideways push.\n\n', ...
    evalc('disp(T_dist)'), 1e3*(P.tabOver - 0.005), sqrt(g/mean(A.zcom))*(P.tabOver - 0.005));

% --- FEA loads ---
W = A.Mtot*g;
F = table(["LC1 Quiet stand"; "LC2 Single support (gait peak)"; "LC3 Footfall x2"; "LC4 Servo stall into link"; "LC5 Weight on tab tip"; "LC6 Fall onto foot x3"], ...
  [W/2; max(A.Fst); 2*max(A.Fst); NaN; W; 3*W], [NaN; max(abs(A.tK(:))); NaN; S(bs).tau; NaN; NaN], ["3.3";"3.3";"2.0";"1.5";"3.3";"1.2"], ...
  'VariableNames', {'LoadCase','Force_N','Joint_torque_Nm','Target_FoS'});
writetable(F, fullfile(outDir, 'fea_load_cases.csv'));
say('=== FEA load cases (W = %.2f N) ===\n%s\n', W, evalc('disp(F)'));

%% ===================== SECTION 5 - FIGURES ==============================
C = [0 114 178; 213 94 0; 0 158 115; 204 121 167]/255;
set(groot, 'defaultAxesFontSize', 10, 'defaultLineLineWidth', 1.5, 'defaultAxesBox', 'off', 'defaultAxesTickDir', 'out');
ls = {'-','--','-','--'}; cj = [1 1 2 2];
f = figure('Position', [100 100 900 360], 'Color', 'w'); hold on; axis equal;
for k = round(linspace(1, numel(gt.t), 11))
  for L = 1:2
    plot([A.hip(k,1) A.knee(k,1,L) A.sole(k,1,L)], [A.hip(k,2) A.knee(k,2,L) A.sole(k,2,L)], '-', 'Color', [C(L,:) 0.6]);
    [ax, az] = arcPts(A.sole(k,:,L), A.pitch(k,L), P); plot(ax, az, '-', 'Color', [C(L,:) 0.6], 'LineWidth', 1);
  end
  plot(A.xcom(k), A.zcom(k), 'o', 'MarkerSize', 5, 'MarkerFaceColor', [.3 .3 .3], 'MarkerEdgeColor', 'w');
end
yline(0, 'Color', [.5 .5 .5]); xlabel('x forward [m]'); ylabel('z up [m]'); ylim([-0.005 0.22]);
title('Rolling gait on rocker feet (one cycle). Dots = COM'); legend({'Left leg','Left sole','Right leg','Right sole'}, 'Location', 'eastoutside');
exportgraphics(f, fullfile(outDir, 'fig1_gait_stick_figure.png'), 'Resolution', 150);

f = figure('Position', [100 100 800 380], 'Color', 'w'); hold on;
ang = rad2deg([A.th1(:,1) A.th2(:,1) A.th1(:,2) A.th2(:,2)]);
for j = 1:4, plot(pct, ang(:,j), ls{j}, 'Color', C(cj(j),:)); end
xlabel('Gait cycle [%]'); ylabel('Servo angle from straight-leg CAD pose [deg]'); grid on; legend(names, 'Location', 'eastoutside');
title('Joint trajectories (0 = straight leg as modelled in SolidWorks)');
exportgraphics(f, fullfile(outDir, 'fig2_joint_angles.png'), 'Resolution', 150);

f = figure('Position', [100 100 800 380], 'Color', 'w'); hold on;
plot(pct, 1e3*(A.xzmp - A.xc), '-', 'Color', C(1,:)); yline(0, 'k-');
xlabel('Gait cycle [%]'); ylabel('ZMP minus contact point [mm]'); grid on;
title('Sagittal balance: offset the IMU loop must correct (rocker contact = point)');
exportgraphics(f, fullfile(outDir, 'fig3_balance.png'), 'Resolution', 150);

f = figure('Position', [100 100 820 420], 'Color', 'w'); hold on;
for j = 1:4, plot(pct, tauM(:,j), ls{j}, 'Color', C(cj(j),:)); end
yline(S(bs).tau/NsGear, '--', 'allowable', 'Color', [.6 .1 .1]); yline(-S(bs).tau/NsGear, '--', 'Color', [.6 .1 .1]);
xlabel('Gait cycle [%]'); ylabel('Servo torque [N m]'); grid on; legend(names, 'Location', 'eastoutside');
title(sprintf('Servo torque, nominal gait (%s, direct drive)', S(bs).name));
exportgraphics(f, fullfile(outDir, 'fig4_motor_torques.png'), 'Resolution', 150);

f = figure('Position', [100 100 820 420], 'Color', 'w'); hold on;
for j = 1:4, plot(pct, I(:,j), ls{j}, 'Color', C(cj(j),:)); end
plot(pct, Itot, '-', 'Color', [.2 .2 .2], 'LineWidth', 2);
xlabel('Gait cycle [%]'); ylabel('Current [A]'); grid on; legend([names {'Total'}], 'Location', 'eastoutside');
title(sprintf('Servo current (mean total %.2f A, peak %.2f A)', mean(Itot), max(Itot)));
exportgraphics(f, fullfile(outDir, 'fig5_currents.png'), 'Resolution', 150);

f = figure('Position', [100 100 900 400], 'Color', 'w');
b = barh(categorical(T_servo.Servo, T_servo.Servo), [T_servo.Peak_hip_Nm T_servo.Peak_knee_Nm], 'grouped', 'EdgeColor', 'none'); hold on;
b(1).FaceColor = C(1,:); b(2).FaceColor = C(2,:);
plot(T_servo.Allowable_peak_Nm, categorical(T_servo.Servo, T_servo.Servo), 'k|', 'MarkerSize', 18, 'LineWidth', 2);
xlabel('Torque [N m]'); title('Peak required torque vs allowable (stall/2.28)'); legend({'Hip','Knee','Allowable'}, 'Location', 'southeast');
exportgraphics(f, fullfile(outDir, 'fig6_servo_comparison.png'), 'Resolution', 150);

% top view of footprints with rocker tabs (tab drawn for the covered arc only)
f = figure('Position', [100 100 820 330], 'Color', 'w'); hold on; axis equal;
xs = [0 0.050 0.100 0.150]; sd = [1 -1 1 -1];
for q = 1:4
  yc = sd(q)*P.legY; c = C(1 + (sd(q) < 0), :);
  rectangle('Position', [xs(q)-P.footL/2, yc-P.footW/2, P.footL, P.footW], 'FaceColor', [c 0.25], 'EdgeColor', c);
  yIn = -sd(q)*P.tabOver; y0 = yc - sd(q)*P.footW/2;
  rectangle('Position', [xs(q)-P.tabT, min(y0, yIn), 2*P.tabT, abs(y0-yIn)], 'FaceColor', [0.85 0.55 0.15 0.45], 'EdgeColor', [0.7 0.4 0.1]);
end
plot([-0.06 0.21], [0 0], 'k:'); xlabel('x [m]'); ylabel('y [m]'); title('Top view: rocker feet with inward tabs (orange), body midline dotted');
exportgraphics(f, fullfile(outDir, 'fig7_footprints.png'), 'Resolution', 150);

% viewer frames
ds = 1:10:numel(gt.t); r4 = @(x) round(x*1e4)/1e4;
V.params = struct('L1', P.L1, 'L2', P.L2, 'R', P.R, 'footL', P.footL, 'footW', P.footW, 'legY', P.legY, ...
  'tabT', P.tabT, 'tabOver', P.tabOver, 'tabThk', P.tabThk, 'Tc', gt.Tc, 'step', 2*G.T+G.e, 'Tss', G.Tss, 'Tds', G.Tds, ...
  'mass', A.Mtot, 'servo', S(bs).name, 'allow', S(bs).tau/NsGear, 'Vservo', S(bs).V);
V.cols = {'t','pct','supp','hipx','hipz','kLx','kLz','sLx','sLz','kRx','kRz','sRx','sRz','pL','pR','xc','xcom','zcom','xzmp', ...
  'qLh','qLk','qRh','qRk','tLh','tLk','tRh','tRk','iLh','iLk','iRh','iRk','itot','covL','covR'};
V.data = r4([gt.t(ds) pct(ds) gt.supp(ds) A.hip(ds,:) A.knee(ds,:,1) A.sole(ds,:,1) A.knee(ds,:,2) A.sole(ds,:,2) ...
  A.pitch(ds,:) A.xc(ds) A.xcom(ds) A.zcom(ds) A.xzmp(ds) ang(ds,:) tauM(ds,:) I(ds,:) Itot(ds) gt.cov(ds,:)]);
vf = fopen(fullfile(outDir, 'viewer_data.json'), 'w'); fprintf(vf, '%s', jsonencode(V)); fclose(vf);
save(fullfile(outDir, 'loads.mat'), 'A', 'P', 'M', 'S', 'bs', 'T_servo', 'T_motor', 'T_batt', 'T_dist', 'F', 'G', 'cfg');
say('Done.\n'); fclose(fid);

%% ===================== LOCAL FUNCTIONS ==================================
function fprintf_both(fid, varargin), fprintf(varargin{:}); fprintf(fid, varargin{:}); end

function s = mj(u), u = min(1, max(0, u)); s = 10*u.^3 - 15*u.^4 + 6*u.^5; end   % minimum-jerk 0->1

function gt = genGait(G, P, dt)
% Joint angles: q1 = hip (thigh from downward vertical, + forward), q2 = knee (shin relative
% to thigh, + forward). Torso upright. Stance leg straight (q2 = 0) rolling on its rocker.
  T = G.T; e = G.e; Ts = G.Tss + G.Tds; Tc = 2*Ts; t = (0:dt:Tc-dt)'; n = numel(t);
  Sst = 2*T + e; R = P.R;
  smooth = isfield(G, 'smooth') && G.smooth;
  if smooth
    % GAIT B: the body rolls at one constant speed; the time split between double and single
    % support follows from the roll distances, and the swing starts and ends at the rolling speed.
    v = Sst/Ts; TdsS = Ts*e/Sst; TssS = Ts - TdsS;
  else
    % GAIT A: each phase starts and ends at rest (minimum-jerk), so the body stops 4 times a cycle.
    v = 0; TdsS = G.Tds; TssS = G.Tss;
  end
  tw = 0.2; if isfield(G, 'tw'), tw = G.tw; end
  qs = -(T + e)/R; qe = (T + e)/R;                 % swing: rear straight pose -> front straight pose
  % swing waypoints (hip q1, knee q2): toe rolls off at the back, knee folds under the body,
  % foot reaches forward nearly level, sets down. Foot pitch = q1 + q2. The knee never straightens
  % mid-swing: a straight leg's rocker is centred on the hip and would touch the floor.
  uw = [0 tw 0.5 1-tw 1];
  w1 = [qs, qs + G.sr, G.sk/2, qe + G.sf, qe];
  w2 = [0,  -G.sb,    -G.sk,   -G.sf,     0];
  s1 = -(v/R)*TssS;                                % dq1/du at lift-off and touch-down (0 for Gait A)
  pp1 = spline(uw, [s1 w1 s1]); pp2 = spline(uw, [0 w2 0]);
  q1 = zeros(n,2); q2 = zeros(n,2); hipx = zeros(n,1); supp = zeros(n,1); cov = zeros(n,2);
  xc = zeros(n,1); uSw = zeros(n,1); share = 0.5*ones(n,2);
  for k = 1:n
    step = floor(t(k)/Ts); tl = t(k) - step*Ts; off = step*Sst;
    st = 1 + mod(step, 2); sw = 3 - st;            % step 0: left = new stance (front)
    if tl < TdsS                                   % double support: both straight legs roll together
      if smooth
        a = -T - e + v*tl;
        al = mj(tl/TdsS); share(k,st) = al; share(k,sw) = 1 - al;   % weight moves to the front leg gradually
      else
        a = -T - e + e*mj(tl/TdsS);
      end
      q1(k,st) = -a/R;  q1(k,sw) = -(a + Sst)/R;   % rear foot is one step further along its arc
      supp(k) = 0;
    else                                           % single support
      if smooth
        u = (tl - TdsS)/TssS; a = -T + v*(tl - TdsS);
      else
        u = mj((tl - TdsS)/TssS); a = -T + 2*T*u;
      end
      q1(k,st) = -a/R;
      b1 = ppval(pp1, u); b2 = ppval(pp2, u);
      if smooth
        % blend the first and last 15% of the swing into the straight leg's rolling motion with a
        % minimum-jerk weight, so joint speed AND acceleration are continuous at lift-off/touch-down
        bl = 0.15;
        if u < bl
          r1 = qs - (v/R)*TssS*u; wgt = mj(u/bl); b1 = r1 + wgt*(b1 - r1); b2 = wgt*b2;
        elseif u > 1 - bl
          r1 = qe - (v/R)*TssS*(u - 1); wgt = mj((1 - u)/bl); b1 = r1 + wgt*(b1 - r1); b2 = wgt*b2;
        end
      end
      q1(k,sw) = b1; q2(k,sw) = b2;
      supp(k) = st; uSw(k) = u;
    end
    hipx(k) = off + a;                            % straight stance leg: hip directly above contact
    xc(k) = hipx(k);
    cov(k,st) = abs(a) <= P.tabT + 1e-9;          % is the stance contact on the tab-covered arc?
  end
  gt.t = t; gt.Tc = Tc; gt.dt = dt; gt.vavg = 2*Sst/Tc; gt.q1 = q1; gt.q2 = q2; gt.hipx = hipx;
  gt.hipz = P.hipZ0*ones(n,1); gt.supp = supp; gt.xc = xc; gt.cov = cov; gt.share = share;
  % servo demand of the joint trajectories (all four joints, periodic differences)
  Q = rad2deg([q1 q2]); Wd = (circshift(Q,-1) - circshift(Q,1))/(2*dt); Ad = (circshift(Wd,-1) - circshift(Wd,1))/(2*dt);
  gt.pkVel = max(abs(Wd(:))); gt.pkAcc = max(abs(Ad(:)));
  % clearance checks: the swing sole must never go below the floor, must clear it by
  % minFloor in mid-swing, and the swing TAB must pass above the stance TAB.
  gt.minFloor = inf; gt.penetration = inf; gt.minTab = inf; gt.tabGapDS = inf;
  for k = 1:2:n
    for L = 1:2
      [~, ~, sx, sz, p] = fk(hipx(k), gt.hipz(k), q1(k,L), q2(k,L), P);
      if supp(k) > 0 && L ~= supp(k)
        [ax, az] = arcPts([sx sz], p, P);
        gt.penetration = min(gt.penetration, min(az));
        if uSw(k) > 0.25 && uSw(k) < 0.75, gt.minFloor = min(gt.minFloor, min(az)); end
        [wx, wz] = arcPts([sx sz], p, P, P.tabT);     % swing foot's own tab underside
        [~, ~, ox, oz, op] = fk(hipx(k), gt.hipz(k), q1(k,supp(k)), q2(k,supp(k)), P);
        [tx, tz] = arcPts([ox oz], op, P, P.tabT);    % stance tab underside, rolled
        inX = wx >= min(tx) & wx <= max(tx);
        if any(inX), gt.minTab = min(gt.minTab, min(wz(inX)) - (max(tz) + P.tabThk)); end
      end
    end
    if supp(k) == 0                                % both tabs on the ground: x-gap between them
      [~, ~, s1, z1, p1] = fk(hipx(k), gt.hipz(k), q1(k,1), q2(k,1), P);
      [~, ~, s2, z2, p2] = fk(hipx(k), gt.hipz(k), q1(k,2), q2(k,2), P);
      e1 = arcPts([s1 z1], p1, P, P.tabT); e2 = arcPts([s2 z2], p2, P, P.tabT);
      gap = max(min(e1) - max(e2), min(e2) - max(e1));
      gt.tabGapDS = min(gt.tabGapDS, gap);
    end
  end
end

function [kx, kz, sx, sz, p] = fk(hx, hz, q1, q2, P)
  kx = hx + P.L1*sin(q1); kz = hz - P.L1*cos(q1);
  p = q1 + q2;                                      % shin (and foot) pitch from vertical
  sx = kx + P.L2*sin(p); sz = kz - P.L2*cos(p);     % lowest point of the sole when p = 0
end

function [ax, az] = arcPts(sole, p, P, smax)
% World points along the sole arc. 'sole' = lowest point of the arc in the foot frame, p = shin/foot
% pitch. The centre of curvature lies R up the shin line from that point. smax limits the arc.
  if nargin < 4, smax = P.arcHalf; end
  s = linspace(-smax, smax, 25); ph = s/P.R;
  cx = sole(1) - P.R*sin(p); cz = sole(2) + P.R*cos(p);
  ax = cx + P.R*sin(p + ph); az = cz - P.R*cos(p + ph);
end

function D = pder(x, dt, vavg, per)
  if per, n = size(x,1); tt = (0:n-1)'*dt; y = x - vavg*tt; D = (circshift(y,-1) - circshift(y,1))/(2*dt) + vavg;
  else, D = gradient(x, dt); end
end

function A = analyze(gt, P, M, mHipServo, mKneeServo, g)
  n = numel(gt.t); dt = gt.dt; vv = gt.vavg; gv = [0 -g]; per = true;
  A.th1 = gt.q1; A.th2 = gt.q2; A.hip = [gt.hipx gt.hipz]; A.xc = gt.xc;
  A.knee = zeros(n,2,2); A.sole = zeros(n,2,2); A.pitch = zeros(n,2);
  for L = 1:2
    [kx, kz, sx, sz, p] = fk(gt.hipx, gt.hipz, gt.q1(:,L), gt.q2(:,L), P);
    A.knee(:,:,L) = [kx kz]; A.sole(:,:,L) = [sx sz]; A.pitch(:,L) = p;
  end
  mT = M.torsoBase + 2*mHipServo;
  B = {}; % {mass, pos, leg, seg(1 thigh, 2 shin), I, angle}
  B{end+1} = {mT, A.hip + [P.torsoCOMx P.torsoCOMz], 0, 0, 0, zeros(n,1)};
  for L = 1:2
    u1 = [sin(gt.q1(:,L)) -cos(gt.q1(:,L))]; u2 = [sin(A.pitch(:,L)) -cos(A.pitch(:,L))];
    B{end+1} = {M.thigh, A.hip + P.thighCOM*P.L1*u1, L, 1, M.thigh*P.L1^2/12, gt.q1(:,L)}; %#ok<AGROW>
    B{end+1} = {mKneeServo, A.hip + P.kneeServoAt*P.L1*u1, L, 1, 0, gt.q1(:,L)}; %#ok<AGROW>
    B{end+1} = {M.shin, A.knee(:,:,L) + P.shinCOM*P.L2*u2, L, 2, M.shin*(P.L2^2/12 + 0.03^2), A.pitch(:,L)}; %#ok<AGROW>
  end
  nb = numel(B); Mt = 0; xc = 0; zc = 0; num = 0; den = 0;
  for b = 1:nb
    m = B{b}{1}; r = B{b}{2};
    a = [pder(pder(r(:,1),dt,vv,per),dt,0,per) pder(pder(r(:,2),dt,0,per),dt,0,per)];
    al = pder(pder(B{b}{6},dt,0,per),dt,0,per);
    B{b}{7} = a; B{b}{8} = al;
    Mt = Mt + m; xc = xc + m*r(:,1); zc = zc + m*r(:,2);
    num = num + m*((a(:,2)+g).*r(:,1) - a(:,1).*r(:,2)) - B{b}{5}*al; den = den + m*(a(:,2)+g);
  end
  A.Mtot = Mt; A.xcom = xc/Mt; A.zcom = zc/Mt; A.xzmp = num./den; A.Fst = den;
  cr = @(r, f) r(:,1).*f(:,2) - r(:,2).*f(:,1);
  mom = @(b, rj) cr(B{b}{2} - rj, B{b}{1}*(B{b}{7} - gv)) + B{b}{5}*B{b}{8};   % moment of body b about rj
  A.tH = zeros(n,2); A.tK = zeros(n,2);
  for L = 1:2
    rh = A.hip; rk = A.knee(:,:,L);
    swingH = zeros(n,1); swingK = zeros(n,1); farH = zeros(n,1); farK = zeros(n,1); torsoH = zeros(n,1); torsoK = zeros(n,1); thK = zeros(n,1);
    for b = 1:nb
      lg = B{b}{3}; sg = B{b}{4};
      if lg == L
        swingH = swingH + mom(b, rh);                         % own leg, distal of hip
        if sg == 2, swingK = swingK + mom(b, rk); else, thK = thK + mom(b, rk); end
      else
        farH = farH + mom(b, rh); farK = farK + mom(b, rk);   % torso + other leg
        if lg == 0, torsoH = torsoH + mom(b, rh); torsoK = torsoK + mom(b, rk); end
      end
    end
    st = gt.supp == L; sw = gt.supp == 3 - L; ds = gt.supp == 0;
    tH = zeros(n,1); tK = zeros(n,1);
    tH(sw) = swingH(sw); tK(sw) = swingK(sw);                  % swing leg: distal bodies only
    tH(st) = -farH(st); tK(st) = -(farK(st) + thK(st));        % stance leg: everything above, sign flipped
    sh = gt.share(:, L);                                       % this leg's share of the torso in double support
    tH(ds) = -sh(ds).*torsoH(ds); tK(ds) = -(sh(ds).*torsoK(ds) + thK(ds));
    A.tH(:,L) = tH; A.tK(:,L) = tK;
  end
  A.wH = [pder(gt.q1(:,1),dt,0,per) pder(gt.q1(:,2),dt,0,per)];
  A.wK = [pder(gt.q2(:,1),dt,0,per) pder(gt.q2(:,2),dt,0,per)];
end

function tq = staticTorques(P, M, ms, g)
% quiet standing on straight legs (both feet down, all joints at 0): servo torques
  t = (0:0.001:0.999)'; n = numel(t);
  st.t = t; st.Tc = 1; st.dt = 0.001; st.vavg = 0; st.q1 = zeros(n,2); st.q2 = zeros(n,2);
  st.hipx = zeros(n,1); st.hipz = P.hipZ0*ones(n,1); st.supp = zeros(n,1); st.xc = zeros(n,1); st.share = 0.5*ones(n,2);
  A = analyze(st, P, M, ms, ms, g);
  tq = mean(abs([A.tH(:,1) A.tK(:,1) A.tH(:,2) A.tK(:,2)]));
end

function m = spdMargin(tau, w, s)
  wnl = (pi/3)/s.t60; wav = wnl*max(0, 1 - abs(tau)/s.tau); req = abs(w); ok = req > 1e-3;
  if ~any(ok(:)), m = inf; else, m = min(wav(ok)./req(ok)); end
end





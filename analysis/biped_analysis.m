%% biped_analysis.m  -  Team ABC (ME 4723) 4-DOF educational biped
% First-pass engineering analysis for the Arduino Engineering Kit Rev 2 biped.
%
% WHAT THIS SCRIPT DOES (run it top to bottom, about 10 s):
%   1. Builds a quasi-static walking gait (hip + knee per leg, sagittal plane).
%   2. Solves inverse kinematics for the 4 joint angles across one gait cycle.
%   3. Computes COM and ZMP and checks them against the support polygon
%      (sagittal AND frontal plane, with and without inward "tab" feet).
%   4. Computes the torque each of the 4 servos must supply (inverse dynamics),
%      including the 2:1 knee pulley, for several load cases.
%   5. Compares torque / speed / RMS torque against candidate servos and picks
%      the lightest hip + knee servo combination that passes.
%   6. Estimates current per motor, total current, and battery life.
%   7. Computes disturbance-rejection limits (capture point) and simulates a push.
%   8. Writes the loads for the FEA load cases.
%
% Every number that is an ASSUMPTION is in Section 1 and is marked "ASSUMED".
% Replace these with SolidWorks Mass Properties / measured values as soon as you
% have them and re-run. All units are SI (m, kg, s, N, N*m, A, V) unless noted.
%
% Outputs go to ./results (PNG figures, CSV tables, results_summary.txt).

clear; close all; clc;
here   = fileparts(mfilename('fullpath'));
outDir = fullfile(here, 'results');
if ~exist(outDir, 'dir'), mkdir(outDir); end
g = 9.81;                                   % gravity [m/s^2]
logFile = fullfile(outDir, 'results_summary.txt');
fid = fopen(logFile, 'w');
say = @(varargin) fprintf_both(fid, varargin{:});   % print to screen and file
say('Team ABC biped - first-pass analysis (%s)\n\n', datestr(now, 'yyyy-mm-dd HH:MM'));

%% ========================================================================
%  SECTION 1 - PARAMETERS (edit here)
%  ========================================================================
% --- Geometry (from Progress Report 2, Appendix 5) ---
P.L1 = 0.1303;          % thigh length hip->knee [m]   (report: L1 = 130.3 mm)
P.L2 = 0.1125;          % shin length knee->ankle [m]  (report: L = 112.5 mm)
P.ankleToSole = 0.020;  % ASSUMED ankle pivot height above sole [m]
P.hipW  = 0.090;        % ASSUMED lateral distance between left/right hip joints [m]
P.footL = 0.080;        % ASSUMED foot length [m] (centred on ankle)
P.footW = 0.040;        % ASSUMED foot width  [m] (centred under the leg)
% Proposed inward "tab" on each foot so one foot alone covers the body midline
P.tabL    = 0.040;      % tab length fore-aft [m] (must be < step length S)
P.tabOver = 0.020;      % how far the tab reaches PAST the midline [m]
P.tabT    = 0.004;      % tab plate thickness [m] (swing foot must clear it)
P.torsoCOMz = 0.035;    % ASSUMED torso COM height above hip axis [m]
P.kneeServoPos = 0.025; % ASSUMED knee servo mounted on thigh, 25 mm below hip
P.Npulley   = 2.0;      % knee pulley reduction (report: 2:1)
P.etaPulley = 0.85;     % pulley + nylon thread efficiency (report: 0.85)
P.rKneePulley = 0.028;  % knee pulley radius [m] (knee_pulley.STL, 56 mm OD)

% --- Masses WITHOUT servos [kg] (ASSUMED, component estimates; the report's
%     0.120 kg total does not include a battery that can run 4 servos) ---
M.chassis   = 0.045;    % printed chassis/electronics bay (PLA, ~40% infill)
M.nano      = 0.005;    % Arduino Nano 33 IoT
M.carrier   = 0.020;    % Nano Motor Carrier
M.battery   = 0.106;    % 2 x 18650 cells + holder (2S pack)
M.bec       = 0.012;    % 6 V / 5 A BEC (servo regulator)
M.killsw    = 0.010;    % kill switch + wiring
M.misc      = 0.020;    % fasteners, wires, IMU
M.thighPrint = 0.020;   % one printed thigh (+ parallel link)
M.shinPrint  = 0.012;   % one shin (two printed bones + steel axles)
M.kneePulley = 0.012;   % knee pulley (rides on shin at the knee)
M.foot       = 0.035;   % foot + TPU pad + tab
M.torsoBase  = M.chassis + M.nano + M.carrier + M.battery + M.bec + M.killsw + M.misc;

% --- Gait (nominal) ---
G.S    = 0.050;   % step length [m] (foot advance per step)
G.Tss  = 0.60;    % single-support time [s]
G.Tds  = 0.40;    % double-support time [s]
G.lift = 0.030;   % swing foot lift [m] (mock-up used 40 mm; 30 mm keeps knee torque down)
G.hipZ = 0.210;   % hip-to-ankle vertical height [m] (87% of full reach 0.243 m)
G.d    = 0.008;   % hip travels +/- d over the stance foot during single support [m]
dt     = 0.001;   % time step [s]

% --- Electrical ---
E.Vlogic_W  = 0.74;   % Nano 33 IoT logic power (report Table 5) [W]
E.etaBEC    = 0.85;   % servo regulator efficiency
E.usable    = 0.80;   % usable fraction of battery capacity
E.batt = struct( ...
  'name', {'Kit 1x18650 (1S, 3.6 V, 2.5 Ah) ASSUMED', '2S 18650 pack (7.2 V, 2.5 Ah)', '2S LiPo (7.4 V, 1.0 Ah)'}, ...
  'V',    {3.6, 7.2, 7.4}, ...
  'Ah',   {2.5, 2.5, 1.0}, ...
  'Imax', {8, 10, 20});            % ASSUMED max continuous discharge current [A]

% --- Candidate servos (typical published values - CONFIRM WITH SELLER DATASHEET) ---
% tau  = stall torque at the rail voltage V [N*m]   (1 kg*cm = 0.0981 N*m)
% t60  = no-load time for 60 deg at V [s];  Is = stall current [A]; Ii = idle [A]
kgcm = 0.0981;
S = struct( ...
 'name', {'Kit-class micro (GS-D9025MG)', 'MG92B micro', 'MG996R standard', 'DS3218 20 kg', 'STS3215 bus servo', 'DS3235 35 kg'}, ...
 'm',    {0.013, 0.014, 0.055, 0.060, 0.055, 0.068}, ...
 'tau',  {2.8*kgcm, 3.5*kgcm, 11*kgcm, 20*kgcm, 19.5*kgcm, 35*kgcm}, ...
 'V',    {6.0, 6.0, 6.0, 6.0, 7.4, 6.8}, ...
 't60',  {0.09, 0.10, 0.14, 0.15, 0.22, 0.13}, ...
 'Is',   {0.8, 1.0, 2.5, 2.5, 2.7, 3.0}, ...
 'Ii',   {0.010, 0.010, 0.010, 0.010, 0.050, 0.010}, ...
 'cost', {6, 9, 8, 18, 20, 25});    % ASSUMED approx. US$ each
NsGear = 2.28;     % team Pugsley factor of safety on servo stall torque
rmsFrac = 0.30;    % ASSUMED: RMS torque must stay below 30% of stall (thermal)

%% ========================================================================
%  SECTION 2 - GAIT + KINEMATICS (nominal case, kit-class servos for now)
%  ========================================================================
gaitNom = genGait(G, P, dt);
say('Gait: step %.0f mm, Tss %.2f s, Tds %.2f s, cycle %.2f s, speed %.1f cm/s\n', ...
    G.S*1e3, G.Tss, G.Tds, gaitNom.Tc, 100*2*G.S/gaitNom.Tc);
say('Leg reach used: max %.0f%% of L1+L2\n', 100*max(gaitNom.reachFrac));

% Swing-foot vs stance-tab clearance (tabs overlap in plan only while swinging)
say('Min swing-foot lift while passing the other foot''s tab: %.1f mm (tab %.0f mm thick)\n\n', ...
    1e3*gaitNom.minTabClear, 1e3*P.tabT);

%% ========================================================================
%  SECTION 3 - SERVO SELECTION LOOP (torque, speed, RMS for every hip/knee pair)
%  ========================================================================
G_fast = G; G_fast.Tss = 0.36; G_fast.Tds = 0.24;       % 40% faster walk
G_crouch = G; G_crouch.hipZ = 0.170;                     % deep stance gait
cases = {G, G_fast, G_crouch};
caseNames = {'Nominal walk (1.0 s/step)', 'Fast walk (0.6 s/step)', 'Crouched walk (hip 170 mm)'};
nS = numel(S);
Nset = [1.0 1.5 2.0];          % knee pulley ratios tried (report design = 2:1)
hipPass = false(nS, nS); kneePass = false(nS, nS);
combo = struct([]);
casePk = zeros(numel(cases), 2);   % joint-side peaks per case (for the summary)
for ih = 1:nS
  for ik = 1:nS
    rBest = []; scoreBest = -inf;
    for N = Nset
      Pn = P; Pn.Npulley = N;
      r = struct('hip', ih, 'knee', ik, 'N', N, 'peakHip', 0, 'peakKnee', 0, 'rmsHip', 0, ...
                 'rmsKnee', 0, 'spdHip', inf, 'spdKnee', inf, 'mass', 0);
      for c = 1:numel(cases)
        gt = genGait(cases{c}, Pn, dt);
        A  = analyzeMotion(gt, Pn, M, S(ih).m, S(ik).m, g);
        [tmH, wmH, tmK, wmK] = motorSide(A, Pn);
        r.peakHip  = max(r.peakHip,  max(abs(tmH(:))));
        r.peakKnee = max(r.peakKnee, max(abs(tmK(:))));
        r.rmsHip   = max(r.rmsHip,   max(rms(tmH)));
        r.rmsKnee  = max(r.rmsKnee,  max(rms(tmK)));
        % speed margin: available speed at that torque / required speed (min over time)
        r.spdHip  = min(r.spdHip,  speedMargin(tmH, wmH, S(ih)));
        r.spdKnee = min(r.spdKnee, speedMargin(tmK, wmK, S(ik)));
        r.mass = A.Mtot;
        if ih == 1 && ik == 1 && N == 2
          casePk(c,:) = [max(abs(A.tauHip(:))) max(abs(A.tauKnee(:)))];
        end
      end
      % knee score = worst of the three ratios (>= 1 means it passes)
      sc = min([S(ik).tau/NsGear/r.peakKnee, rmsFrac*S(ik).tau/r.rmsKnee, r.spdKnee]);
      if sc > scoreBest, scoreBest = sc; rBest = r; end
    end
    r = rBest;
    hipOK  = r.peakHip  <= S(ih).tau/NsGear && r.rmsHip  <= rmsFrac*S(ih).tau && r.spdHip  >= 1;
    kneeOK = scoreBest >= 1;
    hipPass(ih, ik) = hipOK; kneePass(ih, ik) = kneeOK;
    combo = [combo; r]; %#ok<AGROW>
  end
end
say('Joint-side peak torques per load case (kit-class servos, 2:1 knee):\n');
for c = 1:numel(cases)
  say('  %-28s hip %.3f N m   knee %.3f N m\n', caseNames{c}, casePk(c,1), casePk(c,2));
end
say('\n');
both = hipPass & kneePass;
massMat = reshape([combo.mass], nS, nS)';   % rows = hip option, cols = knee option
costMat = repmat([S.cost]', 1, nS)*2 + repmat([S.cost], nS, 1)*2;
massMat(~both) = inf;
[~, best] = min(massMat(:) + 1e-4*costMat(:));
[bh, bk] = ind2sub([nS nS], best);
noPass = ~isfinite(massMat(bh, bk));

% Table of all-same-servo results (easy to read)
T_servo = table();
for i = 1:nS
  r = combo((i-1)*nS + i);
  T_servo = [T_servo; table(string(S(i).name), S(i).tau, S(i).tau/NsGear, r.N, ...
      r.peakHip, r.peakKnee, r.rmsHip, r.rmsKnee, r.spdHip, r.spdKnee, ...
      hipPass(i,i), kneePass(i,i), r.mass, ...
      'VariableNames', {'Servo','Stall_Nm','Allowable_peak_Nm','Best_knee_ratio','Peak_hip_Nm', ...
      'Peak_knee_motor_Nm','RMS_hip_Nm','RMS_knee_motor_Nm','Speed_margin_hip', ...
      'Speed_margin_knee','Hip_pass','Knee_pass','Robot_mass_kg'})]; %#ok<AGROW>
end
writetable(T_servo, fullfile(outDir, 'servo_comparison.csv'));
say('=== Servo comparison (same servo at all 4 joints, worst of 3 load cases) ===\n');
say('%s\n', evalc('disp(T_servo)'));
if noPass
  error('No servo combination passes - increase servo options or reduce mass.');
end
P.Npulley = combo((bh-1)*nS + bk).N;     % use the best knee ratio from here on
say('Recommended (lightest passing hip/knee pair): HIP = %s, KNEE = %s, knee pulley %.1f:1\n', ...
    S(bh).name, S(bk).name, P.Npulley);
T_pass = array2table(double(hipPass & kneePass), 'VariableNames', matlab.lang.makeValidName({S.name}), ...
    'RowNames', {S.name});
writetable(T_pass, fullfile(outDir, 'servo_pair_pass_matrix.csv'), 'WriteRowNames', true);
say('Pass matrix written (rows = hip servo, columns = knee servo).\n');
% Can the kit's own micro servo be used as a HIP if we only walk at nominal speed?
Ak = analyzeMotion(gaitNom, P, M, S(1).m, S(bk).m, g);
[hk, wk] = motorSide(Ak, P);
say('Kit-class micro as HIP, nominal gait only: peak %.3f N m vs allowable %.3f, RMS %.3f vs %.3f, speed margin %.2f\n\n', ...
    max(abs(hk(:))), S(1).tau/NsGear, max(rms(hk)), rmsFrac*S(1).tau, speedMargin(hk, wk, S(1)));

%% ========================================================================
%  SECTION 4 - DETAILED RESULTS FOR THE RECOMMENDED DESIGN (nominal gait)
%  ========================================================================
A = analyzeMotion(gaitNom, P, M, S(bh).m, S(bk).m, g);
[tmH, wmH, tmK, wmK] = motorSide(A, P);
pct = 100*gaitNom.t/gaitNom.Tc;
say('Robot mass %.3f kg, COM height %.3f m above floor\n', A.Mtot, mean(A.zcom));

% --- Stability: ZMP margin to support polygon, with and without tabs ---
[mTab, inTab]   = supportMargin(gaitNom, A, P, true);
[mNoTab, ~]     = supportMargin(gaitNom, A, P, false);
say('Min ZMP margin inside support polygon: WITH tabs %+.1f mm, WITHOUT tabs %+.1f mm\n', ...
    1e3*min(mTab), 1e3*min(mNoTab));
say('  (negative = ZMP outside the feet = robot tips sideways in single support)\n');
say('ZMP inside polygon for %.0f%% of the cycle with tabs\n\n', 100*mean(inTab));

% --- Torque summary table per motor ---
names = {'L hip','L knee','R hip','R knee'};
servoOf = [bh bk bh bk];
jointPk = [max(abs(A.tauHip(:,1))) max(abs(A.tauKnee(:,1))) max(abs(A.tauHip(:,2))) max(abs(A.tauKnee(:,2)))];
motPk   = [max(abs(tmH(:,1))) max(abs(tmK(:,1))) max(abs(tmH(:,2))) max(abs(tmK(:,2)))];
motRms  = [rms(tmH(:,1)) rms(tmK(:,1)) rms(tmH(:,2)) rms(tmK(:,2))];
motW    = [max(abs(wmH(:,1))) max(abs(wmK(:,1))) max(abs(wmH(:,2))) max(abs(wmK(:,2)))];
tauM = [tmH(:,1) tmK(:,1) tmH(:,2) tmK(:,2)];
wM   = [wmH(:,1) wmK(:,1) wmH(:,2) wmK(:,2)];
% --- Current model: I = Iidle + (Istall - Iidle)*|tau|/tau_stall ---
I = zeros(size(tauM));
for j = 1:4
  s = S(servoOf(j));
  I(:,j) = s.Ii + (s.Is - s.Ii)*abs(tauM(:,j))/s.tau;
end
Itot = sum(I, 2);
T_motor = table(string(names'), string({S(servoOf).name}'), jointPk', motPk', motRms', ...
   [S(servoOf).tau]'/NsGear, motW', mean(I)', max(I)', ...
   'VariableNames', {'Motor','Servo','Peak_joint_torque_Nm','Peak_motor_torque_Nm', ...
   'RMS_motor_torque_Nm','Allowable_peak_Nm','Peak_motor_speed_rad_s','Mean_current_A','Peak_current_A'});
writetable(T_motor, fullfile(outDir, 'motor_torque_current.csv'));
say('=== Per-motor results, nominal gait, recommended servos ===\n%s\n', evalc('disp(T_motor)'));
Vservo = max(S(bh).V, S(bk).V);
say('Total servo current: mean %.2f A, peak %.2f A at %.1f V\n', mean(Itot), max(Itot), Vservo);
Iall_stall = 2*S(bh).Is + 2*S(bk).Is;
say('All-4-stalled worst case: %.1f A  -> size the servo regulator (BEC) for >= %.0f A\n\n', ...
    Iall_stall, ceil(Iall_stall*1.0));

% --- Static stand + crouch sweep (quasi-static, double support) ---
hz = linspace(0.150, 0.236, 30);
stand = zeros(numel(hz), 2);
for i = 1:numel(hz)
  Gs = G; Gs.hipZ = hz(i);
  st = staticStand(Gs, P);
  As = analyzeMotion(st, P, M, S(bh).m, S(bk).m, g);
  [h1, ~, k1, ~] = motorSide(As, P);
  stand(i,:) = [max(abs(h1(:))) max(abs(k1(:)))];
end
Gs = G; st = staticStand(Gs, P); As = analyzeMotion(st, P, M, S(bh).m, S(bk).m, g);
[h1, ~, k1, ~] = motorSide(As, P);
Istand = 2*(S(bh).Ii + (S(bh).Is-S(bh).Ii)*mean(abs(h1(:)))/S(bh).tau) + ...
         2*(S(bk).Ii + (S(bk).Is-S(bk).Ii)*mean(abs(k1(:)))/S(bk).tau);

%% ========================================================================
%  SECTION 5 - BATTERY SIZING AND LIFE
%  ========================================================================
Pservo_walk  = Vservo*mean(Itot);
Pservo_stand = Vservo*Istand;
Pbatt_walk   = Pservo_walk/E.etaBEC + E.Vlogic_W;
Pbatt_stand  = Pservo_stand/E.etaBEC + E.Vlogic_W;
Ppeak        = Vservo*max(Itot)/E.etaBEC + E.Vlogic_W;
T_batt = table();
for b = 1:numel(E.batt)
  B = E.batt(b);
  Wh = B.V*B.Ah;
  T_batt = [T_batt; table(string(B.name), Wh, 60*E.usable*Wh/Pbatt_walk, ...
     60*E.usable*Wh/Pbatt_stand, Ppeak/B.V, B.Imax, Ppeak/B.V <= B.Imax, ...
     'VariableNames', {'Battery','Energy_Wh','Walk_life_min','Stand_life_min', ...
     'Peak_batt_current_A','Batt_max_cont_A','Peak_OK'})]; %#ok<AGROW>
end
writetable(T_batt, fullfile(outDir, 'battery_life.csv'));
say('=== Battery ===\nWalking: servo %.2f W, battery draw %.2f W | Standing: battery draw %.2f W\n', ...
    Pservo_walk, Pbatt_walk, Pbatt_stand);
say('%s\n', evalc('disp(T_batt)'));

%% ========================================================================
%  SECTION 6 - DISTURBANCE REJECTION LIMITS (sagittal LIPM + capture point)
%  ========================================================================
zc = mean(A.zcom);  w0 = sqrt(g/zc);
dFoot = P.footL/2 - 0.005;     % usable half-foot (5 mm edge margin)
Smax = 0.070; Tstep = 0.30;    % fastest recovery step (reach-limited)
v0max = w0*dFoot;              % recoverable COM velocity, no step
v1max = w0*(dFoot + Smax*exp(-w0*Tstep));   % with one recovery step
say('=== Disturbance (sagittal) ===\nCOM height %.3f m, omega0 = %.2f rad/s\n', zc, w0);
say('Max push-induced COM velocity: no step %.3f m/s, one step %.3f m/s\n', v0max, v1max);
pulse = [0.3 0.45 0.6]; durs = [0.05 0.10];
T_dist = table();
for k = pulse
  for dd = durs
    dv = k*g*dd;  cp = dv/w0;
    T_dist = [T_dist; table(string(sprintf('%.2f BW pulse, %.0f ms', k, dd*1e3)), dv, 1e3*cp, ...
        dv <= v0max, dv <= v1max, 'VariableNames', {'Disturbance','dV_m_s','Capture_offset_mm', ...
        'Recover_in_place','Recover_one_step'})]; %#ok<AGROW>
  end
end
for th = [8 10 15]
  off = zc*tand(th);
  T_dist = [T_dist; table(string(sprintf('Released from %d deg tilt', th)), 0, 1e3*off, ...
     off <= dFoot, off <= dFoot + Smax*exp(-w0*Tstep), 'VariableNames', T_dist.Properties.VariableNames)]; %#ok<AGROW>
end
writetable(T_dist, fullfile(outDir, 'disturbance_limits.csv'));
say('%s\n', evalc('disp(T_dist)'));
latSS = P.tabOver - 0.005;
say('Frontal plane (single support, tab feet): lateral margin %.0f mm -> max lateral dV %.3f m/s\n\n', ...
    1e3*latSS, w0*latSS);
sim1 = simPush(0.15, w0, dFoot, Smax, Tstep);
sim2 = simPush(0.30, w0, dFoot, Smax, Tstep);

%% ========================================================================
%  SECTION 7 - FEA LOAD CASES (feeds the SolidWorks Simulation plan)
%  ========================================================================
W = A.Mtot*g;
GRFpk = max(hypot(A.RL(:,1), A.RL(:,2)));
tauKneeJ = max(abs(A.tauKnee(:)));
F = table( ...
  ["LC1 Quiet stand (both feet)"; "LC2 Peak single-support (gait)"; "LC3 Footfall impact (2x LC2)"; ...
   "LC4 Hip servo stall into link"; "LC5 Knee servo stall via pulley"; "LC6 Fall onto foot (3x weight)"], ...
  [W/2; GRFpk; 2*GRFpk; NaN; NaN; 3*W], ...
  [NaN; NaN; NaN; S(bh).tau; P.Npulley*P.etaPulley*S(bk).tau; NaN], ...
  [NaN; tauKneeJ/P.rKneePulley; 2*tauKneeJ/P.rKneePulley; NaN; S(bk).tau*P.Npulley/P.rKneePulley; NaN], ...
  ["3.3"; "3.3"; "2.0"; "1.5"; "1.5"; "1.2"], ...
  'VariableNames', {'LoadCase','Foot_force_N','Joint_torque_Nm','Knee_thread_tension_N','Target_FoS'});
writetable(F, fullfile(outDir, 'fea_load_cases.csv'));
say('=== FEA load cases (robot weight %.2f N) ===\n%s\n', W, evalc('disp(F)'));

%% ========================================================================
%  SECTION 8 - FIGURES
%  ========================================================================
C = [0 114 178; 213 94 0; 0 158 115; 204 121 167]/255;   % colour-blind-safe set
set(groot, 'defaultAxesFontSize', 10, 'defaultLineLineWidth', 1.5, ...
    'defaultAxesBox', 'off', 'defaultAxesTickDir', 'out');
ls = {'-','--','-','--'};  cj = [1 1 2 2];   % left = blue, right = orange; hip solid, knee dashed

% Fig 1 - stick figures
f = figure('Position', [100 100 900 360], 'Color', 'w'); hold on; axis equal;
idx = round(linspace(1, numel(gaitNom.t), 13)); idx(end) = [];
for k = idx
  for L = 1:2
    xs = [A.hip(k,1) A.knee(k,1,L) A.ank(k,1,L)]; zs = [A.hip(k,2) A.knee(k,2,L) A.ank(k,2,L)];
    plot(xs, zs, ls{1}, 'Color', [C(L,:) 0.6]);
  end
  plot(A.xcom(k), A.zcom(k), 'o', 'MarkerSize', 5, 'MarkerFaceColor', [0.3 0.3 0.3], 'MarkerEdgeColor', 'w');
end
plot(A.ank(:,1,1), A.ank(:,2,1), ':', 'Color', C(1,:), 'LineWidth', 1);
plot(A.ank(:,1,2), A.ank(:,2,2), ':', 'Color', C(2,:), 'LineWidth', 1);
yline(0, 'Color', [0.5 0.5 0.5]); xlim([-0.08 0.18]); ylim([0 0.24]);
xlabel('x forward [m]'); ylabel('z up [m]');
title('One gait cycle (sagittal view) - left leg blue, right leg orange, dots = COM');
legend({'Left leg','Right leg'}, 'Location', 'northeastoutside');
exportgraphics(f, fullfile(outDir, 'fig1_gait_stick_figure.png'), 'Resolution', 150);

% Fig 2 - joint angles
f = figure('Position', [100 100 800 380], 'Color', 'w'); hold on;
ang = rad2deg([A.th1(:,1) A.th2(:,1) A.th1(:,2) A.th2(:,2)]);
for j = 1:4, plot(pct, ang(:,j), ls{j}, 'Color', C(cj(j),:)); end
xlabel('Gait cycle [%]'); ylabel('Joint angle [deg]'); grid on;
title('Joint trajectories (hip from vertical, knee relative to thigh)');
legend(names, 'Location', 'eastoutside');
exportgraphics(f, fullfile(outDir, 'fig2_joint_angles.png'), 'Resolution', 150);

% Fig 3 - COM / ZMP vs support (sagittal) and margin
f = figure('Position', [100 100 800 560], 'Color', 'w');
subplot(2,1,1); hold on;
lo = min(A.ank(:,1,1), A.ank(:,1,2)) - P.footL/2; hi = max(A.ank(:,1,1), A.ank(:,1,2)) + P.footL/2;
ss = gaitNom.supp > 0; xst = A.ank(:,1,1); xst(gaitNom.supp==2) = A.ank(gaitNom.supp==2,1,2);
lo(ss) = xst(ss) - P.tabL/2; hi(ss) = xst(ss) + P.tabL/2;
fill([pct; flipud(pct)], [lo; flipud(hi)], [0.85 0.85 0.85], 'EdgeColor', 'none');
plot(pct, A.xcom, '-', 'Color', C(1,:)); plot(pct, A.xzmp, '--', 'Color', C(2,:));
ylabel('x [m]'); grid on; title('COM and ZMP vs. support region at body midline (grey)');
legend({'Support at midline','COM','ZMP'}, 'Location', 'eastoutside');
subplot(2,1,2); hold on;
plot(pct, 1e3*mTab, '-', 'Color', C(3,:)); plot(pct, 1e3*mNoTab, '--', 'Color', C(4,:));
yline(0, 'k-'); xlabel('Gait cycle [%]'); ylabel('Margin [mm]'); grid on;
title('ZMP distance inside support polygon (negative = tips over)');
legend({'With inward tabs','Without tabs'}, 'Location', 'eastoutside');
exportgraphics(f, fullfile(outDir, 'fig3_com_zmp_stability.png'), 'Resolution', 150);

% Fig 4 - top view footprints
f = figure('Position', [100 100 800 330], 'Color', 'w'); hold on; axis equal;
fp = [0 0; G.S 1; 2*G.S 0; 3*G.S 1];
for q = 1:size(fp,1)
  side = 1 - 2*fp(q,2);  yc = side*P.hipW/2;
  [px, py] = footPoly(fp(q,1), yc, side, P, true);
  patch(px, py, C(1+fp(q,2),:), 'FaceAlpha', 0.35, 'EdgeColor', C(1+fp(q,2),:));
end
plot([fp(1,1)-0.04 fp(end,1)+0.04], [0 0], 'k:');
xlabel('x [m]'); ylabel('y [m]'); title('Top view: feet with inward tabs (COM path along y = 0)');
exportgraphics(f, fullfile(outDir, 'fig4_footprints_top_view.png'), 'Resolution', 150);

% Fig 5 - motor torques vs allowable
f = figure('Position', [100 100 820 420], 'Color', 'w'); hold on;
for j = 1:4, plot(pct, tauM(:,j), ls{j}, 'Color', C(cj(j),:)); end
yline( S(bh).tau/NsGear, '-', 'Hip allowable', 'Color', [0.4 0.4 0.4], 'LabelHorizontalAlignment', 'left');
yline(-S(bh).tau/NsGear, '-', 'Color', [0.4 0.4 0.4]);
if bk ~= bh
  yline( S(bk).tau/NsGear, '--', 'Knee allowable', 'Color', [0.4 0.4 0.4]);
  yline(-S(bk).tau/NsGear, '--', 'Color', [0.4 0.4 0.4]);
end
xlabel('Gait cycle [%]'); ylabel('Servo output torque [N m]'); grid on;
title(sprintf('Servo torque, nominal gait (hip: %s, knee: %s)', S(bh).name, S(bk).name), 'FontSize', 9);
legend(names, 'Location', 'eastoutside');
exportgraphics(f, fullfile(outDir, 'fig5_motor_torques.png'), 'Resolution', 150);

% Fig 6 - torque-speed operating points
f = figure('Position', [100 100 900 380], 'Color', 'w');
ttl = {'Hip servos','Knee servos'}; so = [bh bk];
for p = 1:2
  subplot(1,2,p); hold on; s = S(so(p)); wnl = (pi/3)/s.t60;
  fill([0 s.tau 0], [0 0 wnl], [0.9 0.9 0.9], 'EdgeColor', [0.6 0.6 0.6]);
  cols = [p p+2];
  for q = 1:2
    j = cols(q); plot(abs(tauM(:,j)), abs(wM(:,j)), '.', 'Color', C(q,:), 'MarkerSize', 6);
  end
  xline(s.tau/NsGear, ':', 'stall/2.28');
  xlabel('|Torque| [N m]'); ylabel('|Speed| [rad/s]'); title(sprintf('%s (%s)', ttl{p}, s.name), 'FontSize', 9);
  legend({'Servo envelope','Left','Right','Allowable torque'}, 'Location', 'northeast'); grid on;
end
exportgraphics(f, fullfile(outDir, 'fig6_torque_speed.png'), 'Resolution', 150);

% Fig 7 - currents
f = figure('Position', [100 100 820 420], 'Color', 'w'); hold on;
for j = 1:4, plot(pct, I(:,j), ls{j}, 'Color', C(cj(j),:)); end
plot(pct, Itot, '-', 'Color', [0.2 0.2 0.2], 'LineWidth', 2);
xlabel('Gait cycle [%]'); ylabel('Current [A]'); grid on;
title(sprintf('Servo current (mean total %.2f A, peak %.2f A)', mean(Itot), max(Itot)));
legend([names, {'Total'}], 'Location', 'eastoutside');
exportgraphics(f, fullfile(outDir, 'fig7_currents.png'), 'Resolution', 150);

% Fig 8 - servo comparison (same servo everywhere)
f = figure('Position', [100 100 900 420], 'Color', 'w');
need = [T_servo.Peak_hip_Nm T_servo.Peak_knee_motor_Nm];
b = barh(categorical(T_servo.Servo, T_servo.Servo), need, 'grouped', 'EdgeColor', 'none'); hold on;
b(1).FaceColor = C(1,:); b(2).FaceColor = C(2,:);
plot(T_servo.Allowable_peak_Nm, categorical(T_servo.Servo, T_servo.Servo), 'k|', 'MarkerSize', 18, 'LineWidth', 2);
xlabel('Torque [N m]'); title('Peak required torque (bars) vs. allowable = stall/2.28 (black tick)');
legend({'Hip required','Knee required (motor side)','Allowable'}, 'Location', 'southeast');
exportgraphics(f, fullfile(outDir, 'fig8_servo_comparison.png'), 'Resolution', 150);

% Fig 9 - stand/crouch sweep
f = figure('Position', [100 100 700 380], 'Color', 'w'); hold on;
plot(1e3*hz, stand(:,1), '-', 'Color', C(1,:)); plot(1e3*hz, stand(:,2), '--', 'Color', C(2,:));
xline(1e3*G.hipZ, ':', 'nominal'); grid on;
xlabel('Hip-to-ankle height [mm]'); ylabel('Static servo torque per leg [N m]');
title('Quiet standing torque vs. crouch depth (double support)');
legend({'Hip','Knee (motor side)'}, 'Location', 'northeast');
exportgraphics(f, fullfile(outDir, 'fig9_stand_crouch.png'), 'Resolution', 150);

% Fig 10 - push recovery simulation
f = figure('Position', [100 100 900 420], 'Color', 'w');
sims = {sim1, sim2}; lbl = {'Small push (0.15 m/s): recovers in place', 'Large push (0.30 m/s): takes a step'};
for p = 1:2
  subplot(1,2,p); hold on; sm = sims{p};
  plot(sm.t, 1e3*sm.x, '-', 'Color', C(1,:)); plot(sm.t, 1e3*sm.cp, '--', 'Color', C(2,:));
  plot(sm.t, 1e3*sm.p, '-', 'Color', C(3,:), 'LineWidth', 1);
  plot(sm.t, 1e3*(sm.foot + dFoot), ':', 'Color', [0.4 0.4 0.4]); plot(sm.t, 1e3*(sm.foot - dFoot), ':', 'Color', [0.4 0.4 0.4]);
  xlabel('Time [s]'); ylabel('x [mm]'); title(lbl{p}, 'FontSize', 9); grid on;
  legend({'COM','Capture point','ZMP','Foot edges'}, 'Location', 'northwest');
end
exportgraphics(f, fullfile(outDir, 'fig10_push_recovery.png'), 'Resolution', 150);

% Save the time histories for the recommended design
TH = array2table([gaitNom.t pct ang tauM I Itot A.xcom A.xzmp], 'VariableNames', ...
  {'t_s','cycle_pct','Lhip_deg','Lknee_deg','Rhip_deg','Rknee_deg','Lhip_Nm','Lknee_Nm', ...
   'Rhip_Nm','Rknee_Nm','Lhip_A','Lknee_A','Rhip_A','Rknee_A','Total_A','xCOM_m','xZMP_m'});
writetable(TH, fullfile(outDir, 'time_history_nominal.csv'));

% Frames for the 3D walking viewer (every 10 ms), written as compact JSON
ds = 1:10:numel(gaitNom.t);
r4 = @(x) round(x*1e4)/1e4;
V.params = struct('L1', P.L1, 'L2', P.L2, 'hipW', P.hipW, 'footL', P.footL, 'footW', P.footW, ...
  'tabL', P.tabL, 'tabOver', P.tabOver, 'tabT', P.tabT, 'ankleToSole', P.ankleToSole, ...
  'torsoCOMz', P.torsoCOMz, 'stepS', G.S, 'Tss', G.Tss, 'Tds', G.Tds, 'Tc', gaitNom.Tc, ...
  'mass', A.Mtot, 'hipServo', S(bh).name, 'kneeServo', S(bk).name, 'kneeRatio', P.Npulley, ...
  'allowHip', S(bh).tau/NsGear, 'allowKnee', S(bk).tau/NsGear, 'Vservo', Vservo);
V.cols = {'t','pct','supp','hipx','hipz','kLx','kLz','aLx','aLz','kRx','kRz','aRx','aRz', ...
  'xcom','zcom','xzmp','mTab','mNoTab','qLh','qLk','qRh','qRk','tLh','tLk','tRh','tRk', ...
  'iLh','iLk','iRh','iRk','itot'};
V.data = r4([gaitNom.t(ds) pct(ds) gaitNom.supp(ds) A.hip(ds,:) A.knee(ds,:,1) A.ank(ds,:,1) ...
  A.knee(ds,:,2) A.ank(ds,:,2) A.xcom(ds) A.zcom(ds) A.xzmp(ds) mTab(ds) mNoTab(ds) ...
  ang(ds,:) tauM(ds,:) I(ds,:) Itot(ds)]);
vf = fopen(fullfile(outDir, 'viewer_data.json'), 'w'); fprintf(vf, '%s', jsonencode(V)); fclose(vf);
say('Done. Results in %s\n', outDir);
fclose(fid);

%% ========================================================================
%  LOCAL FUNCTIONS
%  ========================================================================
function fprintf_both(fid, varargin)
  fprintf(varargin{:}); fprintf(fid, varargin{:});
end

function gait = genGait(G, P, dt)
% Quasi-static gait: double support moves the hip from the old foot to the new
% foot; single support keeps the hip over the stance foot while the other foot
% swings on a cycloid from S behind to S ahead (travel 2S).
  Ts = G.Tss + G.Tds;  Tc = 2*Ts;  t = (0:dt:Tc-dt)';  n = numel(t);
  S = G.S; d = G.d; v = 2*d/G.Tss;
  xh = zeros(n,1); xL = xh; zL = xh; xR = xh; zR = xh; supp = xh;
  for k = 1:n
    step = floor(t(k)/Ts); tl = t(k) - step*Ts; off = step*S;
    if tl < G.Tds                                   % double support
      s = tl/G.Tds; p0 = off - S + d; p1 = off - d;
      h00 = 2*s^3-3*s^2+1; h10 = s^3-2*s^2+s; h01 = -2*s^3+3*s^2; h11 = s^3-s^2;
      xh(k) = h00*p0 + h10*G.Tds*v + h01*p1 + h11*G.Tds*v;
      xNew = off; zNew = 0; xOld = off - S; zOld = 0; sp = 0;
    else                                            % single support
      s = (tl - G.Tds)/G.Tss;
      xh(k) = off - d + v*(tl - G.Tds);
      xNew = off; zNew = 0;
      xOld = off - S + 2*S*(s - sin(2*pi*s)/(2*pi));
      zOld = G.lift*(1 - cos(2*pi*s))/2; sp = 1;
    end
    if mod(step, 2) == 0   % new stance foot = left
      xL(k) = xNew; zL(k) = zNew; xR(k) = xOld; zR(k) = zOld; supp(k) = sp*1;
    else                   % new stance foot = right
      xR(k) = xNew; zR(k) = zNew; xL(k) = xOld; zL(k) = zOld; supp(k) = sp*2;
    end
  end
  gait.t = t; gait.Tc = Tc; gait.dt = dt; gait.vavg = 2*S/Tc;
  gait.xh = xh; gait.zh = P.ankleToSole + G.hipZ;
  gait.xF = [xL xR]; gait.zF = P.ankleToSole + [zL zR]; gait.supp = supp;
  dx = gait.xF - xh; dz = gait.zF - gait.zh;
  gait.reachFrac = max(hypot(dx, dz), [], 2)/(P.L1 + P.L2);
  % clearance of the swing foot over the other foot's tab while they overlap in x
  sw = supp > 0; clr = inf;
  for k = find(sw)'
    st = supp(k); o = 3 - st;
    if abs(gait.xF(k,o) - gait.xF(k,st)) < P.tabL
      clr = min(clr, gait.zF(k,o) - P.ankleToSole - P.tabT);
    end
  end
  gait.minTabClear = clr;
end

function gait = staticStand(G, P)
% Both feet under the hip, no motion (quiet standing).
  t = (0:0.001:0.05)'; n = numel(t);
  gait.t = t; gait.Tc = t(end); gait.dt = 0.001; gait.vavg = 0;
  gait.xh = zeros(n,1); gait.zh = P.ankleToSole + G.hipZ;
  gait.xF = zeros(n,2); gait.zF = P.ankleToSole*ones(n,2); gait.supp = zeros(n,1);
  gait.reachFrac = G.hipZ/(P.L1+P.L2)*ones(n,1); gait.minTabClear = inf;
end

function D = pder(x, dt, vavg, periodic)
% central difference; periodic wrap after removing the mean forward drift
  if periodic
    n = size(x,1); tt = (0:n-1)'*dt; y = x - vavg*tt;
    D = (circshift(y,-1) - circshift(y,1))/(2*dt) + vavg;
  else
    D = gradient(x, dt);
  end
end

function A = analyzeMotion(gait, P, M, mHipServo, mKneeServo, g)
% Inverse kinematics + inverse dynamics with point masses and rod inertias.
% Assumes the foot is kept parallel to the torso by the foot linkage, so the
% ground-reaction MOMENT goes into the linkage and the hip/knee servos only see
% the ground-reaction FORCE (applied at the ankle). See plan, assumption A9.
  n = numel(gait.t); dt = gait.dt; vv = gait.vavg; per = gait.Tc > 0.5;
  gv = [0 -g];
  A.th1 = zeros(n,2); A.th2 = zeros(n,2);
  A.hip = [gait.xh gait.zh*ones(n,1)];
  A.knee = zeros(n,2,2); A.ank = zeros(n,2,2);
  for L = 1:2
    dx = gait.xF(:,L) - gait.xh; dz = gait.zF(:,L) - gait.zh;
    D2 = dx.^2 + dz.^2;
    c2 = (D2 - P.L1^2 - P.L2^2)/(2*P.L1*P.L2);
    th2 = -acos(min(1, max(-1, c2)));                 % knee-forward solution
    th1 = atan2(dx, -dz) - atan2(P.L2*sin(th2), P.L1 + P.L2*cos(th2));
    A.th1(:,L) = th1; A.th2(:,L) = th2;
    A.knee(:,:,L) = A.hip + P.L1*[sin(th1) -cos(th1)];
    A.ank(:,:,L)  = A.knee(:,:,L) + P.L2*[sin(th1+th2) -cos(th1+th2)];
  end
  % ---- point masses ----
  mT = M.torsoBase + 2*mHipServo;
  rT = A.hip + [0 P.torsoCOMz];
  body = {};    % each: {mass, position(n x 2), leg, segment}  segment 1=thigh 2=shin 3=foot
  body{end+1} = {mT, rT, 0, 0};
  for L = 1:2
    th1 = A.th1(:,L); th2 = A.th2(:,L);
    u1 = [sin(th1) -cos(th1)]; u2 = [sin(th1+th2) -cos(th1+th2)];
    body{end+1} = {M.thighPrint, A.hip + 0.45*P.L1*u1, L, 1}; %#ok<AGROW>
    body{end+1} = {mKneeServo,   A.hip + P.kneeServoPos*u1, L, 1}; %#ok<AGROW>
    body{end+1} = {M.shinPrint,  A.knee(:,:,L) + 0.5*P.L2*u2, L, 2}; %#ok<AGROW>
    body{end+1} = {M.kneePulley, A.knee(:,:,L), L, 2}; %#ok<AGROW>
    body{end+1} = {M.foot,       A.ank(:,:,L), L, 3}; %#ok<AGROW>
  end
  nb = numel(body); Mtot = 0; num = zeros(n,1); den = zeros(n,1); Fx = 0; Fz = 0;
  xc = 0; zc = 0;
  for b = 1:nb
    m = body{b}{1}; r = body{b}{2};
    a = [pder(pder(r(:,1),dt,vv,per),dt,0,per) pder(pder(r(:,2),dt,0,per),dt,0,per)];
    body{b}{5} = a;
    Mtot = Mtot + m; xc = xc + m*r(:,1); zc = zc + m*r(:,2);
    num = num + m*((a(:,2)+g).*r(:,1) - a(:,1).*r(:,2));
    den = den + m*(a(:,2)+g);
    Fx = Fx + m*a(:,1); Fz = Fz + m*(a(:,2)+g);
  end
  A.Mtot = Mtot; A.xcom = xc/Mtot; A.zcom = zc/Mtot; A.xzmp = num./den;
  % ---- split ground reaction between feet ----
  R = zeros(n,2,2);
  for k = 1:n
    if gait.supp(k) == 1, al = 1;
    elseif gait.supp(k) == 2, al = 0;
    else
      xl = gait.xF(k,1); xr = gait.xF(k,2);
      if abs(xl - xr) < 1e-9, al = 0.5; else, al = min(1, max(0, (A.xzmp(k) - xr)/(xl - xr))); end
    end
    R(k,:,1) = al*[Fx(k) Fz(k)]; R(k,:,2) = (1-al)*[Fx(k) Fz(k)];
  end
  A.RL = R(:,:,1); A.RR = R(:,:,2);
  % ---- joint torques (torque the joint must apply to the distal side) ----
  cr = @(r, f) r(:,1).*f(:,2) - r(:,2).*f(:,1);
  A.tauHip = zeros(n,2); A.tauKnee = zeros(n,2);
  for L = 1:2
    th1 = A.th1(:,L); th12 = th1 + A.th2(:,L);
    a1 = pder(pder(th1,dt,0,per),dt,0,per); a2 = pder(pder(th12,dt,0,per),dt,0,per);
    tH = M.thighPrint*P.L1^2/12*a1 + M.shinPrint*P.L2^2/12*a2;
    tK = M.shinPrint*P.L2^2/12*a2;
    for b = 2:nb
      if body{b}{3} ~= L, continue; end
      m = body{b}{1}; r = body{b}{2}; a = body{b}{5};
      Fi = m*(a - gv);
      tH = tH + cr(r - A.hip, Fi);
      if body{b}{4} >= 2, tK = tK + cr(r - A.knee(:,:,L), Fi); end
    end
    tH = tH - cr(A.ank(:,:,L) - A.hip, R(:,:,L));
    tK = tK - cr(A.ank(:,:,L) - A.knee(:,:,L), R(:,:,L));
    A.tauHip(:,L) = tH; A.tauKnee(:,L) = tK;
  end
  A.th1d = [pder(A.th1(:,1),dt,0,per) pder(A.th1(:,2),dt,0,per)];
  A.th2d = [pder(A.th2(:,1),dt,0,per) pder(A.th2(:,2),dt,0,per)];
end

function [tmH, wmH, tmK, wmK] = motorSide(A, P)
% hip servo drives the hip directly; knee servo drives the knee through the pulley
  tmH = A.tauHip;            wmH = A.th1d;
  tmK = A.tauKnee/(P.Npulley*P.etaPulley);
  wmK = A.th2d*P.Npulley;
end

function m = speedMargin(tau, w, s)
% ratio of available speed (linear torque-speed line) to required speed; >= 1 passes
  wnl = (pi/3)/s.t60;
  wav = wnl*max(0, 1 - abs(tau)/s.tau);
  req = abs(w);
  ok  = req > 1e-3;
  if ~any(ok(:)), m = inf; return; end
  m = min(wav(ok)./req(ok));
end

function [px, py] = footPoly(xc, yc, side, P, withTab)
% plan-view outline of one foot (side = +1 left, -1 right); tab reaches past y = 0
  main = [xc-P.footL/2 yc-P.footW/2; xc+P.footL/2 yc-P.footW/2; xc+P.footL/2 yc+P.footW/2; xc-P.footL/2 yc+P.footW/2];
  pts = main;
  if withTab
    yIn = -side*P.tabOver;
    tab = [xc-P.tabL/2 yc; xc+P.tabL/2 yc; xc+P.tabL/2 yIn; xc-P.tabL/2 yIn];
    pts = [pts; tab];
  end
  k = convhull(pts(:,1), pts(:,2));
  px = pts(k,1); py = pts(k,2);
end

function [marg, inside] = supportMargin(gait, A, P, withTab)
% signed distance of the ZMP (x = xzmp, y = 0) to the support polygon edge
  n = numel(gait.t); marg = zeros(n,1);
  for k = 1:n
    side = [1 -1];
    if gait.supp(k) > 0
      L = gait.supp(k);
      [px, py] = footPoly(A.ank(k,1,L), side(L)*P.hipW/2, side(L), P, withTab);
    else
      [p1x, p1y] = footPoly(A.ank(k,1,1),  P.hipW/2,  1, P, withTab);
      [p2x, p2y] = footPoly(A.ank(k,1,2), -P.hipW/2, -1, P, withTab);
      X = [p1x; p2x]; Y = [p1y; p2y]; h = convhull(X, Y); px = X(h); py = Y(h);
    end
    q = [A.xzmp(k) 0];
    dmin = inf;
    for e = 1:numel(px)-1
      a = [px(e) py(e)]; b = [px(e+1) py(e+1)]; ab = b - a;
      tt = max(0, min(1, dot(q-a, ab)/dot(ab, ab)));
      dmin = min(dmin, norm(q - (a + tt*ab)));
    end
    if inpolygon(q(1), q(2), px, py), marg(k) = dmin; else, marg(k) = -dmin; end
  end
  inside = marg > 0;
end

function sm = simPush(dv, w0, dFoot, Smax, Tstep)
% Sagittal LIPM with capture-point control. ZMP is limited to the foot. If the
% capture point leaves the foot, a recovery step is placed at the predicted
% capture point (limited to Smax) after a swing time Tstep.
  dt = 0.001; t = (0:dt:2.0)'; n = numel(t);
  x = 0; v = 0; foot = 0; stepT = -1; target = 0;
  sm.t = t; sm.x = zeros(n,1); sm.cp = sm.x; sm.p = sm.x; sm.foot = sm.x;
  for k = 1:n
    if abs(t(k) - 0.2) < dt/2, v = v + dv; end          % push at t = 0.2 s
    cp = x + v/w0;
    if stepT < 0 && abs(cp - foot) > dFoot && t(k) > 0.2   % trigger a step
      stepT = t(k) + Tstep;
      cpT = foot + dFoot*sign(cp-foot) + (cp - foot - dFoot*sign(cp-foot))*exp(w0*Tstep);
      target = foot + sign(cp-foot)*min(Smax, abs(cpT - foot));
    end
    if stepT > 0 && t(k) >= stepT, foot = target; stepT = -2; end
    p = cp + 1.0*(cp - foot);                               % CP feedback, gain 1
    p = min(foot + dFoot, max(foot - dFoot, p));
    a = w0^2*(x - p); v = v + a*dt; x = x + v*dt;
    sm.x(k) = x; sm.cp(k) = cp; sm.p(k) = p; sm.foot(k) = foot;
  end
end

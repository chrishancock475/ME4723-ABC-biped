function physics_8dof_sim(mode, ov)
% PHYSICS_8DOF_SIM  3D rigid-body physics check of the Team ABC biped with HIP-ROLL + ANKLE-ROLL servos
% (8 DOF). Earlier studies: physics_tipover_sim.m (4 DOF, frozen in cad/4dof) and physics_6dof_sim.m
% (hip roll only: tips during the weight shift because rigid feet rock onto their edges).
%
% 8-DOF layout modelled here:
%  - Hip roll: each leg hangs from a roll bracket that turns about a fore-aft axis directly above its
%    foot, at hip-pitch height. The bracket carries the hip-pitch servo; the roll servo is on the chassis.
%  - Ankle roll: each foot is a separate part, turning about a fore-aft axis 30 mm above the sole on the
%    foot centre line; the ankle servo sits on the shin just above it.
%  - Each ankle rolls opposite to its hip (gamma = -rho), so both feet stay parallel to the torso:
%    with both feet on the floor the legs form a parallelogram and the torso SLIDES sideways, level,
%    over the stance foot. The feet are the 4-DOF rocker soles (25 mm wide) without the inward tabs.
%  - Pitch gait: Gait B with a long double support (results_6dof: step 50 mm, single-support roll
%    +-15 mm, double support 40% of each step).
%  - Masses: ABS x fill factor on CAD volumes (shin/foot split from a voxel model of the shin STL),
%    kit electronics, servo masses as set below.
% Bodies: 1 torso, 2/3 roll bracket L/R, 4/5 thigh L/R, 6/7 shin L/R, 8/9 foot L/R.
% Joints: q = [hip pitch L, knee L, hip pitch R, knee R, hip roll L, hip roll R, ankle roll L, ankle roll R]
%
% mode: 'sanity' | 'nominal' | 'report' (3 controllers) | 'all' (report + every test)
if nargin < 1, mode = 'all'; end
here = fileparts(mfilename('fullpath'));
base = struct('dt', 4e-5, 'Tstep', 2.0, 'mu', 0.5, 'rollDeg', 0, 'pitchDeg', 0, 'cycles', 4, ...
              'push', [], 'log', true, 'tStopAfter', inf, 'kA', 3e9, 'alpha', 20, 'vEps', 0.003, ...
              'ctrlK', 1, 'ctrlTau', 0.03, 'ctrlMode', 'none', 'ctrlKd', 0, ...
              'gaitDir', 'results_6dof', 'fill', 0.70, ...
              'rollServoMass', 0.013, 'ankleServoMass', 0.013, 'bracketMass', 0.008, 'ankleBracketMass', 0.004, ...
              'xr', 0.04345, 'ankleH', 0.030, 'comTarget', -0.001, 'shiftDeg', NaN, 'tag', '8dof');
if nargin > 1, f = fieldnames(ov); for j = 1:numel(f), base.(f{j}) = ov.(f{j}); end, end
outDir = fullfile(here, 'results_physics', base.tag); if ~exist(outDir, 'dir'), mkdir(outDir); end
Mdl = buildModel(here, base);
gait = loadGait(here, Mdl, base);
fid = fopen(fullfile(outDir, 'physics_summary.txt'), 'w'); cleanup = onCleanup(@() fclose(fid));
say = @(varargin) fprintf_both(fid, varargin{:});
say('Team ABC biped, 8-DOF (hip roll + ankle roll) - 3D physics check (%s)\n', datestr(now, 'yyyy-mm-dd HH:MM'));
say('Gait: %s (step %.0f mm, single-support roll +-%.0f mm, double support %.0f%% of each step)\n', ...
    base.gaitDir, 1e3*gait.step, 1e3*gait.T, 100*gait.TdsS/gait.Ts);
say(['Hip-roll axes over the feet (x = +-%.1f mm) at hip height; ankle-roll axes %.0f mm above the soles.\n' ...
     'Weight shift: hips roll +-%.1f deg, ankles -+%.1f deg, feet stay flat; torso slides %.0f mm each way.\n'], ...
    1e3*base.xr, 1e3*base.ankleH, rad2deg(gait.alpha), rad2deg(gait.alpha), 1e3*gait.shift);
say('Servos: hip roll %.0f g, ankle roll %.0f g each (masses used in this run)\n\n', 1e3*base.rollServoMass, 1e3*base.ankleServoMass);
say('%s\n', Mdl.report);
say('Static check at mid single support (left foot): COM %.1f mm from the stance-foot centre line (sole +-12.5 mm)\n\n', 1e3*gait.comOffset);

if strcmp(mode, 'sanity')
  o = base; o.Tstep = inf; o.cycles = 0; o.push = struct('tau', 0, 'F', [0; 0; 0], 'dur', 0); o.tStopAfter = 3;
  a = simulate(Mdl, gait, o);
  say('Sanity: standing 3 s on the start pose ->\n%s', describe(a));
  return
end
if strcmp(mode, 'quick')
  o = base; o.log = true; r = simulate(Mdl, gait, o);
  say('Quick (%s, Kd %.3f), %.1f s/step:%s', base.ctrlMode, base.ctrlKd, base.Tstep, describe(r));
  return
end
if strcmp(mode, 'nominal')
  r = simulate(Mdl, gait, base);
  say('=== Nominal (%s), %.1f s/step ===\n%s\n', base.ctrlMode, base.Tstep, describe(r));
  plotRun(r, gait, Mdl, outDir, 'nominal'); animate(r, Mdl, fullfile(outDir, 'physics_nominal.gif'));
  return
end
if any(strcmp(mode, {'report', 'all'}))
  runs = {'none', 'Open loop (servos play the gait, no sensor feedback)', 'open_loop'
          'swing', 'IMU pitch correction on the swing leg', 'imu_swing'
          'ff+swing', 'Feedforward torso pitch + IMU swing correction', 'imu_ff'};
  best = ''; bestS = -inf;
  for i = 1:size(runs, 1)
    o = base; o.ctrlMode = runs{i, 1}; r = simulate(Mdl, gait, o);
    say('=== %s, %.1f s/step, %d steps ===\n%s\n', runs{i, 2}, o.Tstep, 2*o.cycles, describe(r));
    plotRun(r, gait, Mdl, outDir, runs{i, 3});
    animate(r, Mdl, fullfile(outDir, ['physics_' runs{i, 3} '.gif']));
    if r.fell, sc = r.tFall; else, sc = 1e3 - 10*max(r.maxRoll, r.maxPitch); end
    if sc > bestS, bestS = sc; best = runs{i, 1}; end
  end
  base.ctrlMode = best;
  say('Controller used for the remaining tests: %s\n\n', best);
  if strcmp(mode, 'report'), return, end
end

%% Speed, friction and floor-slope cases
cases = {
  sprintf('Nominal %.1f s/step', base.Tstep), struct()
  'Slow 3.0 s/step',                 struct('Tstep', 3.0)
  'Brisk 1.6 s/step',                struct('Tstep', 1.6)
  'Fast 1.3 s/step',                 struct('Tstep', 1.3)
  'Slippery floor (friction 0.3)',   struct('mu', 0.3)
  'Very slippery (friction 0.2)',    struct('mu', 0.2)
  'Floor tilted 3 deg sideways',     struct('rollDeg', 3)
  'Floor tilted 5 deg sideways',     struct('rollDeg', 5)
  'Walking 3 deg downhill',          struct('pitchDeg', 3)
  'Walking 3 deg uphill',            struct('pitchDeg', -3)
};
rows = {}; runs = struct('name', {}, 'r', {});
for i = 1:size(cases, 1)
  o = base; f = fieldnames(cases{i, 2});
  for j = 1:numel(f), o.(f{j}) = cases{i, 2}.(f{j}); end
  r = simulate(Mdl, gait, o);
  say('=== %s ===\n%s\n', cases{i, 1}, describe(r));
  rows(end+1, :) = {cases{i, 1}, r.fell, r.maxRoll, r.maxPitch, 1e3*r.dist, r.yawDeg, 1e3*r.slip, r.pk(1), r.pk(2), r.pk(3), r.pk(4)}; %#ok<AGROW>
  runs(end+1) = struct('name', cases{i, 1}, 'r', r); %#ok<AGROW>
end
T = cell2table(rows, 'VariableNames', {'Case', 'Fell', 'Max_side_tilt_deg', 'Max_fore_aft_tilt_deg', ...
  'Distance_mm', 'Heading_drift_deg', 'Foot_slip_mm', 'Peak_hip_pitch_Nm', 'Peak_knee_Nm', 'Peak_hip_roll_Nm', 'Peak_ankle_roll_Nm'});
writetable(T, fullfile(outDir, 'physics_cases.csv'));
say('=== Summary of cases ===\n%s\n', evalc('disp(T)'));
save(fullfile(outDir, 'torques.mat'), 'runs', '-v7.3');
plotCases(runs, outDir);

%% Push recovery: largest 0.1 s push on the torso that does not tip it over
dirs = {'forward', [0 0 1]; 'backward', [0 0 -1]; 'outward (away from stance side)', [1 0 0]; 'inward (toward the lifted foot)', [-1 0 0]};
phases = {'mid single support', gait.tMidSS; 'double support', gait.tMidDS};
prow = {};
for ph = 1:2
  for d = 1:size(dirs, 1)
    lo = 0; hi = 4;
    for it = 1:6
      F = (lo + hi)/2;
      o = base; o.log = false; o.cycles = 3;
      o.push = struct('tau', gait.Tc + phases{ph, 2}, 'F', F*dirs{d, 2}(:), 'dur', 0.1);
      o.tStopAfter = 2.5;
      r = simulate(Mdl, gait, o);
      if r.fell, hi = F; else, lo = F; end
    end
    J = lo*0.1;
    say('Push %-34s in %-18s: survives %.2f N for 0.1 s (impulse %.3f N s = %.0f mm/s body speed change, %.0f%% of body weight)\n', ...
        dirs{d, 1}, phases{ph, 1}, lo, J, 1e3*J/Mdl.M, 100*lo/(Mdl.M*9.81));
    prow(end+1, :) = {phases{ph, 1}, dirs{d, 1}, lo, J, 1e3*J/Mdl.M}; %#ok<AGROW>
  end
end
P = cell2table(prow, 'VariableNames', {'Phase', 'Direction', 'Max_force_N_0p1s', 'Impulse_Ns', 'Body_speed_change_mm_s'});
writetable(P, fullfile(outDir, 'physics_push_limits.csv'));
plotPush(P, Mdl, outDir);
o = base; o.cycles = 3; F = 0.9*P.Max_force_N_0p1s(strcmp(P.Phase, 'mid single support') & startsWith(P.Direction, 'inward'));
o.push = struct('tau', gait.Tc + gait.tMidSS, 'F', [-F; 0; 0], 'dur', 0.1);
rp = simulate(Mdl, gait, o);
plotRun(rp, gait, Mdl, outDir, 'push_inward'); animate(rp, Mdl, fullfile(outDir, 'physics_push_inward.gif'));
say('\nIllustrative run: %.2f N inward push for 0.1 s in mid single support ->\n%s', F, describe(rp));
say('Done.\n');
end

%% ======================================================================================
function fprintf_both(fid, varargin), fprintf(varargin{:}); fprintf(fid, varargin{:}); end

function s = describe(r)
  if r.fell, st = sprintf('FELL at t = %.2f s (%s)', r.tFall, r.fallWhy); else, st = 'stayed up'; end
  s = sprintf(['  %s. Max torso tilt: sideways %.1f deg, fore-aft %.1f deg. Walked %.0f mm, heading drift %.1f deg, ' ...
               'foot slip %.1f mm.\n  Servo torque (walking part): peak hip pitch %.3f, knee %.3f, hip roll %.3f, ankle roll %.3f N m; ' ...
               'RMS %.3f / %.3f / %.3f / %.3f N m. Peak speed hip roll %.0f deg/s.\n'], ...
      st, r.maxRoll, r.maxPitch, 1e3*r.dist, r.yawDeg, 1e3*r.slip, r.pk, r.rms, r.rollSpeed);
end

%% ---------------------------------- model --------------------------------------------
function Mdl = buildModel(here, o)
  txt = fileread(fullfile(here, 'cad', 'assembly_transforms.json'), 'Encoding', 'UTF-8');
  asm = jsondecode(txt(txt ~= char(65279)));
  names = {asm.name};
  cmp = @(n) asm(strcmp(names, n));
  tfC = @(c) struct('R', reshape(c.rot, 3, 3), 'p', c.pos(:));
  tfI = @(p) struct('R', eye(3), 'p', p(:));
  tfF = @(p) struct('R', diag([1 -1 -1]), 'p', p(:));
  np = fullfile(here, 'cad', 'new_parts'); tp = fullfile(here, 'cad', 'team_parts');
  rho = 1040; mServo = 0.013;
  mCh = 66.28e-6*rho*0.75; mTh = 19.52e-6*rho*0.85;
  H0 = [687.9; 910.61; 1303.13]; K0 = [687.9; 810.61; 1300.36];
  hs = tfC(cmp('ServoMotor 2-6')); TS = stlread(fullfile(tp, 'micro_servo.STL'));
  sc = mean(hs.R*TS.Points' + hs.p, 2);
  Ry = [0 0 1; 0 1 0; -1 0 0];
  servoAt = @(tgt) struct('R', Ry*hs.R, 'p', tgt - Ry*sc + Ry*hs.p);   % servo turned so its shaft runs fore-aft
  % body: 1 torso, 2/3 roll bracket, 4/5 thigh, 6/7 shin, 8/9 foot  (shin/foot: voxel split below)
  parts = {
    1, fullfile(np, 'chassis_revB.stl'),            tfC(cmp('arduino chassis-1')),             mCh,   'chassis rev B'
    1, fullfile(np, 'arduino_motor_carrier.STL'),   tfF([687.9 886.1 1303.2]),                 0.035, 'Motor Carrier'
    1, fullfile(np, 'arduino_nano33iot.STL'),       tfF([687.4 899.5 1303.2]),                 0.005, 'Nano 33 IoT'
    1, fullfile(np, 'kit_18650.STL'),               tfI([687.9 857.1 1303.2]),                 0.048, '18650 + holder'
    1, fullfile(tp, 'micro_servo.STL'),             servoAt(H0 + [1e3*o.xr; 0; 24]),           o.rollServoMass, 'hip-roll servo L'
    1, fullfile(tp, 'micro_servo.STL'),             servoAt(H0 + [-1e3*o.xr; 0; 24]),          o.rollServoMass, 'hip-roll servo R'
    2, fullfile(tp, 'micro_servo.STL'),             tfC(cmp('ServoMotor 2-6')),                mServo, 'hip-pitch servo L'
    3, fullfile(tp, 'micro_servo.STL'),             tfC(cmp('ServoMotor 2-2')),                mServo, 'hip-pitch servo R'
    4, fullfile(np, 'thigh_opt.STL'),               tfC(cmp('thigh linkage-2')),               mTh,   'thigh L'
    4, fullfile(tp, 'micro_servo.STL'),             tfC(cmp('ServoMotor 2-5')),                mServo, 'knee servo L'
    5, fullfile(np, 'thigh_opt.STL'),               tfC(cmp('thigh linkage-1')),               mTh,   'thigh R'
    5, fullfile(tp, 'micro_servo.STL'),             tfC(cmp('ServoMotor 2-3')),                mServo, 'knee servo R'
  };
  nb = 9; np_ = size(parts, 1);
  partCom = zeros(3, 0); partM = zeros(1, 0); partI = zeros(3, 3, 0); bodyOf = zeros(1, 0);
  mesh = struct('V', {}, 'F', {}, 'body', {});
  rep = sprintf('%-24s %7s   COM relative to the hip axis [mm]\n', 'Part', 'mass g');
  for i = 1:np_
    TR = stlread(parts{i, 2});
    V = (parts{i, 3}.R*TR.Points' + parts{i, 3}.p)'; F = TR.ConnectivityList;
    [vol, com, Iu] = meshProps(V/1000, F);
    m = parts{i, 4};
    [partCom, partM, partI, bodyOf] = addPartF(partCom, partM, partI, bodyOf, parts{i, 1}, m, com, m/vol*Iu);
    rep = [rep sprintf('%-24s %7.1f   (%.1f, %.1f, %.1f)\n', parts{i, 5}, 1e3*m, 1e3*com(:) - H0)]; %#ok<AGROW>
    [Fr, Vr] = reducepatch(F, V/1000, min(1, 600/size(F, 1)));
    mesh(end+1) = struct('V', (Vr' - H0/1000), 'F', Fr, 'body', parts{i, 1}); %#ok<AGROW>
  end
  % ---- shins: drop the tab, split into shin (above the ankle axis) and foot (below), mass from voxels ----
  shinNames = {'shin and foot linkage ch2-2', 'shin and foot linkage ch2-1'};
  Mdl.footRaw = cell(1, 2); Mdl.footA = cell(1, 2);
  for L = 1:2
    tf = tfC(cmp(shinNames{L}));
    TR = stlread(fullfile(np, 'shin_ch5_fillets.stl'));
    V = (tf.R*TR.Points' + tf.p)'; F = TR.ConnectivityList;
    ybot = min(V(:, 2)); nearFloor = V(:, 2) < ybot + 9; far = abs(V(:, 3) - H0(3)) > 30;
    xc0 = median(V(nearFloor & far, 1)); inward = -sign(xc0 - H0(1));
    yA = ybot + 1e3*o.ankleH;                                       % ankle axis height [mm]
    [vc, hv] = voxelCentres(V, F, 1.0);                            % voxel centres inside the shin [mm]
    isTab = vc(:, 2) < ybot + 9 & inward*(vc(:, 1) - xc0) > 12.6;
    vc = vc(~isTab, :);
    isFoot = vc(:, 2) < yA;
    dens = rho*o.fill*1e-9;                                         % kg per mm^3
    for part = 1:2
      if part == 1, sel = ~isFoot; b = 5 + L; nm = 'shin (no tab)'; else, sel = isFoot; b = 7 + L; nm = 'foot (sole, no tab)'; end
      P = vc(sel, :)/1000; m = nnz(sel)*hv^3*dens; c = mean(P, 1); r = P - c;
      I = (m/size(P, 1))*[sum(r(:, 2).^2 + r(:, 3).^2) -sum(r(:, 1).*r(:, 2)) -sum(r(:, 1).*r(:, 3));
                          -sum(r(:, 1).*r(:, 2)) sum(r(:, 1).^2 + r(:, 3).^2) -sum(r(:, 2).*r(:, 3));
                          -sum(r(:, 1).*r(:, 3)) -sum(r(:, 2).*r(:, 3)) sum(r(:, 1).^2 + r(:, 2).^2)];
      [partCom, partM, partI, bodyOf] = addPartF(partCom, partM, partI, bodyOf, b, m, c, I);
      rep = [rep sprintf('%-24s %7.1f   (%.1f, %.1f, %.1f)\n', sprintf('%s %s', nm, char('L' + 6*(L == 2))), 1e3*m, 1e3*c(:) - H0)]; %#ok<AGROW>
    end
    % ankle servo (on the shin, just above the axis) and ankle bracket (on the foot)
    [partCom, partM, partI, bodyOf] = addPartF(partCom, partM, partI, bodyOf, 5 + L, o.ankleServoMass, [xc0; yA + 14; H0(3) + 8]/1000, zeros(3));
    [partCom, partM, partI, bodyOf] = addPartF(partCom, partM, partI, bodyOf, 7 + L, o.ankleBracketMass, [xc0; yA - 6; H0(3)]/1000, zeros(3));
    % drawing meshes, split at the ankle
    [Vt, Ft] = dropTabMesh(V, F, ybot, xc0, inward);
    [Fr, Vr] = reducepatch(Ft, Vt/1000, min(1, 900/size(Ft, 1)));
    footFace = all(reshape(Vr(Fr, 2) < yA/1000, [], 3), 2);
    mesh(end+1) = struct('V', (Vr' - H0/1000), 'F', Fr(~footFace, :), 'body', 5 + L); %#ok<AGROW>
    mesh(end+1) = struct('V', (Vr' - H0/1000), 'F', Fr(footFace, :), 'body', 7 + L); %#ok<AGROW>
    % foot contact points: downward faces below the ankle, snapped onto the 200 mm rocker arc
    [pts, A] = sampleDown(Vt/1000, Ft, 0.0025);
    keep = pts(:, 2) < yA/1000 - 0.002; pts = pts(keep, :); A = A(keep);
    ctr = (tf.R*[0; 0; 200] + tf.p)/1000; yc = ctr(2); zc = ctr(3); Rf = 0.200;
    dr = hypot(pts(:, 2) - yc, pts(:, 3) - zc); on = abs(dr - Rf) < 0.0012 & pts(:, 2) < yc;
    pts(on, 2) = yc + (pts(on, 2) - yc).*Rf./dr(on); pts(on, 3) = zc + (pts(on, 3) - zc).*Rf./dr(on);
    Mdl.foot{L} = pts' - H0/1000; Mdl.footA{L} = A';
    Mdl.footArc{L} = Rf*atan2(pts(:, 3) - zc, -(pts(:, 2) - yc))';
    Mdl.footX0(L) = (xc0 - H0(1))/1000; Mdl.footYb(L) = (ybot - H0(2))/1000;
    Mdl.ankle{L} = [(xc0 - H0(1))/1000; (yA - H0(2))/1000; 0];
  end
  extra = {1, 0.030, [687.9; 893; 1303.2], 'regulator etc.'
           2, o.bracketMass, H0 + [1e3*o.xr; -4; 0], 'hip-roll bracket L'
           3, o.bracketMass, H0 + [-1e3*o.xr; -4; 0], 'hip-roll bracket R'};
  for i = 1:size(extra, 1)
    [partCom, partM, partI, bodyOf] = addPartF(partCom, partM, partI, bodyOf, extra{i, 1}, extra{i, 2}, extra{i, 3}/1000, zeros(3));
    rep = [rep sprintf('%-24s %7.1f   (%.1f, %.1f, %.1f)\n', extra{i, 4}, 1e3*extra{i, 2}, extra{i, 3} - H0)]; %#ok<AGROW>
  end
  rep = [rep sprintf('%-24s %7.1f each (on the shin, above the ankle axis); ankle brackets %.0f g each (on the foot)\n', 'ankle-roll servos', 1e3*o.ankleServoMass, 1e3*o.ankleBracketMass)];
  mB = zeros(1, nb); S1 = zeros(3, nb); S2 = zeros(3, 3, nb);
  for b = 1:nb
    k = bodyOf == b; m = sum(partM(k)); c = partCom(:, k)*partM(k)'/m; I = zeros(3);
    for j = find(k)
      r = partCom(:, j) - c; I = I + partI(:, :, j) + partM(j)*(r'*r*eye(3) - r*r');
    end
    mB(b) = m; S1(:, b) = c - H0/1000; S2(:, :, b) = I;
  end
  M = sum(mB);
  rep = [rep sprintf('Body masses [g]: torso %.1f, hip-roll brackets %.1f, thighs %.1f, shins %.1f, feet %.1f (each); total %.1f g\n', ...
    1e3*mB(1), 1e3*mB(2), 1e3*mB(4), 1e3*mB(6), 1e3*mB(8), 1e3*M)];
  rep = [rep sprintf('Foot contact points: %d / %d\n', size(Mdl.foot{1}, 2), size(Mdl.foot{2}, 2))];
  hv = [];
  for i = find(cell2mat(parts(:, 1)) == 1)'
    TR = stlread(parts{i, 2}); V = (parts{i, 3}.R*TR.Points' + parts{i, 3}.p)'/1000; hv = [hv; V]; %#ok<AGROW>
  end
  hv = hv(unique(convhull(hv)), :);
  Mdl.hull = hv' - H0/1000;
  Mdl.m = mB; Mdl.M = M; Mdl.c0 = S1; Mdl.I0 = S2; Mdl.K = [0; (K0(2:3) - H0(2:3))/1000]; Mdl.mesh = mesh;
  Mdl.A = {[o.xr; 0; 0], [-o.xr; 0; 0]};
  Mdl.H0 = H0/1000; Mdl.report = rep;
  Mdl.q1cad = atan2(K0(3) - H0(3), H0(2) - K0(2));
  Mdl.q2cad = atan2(-0.00839965548456324, 0.999964722271611) - Mdl.q1cad;
end

function [pc, pm, pI, bo] = addPartF(pc, pm, pI, bo, b, m, c, I)
  pc = [pc c(:)]; pm = [pm m]; pI = cat(3, pI, I); bo = [bo b];
end

function [Vt, Ft] = dropTabMesh(V, F, ybot, xc0, inward)
  tab = V(:, 2) < ybot + 9 & inward*(V(:, 1) - xc0) > 12.6;
  keep = ~any(tab(F), 2); Ft = F(keep, :);
  used = unique(Ft(:)); map = zeros(size(V, 1), 1); map(used) = 1:numel(used);
  Vt = V(used, :); Ft = map(Ft);
end

function [vc, h] = voxelCentres(P, T, h)
% centres [mm] of h-sized voxels inside a closed triangle mesh (ray casting along x)
  lo = floor(min(P)/h)*h - h; hi = ceil(max(P)/h)*h + h;
  gx = lo(1)+h/2:h:hi(1); gy = lo(2)+h/2:h:hi(2); gz = lo(3)+h/2:h:hi(3);
  A = P(T(:, 1), :); B = P(T(:, 2), :); C = P(T(:, 3), :);
  d = (B(:, 2)-A(:, 2)).*(C(:, 3)-A(:, 3)) - (C(:, 2)-A(:, 2)).*(B(:, 3)-A(:, 3));
  vc = zeros(0, 3);
  for j = 1:numel(gy)
    y = gy(j) + 1e-7;
    cand = min([A(:, 2) B(:, 2) C(:, 2)], [], 2) <= y & max([A(:, 2) B(:, 2) C(:, 2)], [], 2) >= y & abs(d) > 1e-12;
    if ~any(cand), continue, end
    Ac = A(cand, :); Bc = B(cand, :); Cc = C(cand, :); dc = d(cand);
    for k = 1:numel(gz)
      z = gz(k) + 2e-7;
      l1 = ((Bc(:, 2)-y).*(Cc(:, 3)-z) - (Cc(:, 2)-y).*(Bc(:, 3)-z))./dc;
      l2 = ((Cc(:, 2)-y).*(Ac(:, 3)-z) - (Ac(:, 2)-y).*(Cc(:, 3)-z))./dc;
      l3 = 1 - l1 - l2; hit = l1 >= 0 & l2 >= 0 & l3 >= 0;
      if ~any(hit), continue, end
      xs = uniquetol(sort(l1(hit).*Ac(hit, 1) + l2(hit).*Bc(hit, 1) + l3(hit).*Cc(hit, 1)), 1e-6);
      for q = 1:2:numel(xs)-1
        xi = gx(gx > xs(q) & gx < xs(q+1))';
        vc = [vc; xi repmat([gy(j) gz(k)], numel(xi), 1)]; %#ok<AGROW>
      end
    end
  end
end

function [V, com, Ic] = meshProps(P, F)
  a = P(F(:, 1), :); b = P(F(:, 2), :); c = P(F(:, 3), :);
  v = dot(a, cross(b, c, 2), 2)/6; V = sum(v);
  com = sum(v.*(a + b + c)/4, 1)/V;
  s = a + b + c; C = zeros(3);
  for i = 1:3, for j = 1:3
    C(i, j) = sum(v.*(a(:, i).*a(:, j) + b(:, i).*b(:, j) + c(:, i).*c(:, j) + s(:, i).*s(:, j)))/20;
  end, end
  if V < 0, V = -V; C = -C; end
  Cc = C - V*(com'*com);
  Ic = trace(Cc)*eye(3) - Cc;
end

function [pts, A] = sampleDown(P, F, h)
  a = P(F(:, 1), :); b = P(F(:, 2), :); c = P(F(:, 3), :);
  n = cross(b - a, c - a, 2); ar = vecnorm(n, 2, 2)/2; nu = n./max(2*ar, eps);
  sel = find(nu(:, 2) < -0.2 & ar > 0);
  pts = []; A = [];
  for t = sel'
    e = max([norm(b(t, :) - a(t, :)), norm(c(t, :) - a(t, :)), norm(c(t, :) - b(t, :))]);
    k = max(1, ceil(e/h));
    [I, J] = meshgrid(0:k-1); I = I(:); J = J(:);
    up = I + J <= k - 1; dn = I + J <= k - 2;
    u = [(I(up) + 1/3); (I(dn) + 2/3)]/k; w = [(J(up) + 1/3); (J(dn) + 2/3)]/k;
    pts = [pts; a(t, :) + u*(b(t, :) - a(t, :)) + w*(c(t, :) - a(t, :))]; %#ok<AGROW>
    A = [A; repmat(ar(t)/k^2, numel(u), 1)]; %#ok<AGROW>
  end
  [~, ~, g] = unique(round(pts/h), 'rows');
  Aw = accumarray(g, A); P2 = [accumarray(g, A.*pts(:, 1)) accumarray(g, A.*pts(:, 2)) accumarray(g, A.*pts(:, 3))]./Aw;
  pts = P2; A = Aw;
end

%% ---------------------------------- gait ---------------------------------------------
function G = loadGait(here, Mdl, o)
  J = jsondecode(fileread(fullfile(here, o.gaitDir, 'viewer_data.json')));
  cols = J.cols; D = J.data; col = @(n) D(:, strcmp(cols, n));
  Q = deg2rad([col('qLh') col('qLk') col('qRh') col('qRk')]);
  Tc = J.params.Tc; N = size(Q, 1);
  Cf = fft(Q)/N; k = [0:N/2-1, 0, -N/2+1:-1]';
  Ng = round(Tc/5e-4); tg = (0:Ng)'*Tc/Ng;
  E = exp(1i*2*pi*tg*k'/Tc);
  q = real(E*Cf); qd = real(E*(Cf.*(1i*2*pi*k/Tc)));
  cad = [Mdl.q1cad Mdl.q2cad Mdl.q1cad Mdl.q2cad];
  G.tg = tg; G.Tc = Tc; G.dtg = Tc/Ng;
  Ts = Tc/2; Sst = J.params.step; e = J.params.e;
  TdsS = Ts*e/Sst; G.step = Sst; G.T = (Sst - e)/2; G.TdsS = TdsS; G.Ts = Ts;
  G.tMidDS = TdsS/2; G.tMidSS = TdsS + (Ts - TdsS)/2;
  G.supp = col('supp'); G.tdata = col('t');
  th = [-(q - cad) zeros(numel(tg), 4)]; thd = [-qd zeros(numel(tg), 4)];
  [~, iMid] = min(abs(tg - G.tMidSS));
  if isnan(o.shiftDeg)
    alpha = fzero(@(a) comOffset(Mdl, th(iMid, 1:4), a) - o.comTarget, [0 deg2rad(30)]);
  else, alpha = deg2rad(o.shiftDeg); end
  G.alpha = alpha; G.comOffset = comOffset(Mdl, th(iMid, 1:4), alpha);
  G.shift = abs(legPoint(Mdl, 1, 8, Mdl.ankle{1}, [th(iMid, 1:4) -alpha -alpha alpha alpha]) - Mdl.ankle{1}); G.shift = G.shift(1);
  for i = 1:numel(tg)
    [r, rd] = rollAt(tg(i), Ts, TdsS, alpha); th(i, 5:8) = [r r -r -r]; thd(i, 5:8) = [rd rd -rd -rd];
  end
  G.th = th; G.thd = thd;
  m = Mdl.m; ct = Mdl.c0(:, 1); Aa = m(1)*ct(2); Bb = m(1)*ct(3); Lz = zeros(numel(tg), 1);
  for i = 1:20:numel(tg)
    C = config(th(i, :), zeros(1, 8), Mdl); Lz(i) = m(2:end)*C.d(3, 2:end)';
  end
  idx = 1:20:numel(tg); Lz = interp1(tg(idx), Lz(idx), tg, 'pchip');
  ph = zeros(size(Lz));
  for it = 1:8, ff = Aa*sin(ph) + Bb*cos(ph) + Lz; ph = ph - ff./(Aa*cos(ph) - Bb*sin(ph)); end
  ph = max(min(ph, deg2rad(60)), -deg2rad(60));
  G.phiFF = ph; d = gradient([ph; ph(2)], G.dtg); G.phiFFd = d(1:end-1);
end

function [r, rd] = rollAt(tau, Ts, TdsS, alpha)
  step = floor(tau/Ts); tl = tau - step*Ts;
  new = -alpha*(1 - 2*mod(step, 2)); old = -new;
  if tl < TdsS
    u = tl/TdsS; s = 10*u^3 - 15*u^4 + 6*u^5; sd = (30*u^2 - 60*u^3 + 30*u^4)/TdsS;
    r = old + (new - old)*s; rd = (new - old)*sd;
  else, r = new; rd = 0; end
end

function off = comOffset(Mdl, th4, alpha)
% sideways distance [m] COM - left-foot centre line, legs rolled -alpha at the hips and +alpha at the ankles
  q = [th4 -alpha -alpha alpha alpha];
  C = config(q, zeros(1, 8), Mdl);
  footC = legPoint(Mdl, 1, 8, [Mdl.footX0(1); Mdl.footYb(1); 0], q);
  off = C.cT(1) - footC(1);
end

function [p, pd] = ffAt(G, tau)
  x = mod(tau, G.Tc)/G.dtg; i = floor(x); f = x - i; i = min(i, numel(G.tg) - 2) + 1;
  p = G.phiFF(i)*(1 - f) + G.phiFF(i + 1)*f; pd = G.phiFFd(i)*(1 - f) + G.phiFFd(i + 1)*f;
end

function [th, thd] = gaitAt(G, tau)
  x = mod(tau, G.Tc)/G.dtg; i = floor(x); f = x - i; i = min(i, numel(G.tg) - 2) + 1;
  th = G.th(i, :)*(1 - f) + G.th(i + 1, :)*f;
  thd = G.thd(i, :)*(1 - f) + G.thd(i + 1, :)*f;
end

function [th, thd] = command(G, tau, s, o)
  [th, thd] = gaitAt(G, tau); thd = thd*s;
  if strcmp(o.ctrlMode, 'ff+swing')
    [p, pd] = ffAt(G, tau); th([1 3]) = th([1 3]) - p; thd([1 3]) = thd([1 3]) - pd*s;
  end
end

%% ---------------------------------- kinematics ---------------------------------------
function x = legPoint(Mdl, L, b, p, q)
% torso-frame position of point(s) p (CAD coords relative to the hip, 3xN) on body b of leg L
  A = Mdl.A{L}; th_h = q(2*L - 1); th_s = th_h + q(2*L); rho = q(4 + L); gam = q(6 + L);
  switch b
    case {2, 3}, u = p;
    case {4, 5}, u = rotX(th_h)*p;
    case {6, 7}, u = rotX(th_h)*Mdl.K + rotX(th_s)*(p - Mdl.K);
    case {8, 9}, Pa = Mdl.ankle{L}; u = rotX(th_h)*Mdl.K + rotX(th_s)*(Pa - Mdl.K + rotZ(gam)*(p - Pa));
  end
  x = A + rotZ(rho)*(u - A);
end

function C = config(q, qd, Mdl)
  m = Mdl.m; M = Mdl.M; c0 = Mdl.c0; I0 = Mdl.I0; K = Mdl.K;
  nb = 9; d = zeros(3, nb); dd = zeros(3, nb); Ib = I0; wrel = zeros(3, nb);
  d(:, 1) = c0(:, 1);
  ex = [1; 0; 0]; ez = [0; 0; 1];
  for L = 1:2
    A = Mdl.A{L}; th_h = q(2*L - 1); th_s = th_h + q(2*L); rho = q(4 + L); gam = q(6 + L);
    dh = qd(2*L - 1); ds = dh + qd(2*L); dr = qd(4 + L); dg = qd(6 + L);
    Rz = rotZ(rho); Rh = rotX(th_h); Rs = rotX(th_s); Rg = rotZ(gam); Pa = Mdl.ankle{L};
    % hip-roll bracket
    b = 1 + L; x = A + Rz*(c0(:, b) - A);
    d(:, b) = x; dd(:, b) = dr*cross(ez, x - A); Ib(:, :, b) = Rz*I0(:, :, b)*Rz'; wrel(:, b) = dr*ez;
    % thigh
    b = 3 + L; u = Rh*c0(:, b); ud = dh*exc(u); x = A + Rz*(u - A);
    d(:, b) = x; dd(:, b) = dr*cross(ez, x - A) + Rz*ud; Ib(:, :, b) = (Rz*Rh)*I0(:, :, b)*(Rz*Rh)'; wrel(:, b) = dr*ez + dh*(Rz*ex);
    % shin
    b = 5 + L; kp = Rh*K; r = Rs*(c0(:, b) - K); u = kp + r; ud = dh*exc(kp) + ds*exc(r); x = A + Rz*(u - A);
    d(:, b) = x; dd(:, b) = dr*cross(ez, x - A) + Rz*ud; Ib(:, :, b) = (Rz*Rs)*I0(:, :, b)*(Rz*Rs)'; wrel(:, b) = dr*ez + ds*(Rz*ex);
    % foot
    b = 7 + L; ra = Rs*(Pa - K); rf = Rs*(Rg*(c0(:, b) - Pa)); u = kp + ra + rf;
    ud = dh*exc(kp) + ds*exc(ra + rf) + Rs*(dg*cross(ez, Rg*(c0(:, b) - Pa)));
    x = A + Rz*(u - A);
    d(:, b) = x; dd(:, b) = dr*cross(ez, x - A) + Rz*ud; Rb = Rz*Rs*Rg; Ib(:, :, b) = Rb*I0(:, :, b)*Rb';
    wrel(:, b) = dr*ez + ds*(Rz*ex) + dg*(Rz*Rs*ez);
    % foot contact points
    P = Mdl.foot{L}; rf = Rs*(Rg*(P - Pa)); u = kp + ra + rf;
    ud = dh*exc(kp) + ds*exc(ra + rf) + Rs*(dg*[-(Rg(2, :)*(P - Pa)); Rg(1, :)*(P - Pa); zeros(1, size(P, 2))]);
    x = A + Rz*(u - A);
    C.s{L} = x; C.sd{L} = dr*[-(x(2, :) - A(2)); (x(1, :) - A(1)); zeros(1, size(x, 2))] + Rz*ud;
  end
  cT = d*m'/M; cTd = dd*m'/M;
  Ic = zeros(3); h = zeros(3, 1);
  for b = 1:nb
    r = d(:, b) - cT; Ic = Ic + Ib(:, :, b) + m(b)*(r'*r*eye(3) - r*r');
    h = h + Ib(:, :, b)*wrel(:, b) + m(b)*cross(r, dd(:, b) - cTd);
  end
  C.d = d; C.cT = cT; C.cTd = cTd; C.Ic = Ic; C.h = h; C.Ib = Ib; C.wrel = wrel;
end

function phi = eqPitch(C, m)
  Y = m*C.d(2, :)'; Z = m*C.d(3, :)'; phi = atan(-Z/Y);
end

%% ---------------------------------- simulation ---------------------------------------
function S = simulate(Mdl, G, o)
  dt = o.dt; sf = 1.6/o.Tstep; T0 = 0.5; Tr = 1.0;
  tauEnd = o.cycles*G.Tc;
  tauOf = @(t) tauWarp(t, T0, Tr, sf);
  tEnd = T0 + Tr + (tauEnd - sf*Tr/2)/sf;
  if ~isempty(o.push), tPush = T0 + Tr + (o.push.tau - sf*Tr/2)/sf; tEnd = min(tEnd, tPush + o.tStopAfter); else, tPush = inf; end
  if sf == 0, tPush = T0 + 0.5; tEnd = T0 + o.tStopAfter; end
  n = round(tEnd/dt);
  gr = deg2rad(o.rollDeg); gp = deg2rad(o.pitchDeg);
  gvec = 9.81*(rotZ(-gr)*rotX(gp)*[0; -1; 0]);
  kA = o.kA; alpha = o.alpha; mu = o.mu; vEps = o.vEps; M = Mdl.M; Ar = Mdl.footA; nb = 9;
  [th, ~] = command(G, 0, 0, o); thd = zeros(1, 8);
  C = config(th, thd, Mdl);
  R = rotX(eqPitch(C, Mdl.m));
  ymin = min(R(2, :)*([C.s{1} C.s{2}] - C.cT));
  c = [0; -ymin; 0]; v = zeros(3, 1); Lw = zeros(3, 1);
  usesFF = strcmp(o.ctrlMode, 'ff+swing');
  swingFB = any(strcmp(o.ctrlMode, {'swing', 'ff+swing'})) && o.ctrlK ~= 0;
  every = max(1, round(1e-3/dt)); nl = floor(n/every) + 1; li = 0;
  if o.log
    Lg.t = zeros(nl, 1); Lg.c = zeros(3, nl); Lg.R = zeros(3, 3, nl); Lg.th = zeros(nl, 8); Lg.thd = zeros(nl, 8); Lg.cT = zeros(3, nl);
    Lg.rb = zeros(3, nb, nl); Lg.Hb = zeros(3, nb, nl); Lg.F = zeros(3, 2, nl); Lg.Mo = zeros(3, 2, nl);
    Lg.cop = nan(3, nl); Lg.tau = zeros(nl, 1); Lg.arc = nan(nl, 2);
  end
  S.fell = false; S.tFall = nan; S.fallWhy = ''; maxRoll = 0; maxPitch = 0; slip = 0; hull = Mdl.hull; w = zeros(3, 1);
  phiF = 0; pdF = 0; corr = 0;
  for k = 0:n
    t = k*dt; [tau, s] = tauOf(t);
    [th, thd] = command(G, tau, s, o);
    if swingFB
      phi = atan2(R(3, 2), R(2, 2));
      if usesFF, phi = phi - ffAt(G, tau); end
      dphiF = (phi - phiF)/o.ctrlTau; phiF = phiF + dt*dphiF;
      [wgt, dwgt, j] = swingWeight(G, tau); dwgt = dwgt*s;
      if j > 0, th(j) = th(j) - o.ctrlK*wgt*phiF; thd(j) = thd(j) - o.ctrlK*(wgt*dphiF + dwgt*phiF); end
    end
    if o.ctrlKd ~= 0
      % pitch-rate damping: both hip-pitch servos tilt the torso against the measured (lagged) rocking rate
      % IMU rate filter (30 ms) then servo response (30 ms first-order lag)
      pr = w(1); pdF = pdF + dt*(pr - pdF)/o.ctrlTau;
      dcorr = (o.ctrlKd*pdF - corr)/o.ctrlTau; corr = corr + dt*dcorr;
      th([1 3]) = th([1 3]) + corr; thd([1 3]) = thd([1 3]) + dcorr;
    end
    C = config(th, thd, Mdl);
    wT = C.Ic\(R'*Lw - C.h); w = R*wT;
    Ftot = M*gvec; Mtot = zeros(3, 1); Ff = zeros(3, 2); Mo = zeros(3, 2); slipV = 0; slipW = 0; arcNow = [nan nan];
    for L = 1:2
      rel = R*(C.s{L} - C.cT); X = c + rel;
      act = X(2, :) < 0;
      if ~any(act), continue, end
      ra = rel(:, act); Xa = X(:, act);
      Xd = v + cross(repmat(w, 1, size(ra, 2)), ra) + R*(C.sd{L}(:, act) - C.cTd);
      pen = -Xa(2, :);
      Fn = kA*Ar{L}(act).*pen.*(1 - alpha*Xd(2, :)); Fn = max(Fn, 0);
      vt = Xd([1 3], :); sp = sqrt(sum(vt.^2, 1));
      Ft = -mu*Fn.*vt./sqrt(sp.^2 + vEps^2);
      F = [Ft(1, :); Fn; Ft(2, :)];
      Fs = sum(F, 2); Ftot = Ftot + Fs; Mtot = Mtot + sum(cross(ra, F), 2);
      Ff(:, L) = Fs; Mo(:, L) = sum(cross(Xa, F), 2);
      if o.log && mod(k, every) == 0 && sum(Fn) > 0.05, arcNow(L) = sum(Fn.*Mdl.footArc{L}(act))/sum(Fn); end
      slipV = slipV + sum(Fn.*sp); slipW = slipW + sum(Fn);
    end
    if t >= tPush && t < tPush + o.push.dur
      pp = R*(Mdl.c0(:, 1) - C.cT); Ftot = Ftot + o.push.F; Mtot = Mtot + cross(pp, o.push.F);
    end
    if slipW > 0, slip = slip + dt*slipV/slipW; end
    if mod(k, every) == 0
      up = R(:, 2); roll = rad2deg(atan2(up(1), up(2))); pitch = rad2deg(atan2(up(3), up(2)));
      if t > T0, maxRoll = max(maxRoll, abs(roll)); maxPitch = max(maxPitch, abs(pitch)); end
      if o.log
        li = li + 1; Lg.t(li) = t; Lg.c(:, li) = c; Lg.R(:, :, li) = R; Lg.th(li, :) = th; Lg.thd(li, :) = thd; Lg.cT(:, li) = C.cT; Lg.tau(li) = tau;
        Lg.rb(:, :, li) = c + R*(C.d - C.cT);
        for b = 1:nb, Lg.Hb(:, b, li) = R*(C.Ib(:, :, b)*(wT + C.wrel(:, b))); end
        Lg.F(:, :, li) = Ff; Lg.Mo(:, :, li) = Mo; Lg.arc(li, :) = arcNow;
        Fy = Ff(2, 1) + Ff(2, 2);
        if Fy > 0.05, Lg.cop(:, li) = [(Mo(3, 1) + Mo(3, 2))/Fy; 0; -(Mo(1, 1) + Mo(1, 2))/Fy]; end
      end
      tilt = acosd(min(1, R(2, 2)));
      hy = c(2) + R(2, :)*(hull - C.cT);
      if k == 0, c0y = c(2); end
      if tilt > 80 || min(hy) < 0.002 || c(2) < c0y - 0.030
        S.fell = true; S.tFall = t;
        side = ternary(abs(roll) > abs(pitch), 'sideways', 'fore-aft');
        if min(hy) < 0.002, S.fallWhy = ['torso hit the floor, falling ' side];
        elseif tilt > 80, S.fallWhy = 'torso past 80 deg';
        else, S.fallWhy = ['body dropped 30 mm, falling ' side]; end
        break
      end
    end
    v = v + dt*Ftot/M; c = c + dt*v; Lw = Lw + dt*Mtot;
    R = expmSO3(w*dt)*R;
    if mod(k, 1000) == 0, [U, ~, W] = svd(R); R = U*W'; end
  end
  S.maxRoll = maxRoll; S.maxPitch = maxPitch; S.slip = slip; S.tEnd = t;
  fwd = R(:, 3); S.yawDeg = rad2deg(atan2(fwd(1), fwd(3))); S.dist = c(3);
  S.pk = nan(1, 4); S.rms = nan(1, 4); S.rollSpeed = nan;
  if o.log
    f = fieldnames(Lg); for j = 1:numel(f), x = Lg.(f{j}); nd = ndims(x);
      if nd == 2 && size(x, 1) == nl, Lg.(f{j}) = x(1:li, :); elseif nd == 2, Lg.(f{j}) = x(:, 1:li); else, idx = repmat({':'}, 1, nd - 1); Lg.(f{j}) = x(idx{:}, 1:li); end
    end
    S.log = Lg; S.T0 = T0; S.Tr = Tr; S.tPush = tPush; S.o = o;
    S.tq = jointTorques(Lg, Mdl, gvec);   % nl x 8 in q order
    w0 = Lg.t > T0 + Tr;
    if S.fell, w0 = w0 & Lg.t < S.tFall - 0.3; end
    if any(w0)
      tq = S.tq(w0, :); grp = {[1 3], [2 4], [5 6], [7 8]};
      for g = 1:4, S.pk(g) = max(max(abs(tq(:, grp{g})))); S.rms(g) = max(rms(tq(:, grp{g}))); end
      S.rollSpeed = rad2deg(max(max(abs(Lg.thd(w0, 5:8)))));
    end
  end
end

function [w, dw, j] = swingWeight(G, tau)
  Ts = G.Ts; step = floor(tau/Ts); tl = tau - step*Ts; Tss = Ts - G.TdsS;
  if tau <= 0 || tl < G.TdsS, w = 0; dw = 0; j = 0; return, end
  j = 3 - 2*mod(step, 2);
  u = (tl - G.TdsS)/Tss; bl = 0.15;
  mjf = @(x) 10*x^3 - 15*x^4 + 6*x^5; mjd = @(x) 30*x^2 - 60*x^3 + 30*x^4;
  if u < bl, w = mjf(u/bl); dw = mjd(u/bl)/bl/Tss;
  elseif u > 1 - bl, w = mjf((1 - u)/bl); dw = -mjd((1 - u)/bl)/bl/Tss;
  else, w = 1; dw = 0; end
end

function [tau, s] = tauWarp(t, T0, Tr, sf)
  if t < T0, tau = 0; s = 0;
  elseif t < T0 + Tr
    u = (t - T0)/Tr; s = sf*(10*u^3 - 15*u^4 + 6*u^5);
    tau = sf*Tr*(2.5*u^4 - 3*u^5 + u^6);
  else, tau = sf*Tr/2 + sf*(t - T0 - Tr); s = sf;
  end
end

function tq = jointTorques(Lg, Mdl, gvec)
% servo torques from the logged motion and contact forces (Newton-Euler on each subtree), 5 ms smoothing
  t = Lg.t; dtl = mean(diff(t)); nl = numel(t); m = Mdl.m; nb = 9;
  sm = @(x) movmean(x, max(1, round(0.005/dtl)), 1);
  acc = zeros(size(Lg.rb)); dH = zeros(size(Lg.Hb));
  for b = 1:nb
    for j = 1:3
      x = squeeze(Lg.rb(j, b, :)); acc(j, b, :) = sm(gradient(sm(gradient(x, dtl)), dtl));
      y = squeeze(Lg.Hb(j, b, :)); dH(j, b, :) = sm(gradient(y, dtl));
    end
  end
  tq = zeros(nl, 8);
  for i = 1:nl
    R = Lg.R(:, :, i); c = Lg.c(:, i); cT = Lg.cT(:, i); q = Lg.th(i, :);
    W = @(p) c + R*(p - cT);
    for L = 1:2
      A = Mdl.A{L}; Rz = rotZ(q(4 + L)); th_h = q(2*L - 1); th_s = th_h + q(2*L);
      kp = rotX(th_h)*Mdl.K; Pa = Mdl.ankle{L};
      pRoll = W(A);                                aRoll = R*[0; 0; 1];
      pHip = W(A + Rz*(-A));                       aHip = R*Rz*[1; 0; 0];
      pKnee = W(A + Rz*(kp - A));
      pAnk = W(A + Rz*(kp + rotX(th_s)*(Pa - Mdl.K) - A)); aAnk = R*Rz*rotX(th_s)*[0; 0; 1];
      Fc = Lg.F(:, L, i); Mc = Lg.Mo(:, L, i);
      js = {[1 + L, 3 + L, 5 + L, 7 + L], pRoll, aRoll, 4 + L
            [3 + L, 5 + L, 7 + L],        pHip,  aHip,  2*L - 1
            [5 + L, 7 + L],               pKnee, aHip,  2*L
            7 + L,                        pAnk,  aAnk,  6 + L};
      for jq = 1:4
        p = js{jq, 2}; mm = -(Mc - cross(p, Fc));
        for b = js{jq, 1}
          rb = Lg.rb(:, b, i); f = m(b)*(acc(:, b, i) - gvec);
          mm = mm + cross(rb - p, f) + dH(:, b, i);
        end
        tq(i, js{jq, 4}) = js{jq, 3}'*mm;
      end
    end
  end
end

function R = rotX(a), c = cos(a); s = sin(a); R = [1 0 0; 0 c -s; 0 s c]; end
function R = rotZ(a), c = cos(a); s = sin(a); R = [c -s 0; s c 0; 0 0 1]; end
function y = exc(v), y = [zeros(1, size(v, 2)); -v(3, :); v(2, :)]; end
function R = expmSO3(p)
  a = norm(p); if a < 1e-12, R = eye(3); return, end
  k = p/a; Kx = [0 -k(3) k(2); k(3) 0 -k(1); -k(2) k(1) 0];
  R = eye(3) + sin(a)*Kx + (1 - cos(a))*(Kx*Kx);
end
function r = ternary(c, a, b), if c, r = a; else, r = b; end, end

%% ---------------------------------- figures ------------------------------------------
function plotRun(S, G, Mdl, outDir, tag) %#ok<INUSL>
  Lg = S.log; t = Lg.t;
  up = squeeze(Lg.R(:, 2, :)); roll = rad2deg(atan2(up(1, :), up(2, :))); pitch = rad2deg(atan2(up(3, :), up(2, :)));
  f = figure('Visible', 'off', 'Position', [100 100 1000 1150], 'Color', 'w');
  tiledlayout(f, 5, 1, 'TileSpacing', 'compact');
  nexttile; plot(t, roll, t, pitch, 'LineWidth', 1.2); hold on; plot(t, rad2deg(Lg.th(:, 5)), 'k:', 'LineWidth', 1);
  yline(0, 'k:'); shadeStart(S); ylabel('[deg]'); grid on;
  legend('torso sideways tilt', 'torso fore-aft tilt', 'hip-roll command', 'Location', 'best');
  title(sprintf('%s: torso tilt and hip-roll angle', strrep(tag, '_', ' ')));
  nexttile; plot(t, squeeze(Lg.F(2, 1, :)), t, squeeze(Lg.F(2, 2, :)), 'LineWidth', 1.0); shadeStart(S);
  ylabel('floor force [N]'); legend('left foot', 'right foot', 'Location', 'best'); grid on;
  title(sprintf('Vertical floor force on each foot (weight %.1f N)', Mdl.M*9.81));
  nexttile; plot(t, 1e3*Lg.cop(1, :), '.', 'MarkerSize', 3); hold on; plot(t, 1e3*Lg.c(1, :), 'LineWidth', 1.2);
  x0 = 1e3*(Lg.c(1, 1) - Lg.cT(1, 1));
  for L = 1:2, yline(x0 + 1e3*(Mdl.footX0(L) + [-0.0125 0.0125]), '--', 'Color', [0.5 0.5 0.5]); end
  shadeStart(S); ylabel('sideways X [mm]'); legend('centre of pressure', 'centre of mass', 'Location', 'best'); grid on;
  title('Sideways balance (dashed: foot edges)');
  nexttile; plot(t, 1e3*Lg.arc(:, 1), t, 1e3*Lg.arc(:, 2), 'LineWidth', 1.1); yline([-45 45], 'k--', 'sole ends');
  shadeStart(S); grid on; ylim([-55 55]); ylabel('contact along sole [mm]'); legend('left foot', 'right foot', 'Location', 'best');
  title('Where each foot touches along its rocker');
  nexttile; plot(t, S.tq, 'LineWidth', 0.9); yline([0.1205 -0.1205], 'r--'); shadeStart(S); grid on;
  ylabel('servo torque [N m]'); xlabel('time [s]');
  legend('hip pitch L', 'knee L', 'hip pitch R', 'knee R', 'hip roll L', 'hip roll R', 'ankle roll L', 'ankle roll R', 'micro-servo limit', 'Location', 'eastoutside');
  title('Servo torque the simulated motion needs');
  exportgraphics(f, fullfile(outDir, ['physics_' tag '.png']), 'Resolution', 130); close(f);
  f = figure('Visible', 'off', 'Position', [100 100 1400 520], 'Color', 'w');
  tAll = linspace(S.T0 + S.Tr, t(end), 7);
  tl = tiledlayout(f, 2, 7, 'TileSpacing', 'none', 'Padding', 'compact');
  for row = 1:2
    for j = 1:7
      ax = nexttile(tl); [~, i] = min(abs(t - tAll(j)));
      drawRobot(ax, Lg, i, Mdl);
      if row == 1, view(ax, 90, 0); title(ax, sprintf('t = %.2f s', t(i)), 'FontWeight', 'normal'); else, view(ax, 0, 0); end
      axis(ax, 'off');
    end
  end
  title(tl, 'Top row: side view (walking to the right). Bottom row: front view.');
  exportgraphics(f, fullfile(outDir, ['physics_' tag '_snapshots.png']), 'Resolution', 110); close(f);
end

function shadeStart(S)
  xline(S.T0, ':', 'start'); xline(S.T0 + S.Tr, ':', 'full speed');
  if isfinite(S.tPush), xline(S.tPush, 'm-', 'push'); end
end

function drawRobot(ax, Lg, i, Mdl)
  cla(ax); hold(ax, 'on');
  c = Lg.c(:, i); R = Lg.R(:, :, i); cT = Lg.cT(:, i); q = Lg.th(i, :);
  col = {[0.14 0.31 0.56], [0.3 0.3 0.3], [0.3 0.3 0.3], [0.85 0.71 0.17], [0.85 0.71 0.17], [0.85 0.71 0.17], [0.85 0.71 0.17], [0.75 0.45 0.15], [0.75 0.45 0.15]};
  for p = 1:numel(Mdl.mesh)
    V = Mdl.mesh(p).V; b = Mdl.mesh(p).body;
    if isempty(Mdl.mesh(p).F), continue, end
    if b == 1, s = V; else, L = 1 + mod(b, 2); s = legPoint(Mdl, L, b, V, q); end
    W = c + R*(s - cT);
    patch(ax, 'Faces', Mdl.mesh(p).F, 'Vertices', [W(1, :); W(3, :); W(2, :)]', 'FaceColor', col{b}, ...
          'EdgeColor', 'none', 'FaceLighting', 'gouraud', 'AmbientStrength', 0.45);
  end
  patch(ax, c(1) + [-0.18 0.18 0.18 -0.18], c(3) + [-0.2 -0.2 0.2 0.2], [0 0 0 0], [0.9 0.9 0.88], 'EdgeColor', 'none');
  camlight(ax, 'headlight');
  ax.DataAspectRatio = [1 1 1];
  ax.XLim = c(1) + [-0.15 0.15]; ax.YLim = c(3) + [-0.13 0.13]; ax.ZLim = [-0.005 0.25];
end

function animate(S, Mdl, file)
  Lg = S.log; t = Lg.t; fr = S.T0:0.05:t(end);
  f = figure('Visible', 'off', 'Position', [100 100 760 420], 'Color', 'w');
  a1 = subplot(1, 2, 1, 'Parent', f); a2 = subplot(1, 2, 2, 'Parent', f);
  if exist(file, 'file'), delete(file); end
  for j = 1:numel(fr)
    [~, i] = min(abs(t - fr(j)));
    drawRobot(a1, Lg, i, Mdl); view(a1, 90, 0); axis(a1, 'off'); title(a1, sprintf('side  t = %.2f s', t(i)), 'FontWeight', 'normal');
    drawRobot(a2, Lg, i, Mdl); view(a2, 0, 0); axis(a2, 'off'); title(a2, 'front', 'FontWeight', 'normal');
    if isfinite(S.tPush) && t(i) >= S.tPush && t(i) < S.tPush + 0.25, title(a2, 'front  <- PUSH', 'Color', 'm', 'FontWeight', 'bold'); end
    exportgraphics(f, file, 'Append', true, 'Resolution', 60);
  end
  close(f);
end

function plotCases(runs, outDir)
  f = figure('Visible', 'off', 'Position', [100 100 1000 700], 'Color', 'w');
  tiledlayout(f, 2, 1, 'TileSpacing', 'compact');
  for pane = 1:2
    nexttile; hold on;
    for j = 1:numel(runs)
      r = runs(j).r; up = squeeze(r.log.R(:, 2, :));
      if pane == 1, y = atan2(up(1, :), up(2, :)); else, y = atan2(up(3, :), up(2, :)); end
      plot(r.log.t, rad2deg(y), 'DisplayName', runs(j).name);
    end
    grid on;
    if pane == 1, ylabel('sideways tilt [deg]'); legend('Location', 'eastoutside', 'FontSize', 7); title('Sideways torso tilt, all cases');
    else, ylabel('fore-aft tilt [deg]'); xlabel('time [s]'); title('Fore-aft torso tilt, all cases'); end
  end
  exportgraphics(f, fullfile(outDir, 'physics_cases.png'), 'Resolution', 130); close(f);
end

function plotPush(P, Mdl, outDir)
  f = figure('Visible', 'off', 'Position', [100 100 900 380], 'Color', 'w');
  ph = unique(P.Phase, 'stable'); dr = unique(P.Direction, 'stable');
  Y = zeros(numel(dr), numel(ph));
  for i = 1:numel(dr), for j = 1:numel(ph), Y(i, j) = P.Max_force_N_0p1s(strcmp(P.Direction, dr{i}) & strcmp(P.Phase, ph{j})); end, end
  bar(categorical(dr, dr), Y); legend(ph, 'Location', 'northeast'); grid on;
  ylabel('largest 0.1 s push survived [N]');
  yyaxis right; ylim([0 max(Y(:))*1.1 + eps]/(Mdl.M*9.81)*100); ylabel('% of body weight');
  title('Push recovery');
  exportgraphics(f, fullfile(outDir, 'physics_push_limits.png'), 'Resolution', 130); close(f);
end

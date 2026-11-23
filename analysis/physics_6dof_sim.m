function physics_6dof_sim(mode, ov)
% PHYSICS_6DOF_SIM  3D rigid-body physics check of the Team ABC biped with HIP-ROLL servos (6 DOF).
% (The 4-DOF version is physics_tipover_sim.m; its design is frozen in cad/4dof.)
%
% 6-DOF layout modelled here:
%  - Each leg hangs from a roll bracket that turns about a fore-aft (Z) axis directly above its foot
%    (43.4 mm either side of the centre line), at hip-pitch height, so the two legs form a parallelogram
%    and both feet stay level with each other while the torso slides sideways (axes at +-30 mm were
%    tried first: one foot then lifts ~7 mm and the robot tips instead of shifting). The bracket carries the hip-pitch servo; the roll servo is fixed
%    to the chassis. Legs, thighs, knees and rocker radius are unchanged from the 4-DOF CAD.
%  - Both hip-roll servos turn together (parallelogram), sliding the torso sideways over the stance foot.
%  - The inward tabs are removed; each sole is canted by the roll angle so the stance foot sits FLAT
%    while it carries the robot (no ankle-roll servo is needed).
%  - Pitch gait: Gait B with a long double support (results_6dof: step 50 mm, single-support roll
%    +-15 mm, double-support roll 20 mm) so the sideways weight shift is gentle.
% Bodies: 1 torso, 2/3 roll bracket L/R (+ hip-pitch servo), 4/5 thigh L/R (+ knee servo), 6/7 shin L/R.
% Joints: q = [hip pitch L, knee L, hip pitch R, knee R, hip roll L, hip roll R]  (rotation angles)
%
% mode: 'nominal' | 'report' (3 controllers) | 'all' (nominal + every test) | 'sanity'
if nargin < 1, mode = 'all'; end
here = fileparts(mfilename('fullpath'));
base = struct('dt', 4e-5, 'Tstep', 2.0, 'mu', 0.5, 'rollDeg', 0, 'pitchDeg', 0, 'cycles', 4, ...
              'push', [], 'log', true, 'tStopAfter', inf, 'kA', 3e9, 'alpha', 20, 'vEps', 0.003, ...
              'ctrlK', 1, 'ctrlTau', 0.03, 'ctrlMode', 'none', ...
              'gaitDir', 'results_6dof', 'shinMass', 0.0463, 'rollServoMass', 0.013, 'bracketMass', 0.008, ...
              'xr', 0.04345, 'yr', 0.0, 'footW', 0.036, 'comTarget', NaN, 'shiftDeg', NaN, 'tag', '6dof');
if nargin > 1, f = fieldnames(ov); for j = 1:numel(f), base.(f{j}) = ov.(f{j}); end, end
if isnan(base.comTarget), base.comTarget = base.footW/4; end   % middle of the stance foot's outer face
outDir = fullfile(here, 'results_physics', base.tag); if ~exist(outDir, 'dir'), mkdir(outDir); end
Mdl = buildModel(here, base);
gait = loadGait(here, Mdl, base);
Mdl = setRoof(Mdl, gait.alpha, base.footW);
fid = fopen(fullfile(outDir, 'physics_summary.txt'), 'w'); cleanup = onCleanup(@() fclose(fid));
say = @(varargin) fprintf_both(fid, varargin{:});
say('Team ABC biped, 6-DOF (hip roll) - 3D physics check (%s)\n', datestr(now, 'yyyy-mm-dd HH:MM'));
say('Gait: %s (step %.0f mm, single-support roll +-%.0f mm, double support %.0f%% of each step)\n', ...
    base.gaitDir, 1e3*gait.step, 1e3*gait.T, 100*gait.TdsS/gait.Ts);
say(['Hip-roll axes at x = +-%.1f mm (over the feet), at hip-pitch height. Weight shift: both legs roll +-%.1f deg.\n' ...
     'Feet: no tabs; soles widened to %.0f mm and roof-shaped (two faces at %.1f deg meeting on the centre line).\n\n'], ...
    1e3*base.xr, rad2deg(gait.alpha), 1e3*base.footW, rad2deg(gait.alpha));
say('%s\n', Mdl.report);
say('Static check at mid single support (left foot): COM %.1f mm outboard of the stance-foot ridge (its flat outer face spans 0..%.0f mm)\n', 1e3*gait.comOffset, 1e3*base.footW/2);
say('Torso tilt needed for fore-aft static balance: %.1f to %.1f deg\n\n', rad2deg(min(gait.phiFF)), rad2deg(max(gait.phiFF)));

if strcmp(mode, 'sanity')
  o = base; o.Tstep = inf; o.cycles = 0; o.push = struct('tau', 0, 'F', [0; 0; 0], 'dur', 0); o.tStopAfter = 3;
  a = simulate(Mdl, gait, o);
  say('Sanity: standing 3 s on the start pose -> %s', describe(a));
  return
end

if any(strcmp(mode, {'report', 'all'}))
  runs = {'none', 'Open loop (servos play the gait, no sensor feedback)', 'open_loop'
          'swing', 'IMU pitch correction on the swing leg', 'imu_swing'
          'ff+swing', 'Feedforward torso pitch + IMU swing correction', 'imu_ff'};
  best = []; bestT = -inf;
  for i = 1:size(runs, 1)
    o = base; o.ctrlMode = runs{i, 1}; r = simulate(Mdl, gait, o);
    say('=== %s, %.1f s/step, %d steps ===\n%s\n', runs{i, 2}, o.Tstep, 2*o.cycles, describe(r));
    plotRun(r, gait, Mdl, outDir, runs{i, 3});
    animate(r, Mdl, fullfile(outDir, ['physics_' runs{i, 3} '.gif']));
    score = ternary(r.fell, r.tFall, 1e3 - r.pkMax);
    if score > bestT, bestT = score; best = runs{i, 1}; end
  end
  base.ctrlMode = best;
  say('Controller used for the remaining tests: %s\n\n', best);
  if strcmp(mode, 'report'), return, end
end
if strcmp(mode, 'nominal')
  r = simulate(Mdl, gait, base);
  say('=== Nominal (%s), %.1f s/step ===\n%s\n', base.ctrlMode, base.Tstep, describe(r));
  plotRun(r, gait, Mdl, outDir, 'nominal'); animate(r, Mdl, fullfile(outDir, 'physics_nominal.gif'));
  return
end

%% Speed, friction and floor-slope cases
nomName = sprintf('Nominal %.1f s/step', base.Tstep);
cases = {
  nomName,                           struct()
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
  rows(end+1, :) = {cases{i, 1}, r.fell, r.maxRoll, r.maxPitch, 1e3*r.dist, r.yawDeg, 1e3*r.slip, r.pk(1), r.pk(2), r.pk(3)}; %#ok<AGROW>
  runs(end+1) = struct('name', cases{i, 1}, 'r', r); %#ok<AGROW>
end
T = cell2table(rows, 'VariableNames', {'Case', 'Fell', 'Max_side_tilt_deg', 'Max_fore_aft_tilt_deg', ...
  'Distance_mm', 'Heading_drift_deg', 'Foot_slip_mm', 'Peak_hip_pitch_Nm', 'Peak_knee_Nm', 'Peak_hip_roll_Nm'});
writetable(T, fullfile(outDir, 'physics_cases.csv'));
say('=== Summary of cases ===\n%s\n', evalc('disp(T)'));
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
               'foot slip %.1f mm.\n  Servo torque needed (walking part, before any fall): hip pitch %.3f, knee %.3f, hip roll %.3f N m peak; ' ...
               'RMS %.3f / %.3f / %.3f N m.\n'], ...
      st, r.maxRoll, r.maxPitch, 1e3*r.dist, r.yawDeg, 1e3*r.slip, r.pk, r.rms);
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
  mCh = 66.28e-6*rho*0.75; mTh = 19.52e-6*rho*0.85; mSh = o.shinMass;
  H0 = [687.9; 910.61; 1303.13]; K0 = [687.9; 810.61; 1300.36];
  % roll servos: the hip-servo mesh turned so its output shaft runs fore-aft (Z), centred on the roll axis
  % line 24 mm ahead of the hip; transform built from the hip-servo placement
  hs = tfC(cmp('ServoMotor 2-6'));
  TS = stlread(fullfile(tp, 'micro_servo.STL')); sc = mean(hs.R*TS.Points' + hs.p, 2);
  Ry = [0 0 1; 0 1 0; -1 0 0];
  rs = @(sx) struct('R', Ry*hs.R, 'p', [H0(1) + sx*1e3*o.xr; H0(2) + 1e3*o.yr; H0(3) + 24] - Ry*(sc - hs.p) - Ry*hs.p + Ry*hs.p);
  % body: 1 torso, 2/3 roll bracket L/R, 4/5 thigh L/R, 6/7 shin L/R
  parts = {
    1, fullfile(np, 'chassis_revB.stl'),            tfC(cmp('arduino chassis-1')),             mCh,   'chassis rev B'
    1, fullfile(np, 'arduino_motor_carrier.STL'),   tfF([687.9 886.1 1303.2]),                 0.035, 'Motor Carrier'
    1, fullfile(np, 'arduino_nano33iot.STL'),       tfF([687.4 899.5 1303.2]),                 0.005, 'Nano 33 IoT'
    1, fullfile(np, 'kit_18650.STL'),               tfI([687.9 857.1 1303.2]),                 0.048, '18650 + holder'
    1, fullfile(tp, 'micro_servo.STL'),             rs(+1),                                    o.rollServoMass, 'hip-roll servo L'
    1, fullfile(tp, 'micro_servo.STL'),             rs(-1),                                    o.rollServoMass, 'hip-roll servo R'
    2, fullfile(tp, 'micro_servo.STL'),             tfC(cmp('ServoMotor 2-6')),                mServo, 'hip-pitch servo L'
    3, fullfile(tp, 'micro_servo.STL'),             tfC(cmp('ServoMotor 2-2')),                mServo, 'hip-pitch servo R'
    4, fullfile(np, 'thigh_opt.STL'),               tfC(cmp('thigh linkage-2')),               mTh,   'thigh L'
    4, fullfile(tp, 'micro_servo.STL'),             tfC(cmp('ServoMotor 2-5')),                mServo, 'knee servo L'
    5, fullfile(np, 'thigh_opt.STL'),               tfC(cmp('thigh linkage-1')),               mTh,   'thigh R'
    5, fullfile(tp, 'micro_servo.STL'),             tfC(cmp('ServoMotor 2-3')),                mServo, 'knee servo R'
    6, fullfile(np, 'shin_ch5_fillets.stl'),        tfC(cmp('shin and foot linkage ch2-2')),   mSh,   'shin/foot L (no tab)'
    7, fullfile(np, 'shin_ch5_fillets.stl'),        tfC(cmp('shin and foot linkage ch2-1')),   mSh,   'shin/foot R (no tab)'
  };
  nb = 7; mB = zeros(1, nb); S1 = zeros(3, nb); S2 = zeros(3, 3, nb);
  np_ = size(parts, 1);
  partCom = zeros(3, np_); partM = zeros(1, np_); partI = zeros(3, 3, np_); bodyOf = cell2mat(parts(:, 1))';
  mesh = struct('V', {}, 'F', {}, 'body', {});
  rep = sprintf('%-22s %7s   COM relative to the hip axis [mm]\n', 'Part', 'mass g');
  shinV = cell(1, 2);
  for i = 1:np_
    TR = stlread(parts{i, 2});
    V = (parts{i, 3}.R*TR.Points' + parts{i, 3}.p)';               % assembly frame, mm
    F = TR.ConnectivityList;
    b = parts{i, 1};
    [vol, com, Iu] = meshProps(V/1000, F);       % closed CAD mesh (the tab is ~4 g of the 44.7 g; mass set to 40.3 g)
    if b >= 6   % shins: drop the inward tab (faces near the floor, more than 12.5 mm inboard of the foot centre)
      L = b - 5; [V, F, xc0, ybot] = dropTab(V, F, H0); shinV{L} = struct('V', V, 'F', F, 'xc0', xc0, 'ybot', ybot);
    end
    Vm = V/1000;
    m = parts{i, 4}; Ic = m/vol*Iu;
    partCom(:, i) = com(:); partM(i) = m; partI(:, :, i) = Ic;
    rep = [rep sprintf('%-22s %7.1f   (%.1f, %.1f, %.1f)\n', parts{i, 5}, 1e3*m, 1e3*com(:) - H0)]; %#ok<AGROW>
    [Fr, Vr] = reducepatch(F, Vm, min(1, 600/size(F, 1)));
    mesh(end+1) = struct('V', (Vr' - H0/1000), 'F', Fr, 'body', b); %#ok<AGROW>
  end
  % point masses: regulator/switch/wiring (torso), roll brackets (move with the roll joint)
  extra = {1, 0.030, [687.9; 893; 1303.2], 'regulator etc.'
           2, o.bracketMass, H0 + [1e3*o.xr + 8; 1e3*o.yr - 4; 0], 'roll bracket L'
           3, o.bracketMass, H0 + [-1e3*o.xr - 8; 1e3*o.yr - 4; 0], 'roll bracket R'};
  for i = 1:size(extra, 1)
    partCom(:, end+1) = extra{i, 3}/1000; partM(end+1) = extra{i, 2}; partI(:, :, end+1) = zeros(3); bodyOf(end+1) = extra{i, 1}; %#ok<AGROW>
    rep = [rep sprintf('%-22s %7.1f   (%.1f, %.1f, %.1f)\n', extra{i, 4}, 1e3*extra{i, 2}, extra{i, 3} - H0)]; %#ok<AGROW>
  end
  for b = 1:nb
    k = bodyOf == b; m = sum(partM(k)); c = partCom(:, k)*partM(k)'/m; I = zeros(3);
    for j = find(k)
      r = partCom(:, j) - c; I = I + partI(:, :, j) + partM(j)*(r'*r*eye(3) - r*r');
    end
    mB(b) = m; S1(:, b) = c - H0/1000; S2(:, :, b) = I;
  end
  M = sum(mB);
  rep = [rep sprintf('Body masses [g]: torso %.1f, roll brackets %.1f, thighs %.1f, shins %.1f each; total %.1f g\n', ...
    1e3*mB(1), 1e3*mB(2), 1e3*mB(4), 1e3*mB(6), 1e3*M)];
  % ---- foot contact points (tab removed), snapped onto the 200 mm rocker arc about the hip axis ----
  Mdl.footRaw = cell(1, 2); Mdl.footA = cell(1, 2);
  for L = 1:2
    i = find(bodyOf(1:np_) == 5 + L);
    Vs = shinV{L}.V/1000; Fs = shinV{L}.F;
    [pts, A] = sampleDown(Vs, Fs, 0.0025);
    ctr = (parts{i, 3}.R*[0; 0; 200] + parts{i, 3}.p)/1000; yc = ctr(2); zc = ctr(3); Rf = 0.200;
    dr = hypot(pts(:, 2) - yc, pts(:, 3) - zc);
    on = abs(dr - Rf) < 0.0012 & pts(:, 2) < yc;
    pts(on, 2) = yc + (pts(on, 2) - yc).*Rf./dr(on); pts(on, 3) = zc + (pts(on, 3) - zc).*Rf./dr(on);
    Mdl.footRaw{L} = pts' - H0/1000; Mdl.footA{L} = A';
    Mdl.footArc{L} = Rf*atan2(pts(:, 3) - zc, -(pts(:, 2) - yc))';
    Mdl.footX0(L) = shinV{L}.xc0/1000 - H0(1)/1000; Mdl.footYb(L) = shinV{L}.ybot/1000 - H0(2)/1000;
    rep = [rep sprintf('Foot %s: %d contact points on the sole (tab removed)\n', char('L' + 6*(L == 2)), size(pts, 1))]; %#ok<AGROW>
  end
  hv = [];
  for i = find(bodyOf(1:np_) == 1)
    TR = stlread(parts{i, 2}); V = (parts{i, 3}.R*TR.Points' + parts{i, 3}.p)'/1000; hv = [hv; V]; %#ok<AGROW>
  end
  hv = hv(unique(convhull(hv)), :);
  Mdl.hull = hv' - H0/1000;
  Mdl.m = mB; Mdl.M = M; Mdl.c0 = S1; Mdl.I0 = S2; Mdl.K = [0; (K0(2:3) - H0(2:3))/1000]; Mdl.mesh = mesh;
  Mdl.A = {[o.xr; o.yr; 0], [-o.xr; o.yr; 0]};
  Mdl.H0 = H0/1000; Mdl.report = rep;
  Mdl.q1cad = atan2(K0(3) - H0(3), H0(2) - K0(2));
  Mdl.q2cad = atan2(-0.00839965548456324, 0.999964722271611) - Mdl.q1cad;
  Mdl.roof = [0 0.025]; Mdl.foot = Mdl.footRaw; Mdl.footA0 = Mdl.footA;
end

function [V, F, xc0, ybot] = dropTab(V, F, H0)
% remove the inward rocker tab from a shin mesh (assembly mm)
  ybot = min(V(:, 2)); nearFloor = V(:, 2) < ybot + 9;
  far = abs(V(:, 3) - H0(3)) > 30;                       % arc ends: no tab there -> foot centre line
  xc0 = median(V(nearFloor & far, 1));
  inward = -sign(xc0 - H0(1));
  tab = nearFloor & inward*(V(:, 1) - xc0) > 12.6;
  keep = ~any(tab(F), 2); F = F(keep, :);
  used = unique(F(:)); map = zeros(size(V, 1), 1); map(used) = 1:numel(used);
  V = V(used, :); F = map(F);
end

function Mdl = setRoof(Mdl, alpha, W)
% "Roof" sole: the 25 mm sole is widened to W and shaped as two flat faces meeting at a ridge on the
% foot centre line, each face rising outward/inward at alpha. With both legs rolled -alpha (left stance)
% the left OUTER face and the right INNER face lie flat; at +alpha the reverse. In between both feet
% rest on their ridges. The two ridges stay level because the legs form a parallelogram.
  Mdl.roof = [alpha W];
  k = W/0.025;
  for L = 1:2
    P = Mdl.footRaw{L}; u = P(1, :) - Mdl.footX0(L);
    near = P(2, :) < Mdl.footYb(L) + 0.008;           % sole region (the rest of the foot is unchanged)
    u2 = u; u2(near) = u(near)*k;
    P(1, near) = Mdl.footX0(L) + u2(near);
    P(2, near) = P(2, near) + abs(u2(near))*tan(alpha);
    Mdl.foot{L} = P; Mdl.footA{L} = Mdl.footA0{L}.*(1 + (k - 1)*near);
  end
  for p = 1:numel(Mdl.mesh)
    b = Mdl.mesh(p).body; if b < 6, continue, end
    L = b - 5; V = Mdl.mesh(p).V; u = V(1, :) - Mdl.footX0(L);
    near = V(2, :) < Mdl.footYb(L) + 0.008;
    V(1, near) = Mdl.footX0(L) + u(near)*k; V(2, near) = V(2, near) + abs(u(near)*k)*tan(alpha);
    Mdl.mesh(p).V = V;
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
  th = [-(q - cad) zeros(numel(tg), 2)]; thd = [-qd zeros(numel(tg), 2)];
  % hip-roll weight shift: find alpha so the COM sits over the stance-foot centre line at mid single support
  [~, iMid] = min(abs(tg - G.tMidSS));
  if isnan(o.shiftDeg)
    f = @(a) comOffset(Mdl, th(iMid, 1:4), a) - o.comTarget;
    alpha = fzero(f, [0 deg2rad(30)]);
  else, alpha = deg2rad(o.shiftDeg); end
  G.alpha = alpha; G.comOffset = comOffset(Mdl, th(iMid, 1:4), alpha);
  % roll angle: step k (even = left stance) holds -alpha (left) / +alpha (right) in single support;
  % in double support it moves with a minimum-jerk profile from the previous stance value
  for i = 1:numel(tg)
    [r, rd] = rollAt(tg(i), Ts, TdsS, alpha); th(i, 5:6) = r; thd(i, 5:6) = rd;
  end
  G.th = th; G.thd = thd;
  % fore-aft feedforward torso pitch (as in the 4-DOF study)
  m = Mdl.m; ct = Mdl.c0(:, 1); Aa = m(1)*ct(2); Bb = m(1)*ct(3); Lz = zeros(numel(tg), 1);
  for i = 1:numel(tg)
    C = config(th(i, :), zeros(1, 6), Mdl); Lz(i) = m(2:7)*C.d(3, 2:7)';
  end
  ph = zeros(size(Lz));
  for it = 1:8, ff = Aa*sin(ph) + Bb*cos(ph) + Lz; ph = ph - ff./(Aa*cos(ph) - Bb*sin(ph)); end
  ph(abs(ph) > deg2rad(60)) = sign(ph(abs(ph) > deg2rad(60)))*deg2rad(60);
  G.phiFF = ph; d = gradient([ph; ph(2)], G.dtg); G.phiFFd = d(1:end-1);
end

function [r, rd] = rollAt(tau, Ts, TdsS, alpha)
  step = floor(tau/Ts); tl = tau - step*Ts;
  new = -alpha*(1 - 2*mod(step, 2)); old = -new;          % step 0: left stance -> roll -alpha
  if tl < TdsS
    u = tl/TdsS; s = 10*u^3 - 15*u^4 + 6*u^5; sd = (30*u^2 - 60*u^3 + 30*u^4)/TdsS;
    r = old + (new - old)*s; rd = (new - old)*sd;
  else, r = new; rd = 0; end
end

function off = comOffset(Mdl, th4, alpha)
% sideways distance [m] COM - left-foot centre line with both legs rolled by -alpha (torso level)
  Mdl2 = Mdl; Mdl2.foot = Mdl.footRaw;
  C = config([th4 -alpha -alpha], zeros(1, 6), Mdl2);
  footC = legPoint(Mdl, 1, 6, [Mdl.footX0(1); Mdl.footYb(1); 0], [th4 -alpha -alpha]);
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
function x = legPoint(Mdl, L, b, p, th)
% torso-frame position of point p (CAD coords relative to the hip) on body b of leg L
  A = Mdl.A{L}; th_h = th(2*L - 1); th_s = th_h + th(2*L); rho = th(4 + L);
  if b <= 3, u = p;
  elseif b <= 5, u = rotX(th_h)*p;
  else, u = rotX(th_h)*Mdl.K + rotX(th_s)*(p - Mdl.K); end
  x = A + rotZ(rho)*(u - A);
end

function C = config(th, thd, Mdl)
  m = Mdl.m; M = Mdl.M; c0 = Mdl.c0; I0 = Mdl.I0; K = Mdl.K;
  nb = 7; d = zeros(3, nb); dd = zeros(3, nb); Ib = I0; wrel = zeros(3, nb);
  d(:, 1) = c0(:, 1);
  ex = [1; 0; 0]; ez = [0; 0; 1];
  for L = 1:2
    A = Mdl.A{L}; th_h = th(2*L - 1); th_s = th_h + th(2*L); rho = th(4 + L);
    dh = thd(2*L - 1); ds = dh + thd(2*L); dr = thd(4 + L);
    Rz = rotZ(rho); Rh = rotX(th_h); Rs = rotX(th_s);
    % bracket
    b = 1 + L; u = c0(:, b); x = A + Rz*(u - A);
    d(:, b) = x; dd(:, b) = dr*cross(ez, x - A); Ib(:, :, b) = Rz*I0(:, :, b)*Rz'; wrel(:, b) = dr*ez;
    % thigh
    b = 3 + L; u = Rh*c0(:, b); ud = dh*exc(u); x = A + Rz*(u - A);
    d(:, b) = x; dd(:, b) = dr*cross(ez, x - A) + Rz*ud; Ib(:, :, b) = (Rz*Rh)*I0(:, :, b)*(Rz*Rh)'; wrel(:, b) = dr*ez + dh*(Rz*ex);
    % shin
    b = 5 + L; kp = Rh*K; r = Rs*(c0(:, b) - K); u = kp + r; ud = dh*exc(kp) + ds*exc(r); x = A + Rz*(u - A);
    d(:, b) = x; dd(:, b) = dr*cross(ez, x - A) + Rz*ud; Ib(:, :, b) = (Rz*Rs)*I0(:, :, b)*(Rz*Rs)'; wrel(:, b) = dr*ez + ds*(Rz*ex);
    % foot contact points
    rp = Rs*(Mdl.foot{L} - K); u = kp + rp; ud = dh*exc(kp) + ds*exc(rp); x = A + Rz*(u - A);
    C.s{L} = x; C.sd{L} = dr*[-(x(2, :) - A(2)); (x(1, :) - A(1)); zeros(1, size(x, 2))] + Rz*ud;
    C.Rz{L} = Rz; C.kp{L} = A + Rz*(kp - A);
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
  kA = o.kA; alpha = o.alpha; mu = o.mu; vEps = o.vEps; M = Mdl.M; Ar = Mdl.footA;
  % initial state: at rest, balanced fore-aft, standing level; lowered until the lowest point touches
  [th, ~] = command(G, 0, 0, o); thd = zeros(1, 6);
  C = config(th, thd, Mdl);
  R = rotX(eqPitch(C, Mdl.m));
  ymin = min(R(2, :)*([C.s{1} C.s{2}] - C.cT));
  c = [0; -ymin; 0]; v = zeros(3, 1); Lw = zeros(3, 1);
  usesFF = strcmp(o.ctrlMode, 'ff+swing');
  swingFB = any(strcmp(o.ctrlMode, {'swing', 'ff+swing'})) && o.ctrlK ~= 0;
  every = max(1, round(1e-3/dt)); nl = floor(n/every) + 1; li = 0;
  if o.log
    Lg.t = zeros(nl, 1); Lg.c = zeros(3, nl); Lg.R = zeros(3, 3, nl); Lg.th = zeros(nl, 6); Lg.cT = zeros(3, nl);
    Lg.rb = zeros(3, 7, nl); Lg.Hb = zeros(3, 7, nl); Lg.F = zeros(3, 2, nl); Lg.Mo = zeros(3, 2, nl);
    Lg.cop = nan(3, nl); Lg.tau = zeros(nl, 1); Lg.arc = nan(nl, 2);
  end
  S.fell = false; S.tFall = nan; S.fallWhy = ''; maxRoll = 0; maxPitch = 0; slip = 0; hull = Mdl.hull;
  phiF = 0;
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
        li = li + 1; Lg.t(li) = t; Lg.c(:, li) = c; Lg.R(:, :, li) = R; Lg.th(li, :) = th; Lg.cT(:, li) = C.cT; Lg.tau(li) = tau;
        Lg.rb(:, :, li) = c + R*(C.d - C.cT);
        for b = 1:7, Lg.Hb(:, b, li) = R*(C.Ib(:, :, b)*(wT + C.wrel(:, b))); end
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
  S.pk = nan(1, 3); S.rms = nan(1, 3); S.pkMax = inf;
  if o.log
    f = fieldnames(Lg); for j = 1:numel(f), x = Lg.(f{j}); nd = ndims(x);
      if nd == 2 && size(x, 1) == nl, Lg.(f{j}) = x(1:li, :); elseif nd == 2, Lg.(f{j}) = x(:, 1:li); else, idx = repmat({':'}, 1, nd - 1); Lg.(f{j}) = x(idx{:}, 1:li); end
    end
    S.log = Lg; S.T0 = T0; S.Tr = Tr; S.tPush = tPush; S.o = o;
    S.tq = jointTorques(Lg, Mdl, gvec);           % nl x 6: [hipP L, knee L, hipP R, knee R, roll L, roll R]
    w0 = Lg.t > T0 + Tr & Lg.t < (S.tFall - 0.3);
    if S.fell == false, w0 = Lg.t > T0 + Tr; end
    if any(w0)
      tq = S.tq(w0, :);
      S.pk = [max(max(abs(tq(:, [1 3])))) max(max(abs(tq(:, [2 4])))) max(max(abs(tq(:, [5 6]))))];
      S.rms = [max(rms(tq(:, [1 3]))) max(rms(tq(:, [2 4]))) max(rms(tq(:, [5 6])))];
      S.pkMax = max(S.pk);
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
  t = Lg.t; dtl = mean(diff(t)); nl = numel(t); m = Mdl.m;
  sm = @(x) movmean(x, max(1, round(0.005/dtl)), 1);
  acc = zeros(size(Lg.rb)); dH = zeros(size(Lg.Hb));
  for b = 1:7
    for j = 1:3
      x = squeeze(Lg.rb(j, b, :)); acc(j, b, :) = sm(gradient(sm(gradient(x, dtl)), dtl));
      y = squeeze(Lg.Hb(j, b, :)); dH(j, b, :) = sm(gradient(y, dtl));
    end
  end
  tq = zeros(nl, 6);
  for i = 1:nl
    R = Lg.R(:, :, i); c = Lg.c(:, i); cT = Lg.cT(:, i); th = Lg.th(i, :);
    W = @(p) c + R*(p - cT);
    for L = 1:2
      A = Mdl.A{L}; Rz = rotZ(th(4 + L));
      pRoll = W(A); aRoll = R*[0; 0; 1];
      pHip = W(A + Rz*(-A)); aHip = R*Rz*[1; 0; 0];
      pKnee = W(A + Rz*(rotX(th(2*L - 1))*Mdl.K - A));
      Fc = Lg.F(:, L, i); Mc = Lg.Mo(:, L, i);
      js = {[1 + L, 3 + L, 5 + L], pRoll, aRoll, 4 + L; [3 + L, 5 + L], pHip, aHip, 2*L - 1; 5 + L, pKnee, aHip, 2*L};
      for q = 1:3
        p = js{q, 2}; mm = -(Mc - cross(p, Fc));
        for b = js{q, 1}
          rb = Lg.rb(:, b, i); f = m(b)*(acc(:, b, i) - gvec);
          mm = mm + cross(rb - p, f) + dH(:, b, i);
        end
        tq(i, js{q, 4}) = js{q, 3}'*mm;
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
  x0 = 1e3*Lg.c(1, 1) - 1e3*Lg.cT(1, 1);   % torso-frame origin in the world at the start
  yline(x0 + 1e3*[Mdl.footX0(1) - 0.0125, Mdl.footX0(1) + 0.0125], 'b--'); yline(x0 + 1e3*[Mdl.footX0(2) - 0.0125, Mdl.footX0(2) + 0.0125], 'r--');
  shadeStart(S); ylabel('sideways X [mm]'); legend('centre of pressure', 'centre of mass', 'Location', 'best'); grid on;
  title('Sideways balance (dashed: left and right foot edges, flat-foot positions)');
  nexttile; plot(t, 1e3*Lg.arc(:, 1), t, 1e3*Lg.arc(:, 2), 'LineWidth', 1.1); yline([-45 45], 'k--', 'sole ends');
  shadeStart(S); grid on; ylim([-55 55]); ylabel('contact along sole [mm]'); legend('left foot', 'right foot', 'Location', 'best');
  title('Where each foot touches along its rocker');
  nexttile; plot(t, S.tq, 'LineWidth', 0.9); yline([0.1205 -0.1205], 'r--'); shadeStart(S); grid on;
  ylabel('servo torque [N m]'); xlabel('time [s]');
  legend('hip pitch L', 'knee L', 'hip pitch R', 'knee R', 'hip roll L', 'hip roll R', 'micro-servo limit', 'Location', 'best');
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
  c = Lg.c(:, i); R = Lg.R(:, :, i); cT = Lg.cT(:, i); th = Lg.th(i, :);
  col = {[0.14 0.31 0.56], [0.3 0.3 0.3], [0.3 0.3 0.3], [0.85 0.71 0.17], [0.85 0.71 0.17], [0.85 0.71 0.17], [0.85 0.71 0.17]};
  for p = 1:numel(Mdl.mesh)
    V = Mdl.mesh(p).V; b = Mdl.mesh(p).body;
    if b == 1, s = V; else, L = 1 + mod(b, 2); s = legPoint(Mdl, L, b, V, th); end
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

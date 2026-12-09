function physics_tipover_sim(mode, ov)
% PHYSICS_TIPOVER_SIM  3D rigid-body physics check: does the Team ABC biped tip over while walking?
%
% Model (all from the CAD in this folder):
%  - 5 rigid bodies: torso (rev B chassis + 2 hip servos + Motor Carrier + Nano + 18650 holder + 30 g
%    regulator/switch/wiring), 2 thighs (opt link + knee servo), 2 shins (ch5 filleted rocker foot).
%    Masses as in biped_rocker_analysis.m (ABS x fill factor, kit electronics); centre of mass and
%    inertia tensor of every part integrated from its STL mesh and placed with the assembly transforms.
%  - Floating base: 6 DOF, nothing holds the torso up or level. No IMU feedback (open loop).
%  - Joints follow the Gait B trajectories (results_abs/viewer_data.json) exactly: the servos are
%    assumed to track their commands (they have torque margin >= 1.35; the torques the simulation
%    needs are reported so this can be checked).
%  - Ground: points sampled every ~2.5 mm on every downward-facing surface of the real feet (rocker
%    soles AND tabs); sole points are snapped onto the fitted rocker circle. Elastic-foundation normal
%    force with Hunt-Crossley damping, regularised Coulomb friction.
%  - Start: 0.5 s standing, 1 s ramp from rest to walking speed, then N gait cycles.
% Outputs: results_physics/ (summary txt, csv, figures, animation GIF)
%
% mode: 'all' (default), 'nominal' (one quick run + figures), 'dtcheck'
if nargin < 1, mode = 'all'; end
here = fileparts(mfilename('fullpath'));
base = struct('dt', 4e-5, 'Tstep', 1.6, 'mu', 0.5, 'rollDeg', 0, 'pitchDeg', 0, 'cycles', 4, ...
              'push', [], 'log', true, 'tStopAfter', inf, 'kA', 3e9, 'alpha', 20, 'vEps', 0.003, ...
              'ctrlK', 1, 'ctrlTau', 0.03, 'ctrlMode', 'swing', ...
              'gaitDir', 'results_abs', 'shinMass', 0, 'battDrop', 0, 'tag', '', ...
              'legScale', 1, 'kneeAtHip', false, 'thighMass', 0, ...
              'balKp', 0, 'balKd', 0, 'balKnee', 1, 'balHip', 0, 'balMax', deg2rad(25), ...
              'lqrOn', false, 'lqrScale', 1, 'servoWn', 2*pi*6, 'servoZeta', 0.8, 'lqrArcMM', 5, 'lqrPitchDeg', 10, ...
              'lqrRateDeg', 60, 'lqrJointDeg', 20, 'lqrInDeg', 10, 'lqrSwingPen', 10, 'lqrTiltPen', 0, 'lqrMaxDeg', 25, 'lqrFixed', '', 'imuTau', 0.01, 'padT', 0, 'padMass', 0, 'padTab', true, 'padMu', NaN, 'padCy', -15.8, ...
              'cmd', [], 'tEnd', 0, 'ctrlHz', inf, 'pwmHz', inf, 'linkHz', inf, 'linkPhase', 0.5, 'quantDeg', 0, 'decelD', 0.4, 'rampT', 1.0, 'standFrac', 0, ...
              'pidOn', false, 'pidKp', [-0.11205 0.00054], 'pidKi', [-0.0036 -0.0034], 'pidKd', [-0.1035 0.1883], 'pidIMaxDeg', 10, 'pidLegs', 'stance');
% PID balance controller (pidOn, instead of lqrOn; same IMU filter, servo model and firmware timing):
%  du_hip  = Kp(1)*pitch + Ki(1)*int(pitch) + Kd(1)*pitch rate   (rad; pitch > 0 = torso leaning forward)
%  du_knee = Kp(2)*pitch + Ki(2)*int(pitch) + Kd(2)*pitch rate   added to the plan of the leg(s) on the floor:
%  pidLegs 'floor' = every leg on the floor (the swing leg's correction fades out/in over 15% of the swing),
%          'stance' = only the stance leg (as the LQR schedules it). Fixed gains, no joint-state feedback.
%  Default gains: designed on the saved LQR linear models (pid_design.m, stance leg) then trimmed in this
%  simulation (Kp x 0.9); see results_physics/pid_final/PID_README.md. The LQR's own averaged pitch gains
%  (Kp [-0.442 0.021], Kd [-0.276 0.345]) fall within ~1 s as a plain PID.
% Firmware-in-the-loop options (walk/stand on command, as in firmware/biped_walker):
%  cmd       [t walk; ...] command schedule (walk = 1 walk forward, 0 stand still); runs to tEnd
%  ctrlHz    controller rate (gait clock, observer, LQR) - inf = every physics step
%  pwmHz     servo command refresh (held between pulses);  quantDeg  servo command resolution
%  linkHz    (carrier servos) the controller sends each servo at most linkHz over I2C, not in step with the carrier's own
%            pulse frame (pwmHz 45.8): a second sample-and-hold before the pwmHz one; linkPhase = its offset (0..1 of a period)
%  decelD    gait time [s] used to slow down into the standing pose;  rampT  start-up ramp [s]
%  standFrac standing phase as a fraction of the double support (0 = its start, 0.5 = middle).
%            0 is the one that works: standing at mid double support and walking off from there falls.
% Robot-matching options (2026-11-26, docs/SPEC_floor_balance_and_walk_validation.md, R3-R5):
%  ctrlFrom  struct of option overrides = the design the CONTROLLER was made for (its gait plan and LQR table), run on
%            the plant given by the main options. E.g. the short-leg tables in the firmware on the as-built 100 mm legs.
%            The servos reproduce the commanded team angles q, so the plan is shifted by the two models' TH_CAD difference.
%  fwStart   [settle glide fade] s: the firmware's unlock sequence (needs cmd): stand in the rest pose restQ [deg, team
%            angles], glide to the plan's standing pose (min-jerk), then fade the balance in linearly. Walk commands wait.
%  imuOffDeg IMU pitch reads this much too high;  zeroErrDeg [1x4] servo zero errors in the team angles q [deg]
base.ctrlFrom = []; base.fwStart = []; base.restQ = [7.5 0 -7.5 0]; base.imuOffDeg = 0; base.zeroErrDeg = [0 0 0 0];
% 'export' mode: exportTo = header file name in firmware/biped_walker ('' = gait_tables.h, the set the firmware builds by
% default); exportStandOnly = true marks the set as not passed for walking (the firmware then refuses w and home).
base.exportTo = ''; base.exportStandOnly = false;
% Joint play and give (2026-11-26): the real joint sits at the servo angle + an offset that follows the load on it.
%  jointPlayDeg  free travel of each joint [deg, total; scalar or 1x4 in joint order] (backlash). The joint moves across
%                its gap only while the load torque on it exceeds a friction torque jointPlayT0 [N m], at a speed of
%                (excess torque)/jointPlayB [N m s/rad], and stops at the ends of the gap (half the travel each way).
%                2 mm of free movement at the foot with equal play in hip and knee is 2/(200+100) rad = 0.38 deg per joint.
%  jointSagDegNm elastic give [deg per N m], added on top. NOT USABLE YET: at 10 and 30 deg per N m the run diverges at once
%                (the quasi-static torque feeds straight back into the joint angle); it needs a proper joint spring.
% The load torque is taken quasi-statically from the foot forces and the leg weight (no inertia terms), through a
% 10 ms filter (the contact forces are spiky).
base.jointPlayDeg = 0; base.jointSagDegNm = 0; base.jointPlayT0 = 0.01; base.jointPlayB = 0.03;
% tabLoad: share of the model's contact stiffness that the feet's inward tabs really have (1 = rigid tab as modelled,
% 0 = the tab carries nothing). The tab is a thin cantilever and only spans the middle of the sole (about +-5 deg of arc).
base.tabLoad = 1;
base.tabShiftMM = 0;
base.flatMM = 0; base.flatAtMM = 0;   % design test: flat patch in the sole and tab [mm long, mm along the sole, - = heel]
base.soleR = 0;                         % design test (2026-12-05): sole radius [mm], 0 = as printed (200)
base.tabLenScale = 1; base.footOutMM = 0;  % design test (2026-12-05): tab length factor; outer foot edge moved out [mm]
% standTrim: STANDING AUTO-TRIM (2026-11-30). A knee zero error shows as a steady pitch while the robot stands with the
% balance on (sim: knees 3 deg back -> -3.8 deg, 2 back -> -2.5, 3 forward -> +6.8; joint play alone -> 0). While it
% stands (balance fully faded in, no walk command yet) both knee zeros are moved at standTrim x pitch [1/s] until the
% pitch is 0, then frozen when the walk starts. 0 = off. Limit standTrimMax [deg].
base.standTrim = 0; base.standTrimMax = 6;
% flTrimDeg / flBalDeg (2026-12-06, floor slope): the floor pitch the controller has been told [deg, the IMU's sign]:
% flTrimDeg is taken off the pitch the standing trim drives to 0 (the firmware's contact hold with fl_p: the stance is
% set square to the floor), flBalDeg off the pitch the balance sees (fl_bal x fl_p). 0 = plumb, as before.
base.flTrimDeg = 0; base.flBalDeg = 0;
% Servo realism (2026-11-30, after the robot's left knee swung at 4 Hz with set 7 at k_scale 1, which the plain model does
% not show): servoRateDps = top speed of the true servo [deg/s] (inf = none); servoDelayMs = dead time between the pulse
% and the servo starting to follow it [ms]. Both act on the TRUE servo only; the controller's observer does not know.
base.servoRateDps = inf; base.servoDelayMs = 0;
% lqrKneeScale: the balance corrections of the two KNEES times this (hips unchanged). On the robot (2026-11-30) the standing
% knee's correction swings at 5 Hz, at k_scale 1 while standing and at 0.75 as soon as it is on one leg.
base.lqrKneeScale = 1;
% ---- firmware-in-the-loop additions of 2026-11-30 (docs/SPEC_tilt_balance_controller.md) ----
% soleFacets  true: the sole's contact points stay on the shin mesh's facets (straight edges of about 10 mm, as printed:
%             the user's g-code shows 8 to 10 mm edges, 0.06 mm proud at the corners) instead of being put on the R200 circle.
% kneeSsOnly  true: lqrKneeScale acts only from the lift to the end of the loading (gait time in the step >= the double
%             support), as the firmware's k_knee; in the rock the knees keep the full gain.
% fwSeq       struct: the firmware's step sequence, driven here instead of 'cmd' (cmd must still be non-empty: [0 0]):
%             steps (number), standS (standing before the first step, after the balance is in), walkS (walk request
%             held this long), stopPh (gait time in the step where the stop lands; [] = the standing phase), pauseS
%             (balance there), finS (finish move), betweenS (standing between steps), fin (false = no finish move:
%             a plain stop at the standing phase).
% phiRun      struct: chassis rotation applied at run time on top of a level plan, as Gait.h GAIT_PHI_RUNTIME: deg
%             (-18 = top back), out (s for the gate to fall), fin (gate target in the finish move), ref (share used as
%             the balance's pitch reference), scale. Schedule per step: 0 in the lift, in over the carry, held, out over
%             the next rock. Use it with a gait planned WITHOUT tilt.
% tiltFb      struct: the tilt balance loop: both hips together by -(kp*e + kd*de + ki*int e) [rad per rad, s, 1/s],
%             limited to maxDeg, slewed at rateDps, e low-passed with tau [s]; sig 'pitch' (pitch error) or 'contact'
%             (pitch error + the standing leg's hip and knee deviations = where the contact is on the sole).
base.soleFacets = false; base.kneeSsOnly = false; base.fwSeq = []; base.phiRun = []; base.tiltFb = []; base.ccFb = []; base.ldFb = []; base.ctFb = [];   % test of a foot design: the inward tabs moved this far along the sole [mm, + = toward the toe, - = toward the heel]
% hipRollDegNm: sideways give of each leg at its hip [deg per N m] (0 = rigid, as the model always was). The whole leg turns
% about the fore-aft axis through its hip joint by (load moment about that axis) x hipRollDegNm, with a first-order lag
% hipRollLag [s] (quasi-static: no leg inertia about this axis). Measured 2026-11-26: standing on one foot the chassis rolls
% 7.5 deg under about 0.16 N m, i.e. about 47 deg per N m.
base.hipRollDegNm = 0; base.hipRollLag = 0.05;
% Filter on the gyro pitch rate before the balance controller uses it (firmware 2026-11-27, against the 27-30 Hz shake of
% the servos and legs): rateLpHz = 2nd-order Butterworth low-pass cutoff [Hz], rateNotchHz / rateNotchQ = notch. 0 = off.
% The controller design does not know about it: these options only test that the balance tolerates the lag.
base.rateLpHz = 0; base.rateNotchHz = 0; base.rateNotchQ = 2.5;
% gyroNoiseDps: noise on the gyro pitch rate [deg/s, standard deviation], a new value every control tick (the robot's
% gyro at rest shows 0.1 to 0.3 deg/s). Fixed random seed, so runs can be compared.
base.gyroNoiseDps = 0;
if nargin > 1, f = fieldnames(ov); for j = 1:numel(f), base.(f{j}) = ov.(f{j}); end, end
outDir = fullfile(here, 'results_physics', base.tag); if ~exist(outDir, 'dir'), mkdir(outDir); end
Mdl = buildModel(here, base.shinMass, base.battDrop, base);
if strcmp(mode, 'modelout')
  % The fore-aft (planar) model of this robot, for make_balanced_gait.m: masses, centres of mass, knee, sole arcs.
  % Frame: origin on the hip axis, y up, z forward, CAD pose (joint rotations th = 0; gait angle q = qcad - th).
  PM = struct('m', Mdl.m, 'c0', Mdl.c0(2:3, :), 'K', Mdl.K(2:3), 'Rf', Mdl.Rf, 'q1cad', Mdl.q1cad, 'q2cad', Mdl.q2cad, ...
              'arcC', zeros(2, 2), 'arcEnds', zeros(2, 2), 'tabEnds', zeros(2, 2), 'report', Mdl.report);
  for L = 1:2
    c = Mdl.arcC{L}; P = Mdl.foot{L}; dr = hypot(P(2, :) - c(2), P(3, :) - c(3));
    on = abs(dr - Mdl.Rf) < 2e-4 & P(2, :) < c(2);
    PM.arcC(:, L) = c(2:3);
    PM.arcEnds(L, :) = [min(Mdl.footArc{L}(on)) max(Mdl.footArc{L}(on))];                                  % sole arc, along the sole [m], + = toe
    PM.tabEnds(L, :) = [min(Mdl.footArc{L}(on & Mdl.footTab{L})) max(Mdl.footArc{L}(on & Mdl.footTab{L}))];  % the part with the inward tab
  end
  save(fullfile(outDir, 'planar_model.mat'), '-struct', 'PM');
  % leg_samples.mat, for analysis/check_leg_contact.py (do the two legs touch in a simulated walk?): surface points of each
  % leg body on a 3 mm grid, same frame, all three axes [m] (x = sideways, the left leg at +x). S2..S5 = thigh L, thigh R,
  % shin/foot L, shin/foot R; K = knee; hipX = where each leg's sideways give (rho in motion.csv) turns it, on the hip axis.
  LS = struct('S2', Mdl.legS{2}, 'S3', Mdl.legS{3}, 'S4', Mdl.legS{4}, 'S5', Mdl.legS{5}, 'K', Mdl.K, 'hipX', Mdl.c0(1, 2:3)); %#ok<NASGU>
  save(fullfile(outDir, 'leg_samples.mat'), '-struct', 'LS');
  fprintf('%s\nPlanar model saved: %s\n  sole arc L %.1f..%.1f, R %.1f..%.1f mm; tab L %.1f..%.1f, R %.1f..%.1f mm\n', Mdl.report, fullfile(outDir, 'planar_model.mat'), ...
          1e3*PM.arcEnds(1, :), 1e3*PM.arcEnds(2, :), 1e3*PM.tabEnds(1, :), 1e3*PM.tabEnds(2, :));
  return
end
gait = loadGait(here, Mdl, base.gaitDir);
fid = fopen(fullfile(outDir, 'physics_summary.txt'), 'w'); cleanup = onCleanup(@() fclose(fid));
say = @(varargin) fprintf_both(fid, varargin{:});
say('Team ABC biped - 3D physics tip-over check (%s)\n', datestr(now, 'yyyy-mm-dd HH:MM'));
say('Gait: %s (step %.0f mm, single-support roll +-%.0f mm, tab covers +-21 mm)\n\n', base.gaitDir, 1e3*gait.step, 1e3*gait.T);
say('%s\n', Mdl.report);
sup = interp1(gait.tdata, gait.supp, mod(gait.tg, gait.Tc), 'previous', 'extrap');
say('Torso tilt needed for static balance (legs at their planned angles to the floor): %.1f to %.1f deg (double support %.1f to %.1f deg)\n\n', ...
    rad2deg(min(gait.phiFF)), rad2deg(max(gait.phiFF)), rad2deg(min(gait.phiFF(sup == 0))), rad2deg(max(gait.phiFF(sup == 0))));
if strcmp(mode, 'ffonly'), return, end
if strcmp(mode, 'clearance')
  % kinematic check over one planned gait cycle (no dynamics): side gaps leg-leg and leg-battery, worst phase
  n = numel(gait.tg); bl = inf(n, 1); lg = inf(n, 1);
  for i = 1:n, [bl(i), lg(i)] = legClearance(Mdl, gait.th(i, :)); end
  [b0, ib] = min(bl); [l0, il] = min(lg);
  say('Planned gait, side clearance: leg to leg min %.1f mm at %.0f%% of the cycle; leg to battery min %.1f mm at %.0f%% of the cycle\n', ...
      1e3*l0, 100*gait.tg(il)/gait.Tc, 1e3*b0, 100*gait.tg(ib)/gait.Tc);
  say('  fraction of the cycle with leg-leg overlap %.0f%%, with leg-battery overlap %.0f%%\n', 100*mean(lg < 0), 100*mean(bl < 0));
  [~, ~, who] = legClearance(Mdl, gait.th(ib, :)); say('  battery overlap at its worst: %s\n', who);
  [~, ~, ~, who2] = legClearance(Mdl, gait.th(il, :)); say('  leg-leg overlap at its worst: %s\n', who2);
  Mc = Mdl; Mc.battBox = Mdl.chBox; cl = inf(n, 1);          % same check against the chassis below the rev E floor top
  for i = 1:n, cl(i) = legClearance(Mc, gait.th(i, :)); end
  [c0, ic] = min(cl); [~, ~, whoC] = legClearance(Mc, gait.th(ic, :));
  say('Leg to chassis bottom (below Y 882.5 mm, box X %.1f..%.1f, height %.1f..%.1f mm): min %.1f mm at %.0f%% of the cycle, overlap %.0f%% of the cycle\n  %s\n', ...
      1e3*Mdl.chBox(1, :), 1e3*Mdl.chBox(2, :), 1e3*c0, 100*gait.tg(ic)/gait.Tc, 100*mean(cl < 0), whoC);
  % highest leg point under the chassis footprint over the cycle: how far above the chassis bottom the legs reach
  B = Mdl.chBox; best = -inf; bw = [];
  for i = 1:n
    th = gait.th(i, :);
    for b = 4:5   % shins/feet (the thighs hang beside the chassis)
      V = Mdl.legS{b}; L = b - 3; P = rotX(th(2*L - 1))*Mdl.K + rotX(th(2*L - 1) + th(2*L))*(V - Mdl.K);
      in = P(1, :) > B(1, 1) & P(1, :) < B(1, 2) & P(3, :) > B(3, 1) & P(3, :) < B(3, 2) & P(2, :) < B(2, 2);
      if any(in), [y, j] = max(P(2, in)); if y > best, q = P(:, in); best = y; bw = [q(:, j); b; i]; end, end
      nr = P(1, :) > B(1, 1) - 0.005 & P(1, :) < B(1, 2) + 0.005 & P(3, :) > B(3, 1) - 0.005 & P(3, :) < B(3, 2) + 0.005 & P(2, :) > B(2, 1) - 0.003;
      if any(nr), if ~exist('near', 'var'), near = zeros(3, 0); end, near = [near P(:, nr)]; end %#ok<AGROW>

    end
  end
  if ~isempty(bw)
    say('  highest leg point under the chassis footprint: %.1f mm above the chassis bottom (%s at x %.1f, fore-aft %.1f mm, %.0f%% of the cycle)\n', ...
        1e3*(best - B(2, 1)), 'shin/foot',1e3*bw(1), 1e3*bw(3), 100*gait.tg(bw(5))/gait.Tc);
  end
  if exist('near', 'var')   % where the shins come within 3 mm of the chassis bottom height (footprint +5 mm)
    say('  shin points within 3 mm of the chassis bottom height (footprint +5 mm): %d; |x| %.1f..%.1f, fore-aft %.1f..%.1f mm\n', ...
        size(near, 2), 1e3*min(abs(near(1, :))), 1e3*max(abs(near(1, :))), 1e3*min(near(3, :)), 1e3*max(near(3, :)));
    up = near(2, :) - B(2, 1); fa = near(3, :); edgeD = min(B(3, 2) - fa, fa - B(3, 1));   % distance in from the front/back face
    for dd = -2:1:12, k = edgeD > dd/1000; if any(k), say('    more than %d mm in from the front/back face: highest %.1f mm above the bottom\n', dd, 1e3*max(up(k))); end, end
    % rev G shin reliefs (build_revG.ps1): stepped bottom corner notches |x| >= 40 mm from the chassis centre, 6 mm
    % tall for 4 mm in from the front/back face, 3 mm tall from 4 to 8 mm in -> the remaining solid inside the footprint
    xc = mean(B(1, :)); xin = abs(near(1, :) - xc) <= B(1, 2) - xc;
    notch = abs(near(1, :) - xc) >= 0.040 & ((edgeD < 0.004 & up < 0.006) | (edgeD < 0.008 & up < 0.003));
    k = xin & edgeD > 0 & ~notch;
    if any(k), [u, j] = max(up(k)); q = near(:, k); e = edgeD(k);
      say('  with the rev G corner notches: highest shin point inside the chassis outline %.1f mm above the bottom (negative = clear) at x %.2f (centre %.2f), fore-aft %.2f mm, %.2f mm in from the face\n', ...
          1e3*u, 1e3*q(1, j), 1e3*xc, 1e3*q(3, j), 1e3*e(j));
    else, say('  with the rev G corner notches: no shin point inside the chassis outline within 3 mm of the bottom\n'); end
  end
  save(fullfile(outDir, 'clearance.mat'), 'bl', 'lg', 'cl');
  return
end
if strcmp(mode, 'stills')
  % report stills: one full stride at steady walking, camera turned with the robot so it is always side-on
  if base.lqrOn, [gait.K, gait.Ktau] = lqrTable(Mdl, gait, base); gait.K = fixGains(gait.K, gait.Ktau, gait, base); end
  r = simulate(Mdl, gait, base); Lg = r.log; t = Lg.t;
  if isfield(base, 'stillsDt'), dts = base.stillsDt; else, dts = (gait.Tc/(1.6/base.Tstep))/8; end
  if isfield(base, 'stillsTau')
    % frames at chosen gait phases (gait time tau, steady walking: t = T0 + Tr + (tau - sf Tr/2)/sf), labelled
    sf = 1.6/base.Tstep; tt = 0.5 + 1.0 + (base.stillsTau - sf*1.0/2)/sf; lbl = base.stillsLabels;
  else
    t1 = base.stillsStart; tt = t1 + (0:7)*dts; lbl = {};
  end
  nF = numel(tt);
  f = figure('Visible', 'off', 'Position', [100 100 250*nF 820], 'Color', 'w');
  tl = tiledlayout(f, 2, nF, 'TileSpacing', 'none', 'Padding', 'compact');
  if ~isempty(lbl), tl.OuterPosition = [0 0 1 0.9]; end      % room for the title above the frame labels
  for row = 1:2
    for j = 1:nF
      [~, i] = min(abs(t - tt(j))); ax = nexttile(tl);
      drawRobot(ax, Lg, i, Mdl);
      if ~isempty(lbl)   % zoom on the robot (drawRobot's limits are sized for the larger designs)
        cc = Lg.c(:, i); ax.XLim = cc(1) + [-0.085 0.085]; ax.YLim = cc(3) + [-0.095 0.095]; ax.ZLim = [-0.004 0.185];
      end
      fwd = Lg.R(:, 3, i); psi = rad2deg(atan2(fwd(1), fwd(3)));
      if row == 1
        view(ax, 90 - psi, 4);
        if isempty(lbl), title(ax, sprintf('t = %.2f s', t(i)), 'FontWeight', 'normal', 'FontSize', 11);
        else, title(ax, [lbl{j}, {sprintf('(%.0f%% of the cycle)', 100*mod(base.stillsTau(j), gait.Tc)/gait.Tc)}], 'FontWeight', 'normal', 'FontSize', 10); end
      else, view(ax, -psi, 4); end
      axis(ax, 'off');
    end
  end
  if isempty(lbl), title(tl, base.stillsTitle, 'FontSize', 13);
  else, annotation(f, 'textbox', [0 0.93 1 0.07], 'String', base.stillsTitle, 'EdgeColor', 'none', ...
                   'HorizontalAlignment', 'center', 'VerticalAlignment', 'middle', 'FontSize', 13); end
  if isfield(base, 'stillsName'), nm = base.stillsName; else, nm = 'walking_stills.png'; end
  exportgraphics(f, fullfile(outDir, nm), 'Resolution', 140); close(f);
  say('%s', describe(r));
  return
end
if strcmp(mode, 'pose')
  % picture of the model standing in its start pose: isometric, side and front views of the CAD meshes
  [th0, ~] = gaitAt(gait, 0); C = config(th0, 0*th0, Mdl.m, Mdl.M, Mdl.c0, Mdl.I0, Mdl.K, Mdl.foot);
  R = eye(3); ymin = min([C.s{1}(2, :) C.s{2}(2, :)] - C.cT(2));
  Lg = struct('c', [0; -ymin; 0], 'R', R, 'cT', C.cT, 'th', th0);
  f = figure('Visible', 'off', 'Position', [100 100 1500 620], 'Color', 'w');
  tl = tiledlayout(f, 1, 3, 'TileSpacing', 'none', 'Padding', 'compact');
  vw = {[-50 18], [90 0], [0 0]}; nm = {'isometric', 'side (walks to the right)', 'front'};
  for j = 1:3
    ax = nexttile(tl); drawRobot(ax, Lg, 1, Mdl); view(ax, vw{j}(1), vw{j}(2)); axis(ax, 'off');
    title(ax, nm{j}, 'FontWeight', 'normal', 'FontSize', 12);
  end
  if isfield(base, 'poseTitle'), title(tl, base.poseTitle, 'FontSize', 14); end
  exportgraphics(f, fullfile(outDir, 'model_pose.png'), 'Resolution', 150); close(f);
  return
end
if strcmp(mode, 'standpose')
  % static standing poses with the servos holding fixed angles and NO balance control (the firmware's LOCKED / HOLD state).
  % base.poses: rows of team joint angles q [deg] = [left hip, left knee, right hip, right knee] (hip + = thigh forward,
  % knee + = shin forward relative to the thigh). For each pose: kinematic clearances (leg-leg, leg-battery, leg-chassis
  % bottom), then 3 runs of 4 s standing: no push, a fore-aft push and a sideways push of base.pushBW x body weight for 0.1 s.
  % Holding torque = mean |servo torque| over the last second of the no-push run (servo current, so power, scales with it).
  % Writes standpose.csv (one row per pose).
  cad = [Mdl.q1cad Mdl.q2cad Mdl.q1cad Mdl.q2cad]; Mc = Mdl; Mc.battBox = Mdl.chBox;
  if ~isfield(base, 'pushBW'), base.pushBW = 0.1; end
  W = Mdl.M*9.81; rows = {};
  for i = 1:size(base.poses, 1)
    q = base.poses(i, :); th = cad - deg2rad(q);
    [bl, lg] = legClearance(Mdl, th); cl = legClearance(Mc, th); bc = battClearance(Mdl, th);
    if isfield(base, 'clearOnly') && base.clearOnly
      % geometry only: smallest 3D distance between the left and right shin/foot surfaces (sampled points; feet tabs pass
      % each other fore-aft), and the same for the thighs
      Pl = rotX(th(1))*Mdl.K + rotX(th(1) + th(2))*(Mdl.legS{4} - Mdl.K); Pr = rotX(th(3))*Mdl.K + rotX(th(3) + th(4))*(Mdl.legS{5} - Mdl.K);
      D2 = sum(Pl.^2, 1)' + sum(Pr.^2, 1) - 2*(Pl'*Pr);          % squared distances (no toolbox needed)
      [d2, idx] = min(D2(:)); [ii, jj] = ind2sub(size(D2), idx); dmin = sqrt(max(d2, 0));
      say('pose q [%g %g %g %g] deg: shin/foot L-R closest %.1f mm (L point %s, R point %s mm), leg-leg side gap %.1f mm, leg-battery %.1f mm, leg-chassis %.1f mm\n', ...
          q, 1e3*dmin, mat2str(round(1e4*Pl(:, ii)')/10), mat2str(round(1e4*Pr(:, jj)')/10), 1e3*lg, 1e3*bl, 1e3*cl);
      continue
    end
    o = base; o.poseTh = th; o.Tstep = inf; o.cycles = 0; o.lqrOn = false; o.pidOn = false; o.ctrlMode = 'none';
    o.cmd = []; o.tStopAfter = 3.5;
    pushes = {[0; 0; 0], [0; 0; base.pushBW*W], [base.pushBW*W; 0; 0]}; res = cell(1, 3);
    for k = 1:3
      o.push = struct('tau', 0, 'F', pushes{k}, 'dur', 0.1); res{k} = simulate(Mdl, gait, o);
    end
    if isfield(base, 'glideTo')     % glide rest pose -> base.glideTo (the walking start pose) and back, balance off
      thB = cad - deg2rad(base.glideTo); g = base.glideT; og = o; og.push = struct('tau', 0, 'F', [0; 0; 0], 'dur', 0); og.tStopAfter = 1 + g + 1.5;
      og.poseA = th; og.poseB = thB; og.poseRamp = [1.0 g]; rg1 = simulate(Mdl, gait, og);
      og.poseA = thB; og.poseB = th; og.poseTh = thB; rg2 = simulate(Mdl, gait, og);
      gl = @(rr) ternary(rr.fell, sprintf('FELL %.1f s', rr.tFall), sprintf('up, tilt %.1f/%.1f, slip %.1f mm, peak torque hip %.3f knee %.3f N m', rr.maxRoll, rr.maxPitch, 1e3*rr.slip, rr.pkHip, rr.pkKnee));
      say('  glide %.1f s to [%g %g %g %g]: %s | and back: %s\n', g, base.glideTo, gl(rg1), gl(rg2));
    end
    r = res{1}; lgx = r.log; last = lgx.t > lgx.t(end) - 1;
    holdT = [mean(abs(r.tqHip(last, :)), 1) mean(abs(r.tqKnee(last, :)), 1)];   % [hipL hipR kneeL kneeR] N m
    up = squeeze(lgx.R(:, 2, :)); pit = rad2deg(atan2(up(3, :), up(2, :))); rol = rad2deg(atan2(up(1, :), up(2, :)));
    st = @(rr) ternary(rr.fell, sprintf('FELL %.1f s', rr.tFall), sprintf('up, tilt %.1f/%.1f', rr.maxRoll, rr.maxPitch));
    say('pose q [%g %g %g %g] deg: leg-leg gap %.1f mm, leg-battery %.1f mm (vertical %.1f), leg-chassis %.1f mm | settled pitch %.1f roll %.1f deg | hold torque hip %.3f/%.3f knee %.3f/%.3f N m (sum %.3f) | still: %s | fore-aft push: %s | side push: %s\n', ...
        q, 1e3*lg, 1e3*bl, 1e3*bc, 1e3*cl, mean(pit(last)), mean(rol(last)), holdT, sum(holdT), st(res{1}), st(res{2}), st(res{3}));
    rows(end+1, :) = {q(1), q(2), q(3), q(4), 1e3*lg, 1e3*bl, 1e3*bc, 1e3*cl, mean(pit(last)), mean(rol(last)), holdT(1), holdT(2), holdT(3), holdT(4), sum(holdT), ...
                      res{1}.fell, res{2}.fell, res{3}.fell, res{2}.maxPitch, res{3}.maxRoll}; %#ok<AGROW>
    T = cell2table(rows, 'VariableNames', {'qLH', 'qLK', 'qRH', 'qRK', 'legGap', 'legBatt', 'battVert', 'legChassis', 'pitch', 'roll', ...
        'tHipL', 'tHipR', 'tKneeL', 'tKneeR', 'tSum', 'fellStill', 'fellFore', 'fellSide', 'pushPitch', 'pushRoll'});
    writetable(T, fullfile(outDir, 'standpose.csv'));
  end
  return
end
if base.lqrOn
  if ~isempty(base.ctrlFrom)
    bc = base; fc = fieldnames(base.ctrlFrom); for j = 1:numel(fc), bc.(fc{j}) = base.ctrlFrom.(fc{j}); end
    bc.ctrlFrom = [];
    MdlC = buildModel(here, bc.shinMass, bc.battDrop, bc); gC = loadGait(here, MdlC, bc.gaitDir);
    [gC.K, gC.Ktau, info] = lqrTable(MdlC, gC, bc); gC.K = fixGains(gC.K, gC.Ktau, gC, bc);
    cadP = [Mdl.q1cad Mdl.q2cad Mdl.q1cad Mdl.q2cad]; cadC = [MdlC.q1cad MdlC.q2cad MdlC.q1cad MdlC.q2cad];
    gC.th = gC.th + (cadP - cadC);        % same team angles q = cad - th on both models
    gait = gC;
    say('CONTROLLER FROM ANOTHER DESIGN: gait %s and its LQR table (legScale %.2f, kneeAtHip %d, lqrInDeg %.2f, total %.1f g) on this plant (legScale %.2f, total %.1f g)\n', ...
        bc.gaitDir, bc.legScale, bc.kneeAtHip, bc.lqrInDeg, 1e3*MdlC.M, base.legScale, 1e3*Mdl.M);
    q0 = rad2deg(cadP - gaitAt(gait, base.standFrac*gait.TdsS));
    say('  standing pose commanded (team angles): hips %+.1f / %+.1f deg, knees %+.1f / %+.1f deg\n', q0([1 3 2 4]));
  else
    [gait.K, gait.Ktau, info] = lqrTable(Mdl, gait, base); gait.K = fixGains(gait.K, gait.Ktau, gait, base);
  end
  say('LQR (gain-scheduled over %d gait phases): closed-loop slowest pole %.2f 1/s (open loop fastest unstable %.2f 1/s); |K| range %.2f..%.2f\n\n', ...
      numel(gait.Ktau), info.slowest, info.openUnst, info.kmin, info.kmax);
end

if isfield(base, 'Iscale'), Mdl.I0 = Mdl.I0*base.Iscale; end
if strcmp(mode, 'sanity')
  % (a) standing still: must stay put and level
  o = base; o.Tstep = inf; o.cycles = 0; o.push = struct('tau', 0, 'F', [0; 0; 0], 'dur', 0); o.tStopAfter = 3;
  a = simulate(Mdl, gait, o);
  say('Sanity (a) standing 3 s: tilt %.3f / %.3f deg, drift %.3f mm, sink %.3f mm\n', a.maxRoll, a.maxPitch, 1e3*norm(a.log.c([1 3], end) - a.log.c([1 3], 1)), 1e3*(a.log.c(2, 1) - a.log.c(2, end)));
  % (b) standing, 0.1 s forward nudge: rocks like a rocking chair and settles
  [th0, ~] = gaitAt(gait, 0); C = config(th0, 0*th0, Mdl.m, Mdl.M, Mdl.c0, Mdl.I0, Mdl.K, Mdl.foot);
  hc = C.cT(2) - min([C.s{1}(2, :) C.s{2}(2, :)]);
  for mu = [0.5 1.5]
    o.mu = mu; o.push = struct('tau', 0, 'F', [0; 0; 0.05], 'dur', 0.1); o.tStopAfter = 6;
    b = simulate(Mdl, gait, o);
    up = squeeze(b.log.R(:, 2, :)); p = rad2deg(atan2(up(3, :), up(2, :))); tt = b.log.t';
    k = tt > b.tPush + 0.3; pz = p(k) - mean(p(k)); tz = tt(k);
    zc = tz(find(pz(1:end-1) < 0 & pz(2:end) >= 0));
    say('Sanity (b) 0.05 N x 0.1 s nudge, friction %.1f: pitch amplitude %.2f deg, rocking period %.3f s, foot slip %.2f mm\n', ...
        mu, (max(pz) - min(pz))/2, mean(diff(zc)), 1e3*b.slip);
    % rolling check: COM forward speed vs (COM height x pitch rate); energy check
    dtl = mean(diff(tt)); vz = gradient(b.log.c(3, :), dtl); vy = gradient(b.log.c(2, :), dtl); pr = gradient(deg2rad(p), dtl);
    kk = find(k);
    ratio = (max(vz(kk)) - min(vz(kk)))/(max(pr(kk)) - min(pr(kk)));
    E = 0.5*Mdl.M*(vz.^2 + vy.^2) + 0.5*C.Ic(1, 1)*pr.^2 + Mdl.M*9.81*b.log.c(2, :);
    say('   COM speed / pitch rate = %.1f mm/rad (rolling would be ~%.0f, the COM height); energy drift %.2e J of %.2e J swing\n', ...
        1e3*ratio, 1e3*hc, max(E(kk)) - min(E(kk)), 0.5*C.Ic(1, 1)*max(pr(kk))^2 + 0.5*Mdl.M*max(vz(kk))^2);
    xc = b.log.c(3, kk); say('   COM fore-aft travel %.2f mm, contact-point travel %.2f mm\n', 1e3*(max(xc) - min(xc)), 1e3*0.2*deg2rad(max(pz) - min(pz)));
  end
  % expected small-rocking period of a rigid body on a rocker: w^2 = m g e / (I_com + m hc^2),
  % e = COM depth below the rocker centre, hc = COM height above the floor
  [th0, ~] = gaitAt(gait, 0); C = config(th0, 0*th0, Mdl.m, Mdl.M, Mdl.c0, Mdl.I0, Mdl.K, Mdl.foot);
  floorY = min([C.s{1}(2, :) C.s{2}(2, :)]); hc = C.cT(2) - floorY; Rc = 0.200; e = Rc - hc;
  Texp = 2*pi*sqrt((C.Ic(1, 1) + Mdl.M*hc^2)/(Mdl.M*9.81*e));
  say('  expected rocking period (rigid body on a %.0f mm rocker, COM %.1f mm up, %.1f mm below the rocker centre): %.3f s\n', 1e3*Rc, 1e3*hc, 1e3*e, Texp);
  % geometric check: COM height above the lowest contact point vs pitch (rolling rigid body)
  ph = deg2rad(-4:1:4); hh = zeros(size(ph));
  for j = 1:numel(ph)
    Rp = rotX(ph(j)); pts = Rp*([C.s{1} C.s{2}] - C.cT); hh(j) = -min(pts(2, :));
  end
  pf = polyfit(ph, hh, 2);
  say('  COM height vs pitch: %s mm -> e_eff = %.1f mm (wheel model %.1f)\n', mat2str(round(1e4*hh)/10), 1e3*2*pf(1), 1e3*e);
  [~, iL] = min(C.s{1}(2, :)); [~, iR] = min(C.s{2}(2, :));
  say('  lowest contact points (torso frame, mm): L %s  R %s\n', mat2str(round(1e4*C.s{1}(:, iL)')/10), mat2str(round(1e4*C.s{2}(:, iR)')/10));
  say('  inertia about COM (g m^2): %s\n', mat2str(round(1e6*C.Ic)/1e3));
  return
end
if strcmp(mode, 'dtcheck')
  o = base; o.cycles = 1; a = simulate(Mdl, gait, o); o.dt = 5e-5; b = simulate(Mdl, gait, o);
  say('dt check (1 cycle): dt 1e-4 -> max roll %.3f, pitch %.3f deg, z %.2f mm | dt 5e-5 -> %.3f, %.3f deg, z %.2f mm\n', ...
      a.maxRoll, a.maxPitch, 1e3*a.dist, b.maxRoll, b.maxPitch, 1e3*b.dist);
  return
end

if strcmp(mode, 'pidtune')
  % batch of PID cases (base.cases = cell array of option structs), each a walk-on-command test; one CSV row each
  rows = {};
  for i = 1:numel(base.cases)
    o = base; f = fieldnames(base.cases{i}); for j = 1:numel(f), o.(f{j}) = base.cases{i}.(f{j}); end
    if isempty(o.cmd), o.cmd = [0 0; 1 1]; o.tEnd = 13; end
    tic; r = simulate(Mdl, gait, o);
    lbl = sprintf('Kp [%g %g] Ki [%g %g] Kd [%g %g] legs %s', o.pidKp, o.pidKi, o.pidKd, o.pidLegs);
    say('%s (%.0f s):\n%s', lbl, toc, describe(r));
    if r.fell, tf = r.tFall; else, tf = nan; end
    rows(end+1, :) = {o.pidKp(1), o.pidKp(2), o.pidKi(1), o.pidKi(2), o.pidKd(1), o.pidKd(2), o.pidLegs, r.fell, tf, 1e3*r.dist, r.maxPitch, r.maxRoll, r.yawDeg}; %#ok<AGROW>
    T = cell2table(rows, 'VariableNames', {'KpHip', 'KpKnee', 'KiHip', 'KiKnee', 'KdHip', 'KdKnee', 'legs', 'fell', 'tFall', 'dist_mm', 'maxPitch', 'maxRoll', 'yaw'});
    writetable(T, fullfile(outDir, 'pid_cases.csv'));
  end
  return
end
if strcmp(mode, 'quick')
  o = base; r = simulate(Mdl, gait, o);
  say('Quick %s Kp %.2f Kd %.3f knee %.1f hip %.1f: %s', base.ctrlMode, base.balKp, base.balKd, base.balKnee, base.balHip, describe(r));
  return
end
if strcmp(mode, 'startstop')
  % walk / stand on command (firmware gait clock): stand, walk, stop, stand, walk again, stop, stand
  o = base; if isempty(o.cmd), o.cmd = [0 0; 2 1; 10 0; 16 1; 23 0]; o.tEnd = 29; end
  tic; r = simulate(Mdl, gait, o);
  say('Start/stop on command (ctrl %g Hz, servo refresh %g Hz, resolution %g deg, stand phase %.2f of double support, decel %.2f s of gait, ramp %.1f s)\n', ...
      o.ctrlHz, o.pwmHz, o.quantDeg, o.standFrac, o.decelD, o.rampT);
  say('  commands: %s\n', mat2str(o.cmd));
  say('%s', describe(r)); say('  (sim %.0f s in %.0f s)\n', r.tEnd, toc);
  ssReport(r, say);
  % what the firmware would see: its fall limits (pitch 45 / roll 35 deg), and a 100 Hz trace like the robot's logs
  lg = r.log; up = squeeze(lg.R(:, 2, :)); pp = rad2deg(atan2(up(3, :), up(2, :)))'; rl = rad2deg(atan2(up(1, :), up(2, :)))';
  tBal = 0;
  if ~isempty(o.fwStart)
    tBal = o.fwStart(1) + o.fwStart(2);
    say('  firmware start: rest pose [%g %g %g %g] for %.1f s, glide %.1f s, balance x%.2f fades in from t = %.2f s over %.1f s\n', o.restQ, o.fwStart(1), o.fwStart(2), o.lqrScale, tBal, o.fwStart(3));
  end
  iF = find(abs(pp) > 45 | abs(rl) > 35, 1);
  if isempty(iF), say('  firmware fall limits: not reached (pitch %+.1f..%+.1f deg, roll %+.1f..%+.1f deg over the run)\n', min(pp), max(pp), min(rl), max(rl));
  else
    say('  FIRMWARE FALL LIMIT reached at t = %.2f s (%.2f s after the balance starts to fade in): pitch %+.1f, roll %+.1f deg -> falling %s\n', ...
        lg.t(iF), lg.t(iF) - tBal, pp(iF), rl(iF), ternary(abs(rl(iF)) > 35, 'sideways', ternary(pp(iF) > 0, 'FORWARD', 'BACKWARD')));
  end
  if base.rateLpHz > 0 || base.rateNotchHz > 0
    say('  gyro rate filter: low-pass %g Hz, notch %g Hz (Q %g)\n', base.rateLpHz, base.rateNotchHz, base.rateNotchQ);
  end
  if base.tabLoad ~= 1, say('  feet tabs carry %.0f %% of the modelled contact stiffness\n', 100*base.tabLoad); end
  if base.hipRollDegNm > 0
    say('  legs give sideways at the hip, %g deg per N m: leg turn over the run L %+.1f..%+.1f, R %+.1f..%+.1f deg\n', base.hipRollDegNm, ...
        rad2deg(min(lg.rho(:, 1))), rad2deg(max(lg.rho(:, 1))), rad2deg(min(lg.rho(:, 2))), rad2deg(max(lg.rho(:, 2))));
  end
  if any(base.jointPlayDeg > 0) || any(base.jointSagDegNm > 0)
    say('  joint play %s deg (total travel), give %s deg per N m: joint offset over the run %+.2f..%+.2f deg, load torque up to %.3f N m\n', ...
        mat2str(base.jointPlayDeg), mat2str(base.jointSagDegNm), rad2deg(min(lg.pJ(:))), rad2deg(max(lg.pJ(:))), max(abs(lg.tauJ(:))));
  end
  cadv = [Mdl.q1cad Mdl.q2cad Mdl.q1cad Mdl.q2cad]; ii = (1:10:numel(lg.t))';
  tr = [lg.t(ii) pp(ii) rl(ii) rad2deg(cadv - lg.th(ii, :))]; vn = {'t_s', 'pitch_deg', 'roll_deg', 'qLh', 'qLk', 'qRh', 'qRk'};
  if isfield(lg, 'du'), tr = [tr, -rad2deg(lg.du(ii, :))]; vn = [vn, {'duLh', 'duLk', 'duRh', 'duRk'}]; end
  tr = [tr, squeeze(lg.F(2, :, ii))'/(Mdl.M*9.81)]; vn = [vn, {'loadL_BW', 'loadR_BW'}];
  writetable(array2table(tr, 'VariableNames', vn), fullfile(outDir, 'trace.csv'));
  % motion.csv (100 Hz): the body and joint motion for the Unity playback (unity/ABC_biped_anim, RenderSimPlayback.cs).
  % Sim axes: X lateral (left leg at +X), Y up, Z forward. hip = the hip axis point the legs turn about (torso origin),
  % up / fwd = the torso's Y and Z axes in the world, th = joint angles as in gait_tables.h, rho = sideways turn of each leg.
  nI = numel(ii); hipW = zeros(nI, 3); upW = zeros(nI, 3); fwW = zeros(nI, 3);
  for kk = 1:nI
    Rk = lg.R(:, :, ii(kk)); hipW(kk, :) = (lg.c(:, ii(kk)) - Rk*lg.cT(:, ii(kk)))'; upW(kk, :) = Rk(:, 2)'; fwW(kk, :) = Rk(:, 3)';
  end
  mo = [lg.t(ii) hipW upW fwW lg.th(ii, :) lg.rho(ii, :) pp(ii) rl(ii)];
  mn = {'t_s', 'hipX', 'hipY', 'hipZ', 'upX', 'upY', 'upZ', 'fwdX', 'fwdY', 'fwdZ', 'thLh', 'thLk', 'thRh', 'thRk', 'rhoL', 'rhoR', 'pitch_deg', 'roll_deg'};
  if isfield(lg, 'du'), mo = [mo, -rad2deg(lg.du(ii, :))]; mn = [mn, {'duLh', 'duLk', 'duRh', 'duRk'}]; end
  % contact on each sole: where along the sole [mm, + = toe] and how much of it on the inward tab; floor force on each foot
  % fore-aft and sideways, in body weights
  mo = [mo, 1e3*lg.arc(ii, :), lg.tab(ii, :), squeeze(lg.F(3, :, ii))'/(Mdl.M*9.81), squeeze(lg.F(1, :, ii))'/(Mdl.M*9.81), squeeze(lg.F(2, :, ii))'/(Mdl.M*9.81)];
  mn = [mn, {'arcL_mm', 'arcR_mm', 'tabL', 'tabR', 'FzL_BW', 'FzR_BW', 'FxL_BW', 'FxR_BW', 'loadL_BW', 'loadR_BW'}];
  writetable(array2table(mo, 'VariableNames', mn), fullfile(outDir, 'motion.csv'));
  % torque.csv (the log's own rate, not thinned): the servo torque the motion needed at each joint (jointTorques), so that
  % the length of a peak can be read (analysis/check_servo_torque.py). The sim does not limit the torque.
  if isfield(r, 'tqHip')
    writetable(array2table([lg.t(:) r.tqHip r.tqKnee], 'VariableNames', {'t_s', 'tqLh', 'tqRh', 'tqLk', 'tqRk'}), fullfile(outDir, 'torque.csv'));
  end
  plotStartStop(r, outDir, 'startstop');
  if ~isfield(o, 'noGif') || ~o.noGif, animate(r, Mdl, fullfile(outDir, 'physics_startstop.gif')); end
  return
end
if strcmp(mode, 'stopsweep')
  % stop command at 8 phases across one gait cycle, then stand for 4 s
  say('Stop-command phase sweep (ctrl %g Hz, servo refresh %g Hz, resolution %g deg, stand phase %.2f)\n', base.ctrlHz, base.pwmHz, base.quantDeg, base.standFrac);
  rows = {};
  for kk = 0:7
    o = base; tS = 0.5 + 6.4 + kk*gait.Tc/8; o.cmd = [0 0; 0.5 1; tS 0]; o.tEnd = tS + 5.5; o.log = true;
    r = simulate(Mdl, gait, o);
    lg = r.log; st = find(lg.mode == 0 & lg.t > tS, 1); i1 = find(lg.t >= tS, 1);
    if isempty(st), tStand = nan; else, tStand = lg.t(st); end
    ph = nan; if ~isempty(i1), ph = mod(lg.tau(i1), gait.Tc)/gait.Tc; end
    say('  stop at t = %.2f s (gait phase %.2f of 1): %s', tS, ph, describe(r));
    if ~isnan(tStand)
      up = squeeze(lg.R(:, 2, lg.t > tStand)); pp = rad2deg(atan2(up(3, :), up(2, :)));
      say('    standing from t = %.2f s: pitch %.1f..%.1f deg, body moved %.1f mm while standing\n', tStand, min(pp), max(pp), ...
          1e3*norm(lg.c([1 3], end) - lg.c([1 3], st)));
    end
    rows(end+1, :) = {tS, ph, r.fell, tStand - tS, r.maxRoll, r.maxPitch}; %#ok<AGROW>
  end
  T = cell2table(rows, 'VariableNames', {'Stop_cmd_s', 'Gait_phase', 'Fell', 'Time_to_stand_s', 'Max_side_tilt_deg', 'Max_fore_aft_tilt_deg'});
  writetable(T, fullfile(outDir, 'stop_sweep.csv')); say('%s\n', evalc('disp(T)'));
  return
end
if strcmp(mode, 'export')
  exportFirmware(here, Mdl, gait, base);
  return
end
if strcmp(mode, 'savelqr')
  saveLqr(outDir, gait, info, base, say);
  return
end
if strcmp(mode, 'report')
  runs = {'none', 'Open loop (servos play the Gait B angles, no sensor feedback)', 'open_loop'
          'swing', 'IMU correction on the swing leg (stance hip rigid, swing leg follows the floor)', 'imu_swing'
          'ff+swing', 'Feedforward torso tilt + IMU swing correction', 'imu_ff'};
  for i = 1:size(runs, 1)
    o = base; o.ctrlMode = runs{i, 1}; o.cycles = 2; r = simulate(Mdl, gait, o);
    say('=== %s ===\n%s', runs{i, 2}, describe(r));
    % where the stance foot touched at the start of the first single-support phase
    i0 = find(r.log.tau >= gait.TdsS, 1);
    if isempty(i0), i0 = numel(r.log.t); end
    tSS = r.log.t(i0);
    say('  At the start of single support the left (stance) foot touches %.0f mm along its sole (plan %.0f mm; tab covers -21..+21).\n', 1e3*r.log.arc(i0, 1), -1e3*gait.T);
    sw = r.log.tau >= gait.TdsS & r.log.tau < gait.Ts;   % first single support (left stance)
    if any(sw), a = r.log.arc(sw, 1); say('  During that single support the stance contact ranged %.0f..%.0f mm (tab -21..+21).\n', 1e3*min(a), 1e3*max(a)); end
    xx = r.log.t > r.T0 & r.log.t < tSS; up = squeeze(r.log.R(:, 2, xx));
    if any(xx), say('  Torso pitch change during the first double-support roll: %.1f deg; body moved %.1f mm (plan %.0f mm).\n\n', ...
        rad2deg(atan2(up(3, end), up(2, end)) - atan2(up(3, 1), up(2, 1))), 1e3*(r.log.c(3, find(xx, 1, 'last')) - r.log.c(3, find(xx, 1))), 1e3*(gait.step - 2*gait.T)); end
    plotRun(r, gait, Mdl, outDir, runs{i, 3});
    if i <= 2, animate(r, Mdl, fullfile(outDir, ['physics_' runs{i, 3} '.gif'])); end
  end
  return
end
%% 1. Nominal gait: first open loop (servos just play the gait), then with the IMU pitch correction
if ~strcmp(mode, 'imu')
  o = base; o.ctrlK = 0; o.lqrOn = false; ol = simulate(Mdl, gait, o);
  say('=== Open loop (no IMU): 1.6 s/step, flat floor, friction 0.5 ===\n%s\n', describe(ol));
  plotRun(ol, gait, Mdl, outDir, 'open_loop');
  animate(ol, Mdl, fullfile(outDir, 'physics_open_loop.gif'));
end
if base.lqrOn, say('All runs below use the gain-scheduled LQR balance controller (input weight %.0f deg).\n\n', base.lqrInDeg); else, say('All runs below use the IMU pitch correction (gain %.1f, %.0f ms lag).\n\n', base.ctrlK, 1e3*base.ctrlTau); end
tic; nom = simulate(Mdl, gait, base);
say('=== Nominal: 1.6 s/step, flat floor, friction 0.5, %d cycles (%d steps) ===\n', base.cycles, 2*base.cycles);
say('%s(sim %.0f s of motion in %.0f s)\n\n', describe(nom), nom.tEnd, toc);
plotRun(nom, gait, Mdl, outDir, 'nominal');
animate(nom, Mdl, fullfile(outDir, 'physics_nominal.gif'));
if any(strcmp(mode, {'nominal', 'imu'})), return, end

%% 2. Speed, friction and floor-slope cases
cases = {
  'Slow 2.4 s/step',                 struct('Tstep', 2.4)
  'Brisk 1.3 s/step',                struct('Tstep', 1.3)
  'Fast 1.0 s/step',                 struct('Tstep', 1.0)
  'Slippery floor (friction 0.3)',   struct('mu', 0.3)
  'Very slippery (friction 0.2)',    struct('mu', 0.2)
  'Floor tilted 3 deg sideways',     struct('rollDeg', 3)
  'Floor tilted 5 deg sideways',     struct('rollDeg', 5)
  'Walking 3 deg downhill',          struct('pitchDeg', 3)
  'Walking 3 deg uphill',            struct('pitchDeg', -3)
};
rows = {};
rows(end+1, :) = {'Nominal 1.6 s/step', nom.fell, nom.maxRoll, nom.maxPitch, 1e3*nom.dist, nom.yawDeg, 1e3*nom.slip, nom.pkHip, nom.pkKnee};
runs = struct('name', {}, 'r', {});
for i = 1:size(cases, 1)
  o = base; f = fieldnames(cases{i, 2});
  for j = 1:numel(f), o.(f{j}) = cases{i, 2}.(f{j}); end
  r = simulate(Mdl, gait, o);
  say('=== %s ===\n%s\n', cases{i, 1}, describe(r));
  rows(end+1, :) = {cases{i, 1}, r.fell, r.maxRoll, r.maxPitch, 1e3*r.dist, r.yawDeg, 1e3*r.slip, r.pkHip, r.pkKnee}; %#ok<AGROW>
  runs(end+1) = struct('name', cases{i, 1}, 'r', r); %#ok<AGROW>
end
T = cell2table(rows, 'VariableNames', {'Case', 'Fell', 'Max_side_tilt_deg', 'Max_fore_aft_tilt_deg', ...
  'Distance_mm', 'Heading_drift_deg', 'Foot_slip_mm', 'Peak_hip_torque_Nm', 'Peak_knee_torque_Nm'});
writetable(T, fullfile(outDir, 'physics_cases.csv'));
say('=== Summary of cases ===\n%s\n', evalc('disp(T)'));
plotCases(nom, runs, outDir);

%% 3. Push recovery: largest 0.1 s push on the torso that does not tip it over
% Pushes are applied in the 2nd cycle, mid single support on the left foot (+X leg) and mid double support.
dirs = {'forward', [0 0 1]; 'backward', [0 0 -1]; 'outward (away from stance side)', [1 0 0]; 'inward (toward the lifted foot)', [-1 0 0]};
phases = {'mid single support', gait.tMidSS; 'double support', gait.tMidDS};
prow = {};
for ph = 1:2
  for d = 1:size(dirs, 1)
    lo = 0; hi = 3;                      % N, 0.1 s pulse
    for it = 1:5
      F = (lo + hi)/2;
      o = base; o.log = false; o.cycles = 3;
      o.push = struct('tau', gait.Tc + phases{ph, 2}, 'F', F*dirs{d, 2}(:), 'dur', 0.1);
      o.tStopAfter = 2.5;                % seconds after the push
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
% one illustrative push just below the inward limit, with log, for the figure / animation
o = base; o.cycles = 3; F = 0.9*P.Max_force_N_0p1s(strcmp(P.Phase, 'mid single support') & startsWith(P.Direction, 'inward'));
o.push = struct('tau', gait.Tc + gait.tMidSS, 'F', [-F; 0; 0], 'dur', 0.1);
rp = simulate(Mdl, gait, o);
plotRun(rp, gait, Mdl, outDir, 'push_inward');
animate(rp, Mdl, fullfile(outDir, 'physics_push_inward.gif'));
say('\nIllustrative run: %.2f N inward push for 0.1 s in mid single support -> %s\n', F, describe(rp));
say('Done.\n');
end

%% ======================================================================================
function fprintf_both(fid, varargin), fprintf(varargin{:}); fprintf(fid, varargin{:}); end

function s = describe(r)
  if r.fell, st = sprintf('FELL at t = %.2f s (%s)', r.tFall, r.fallWhy); else, st = 'stayed up'; end
  s = sprintf(['  %s. Max torso tilt: sideways %.1f deg, fore-aft %.1f deg. Walked %.0f mm, heading drift %.1f deg, ' ...
               'foot slip %.1f mm.\n  Servo torque the motion needed: hip %.3f N m, knee %.3f N m peak (allowable 0.120).\n' ...
               '  Battery-to-leg clearance: %.1f mm (negative = the legs hit the battery).\n'], ...
      st, r.maxRoll, r.maxPitch, 1e3*r.dist, r.yawDeg, 1e3*r.slip, r.pkHip, r.pkKnee, 1e3*r.battClr);
  if isfield(r, 'legGap')
    s = [s sprintf('  Side clearance (3 mm grid): leg to leg %.1f mm, leg to battery %.1f mm (negative = they overlap; the sim does not stop them).\n', ...
                   1e3*r.legGap, 1e3*r.battLat)];
  end
end

function ssReport(r, say)
% one line per standing / moving segment of a start-stop run
  lg = r.log; mv = lg.mode > 0; up = squeeze(lg.R(:, 2, :)); pp = rad2deg(atan2(up(3, :), up(2, :)))';
  rl = rad2deg(atan2(up(1, :), up(2, :)))';
  e = [1; find(diff(mv)) + 1; numel(mv) + 1];
  for j = 1:numel(e) - 1
    a = e(j); b = e(j + 1) - 1; if b <= a, continue, end
    nm = 'standing'; if mv(a), nm = 'walking '; end
    say('  %s %5.2f-%5.2f s: moved %5.0f mm, pitch %5.1f..%5.1f deg, roll %5.1f..%5.1f deg\n', nm, lg.t(a), lg.t(b), ...
        1e3*norm(lg.c([1 3], b) - lg.c([1 3], a)), min(pp(a:b)), max(pp(a:b)), min(rl(a:b)), max(rl(a:b)));
  end
end

function plotStartStop(r, outDir, tag)
  lg = r.log; t = lg.t; up = squeeze(lg.R(:, 2, :));
  f = figure('Visible', 'off', 'Position', [100 100 1100 760], 'Color', 'w');
  tl = tiledlayout(f, 3, 1, 'TileSpacing', 'compact');
  ax = nexttile(tl); hold(ax, 'on'); grid(ax, 'on');
  area(ax, t, lg.walk, 'FaceColor', [0.85 0.92 1], 'EdgeColor', 'none', 'DisplayName', 'walk command');
  plot(ax, t, lg.s, 'LineWidth', 1.5, 'DisplayName', 'gait speed s');
  ylabel(ax, 'command / speed'); legend(ax, 'Location', 'eastoutside'); ylim(ax, [-0.05 1.1]);
  title(ax, 'Walk / stand on command (gait clock)');
  ax = nexttile(tl); hold(ax, 'on'); grid(ax, 'on');
  plot(ax, t, rad2deg(atan2(up(3, :), up(2, :))), 'LineWidth', 1.2, 'DisplayName', 'pitch (+ forward)');
  plot(ax, t, rad2deg(atan2(up(1, :), up(2, :))), 'LineWidth', 1.2, 'DisplayName', 'roll');
  ylabel(ax, 'torso tilt [deg]'); legend(ax, 'Location', 'eastoutside');
  ax = nexttile(tl); hold(ax, 'on'); grid(ax, 'on');
  plot(ax, t, 1e3*lg.c(3, :), 'LineWidth', 1.5, 'DisplayName', 'forward');
  plot(ax, t, 1e3*lg.c(1, :), 'LineWidth', 1.2, 'DisplayName', 'sideways');
  ylabel(ax, 'body position [mm]'); xlabel(ax, 'time [s]'); legend(ax, 'Location', 'eastoutside');
  exportgraphics(f, fullfile(outDir, ['physics_' tag '.png']), 'Resolution', 130); close(f);
end

function saveLqr(outDir, G, info, o, say)
% Saves the gain-scheduled LQR design for later verification: every phase's linear model (A, B), weights
% (Q, R), gain K and closed-loop poles, plus the options that produced them (results_physics/<tag>/).
  NK = numel(G.Ktau); jn = {'Lhip', 'Lknee', 'Rhip', 'Rknee'};
  sn = {'pitch', 'pitchRate', 'dLhip', 'dLknee', 'dRhip', 'dRknee', 'dLhipRate', 'dLkneeRate', 'dRhipRate', 'dRkneeRate'};
  lqr = struct('K', G.K, 'tau', G.Ktau, 'A', info.A, 'B', info.B, 'Q', info.Q, 'R', info.R, 'closedLoopEig', info.clEig, 'd0', info.d0, 'planThd', info.thd, 'planThdd', info.thdd, 'servoWn', o.servoWn, 'servoZeta', o.servoZeta, ...
               'stanceLeg', info.stanceLeg, 'jointNames', {jn}, 'stateNames', {sn}, 'options', o, 'gaitTc', G.Tc, 'gaitTs', G.Ts, 'gaitTds', G.TdsS, ...
               'created', datestr(now, 'yyyy-mm-dd HH:MM'), ...
               'law', 'du = -K(:,:,i)*x, x = [pitch; pitch rate; th - plan (4); thd - plan (4)] (rad, rad/s, sim joint coords th), i = nearest phase, du clamped to +-lqrMaxDeg');
  save(fullfile(outDir, 'lqr_gains.mat'), 'lqr');
  rows = cell(NK*4, 3 + 10);
  for i = 1:NK
    for j = 1:4
      rows((i - 1)*4 + j, :) = [{i - 1, G.Ktau(i), jn{j}}, num2cell(G.K(j, :, i))];
    end
  end
  T = cell2table(rows, 'VariableNames', [{'phase', 'tau_s', 'joint'}, strcat('K_', sn)]);
  writetable(T, fullfile(outDir, 'lqr_gains.csv'));
  % poles
  P = table((0:NK-1)', G.Ktau, info.stanceLeg, max(real(info.clEig))', min(abs(real(info.clEig)))', ...
            'VariableNames', {'phase', 'tau_s', 'stance_leg', 'max_real_pole', 'slowest_decay'});
  writetable(P, fullfile(outDir, 'lqr_poles.csv'));
  % stance / swing averages of the pitch and pitch-rate gains (what a fixed-gain PD on the IMU would use)
  role = zeros(2, 2, 2);   % (stance/swing, hip/knee, pitch/rate)
  for i = 1:NK
    L = info.stanceLeg(i); sw = 3 - L;
    role(1, :, :) = role(1, :, :) + reshape(-G.K([2*L - 1 2*L], 1:2, i), 1, 2, 2)/NK;
    role(2, :, :) = role(2, :, :) + reshape(-G.K([2*sw - 1 2*sw], 1:2, i), 1, 2, 2)/NK;
  end
  say('Saved the LQR design: %d phases x 4 joints x 10 states -> lqr_gains.mat / lqr_gains.csv / lqr_poles.csv\n', NK);
  say('  closed loop: every phase stable = %d, slowest decay %.2f 1/s, |K| %.2f..%.2f\n', all(real(info.clEig(:)) < 0), info.slowest, info.kmin, info.kmax);
  say('  mean IMU gains (du = g_p*pitch + g_d*rate, rad/rad and rad/(rad/s)) by role:\n');
  rn = {'stance', 'swing '}; jj = {'hip ', 'knee'};
  for a = 1:2, for b = 1:2
    say('    %s %s: g_p %+6.3f  g_d %+6.3f\n', rn{a}, jj{b}, role(a, b, 1), role(a, b, 2));
  end, end
  fw = fullfile(fileparts(fileparts(outDir)), '..', 'firmware', 'biped_walker', 'gait_tables.h');
  if exist(fw, 'file'), copyfile(fw, fullfile(outDir, 'gait_tables_snapshot.h')); say('  firmware gait_tables.h copied as gait_tables_snapshot.h\n'); end
end

function exportFirmware(here, Mdl, G, o)
% Writes firmware/biped_walker/gait_tables.h: the gait plan, the LQR gain table and the clock and servo
% model constants, all in the simulation's joint coordinates (th, rad, about +X from the CAD pose).
  fw = fullfile(fileparts(here), 'firmware', 'biped_walker'); if ~exist(fw, 'dir'), mkdir(fw); end
  N = 256; tq = (0:N-1)'*G.Tc/N; TH = zeros(N, 4); THD = zeros(N, 4);
  for i = 1:N, [TH(i, :), THD(i, :)] = gaitAt(G, tq(i)); end
  cad = [Mdl.q1cad Mdl.q2cad Mdl.q1cad Mdl.q2cad];
  fn = 'gait_tables.h'; if ~isempty(o.exportTo), fn = o.exportTo; end
  fid = fopen(fullfile(fw, fn), 'w'); c = onCleanup(@() fclose(fid));
  p = @(varargin) fprintf(fid, varargin{:});
  p('// %s - GENERATED by physics_tipover_sim(''export'', ...) on %s. Do not edit by hand.\n', fn, datestr(now, 'yyyy-mm-dd HH:MM'));
  p('// Gait: %s (step %.0f mm, %.2f s per step). Design: legScale %.2f, battery %g mm below the hip.\n', o.gaitDir, 1e3*G.step, G.Ts, o.legScale, o.battDrop);
  p('// Model: knee servos %s, total mass %.1f g. LQR input weight (lqrInDeg) %.2f, designed for %.1f Hz servos.\n', ...
    ternary(o.kneeAtHip, 'at the hips', 'on the thighs'), 1e3*Mdl.M, o.lqrInDeg, o.servoWn/(2*pi));
  if o.exportStandOnly, p('// STANDING ONLY: this set has not passed the walking tests in the simulation. The firmware refuses w and home.\n'); end
  p('// Joint order: 0 left hip, 1 left knee, 2 right hip, 3 right knee.\n');
  p('// th = simulation joint coordinate [rad] (rotation about +X from the CAD pose). The team''s joint angle\n');
  p('// convention is q = TH_CAD - th  (hip: thigh from vertical, + forward; knee: shin relative to thigh, + forward).\n');
  p('#pragma once\n\n');
  p('// LQR weights: input %g deg, contact %g mm, pitch %g deg, rate %g deg/s, joints %g deg, swing-leg penalty %g.\n', ...
    o.lqrInDeg, o.lqrArcMM, o.lqrPitchDeg, o.lqrRateDeg, o.lqrJointDeg, o.lqrSwingPen);
  p('#define TABLES_NAME "%s legScale %.2f lqr %.2f%s%s"\n', strrep(o.gaitDir, 'results_', ''), o.legScale, o.lqrInDeg, ...
    ternary(o.lqrArcMM ~= 5, sprintf(' arc %g', o.lqrArcMM), ''), ternary(o.exportStandOnly, ' stand-only', ''));
  if o.exportStandOnly, p('#define TABLES_STANDING_ONLY 1\n'); end
  p('const float GAIT_TC = %.6ff;        // gait cycle (two steps) [s]\n', G.Tc);
  p('const float GAIT_TS = %.6ff;        // one step [s]\n', G.Ts);
  p('const float GAIT_TDS = %.6ff;       // double support at the start of each step [s]\n', G.TdsS);
  p('const float STAND_PHASE0 = %.6ff;   // standing phase (+ k * GAIT_TS)\n', o.standFrac*G.TdsS);
  p('const float RAMP_T = %.4ff;         // start-up speed ramp [s]\n', o.rampT);
  p('const float DECEL_D = %.4ff;        // gait time used to slow into the standing pose [s]\n', o.decelD);
  p('const float SERVO_WN = %.5ff;       // servo model natural frequency [rad/s]\n', o.servoWn);
  p('const float SERVO_ZETA = %.4ff;\n', o.servoZeta);
  p('const float LQR_MAX = %.6ff;        // correction limit per joint [rad]\n', deg2rad(o.lqrMaxDeg));
  p('const float IMU_TAU = %.4ff;        // IMU filter time constant the gains were designed with [s]\n', o.imuTau);
  p('const float TH_CAD[4] = {%.6ff, %.6ff, %.6ff, %.6ff};\n\n', cad);
  p('const int GAIT_N = %d;\n', N);
  p('// plan joint angles th [rad] and their gait-time derivatives [rad per gait second] at tau = i*GAIT_TC/GAIT_N\n');
  p('const float GAIT_TH[%d][4] = {\n', N);
  for i = 1:N, p('  {%.6ff, %.6ff, %.6ff, %.6ff},\n', TH(i, :)); end
  p('};\nconst float GAIT_THD[%d][4] = {\n', N);
  for i = 1:N, p('  {%.6ff, %.6ff, %.6ff, %.6ff},\n', THD(i, :)); end
  p('};\n\n');
  if any(abs(G.phiRef) > 1e-6)   % planned chassis tilt (make_balanced_gait tilt / tiltDown): the balance measures pitch from it
    NP = 128; ph = interp1(G.tg, G.phiRef, (0:NP - 1)'*G.Tc/NP);
    p('#define GAIT_PHI_N %d\n// planned chassis pitch [rad, + = top forward] at tau = i*GAIT_TC/GAIT_PHI_N (linear between)\n', NP);
    p('const float GAIT_PHI[%d] = {%s};\n\n', NP, strjoin(compose('%.5ff', ph), ', '));
  end
  NK = numel(G.Ktau);
  p('const int LQR_N = %d;\n', NK);
  p('// gain-scheduled LQR, phase tau = i*GAIT_TC/LQR_N. du[j] = -sum_k K[i][j][k]*x[k],\n');
  p('// x = {pitch, pitch rate, th0..th3 - plan, thd0..thd3 - plan}; pitch > 0 = torso leaning forward.\n');
  p('const float LQR_K[%d][4][10] = {\n', NK);
  for i = 1:NK
    p('  {');
    for j = 1:4, p('{%s}%s', strjoin(compose('%.5ff', G.K(j, :, i)), ', '), ternary(j < 4, ', ', '')); end
    p('},\n');
  end
  p('};\n');
  fprintf('wrote %s\n', fullfile(fw, fn));
end

%% ---------------------------------- model --------------------------------------------
function Mdl = buildModel(here, shinMass, battDrop, o)
  if nargin < 3, battDrop = 0; end
  if nargin < 4, o = struct('legScale', 1, 'kneeAtHip', false, 'thighMass', 0, ...
              'balKp', 0, 'balKd', 0, 'balKnee', 1, 'balHip', 0, 'balMax', deg2rad(25)); end
  s = o.legScale;   % leg study: thigh and shin shortened vertically by s; rocker radius 200*s, still centred on the hip
  txt = fileread(fullfile(here, 'cad', 'assembly_transforms.json'), 'Encoding', 'UTF-8');
  asm = jsondecode(txt(txt ~= char(65279)));
  names = {asm.name};
  cmp = @(n) asm(strcmp(names, n));
  tfC = @(c) struct('R', reshape(c.rot, 3, 3), 'p', c.pos(:));
  tfI = @(p) struct('R', eye(3), 'p', p(:));
  tfF = @(p) struct('R', diag([1 -1 -1]), 'p', p(:));           % 180 deg about X (boards component side up)
  np = fullfile(here, 'cad', 'new_parts'); tp = fullfile(here, 'cad', 'team_parts');
  % servos: 4 x "ServoMotor 2" (2 hips on the torso, 2 knees on the thighs), CAD shape and assembly position.
  % 13 g = metal-gear micro servo class (MG90S 13.4 g; 2.8 kg cm stall, the rating used in the analysis).
  % The CAD part has no material, so set o.servoMass to the weighed value if it differs (SG90 class ~9 g).
  rho = 1040; mServo = 0.013; if isfield(o, 'servoMass') && o.servoMass > 0, mServo = o.servoMass; end
  mCh = 66.28e-6*rho*0.75; mTh = 19.52e-6*rho*0.85; mSh = 61.37e-6*rho*0.70;
  if shinMass > 0, mSh = shinMass; end   % lighter-shin study: same shape, lower infill (mass scaled uniformly)
  if o.thighMass > 0, mTh = o.thighMass; end
  H0 = [687.9; 910.61; 1303.13]/1000; K0 = [687.9; 810.61; 1300.36]/1000;
  % battery: CAD position (holder under the floor), or hung lower on two ABS straps, turned to run
  % fore-aft so it fits between the legs; battDrop = depth of the battery centre below the hip axis [mm]
  battTf = tfI([687.9 857.1 1303.2]); strap = [0 0];
  if battDrop > 0 && ~(isfield(o, 'revC') && o.revC)
    TB = stlread(fullfile(np, 'kit_18650.STL')); bc = (min(TB.Points) + max(TB.Points))'/2;
    Rb = [0 0 1; 0 1 0; -1 0 0];                                % part x (cell axis) -> assembly -Z
    tgt = [687.9; 910.61 - battDrop; 1303.2];
    battTf = struct('R', Rb, 'p', tgt - Rb*bc);
    top = max(Rb(2, :)*TB.Points' + battTf.p(2));               % holder top [mm]
    Ls = 877.5 - top;                                          % strap length from the chassis underside
    strap = [0.0624e-3*max(Ls, 0), (877.5 + top)/2];             % 2 straps 3 x 10 mm ABS: 0.062 g per mm
  end
  % rev C (build_chassis_revC.ps1): closed-floor team chassis with 6 mm standoffs (boards 4 mm higher) and the
  % 18650 holder screwed under the floor centre (base up against the floor, cell below) with an M3 screw + nut
  revC = isfield(o, 'revC') && o.revC;
  chFile = 'chassis_revB.stl'; chName = 'chassis rev B'; dB = 0; battFile = 'kit_18650.STL';
  bracket = zeros(4, 0);   % extra point masses [mass kg; x; y; z mm] (drop bracket)
  if revC
    chFile = 'chassis_revC.STL'; chName = 'chassis rev C'; mCh = 86.69e-6*rho*0.75; dB = 4.0;
    if isfield(o, 'revCLight') && o.revCLight   % lightened rev C (build_chassis_revC_light.ps1): wall windows + floor pockets
      chFile = 'chassis_revC_light.STL'; chName = 'chassis revC light'; mCh = 69.30e-6*rho*0.75;
    end
    % rev G (build_revG.ps1): rev E/F chassis with the floor, standoffs and boards 15 mm lower (USB access under the
    % hip servos); walls extended down to the new floor; bracket v6 (6 mm struts) keeps the battery where it was
    % option boardDrop [mm] (default 7, build_revG.ps1 -DROP; must match the chassis_revG.STL on disk), brVol [mm3] =
    % SolidWorks volume of bracket v6 from build_revG_log.txt (default 9360: 7 mm drop, battery 70, 14 mm struts)
    revG = isfield(o, 'revG') && o.revG; fBot = 877.5;               % floor underside in the assembly [mm]
    gDrop = 7; if isfield(o, 'boardDrop'), gDrop = o.boardDrop; end
    if revG, chFile = 'chassis_revG.STL'; dB = dB - gDrop; fBot = 877.5 - gDrop; end
    battFile = 'holder_screw.STL'; battTf = tfI([687.9 fBot 1303.2]);      % part Y 0 = holder base top = floor underside
    revE = (isfield(o, 'revE') && o.revE) || revG;
    if revE
      % rev E (build_revE.ps1): current chassis (XT30 opening, M3 nut pockets, holes under the motor mounts removed) with
      % its mass from the STL volume; holder v3 (two countersunk M3 at Z +-18) on bracket v4
      TC = stlread(fullfile(np, chFile)); mCh = abs(meshVolume(TC.Points, TC.ConnectivityList))*1e-9*rho*0.75;
      battFile = 'holder_screw_v3.STL'; chName = 'chassis rev E'; if revG, chName = 'chassis rev G'; end
    end
    if battDrop > 0
      % DROP BRACKET: the holder is screwed (same centre M3 screw, base up) under a 70 x 22 x 3 mm ABS platform
      % that hangs on a 20 x 3 mm ABS strut from a 20 x 20 x 3 mm flange screwed to the floor's centre hole.
      % Holder turned to run fore-aft (fits between the legs); battery centre battDrop below the hip axis.
      TB = stlread(fullfile(np, battFile)); bc = (min(TB.Points) + max(TB.Points))'/2;
      Rb = [0 0 1; 0 1 0; -1 0 0];                                % part x (cell axis) -> assembly -Z
      tgt = [687.9; 910.61 - battDrop; 1303.2];
      battTf = struct('R', Rb, 'p', tgt - Rb*bc);
      top = max(Rb(2, :)*TB.Points' + battTf.p(2));               % holder base top [mm]
      tPl = 3; Ls = fBot - 3 - (top + tPl);                    % strut between flange and platform [mm]
      if Ls < 0, error('battDrop %.0f mm is too small for the bracket', battDrop); end
      rhoP = rho*0.75;                                             % printed ABS, 75 % infill
      mFl = 20*20*3e-9*rhoP; mSt = 20*3*Ls*1e-9*rhoP; mPl = 70*22*tPl*1e-9*rhoP;
      if isfield(o, 'revD') && o.revD   % rev D bracket as built (build_revD.ps1): 20 x 26 flange, TWO 20 x 2 struts
        mFl = 20*26*3e-9*rhoP; mSt = 2*20*2*Ls*1e-9*rhoP;
      end
      bracket = [mFl, 687.9, fBot - 1.5, 1303.2;  mSt, 687.9, fBot - 3 - Ls/2, 1303.2;  mPl, 687.9, top + tPl/2, 1303.2]';
      bracketRep = sprintf('%-16s %7.1f            strut %.0f mm long, battery centre %.0f mm below the hip; + 1.5 g second M3 screw/nut\n', ...
                           'drop bracket', 1e3*(mFl + mSt + mPl), Ls, battDrop);
      bracket(:, end+1) = [0.0015; 687.9; top + tPl; 1303.2];
      if revE
        % bracket v4 (bracket_strength.m, build_revE.ps1), printed at 100 % infill: long plate 64 x 24 x 3 against the
        % floor, two 20 x 2 struts (Z +-9) with 10 x 33 windows, gussets at both ends, small plate 20 x 45 x 3 under it.
        % SolidWorks volume 11.86 cm3; the pieces below are scaled to it. Screws: 2 x M3x8 + nut into the floor
        % (X +-20), 2 x M3 + nut holding the holder (Z +-18), about 1.2 g per pair.
        rhoF = rho;
        v = [64*24*3, 2*(20*2*Ls - 10*33*2), 2*20*(4^2/2 + 2^2/2), 2*20*(4^2/2 + 4^2/2), 20*45*3];   % mm3
        vName = 'v4 (100%% infill, 11.86 cm3)';
        if revG      % bracket v6 (build_revG.ps1): v5 layout, gussets only when the struts are >= 10 mm
          brV = 9360; if isfield(o, 'brVol'), brV = o.brVol; end
          v(2) = 2*20*2*Ls; if Ls < 10, v(3) = 0; v(4) = 0; end
          v = v*brV/sum(v); vName = sprintf('v6 (100%%%% infill, %.0f mm struts, %.2f cm3)', Ls, brV/1000);
        elseif Ls < 40   % bracket v5 (build_revF.ps1, battery 70 mm below the hip): 21 mm struts, no windows, 9.92 cm3
          v(2) = 2*20*2*Ls; v = v*9920/sum(v); vName = 'v5 (100%% infill, no windows; 9.92 cm3 at 21 mm struts)';
        else
          v = v*11860/sum(v);
        end
        yTop = fBot; yPl = yTop - 3 - Ls;
        bracket = [v(1)*1e-9*rhoF, 687.9, yTop - 1.5,      1303.2
                   v(2)*1e-9*rhoF, 687.9, yTop - 3 - Ls/2, 1303.2
                   v(3)*1e-9*rhoF, 687.9, yTop - 4.5,      1303.2
                   v(4)*1e-9*rhoF, 687.9, yPl + 1.5,       1303.2
                   v(5)*1e-9*rhoF, 687.9, yPl - 1.5,       1303.2
                   0.0012, 687.9 + 20, yTop - 1, 1303.2
                   0.0012, 687.9 - 20, yTop - 1, 1303.2
                   0.0012, 687.9, yPl - 1.5, 1303.2 + 18
                   0.0012, 687.9, yPl - 1.5, 1303.2 - 18]';
        bracketRep = sprintf(['%-16s %7.1f            ' vName ', struts %.0f mm, battery centre %.0f mm below the hip; + 4 M3 screws/nuts %.1f g\n'], ...
                             'drop bracket', 1e3*sum(bracket(1, 1:5)), Ls, battDrop, 1e3*sum(bracket(1, 6:9)));
      end
    end
  end
  % body: 1 torso, 2 thigh L(+X), 3 thigh R, 4 shin L, 5 shin R
  parts = {
    1, fullfile(np, chFile),                        tfC(cmp('arduino chassis-1')),             mCh,   chName
    1, fullfile(tp, 'micro_servo.STL'),             tfC(cmp('ServoMotor 2-6')),                mServo, 'hip servo L'
    1, fullfile(tp, 'micro_servo.STL'),             tfC(cmp('ServoMotor 2-2')),                mServo, 'hip servo R'
    1, fullfile(np, 'arduino_motor_carrier.STL'),   tfF([687.9 886.1 + dB 1303.2]),            0.035, 'Motor Carrier'
    1, fullfile(np, 'arduino_nano33iot.STL'),       tfF([687.4 899.5 + dB 1303.2]),            0.005, 'Nano 33 IoT'
    1, fullfile(np, battFile),                      battTf,                                    0.048, '18650 + holder'
    2, fullfile(np, 'thigh_opt.STL'),               tfC(cmp('thigh linkage-2')),               mTh,   'thigh L'
    2, fullfile(tp, 'micro_servo.STL'),             tfC(cmp('ServoMotor 2-5')),                mServo, 'knee servo L'
    3, fullfile(np, 'thigh_opt.STL'),               tfC(cmp('thigh linkage-1')),               mTh,   'thigh R'
    3, fullfile(tp, 'micro_servo.STL'),             tfC(cmp('ServoMotor 2-3')),                mServo, 'knee servo R'
    4, fullfile(np, 'shin_ch5_fillets.stl'),        tfC(cmp('shin and foot linkage ch2-2')),   mSh,   'shin/foot L'
    5, fullfile(np, 'shin_ch5_fillets.stl'),        tfC(cmp('shin and foot linkage ch2-1')),   mSh,   'shin/foot R'
  };
  mB = zeros(1, 5); S1 = zeros(3, 5); S2 = zeros(3, 3, 5);       % mass, first moment, inertia accumulators
  partCom = zeros(3, size(parts, 1)); partM = zeros(1, size(parts, 1)); partI = zeros(3, 3, size(parts, 1));
  mesh = struct('V', {}, 'F', {}, 'body', {}); legS = cell(1, 5);
  rep = sprintf('%-16s %7s %8s   COM in assembly frame [mm]\n', 'Part', 'mass g', 'vol cm3');
  for i = 1:size(parts, 1)
    TR = stlread(parts{i, 2});
    V = (parts{i, 3}.R*TR.Points' + parts{i, 3}.p)'/1000;        % assembly frame, metres
    V = legMorph(V, parts{i, 1}, parts{i, 5}, H0, s, o);
    if parts{i, 1} >= 2   % leg surface samples for the side-clearance check (tabs trimmed like the contact points)
      sp = sampleDown(V, TR.ConnectivityList, 0.003, true);
      if parts{i, 1} >= 4, sp = sp(~tabCut(sp, H0, o), :); end
      legS{parts{i, 1}} = [legS{parts{i, 1}} sp' - H0];
    end
    [vol, com, Iu] = meshProps(V, TR.ConnectivityList);
    m = parts{i, 4}; Ic = m/vol*Iu;
    partCom(:, i) = com(:); partM(i) = m; partI(:, :, i) = Ic;
    rep = [rep sprintf('%-16s %7.1f %8.2f   (%.1f, %.1f, %.1f)\n', parts{i, 5}, 1e3*m, 1e6*vol, 1e3*com)]; %#ok<AGROW>
    % decimated mesh for drawing
    [Fr, Vr] = reducepatch(TR.ConnectivityList, V, min(1, 600/size(TR.ConnectivityList, 1)));
    mesh(end+1) = struct('V', (Vr' - H0), 'F', Fr, 'body', parts{i, 1}); %#ok<AGROW>
  end
  % 30 g regulator / kill switch / wiring: point mass inside the chassis cavity
  mMisc = 0.030; pMisc = [687.9; 893; 1303.2]/1000;
  if revC, mMisc = 0.0315; end    % + M3x10 screw and nut (about 1.5 g, at the floor centre: close enough to the cavity point mass)
  partCom(:, end+1) = pMisc; partM(end+1) = mMisc; partI(:, :, end+1) = zeros(3);
  bodyOf = [cell2mat(parts(:, 1))' 1];
  if strap(1) > 0
    partCom(:, end+1) = [687.9; strap(2); 1303.2]/1000; partM(end+1) = strap(1); partI(:, :, end+1) = zeros(3); bodyOf(end+1) = 1;
  end
  for j = 1:size(bracket, 2)     % rev C drop bracket (torso)
    partCom(:, end+1) = bracket(2:4, j)/1000; partM(end+1) = bracket(1, j); partI(:, :, end+1) = zeros(3); bodyOf(end+1) = 1; %#ok<AGROW>
  end
  % extra point masses, option addMass: rows [body, mass g, x, y, z mm] with body 1 torso, 2 / 3 thigh L / R, 4 / 5 shin L / R
  % and the position from the hip axis at the midline in the CAD pose (x sideways, left +; y up; z forward).
  % analysis/support_masses.m gives the rows for the hip and knee supports (2026-11-28).
  addRep = '';
  if isfield(o, 'addMass') && ~isempty(o.addMass)
    for j = 1:size(o.addMass, 1)
      a = o.addMass(j, :);
      partCom(:, end+1) = H0 + a(3:5)'/1000; partM(end+1) = a(2)/1000; partI(:, :, end+1) = zeros(3); bodyOf(end+1) = a(1); %#ok<AGROW>
    end
    am = accumarray(o.addMass(:, 1), o.addMass(:, 2), [5 1])';
    addRep = sprintf('%-16s %7.1f            added point masses (addMass): torso %.1f, thigh L %.1f, thigh R %.1f, shin L %.1f, shin R %.1f g\n', 'supports etc.', sum(am), am);
  end
  % TPU grip pads under each sole + tab: point mass at the pad centroid (part frame y = -15.8 mm, on the sole)
  if isfield(o, 'padMass') && o.padMass > 0
    for L = 1:2
      ip = find(cell2mat(parts(:, 1)) == 3 + L);
      pcy = -15.8; if isfield(o, 'padCy'), pcy = o.padCy; end
      pc = (parts{ip, 3}.R*[0; pcy; 0] + parts{ip, 3}.p)/1000; pc(2) = H0(2) + s*(pc(2) - H0(2)) - o.padT/2;
      partCom(:, end+1) = pc; partM(end+1) = o.padMass; partI(:, :, end+1) = zeros(3); bodyOf(end+1) = 3 + L; %#ok<AGROW>
    end
  end
  for b = 1:5
    k = bodyOf == b; m = sum(partM(k)); c = partCom(:, k)*partM(k)'/m; I = zeros(3);
    for j = find(k)
      r = partCom(:, j) - c; I = I + partI(:, :, j) + partM(j)*(r'*r*eye(3) - r*r');
    end
    mB(b) = m; S1(:, b) = c - H0; S2(:, :, b) = I;
  end
  rep = [rep sprintf('%-16s %7.1f            (%.1f, %.1f, %.1f)\n', 'regulator etc.', 1e3*mMisc, 1e3*pMisc)];
  if strap(1) > 0, rep = [rep sprintf('%-16s %7.1f            battery hung %.0f mm below the hip on 2 straps %.0f mm long\n', 'battery straps', 1e3*strap(1), battDrop, 2*(877.5 - strap(2)))]; end
  if ~isempty(bracket), rep = [rep bracketRep]; end
  rep = [rep addRep];
  legMom = sum(mB(2:5).*(-S1(2, 2:5)));
  rep = [rep sprintf('Pendulum strength (mass x depth below hip): torso %.1f g m, both legs %.1f g m (straight)\n', 1e3*mB(1)*(-S1(2, 1)), 1e3*legMom)];
  M = sum(mB);
  rep = [rep sprintf('Body masses [g]: torso %.1f, thighs %.1f, shins %.1f; total %.1f g\n', 1e3*mB(1), 1e3*mB(2), 1e3*mB(4), 1e3*M)];
  % ---- foot contact points: every downward-facing face of each shin mesh, ~2.5 mm spacing ----
  Mdl.foot = cell(1, 2); Mdl.footA = cell(1, 2);
  for L = 1:2
    i = find(cell2mat(parts(:, 1)) == 3 + L);
    TR = stlread(parts{i, 2});
    V = (parts{i, 3}.R*TR.Points' + parts{i, 3}.p)'/1000;
    V = legMorph(V, parts{i, 1}, parts{i, 5}, H0, s, o);
    [pts, A] = sampleDown(V, TR.ConnectivityList, 0.0025);
    % snap the rocker-sole points onto the design arc: R 200 mm about the part's (x 0, z 200 mm) line,
    % i.e. the hip axis (checked: the tab vertices lie on it exactly; the STL facets the sole in 10 mm chords)
    ctr = (parts{i, 3}.R*[0; 0; 200] + parts{i, 3}.p)/1000; yc = H0(2) + s*(ctr(2) - H0(2)); zc = ctr(3); Rf = 0.200*s;
    low = pts(:, 2) < min(pts(:, 2)) + 0.006;
    [~, ~, ~, res] = fitCircle(pts(low, 2), pts(low, 3));
    dr = hypot(pts(:, 2) - yc, pts(:, 3) - zc);
    on = abs(dr - Rf) < 0.0012 & pts(:, 2) < yc;
    if ~(isfield(o, 'soleFacets') && o.soleFacets)   % soleFacets: leave the points on the mesh's straight facets (the printed shape)
      pts(on, 2) = yc + (pts(on, 2) - yc).*Rf./dr(on); pts(on, 3) = zc + (pts(on, 3) - zc).*Rf./dr(on);
    end
    if s ~= 1   % shortened leg: the stretched sole is an ellipse; put the sole and tab bottoms back on the circle
      on = pts(:, 2) < min(pts(:, 2)) + 0.008 & abs(pts(:, 3) - zc) < Rf;
      pts(on, 2) = yc - sqrt(Rf^2 - (pts(on, 3) - zc).^2);
    end
    if isfield(o, 'soleR') && o.soleR > 0 && abs(o.soleR/1000 - Rf) > 1e-6
      % design test (2026-12-05): sole and tab re-curved to radius soleR [mm]. The lowest point (under the hip, leg straight)
      % stays where it is and every arc point keeps its distance ALONG the sole, so the tab ends keep their arc positions
      % (score_seq --tab is unchanged); the centre of curvature moves to soleR above the floor. Other points that the new,
      % tighter curve would put inside the material below the sole are dropped (that material would be cut away).
      Rn = o.soleR/1000; dr = hypot(pts(:, 2) - yc, pts(:, 3) - zc); on = abs(dr - Rf) < 0.0015 & pts(:, 2) < yc;
      be = atan2(pts(on, 3) - zc, -(pts(on, 2) - yc)); ycN = yc - Rf + Rn; beN = be*Rf/Rn;
      pts(on, 3) = zc + Rn*sin(beN); pts(on, 2) = ycN - Rn*cos(beN);
      dz = pts(:, 3) - zc; ySurf = ycN - sqrt(max(Rn^2 - dz.^2, 0));
      drop = ~on & abs(dz) < Rn & pts(:, 2) < ySurf + 0.0005;
      pts = pts(~drop, :); A = A(~drop);
      rep = [rep sprintf('Foot %s: sole re-curved R %.0f -> %.0f mm (%d arc points, %d points under the new sole dropped)\n', char('L' + 6*(L == 2)), 1e3*Rf, o.soleR, nnz(on), nnz(drop))]; %#ok<AGROW>
      yc = ycN; Rf = Rn;
    end
    xcFix = NaN;   % foot centre line found before the tab / width design tests move points (they would bias the median below)
    if (isfield(o, 'tabLenScale') && o.tabLenScale ~= 1) || (isfield(o, 'footOutMM') && o.footOutMM ~= 0)
      % design test (2026-12-05): tabLenScale stretches the inward tab fore-aft about its own middle (points turned about the
      % sole's centre, so they stay on the arc; contact area scaled with them). footOutMM moves the foot's OUTER edge out by that
      % many mm (the outboard half of the foot stretched sideways about the foot centre line; - = narrower).
      arc0 = Rf*atan2(pts(:, 3) - zc, -(pts(:, 2) - yc)); inw = -sign(mean(pts(:, 1)) - H0(1));
      xcF = median(pts(abs(arc0) > 0.03, 1)); xcFix = xcF; lat = inw*(pts(:, 1) - xcF);
      if isfield(o, 'tabLenScale') && o.tabLenScale ~= 1
        tb = lat > 0.0125; be = atan2(pts(tb, 3) - zc, -(pts(tb, 2) - yc)); rr = hypot(pts(tb, 2) - yc, pts(tb, 3) - zc);
        bc = (max(be) + min(be))/2; be = bc + o.tabLenScale*(be - bc);
        pts(tb, 3) = zc + rr.*sin(be); pts(tb, 2) = yc - rr.*cos(be); A(tb) = A(tb)*o.tabLenScale;
        rep = [rep sprintf('Foot %s: tab stretched x%.2f, now %.1f .. %.1f mm along the sole (before the tab shift)\n', char('L' + 6*(L == 2)), o.tabLenScale, 1e3*Rf*min(be), 1e3*Rf*max(be))]; %#ok<AGROW>
      end
      if isfield(o, 'footOutMM') && o.footOutMM ~= 0
        ob = lat < 0; h0 = max(-lat(ob)); k = (h0 + o.footOutMM/1000)/h0;
        pts(ob, 1) = xcF + (pts(ob, 1) - xcF)*k; A(ob) = A(ob)*k;
        rep = [rep sprintf('Foot %s: outer edge %.1f -> %.1f mm from the foot centre line\n', char('L' + 6*(L == 2)), 1e3*h0, 1e3*h0 + o.footOutMM)]; %#ok<AGROW>
      end
    end
    padded = false(size(pts, 1), 1);
    if isfield(o, 'padT') && o.padT > 0   % TPU pad: the rolling surface moves out radially by the pad thickness
      dr = hypot(pts(:, 2) - yc, pts(:, 3) - zc); on = abs(dr - Rf) < 0.0015 & pts(:, 2) < yc;
      if isfield(o, 'padTab') && ~o.padTab   % sole-only pad: leave the inward tab bare
        arcT = Rf*atan2(pts(:, 3) - zc, -(pts(:, 2) - yc)); xcT = median(pts(abs(arcT) > 0.03*s, 1)); inw = -sign(mean(pts(:, 1)) - H0(1));
        on = on & ~(inw*(pts(:, 1) - xcT) > 0.0125);
      end
      padded = on;
      pts(on, 2) = yc + (pts(on, 2) - yc).*(Rf + o.padT)./dr(on); pts(on, 3) = zc + (pts(on, 3) - zc).*(Rf + o.padT)./dr(on);
    end
    cut = tabCut(pts, H0, o); pts = pts(~cut, :); A = A(~cut); padded = padded(~cut);   % tabOver: shorter tabs
    Mdl.foot{L} = pts' - H0; Mdl.footA{L} = A'; Mdl.footPad{L} = padded';
    % per point: position along the sole arc [m] (0 = under the hip when the leg is straight, + = toe)
    % and whether it is on the inward tab (more than 12.5 mm inboard of the foot centre line)
    fwd = sign(parts{i, 3}.R(3, 1));   % part +x -> assembly +/-Z
    Mdl.footArc{L} = Rf*atan2(pts(:, 3) - zc, -(pts(:, 2) - yc))';
    legX = mean(pts(:, 1)); inward = -sign(legX - H0(1));
    xc0 = median(pts(abs(Mdl.footArc{L}) > 0.03, 1));   % foot centre line (from the arc ends, where there is no tab)
    if ~isnan(xcFix), xc0 = xcFix; end
    Mdl.footTab{L} = inward*(pts(:, 1)' - xc0) > 0.0125;
    if isfield(o, 'tabShiftMM') && o.tabShiftMM ~= 0   % design test (2026-11-30): the tab's contact points turned about the sole's centre
      tb = Mdl.footTab{L}'; be = atan2(pts(tb, 3) - zc, -(pts(tb, 2) - yc)) + o.tabShiftMM/1000/Rf; rr = hypot(pts(tb, 2) - yc, pts(tb, 3) - zc);
      pts(tb, 3) = zc + rr.*sin(be); pts(tb, 2) = yc - rr.*cos(be);
      Mdl.foot{L} = pts' - H0; Mdl.footArc{L} = Rf*atan2(pts(:, 3) - zc, -(pts(:, 2) - yc))';
    end
    if isfield(o, 'flatMM') && o.flatMM > 0   % design test (2026-12-02): a flat patch cut into the sole and tab, flatMM long, centred flatAtMM along the arc (- = heel)
      bc = 0; if isfield(o, 'flatAtMM'), bc = o.flatAtMM/1000/Rf; end
      hf = o.flatMM/2000/Rf; be = atan2(pts(:, 3) - zc, -(pts(:, 2) - yc)); rr = hypot(pts(:, 2) - yc, pts(:, 3) - zc);
      fl = abs(be - bc) < hf & abs(rr - Rf) < 0.0015 & pts(:, 2) < yc;
      rr(fl) = min(rr(fl), Rf*cos(hf)./cos(be(fl) - bc));
      pts(fl, 3) = zc + rr(fl).*sin(be(fl)); pts(fl, 2) = yc - rr(fl).*cos(be(fl));
      Mdl.foot{L} = pts' - H0;
      rep = [rep sprintf('Foot %s: flat patch %.0f mm long at %.0f mm on the sole, %d points, %.2f mm deep\n', char('L' + 6*(L == 2)), o.flatMM, 1e3*bc*Rf, nnz(fl), 1e3*Rf*(1 - cos(hf)))]; %#ok<AGROW>
    end
    Mdl.footX0(L) = xc0 - H0(1); Mdl.fwd = fwd;
    Mdl.arcC{L} = [xc0; yc; zc] - H0; Mdl.Rf = Rf;      % rocker centre (torso frame, CAD pose) and radius
    rep = [rep sprintf('Foot %s: centre line %.1f mm from the midline, tab tip %.1f mm past the midline\n', ...
                       char('L' + 6*(L == 2)), 1e3*abs(xc0 - H0(1)), 1e3*max(-inward*(H0(1) - pts(:, 1))))]; %#ok<AGROW>
    rep = [rep sprintf('Foot %s: %d contact points (%d on the rocker arc), sole radius %.1f mm (STL facets deviate %.2f mm rms), centre %.1f mm above / %.1f mm ahead of the hip\n', ...
      char('L' + 6*(L == 2)), size(pts, 1), nnz(on), 1e3*Rf, 1e3*res, 1e3*(yc - H0(2)), 1e3*(zc - H0(3)))]; %#ok<AGROW>
  end
  % torso hull points for "torso hit the floor" detection
  hv = [];
  for i = find(cell2mat(parts(:, 1)) == 1)'
    TR = stlread(parts{i, 2}); V = (parts{i, 3}.R*TR.Points' + parts{i, 3}.p)'/1000; hv = [hv; V]; %#ok<AGROW>
  end
  hv = hv(unique(convhull(hv)), :);
  Mdl.hull = hv' - H0;
  % battery box and leg vertices (torso frame) for the battery-vs-leg clearance check
  ib = find(strcmp(parts(:, 5), '18650 + holder'));
  TB = stlread(parts{ib, 2}); VB = (parts{ib, 3}.R*TB.Points' + parts{ib, 3}.p)/1000 - H0;
  Mdl.battBox = [min(VB, [], 2) max(VB, [], 2)];
  % chassis box below the rev E floor top (882.5 mm): the part rev G deepens; checked against the legs in 'clearance'
  TCh = stlread(parts{1, 2}); VC = (parts{1, 3}.R*TCh.Points' + parts{1, 3}.p)/1000 - H0;
  Mdl.chBox = [min(VC, [], 2) max(VC, [], 2)]; Mdl.chBox(2, 2) = 0.8825 - H0(2);
  Mdl.legV = cell(1, 5); Mdl.legS = legS;
  for p = 1:numel(mesh), b = mesh(p).body; if b > 1, Mdl.legV{b} = [Mdl.legV{b} mesh(p).V]; end, end
  Mdl.m = mB; Mdl.M = M; Mdl.c0 = S1; Mdl.I0 = S2; Mdl.K = [0; s*(K0(2) - H0(2)); K0(3) - H0(3)]; Mdl.mesh = mesh;
  Mdl.H0 = H0; Mdl.report = rep;
  Mdl.q1cad = atan2(K0(3) - H0(3), s*(H0(2) - K0(2)));
  Mdl.q2cad = atan2(-0.00839965548456324, s*0.999964722271611) - Mdl.q1cad;
end

function V = legMorph(V, body, name, H0, s, o)
% leg design study: shorten leg parts vertically about the hip; move the knee servo up to the hip
% hipIn [mm]: move each leg (and its hip servo) that far toward the centre line (hips closer together;
% the joint axes run along X, so they are unchanged)
  if isfield(o, 'hipIn') && o.hipIn ~= 0 && (body >= 2 || contains(name, 'hip servo'))
    V(:, 1) = V(:, 1) - sign(mean(V(:, 1)) - H0(1))*o.hipIn/1000;
  end
  if body < 2, return, end
  V(:, 2) = H0(2) + s*(V(:, 2) - H0(2));
  if o.kneeAtHip && contains(name, 'knee servo'), V(:, 2) = V(:, 2) - mean(V(:, 2)) + H0(2) - 0.010; end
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

function cut = tabCut(pts, H0, o)
% tabOver [mm]: the inward foot tab ends this far past the body midline (points beyond it are cut away)
% tabArc [mm]: the inward tab is trimmed fore-aft to +-tabArc about the hip (CAD pose, leg straight); the tab is
%   the part more than 12.5 mm inboard of the foot centre line (rev E: centre line 43.2 mm out, so 30.7 mm, less hipIn)
  cut = false(size(pts, 1), 1);
  inw = -sign(mean(pts(:, 1)) - H0(1));            % +1 for the right leg (at -X), -1 for the left
  if isfield(o, 'tabOver') && ~isnan(o.tabOver)
    cut = inw*(pts(:, 1) - H0(1)) > o.tabOver/1000;
  end
  if isfield(o, 'tabArc') && ~isnan(o.tabArc)
    hin = 0; if isfield(o, 'hipIn'), hin = o.hipIn/1000; end
    onTab = inw*(pts(:, 1) - H0(1)) > -(0.0307 - hin);
    cut = cut | (onTab & abs(pts(:, 3) - H0(3)) > o.tabArc/1000);
  end
end

function [pts, A] = sampleDown(P, F, h, allFaces)
  a = P(F(:, 1), :); b = P(F(:, 2), :); c = P(F(:, 3), :);
  n = cross(b - a, c - a, 2); ar = vecnorm(n, 2, 2)/2; nu = n./max(2*ar, eps);
  sel = find(nu(:, 2) < -0.2 & ar > 0);
  if nargin > 3 && allFaces, sel = find(ar > 0); end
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
  % merge to one point per h-sized cell (area-weighted), so slivers do not pile up points
  [~, ~, g] = unique(round(pts/h), 'rows');
  Aw = accumarray(g, A); P2 = [accumarray(g, A.*pts(:, 1)) accumarray(g, A.*pts(:, 2)) accumarray(g, A.*pts(:, 3))]./Aw;
  pts = P2; A = Aw;
end

function [yc, zc, R, res] = fitCircle(y, z)
  Aa = [y z ones(size(y))]; bb = -(y.^2 + z.^2); p = Aa\bb;
  yc = -p(1)/2; zc = -p(2)/2; R = sqrt(yc^2 + zc^2 - p(3));
  res = sqrt(mean((hypot(y - yc, z - zc) - R).^2));
end

%% ---------------------------------- gait ---------------------------------------------
function G = loadGait(here, Mdl, gaitDir)
  J = jsondecode(fileread(fullfile(here, gaitDir, 'viewer_data.json')));
  cols = J.cols; D = J.data; col = @(n) D(:, strcmp(cols, n));
  Q = deg2rad([col('qLh') col('qLk') col('qRh') col('qRk')]);
  Tc = J.params.Tc; N = size(Q, 1);
  Cf = fft(Q)/N; k = [0:N/2-1, 0, -N/2+1:-1]';                 % Fourier series (signals are periodic)
  Ng = round(Tc/5e-4); tg = (0:Ng)'*Tc/Ng;
  E = exp(1i*2*pi*tg*k'/Tc);
  q = real(E*Cf); qd = real(E*(Cf.*(1i*2*pi*k/Tc)));
  % joint rotation angles about +X used by the CAD kinematics (see viewer): theta = -(q - q_cad)
  cad = [Mdl.q1cad Mdl.q2cad Mdl.q1cad Mdl.q2cad];
  G.tg = tg; G.th = -(q - cad); G.thd = -qd; G.Tc = Tc; G.dtg = Tc/Ng;
  G.supp = col('supp'); G.tdata = col('t');
  % planned chassis tilt (make_balanced_gait options 'tilt' / 'tilt0', 2026-11-30): the balance controller holds the torso
  % at this pitch instead of level (+ = top forward). Gait files without the column: level.
  G.phiRef = zeros(size(tg)); G.phiRefd = G.phiRef;
  if any(strcmp(cols, 'pitch_deg'))
    Cp = fft(deg2rad(col('pitch_deg')))/N; G.phiRef = real(E*Cp); G.phiRefd = real(E*(Cp.*(1i*2*pi*k/Tc)));
  end
  Ts = Tc/2; Sst = J.params.step; e = 0.008; if isfield(J.params, 'e'), e = J.params.e; end
  TdsS = Ts*e/Sst; G.step = Sst; G.T = (Sst - e)/2;
  G.tMidDS = TdsS/2; G.tMidSS = TdsS + (Ts - TdsS)/2;   % step 0 = left foot stance
  G.TdsS = TdsS; G.Ts = Ts;
  G.Tlift = NaN; G.Tcarry = NaN; G.Tdown = NaN;
  if isfield(J.params, 'options') && isfield(J.params.options, 'Tlift'), G.Tlift = J.params.options.Tlift; G.Tcarry = J.params.options.Tcarry; G.Tdown = J.params.options.Tdown; end
  % Feedforward torso tilt: with straight stance legs the floor contact is always under the hip (rocker
  % centred on the hip), so static balance needs the total COM over the hip. Keep the LEGS at their
  % planned angles to the floor and find the torso tilt phi that balances them:
  %   m_t*(c_y sin(phi) + c_z cos(phi)) + sum(m_leg * z_leg) = 0
  m = Mdl.m; ct = Mdl.c0(:, 1); A = m(1)*ct(2); B = m(1)*ct(3);
  Lz = zeros(size(G.th, 1), 1);
  for i = 1:size(G.th, 1)
    C = config(G.th(i, :), zeros(1, 4), m, Mdl.M, Mdl.c0, Mdl.I0, Mdl.K, Mdl.foot);
    Lz(i) = m(2:5)*C.d(3, 2:5)';
  end
  ph = zeros(size(Lz));
  for it = 1:8, f = A*sin(ph) + B*cos(ph) + Lz; ph = ph - f./(A*cos(ph) - B*sin(ph)); end
  G.phiFF = ph; d = gradient([ph; ph(2)], G.dtg); G.phiFFd = d(1:end-1);
end

function [p, pd] = ffAt(G, tau)
  x = mod(tau, G.Tc)/G.dtg; i = floor(x); f = x - i; i = min(i, numel(G.tg) - 2) + 1;
  p = G.phiFF(i)*(1 - f) + G.phiFF(i + 1)*f; pd = G.phiFFd(i)*(1 - f) + G.phiFFd(i + 1)*f;
end

function [p, pd] = pitchRefAt(G, tau)
% planned chassis tilt and its rate (per second of gait time) at gait time tau
  x = mod(tau, G.Tc)/G.dtg; i = floor(x); f = x - i; i = min(i, numel(G.tg) - 2) + 1;
  p = G.phiRef(i)*(1 - f) + G.phiRef(i + 1)*f; pd = G.phiRefd(i)*(1 - f) + G.phiRefd(i + 1)*f;
end

function phi = eqPitch(C, m)
% torso pitch at which the robot (rigid, straight stance legs) balances: total COM over the hip
  Y = m*C.d(2, :)'; Z = m*C.d(3, :)'; phi = atan(-Z/Y);
end

function [th, thd] = command(G, tau, s, o)
% servo commands before IMU feedback: the plan, plus the feedforward torso tilt on both hips
  if isfield(o, 'poseTh') && ~isempty(o.poseTh)                       % 'standpose': a fixed (or gliding) pose
    th = o.poseTh; thd = 0*th; if isfield(o, 'poseThd'), thd = o.poseThd; end, return
  end
  [th, thd] = gaitAt(G, tau); thd = thd*s;
  if any(strcmp(o.ctrlMode, {'ff', 'ff+swing'}))
    [p, pd] = ffAt(G, tau); th([1 3]) = th([1 3]) - p; thd([1 3]) = thd([1 3]) - pd*s;
  end
end

function [th, thd] = gaitAt(G, tau)
  x = mod(tau, G.Tc)/G.dtg; i = floor(x); f = x - i; i = min(i, numel(G.tg) - 2) + 1;
  th = G.th(i, :)*(1 - f) + G.th(i + 1, :)*f;
  thd = G.thd(i, :)*(1 - f) + G.thd(i + 1, :)*f;
end

%% ---------------------------------- simulation ---------------------------------------
function S = simulate(Mdl, G, o)
  dt = o.dt; sf = 1.6/o.Tstep; T0 = 0.5; Tr = 1.0;
  tauEnd = o.cycles*G.Tc;
  % time warp: tau = gait time. Ramp speed factor 0 -> sf over Tr (minimum jerk)
  tauOf = @(t) tauWarp(t, T0, Tr, sf);
  tEnd = T0 + Tr + (tauEnd - sf*Tr/2)/sf;
  if ~isempty(o.push), tPush = T0 + Tr + (o.push.tau - sf*Tr/2)/sf; tEnd = min(tEnd, tPush + o.tStopAfter); else, tPush = inf; end
  if sf == 0, tPush = T0 + 0.5; tEnd = T0 + o.tStopAfter; end      % standing tests
  useClock = ~isempty(o.cmd);
  if useClock
    % walk/stand on command: the firmware's gait clock (clockStep) drives the gait time
    gc = clockInit(G, o); tau = gc.tau; s = 0; tEnd = o.tEnd; tPush = inf;
    if ~isempty(o.push), tPush = o.push.t; end
  else
    tau = 0; s = 0;
  end
  nCtrl = max(1, round(1/(o.ctrlHz*dt))); nPwm = max(1, round(1/(o.pwmHz*dt))); nLink = max(1, round(1/(o.linkHz*dt))); kLink = round(o.linkPhase*nLink);
  dtC = nCtrl*dt;
  n = round(tEnd/dt);
  gr = deg2rad(o.rollDeg); gp = deg2rad(o.pitchDeg);
  gvec = 9.81*(rotZ(-gr)*rotX(gp)*[0; -1; 0]);                     % tilted floor = tilted gravity
  % contact parameters
  kA = o.kA; alpha = o.alpha; mu = o.mu; vEps = o.vEps;
  m = Mdl.m; M = Mdl.M; c0 = Mdl.c0; I0 = Mdl.I0; K = Mdl.K;
  P0 = Mdl.foot; Ar = Mdl.footA;
  if isfield(o, 'tabLoad') && o.tabLoad ~= 1
    for L = 1:2, Ar{L}(Mdl.footTab{L}) = Ar{L}(Mdl.footTab{L})*o.tabLoad; end
  end
  % initial state: at rest in the balanced pose for the first command, feet just touching
  [th, thd] = command(G, tau, 0, o); thd = 0*thd;
  fw = useClock && isfield(o, 'fwStart') && ~isempty(o.fwStart); tBal = 0; thRest = th; zE = zeros(1, 4); imuOff = 0;
  if isfield(o, 'zeroErrDeg'), zE = -deg2rad(o.zeroErrDeg); end          % q = cad - th, so a +q error is -th
  if isfield(o, 'imuOffDeg'), imuOff = deg2rad(o.imuOffDeg); end
  trimK = 0; trimDone = false; walkReq = 0; stillT = 0;
  sq = struct('on', isfield(o, 'fwSeq') && ~isempty(o.fwSeq), 'st', 0, 't0', NaN, 'n', 0, 'tDone', NaN);
  if sq.on
    dflt = struct('steps', 4, 'standS', 4, 'walkS', 1.0, 'stopPh', [], 'pauseS', 1.5, 'finS', 3, 'betweenS', 1.0, 'fin', true);
    fn = fieldnames(dflt); for ii = 1:numel(fn), if ~isfield(o.fwSeq, fn{ii}), o.fwSeq.(fn{ii}) = dflt.(fn{ii}); end, end
  end
  ccOff = 0; ccLeg = 0; ccBoth = 0; ldLp = 0; ldOut = 0; ctPhi = 0; ctI = 0; ctSd = 0;   % contact-centring loop and rocking damper (ccFb, ldFb)
  phiGate = 0; phE = 0; phEd = 0; dTilt = 0; tfI = 0; eF = 0; phiOn = isfield(o, 'phiRun') && ~isempty(o.phiRun); tfOn = isfield(o, 'tiltFb') && ~isempty(o.tiltFb);
  if phiOn
    dflt = struct('deg', -18, 'out', 4, 'fin', 0.5, 'ref', 1, 'scale', 1, 'from', 'carry');
    fn = fieldnames(dflt); for ii = 1:numel(fn), if ~isfield(o.phiRun, fn{ii}), o.phiRun.(fn{ii}) = dflt.(fn{ii}); end, end
    if isnan(G.Tlift), error('phiRun needs a gait from make_balanced_gait (phase times)'); end
  end
  if tfOn
    dflt = struct('kp', 0, 'kd', 0, 'ki', 0, 'maxDeg', 8, 'rateDps', 20, 'tau', 0.1, 'sig', 'pitch');
    fn = fieldnames(dflt); for ii = 1:numel(fn), if ~isfield(o.tiltFb, fn{ii}), o.tiltFb.(fn{ii}) = dflt.(fn{ii}); end, end
  end
  trimOn = isfield(o, 'standTrim') && o.standTrim > 0;
  flT = deg2rad(o.flTrimDeg); flB = deg2rad(o.flBalDeg);
  if fw   % firmware unlock sequence: start in the rest pose (team angles restQ), glide to the plan, fade the balance in
    thRest = [Mdl.q1cad Mdl.q2cad Mdl.q1cad Mdl.q2cad] - deg2rad(o.restQ); tBal = o.fwStart(1) + o.fwStart(2);
  end
  th = thRest + zE;
  C = config(th, thd, m, M, c0, I0, K, P0);
  R = rotX(eqPitch(C, m));
  ymin = min(R(2, :)*([C.s{1} C.s{2}] - C.cT));
  c = [0; -ymin; 0]; v = zeros(3, 1); Lw = zeros(3, 1);
  usesFF = any(strcmp(o.ctrlMode, {'ff', 'ff+swing'}));
  swingFB = any(strcmp(o.ctrlMode, {'swing', 'ff+swing'})) && o.ctrlK ~= 0;
  % logs (1 ms)
  every = max(1, round(1e-3/dt)); nl = floor(n/every) + 1; li = 0;
  if o.log
    Lg.t = zeros(nl, 1); Lg.c = zeros(3, nl); Lg.R = zeros(3, 3, nl); Lg.th = zeros(nl, 4); Lg.cT = zeros(3, nl);
    Lg.rb = zeros(3, 5, nl); Lg.Hb = zeros(3, 5, nl); Lg.F = zeros(3, 2, nl); Lg.Mo = zeros(3, 2, nl);
    Lg.cop = nan(3, nl); Lg.tau = zeros(nl, 1); Lg.arc = nan(nl, 2); Lg.tab = nan(nl, 2);
  end
  S.fell = false; S.tFall = nan; S.fallWhy = ''; maxRoll = 0; maxPitch = 0; slip = 0;
  hull = Mdl.hull;
  battClr = inf; battLat = inf; legGap = inf;
  phiF = 0; w = zeros(3, 1);                    % IMU pitch-error estimate (first-order lag = filter + servo response)
  bP = 0; bR = 0; cK = 0; cH = 0; useBal = o.balKp ~= 0 || o.balKd ~= 0;
  servoLoop = o.lqrOn || o.pidOn;
  if servoLoop   % servo states (the joints follow a 2nd-order servo model of the commands) and IMU filter states
    qS = thRest + zE; qdS = zeros(1, 4); imuP = R0pitch(R) + imuOff; imuR = 0;
    qO = thRest; qdO = qdS; uSend = thRest; uHeld = thRest; uLink = thRest;   % controller's servo observer, last command, command at the servo
    pidI = 0; Lg.du = zeros(nl, 4); duLog = zeros(1, 4);
    nDel = 0; dI = 1; dBuf = []; rateLim = inf;
    if isfield(o, 'servoDelayMs') && o.servoDelayMs > 0, nDel = max(1, round(o.servoDelayMs/1000/dt)); dBuf = repmat(thRest, nDel, 1); end
    if isfield(o, 'servoRateDps'), rateLim = deg2rad(o.servoRateDps); end
  end
  Lg.mode = zeros(nl, 1); Lg.s = zeros(nl, 1); Lg.walk = zeros(nl, 1); walkReq = 0;
  % joint play / give: offset pJ of each real joint from its servo angle, driven by the joint's load torque tauJ
  jplay = zeros(1, 4); jsag = zeros(1, 4);
  if isfield(o, 'jointPlayDeg'), jplay = deg2rad(o.jointPlayDeg).*ones(1, 4)/2; end
  if isfield(o, 'jointSagDegNm'), jsag = deg2rad(o.jointSagDegNm).*ones(1, 4); end
  sagT = 0.01; if isfield(o, 'jointSagT'), sagT = o.jointSagT; end    % filter on the load torque [s] (2026-11-30: an option)
  usePlay = any(jplay > 0) || any(jsag > 0); pJ = zeros(1, 4); pJd = zeros(1, 4); tauJ = zeros(1, 4);
  pG = zeros(1, 4); tauF = zeros(1, 4);        % position in the gap, filtered load torque
  kRoll = 0; if isfield(o, 'hipRollDegNm'), kRoll = deg2rad(o.hipRollDegNm); end   % sideways give of each leg [rad per N m]
  useRoll = kRoll > 0; rho = [0 0]; rhod = [0 0]; tauR = [0 0]; tauRf = [0 0];
  if o.log, Lg.rho = zeros(nl, 2); end
  rfLp = [0 0]; rfN = [0 0];                    % states of the rate low-pass and notch (rateLpHz, rateNotchHz)
  gyN = 0; gyNsd = 0; if isfield(o, 'gyroNoiseDps'), gyNsd = deg2rad(o.gyroNoiseDps); end
  gyStream = RandStream('mt19937ar', 'Seed', 4723);   % (a name of its own: rs is the shin position further down)
  wLp = 0; if isfield(o, 'rateLpHz'), wLp = 2*pi*o.rateLpHz; end
  wN = 0; qN = 2.5; if isfield(o, 'rateNotchHz'), wN = 2*pi*o.rateNotchHz; qN = o.rateNotchQ; end
  if o.log, Lg.pJ = zeros(nl, 4); Lg.tauJ = zeros(nl, 4); end
  for k = 0:n
    t = k*dt; tick = mod(k, nCtrl) == 0;
    if useClock
      if tick
        walkReq = o.cmd(find(o.cmd(:, 1) <= t, 1, 'last'), 2); if isempty(walkReq), walkReq = 0; end
        if fw && t < tBal, walkReq = 0; end
        if sq.on   % the firmware's step sequence: stand, walk request, stop inside the step, pause, finish move, repeat
          q = o.fwSeq; tReady = 0; if fw, tReady = tBal + o.fwStart(3); end
          switch sq.st
            case 0   % standing in a standing pose
              walkReq = 0; if isnan(sq.t0), sq.t0 = tReady + q.standS; end
              if t >= sq.t0 && gc.mode == 0, sq.st = 1; sq.t0 = t; walkReq = 1; end
            case 1   % walk requested
              walkReq = 1; if t - sq.t0 >= q.walkS, sq.st = 2; walkReq = 0; end
            case 2   % stopping: the clock runs on to the stop phase
              walkReq = 0; if gc.mode == 0, sq.st = 3; sq.t0 = t; end
            case 3   % pause where it stopped, balance on
              walkReq = 0;
              if t - sq.t0 >= q.pauseS
                if q.fin, [gc, okf] = clockFinish(gc, q.finS); else, okf = false; end
                if okf, sq.st = 4; else, sq.n = sq.n + 1; sq.st = 0; sq.t0 = t + q.betweenS; if sq.n >= q.steps, sq.st = 5; sq.tDone = t; fprintf('seq: %d steps done at t = %.2f s\n', sq.n, t); end, end
              end
            case 4   % finish move
              walkReq = 0;
              if gc.mode == 0, sq.n = sq.n + 1; sq.st = 0; sq.t0 = t + q.betweenS; if sq.n >= q.steps, sq.st = 5; sq.tDone = t; fprintf('seq: %d steps done at t = %.2f s\n', sq.n, t); end, end
            otherwise
              walkReq = 0;
          end
        end
        gc = clockStep(gc, dtC, walkReq); tau = gc.tau; s = gc.s;
      end
    elseif tick
      [tau, s] = tauOf(t);
    end
    if isfield(o, 'poseRamp') && ~isempty(o.poseRamp)   % 'standpose' glide: poseA -> poseB, min-jerk, from poseRamp(1) over poseRamp(2) s
      u = min(1, max(0, (t - o.poseRamp(1))/o.poseRamp(2))); bj = 10*u^3 - 15*u^4 + 6*u^5;
      dbj = (30*u^2 - 60*u^3 + 30*u^4)/o.poseRamp(2)*(u > 0 && u < 1);
      o.poseTh = o.poseA + bj*(o.poseB - o.poseA); o.poseThd = dbj*(o.poseB - o.poseA);
    end
    [th, thd] = command(G, tau, s, o);
    if strcmp(o.ctrlMode, 'both') || swingFB
      % IMU pitch correction. phi > 0 = torso leaning forward; with feedforward the error is measured
      % from the planned (balancing) tilt.
      phi = atan2(R(3, 2), R(2, 2));
      if usesFF, phi = phi - ffAt(G, tau); end
      dphiF = (phi - phiF)/o.ctrlTau; phiF = phiF + dt*dphiF;
      if strcmp(o.ctrlMode, 'both')
        th([1 3]) = th([1 3]) - o.ctrlK*phiF; thd([1 3]) = thd([1 3]) - o.ctrlK*dphiF;
      else
        % 'swing': only the leg in the air is corrected (weight fades in/out over the first/last 15%
        % of the swing); the stance hip stays rigid to the torso so the robot rocks like a rocking chair
        [wgt, dwgt, j] = swingWeight(G, tau); dwgt = dwgt*s;
        if j > 0
          th(j) = th(j) - o.ctrlK*wgt*phiF; thd(j) = thd(j) - o.ctrlK*(wgt*dphiF + dwgt*phiF);
        end
      end
    end
    if servoLoop
      % GAIN-SCHEDULED LQR (or the PID, see pidOn): state = [torso pitch, pitch rate, joint deviations from plan, joint-rate deviations]
      % from the IMU (10 ms filter) and the servo model; command = plan - K*state, through 2nd-order servos.
      % Firmware-in-the-loop: the controller runs every nCtrl physics steps on its own servo observer
      % (qO: the same 2nd-order model, fed with what it sent); the true servo (qS) follows the command
      % that reached it (refreshed every nPwm steps, quantised to quantDeg). With ctrlHz = pwmHz = inf
      % and quantDeg = 0 the observer equals the true servo (the original continuous controller).
      if gyNsd > 0 && tick, gyN = gyNsd*randn(gyStream, 1, 1); end
      gy = w(1) + gyN;
      if wN > 0     % notch: gy - band-pass(gy)
        rfN(2) = rfN(2) + dt*(-wN^2*rfN(1) - (wN/qN)*rfN(2) + gy); rfN(1) = rfN(1) + dt*rfN(2);
        gy = gy - (wN/qN)*rfN(2);
      end
      if wLp > 0    % 2nd-order Butterworth low-pass
        rfLp(2) = rfLp(2) + dt*(wLp^2*(gy - rfLp(1)) - sqrt(2)*wLp*rfLp(2)); rfLp(1) = rfLp(1) + dt*rfLp(2);
        gy = rfLp(1);
      end
      imuP = imuP + dt*(R0pitch(R) + imuOff - imuP)/o.imuTau; imuR = imuR + dt*(gy - imuR)/o.imuTau;
      if tick
        if o.pidOn
          kiMax = max(abs(o.pidKi));
          pidI = pidI + dtC*imuP;
          if kiMax > 0, iLim = deg2rad(o.pidIMaxDeg)/kiMax; pidI = max(min(pidI, iLim), -iLim); end   % anti-windup
          vv = o.pidKp*imuP + o.pidKi*pidI + o.pidKd*imuR;                    % [hip knee]
          tm = mod(tau, G.Tc);
          if strcmp(o.pidLegs, 'stance')
            Ls = 1 + mod(floor(tm/G.Ts), 2); lw = [Ls == 1, Ls == 2];
          else
            [wg, ~, js] = swingWeight(G, tm); lw = [1 - (js == 1)*wg, 1 - (js == 3)*wg];
          end
          du = [lw(1)*vv, lw(2)*vv]';
        else
          [~, ik] = min(abs(G.Ktau - mod(tau, G.Tc)));
          [pRef, pRefd] = pitchRefAt(G, tau);              % planned chassis tilt: the pitch error is measured from it
          pRefd = s*pRefd;
          if phiOn   % rotation applied here to a level plan, as Gait.h (GAIT_PHI_RUNTIME): both hips turn by it
            tl = mod(tau, G.Ts); mjq = @(x) 10*min(1, max(0, x))^3 - 15*min(1, max(0, x))^4 + 6*min(1, max(0, x))^5;
            if tl < G.TdsS, shp = 1 - mjq(tl/G.TdsS);
            elseif strcmp(o.phiRun.from, 'lift'), shp = mjq((tl - G.TdsS - 0.5*G.Tlift)/(0.5*G.Tlift + G.Tcarry));   % from the middle of the lift
            elseif tl < G.TdsS + G.Tlift, shp = 0; else, shp = mjq((tl - G.TdsS - G.Tlift)/G.Tcarry); end
            if useClock && gc.fin, phiGate = phiGate + max(min(o.phiRun.fin - phiGate, dtC/o.phiRun.out), -dtC/o.phiRun.out);
            else, phiGate = phiGate + max(min(s - phiGate, dtC/0.3), -dtC/o.phiRun.out); end
            phNew = deg2rad(o.phiRun.deg)*o.phiRun.scale*phiGate*shp; phEd = (phNew - phE)/dtC; phE = phNew;
            th([1 3]) = th([1 3]) - phE; thd([1 3]) = thd([1 3]) - phEd;
            pRef = pRef + o.phiRun.ref*phE; pRefd = pRefd + o.phiRun.ref*phEd;
          end
          if tfOn   % TILT BALANCE LOOP: small slow turns of both hips together, from the robot's fore-aft balance
            q = o.tiltFb; e = imuP - pRef; ed = imuR - pRefd;
            if strcmp(q.sig, 'contact')   % where the contact is on the standing sole: pitch + that leg's hip and knee deviations
              Ls = 1 + mod(floor(mod(tau, G.Tc)/G.Ts), 2);
              e = e + (qO(2*Ls - 1) - th(2*Ls - 1)) + (qO(2*Ls) - th(2*Ls)); ed = ed + (qdO(2*Ls - 1) - thd(2*Ls - 1)) + (qdO(2*Ls) - thd(2*Ls));
            end
            eF = eF + dtC*(e - eF)/max(q.tau, dtC);
            want = -(q.kp*eF + q.kd*ed + q.ki*tfI); lim = deg2rad(q.maxDeg);
            if abs(want) < lim || sign(want) ~= sign(-eF), tfI = tfI + eF*dtC; end           % no wind-up at the limit
            want = max(min(want, lim), -lim); stp = max(min(want - dTilt, deg2rad(q.rateDps)*dtC), -deg2rad(q.rateDps)*dtC);
            if fw && t < tBal, stp = -dTilt; tfI = 0; end                                    % not while gliding from the rest pose
            dTilt = dTilt + stp; th([1 3]) = th([1 3]) + dTilt; thd([1 3]) = thd([1 3]) + stp/dtC;
          end
          % CONTACT-CENTRING LOOP and ROCKING DAMPER, as firmware Gait.h Balance::step (2026-12-02). ccFb: struct T [s], ref [mm],
          % maxDeg, ds (true: also on two feet, both hips, front foot to ref2), ref2 [mm]. ldFb: struct k, tau [s], maxDeg.
          gN = 1; if fw, gN = min(1, max(0, (t - tBal)/o.fwStart(3))); end
          if ~isempty(o.ccFb) || ~isempty(o.ldFb) || ~isempty(o.ctFb)
            Ls = 1 + mod(floor(mod(tau, G.Tc)/G.Ts), 2); sgl = mod(tau, G.Ts) >= G.TdsS; cadQ = [Mdl.q1cad Mdl.q2cad];
            ccS = -200*((cadQ(1) - qO(2*Ls - 1)) + (cadQ(2) - qO(2*Ls)) - imuP);      % [mm], + = toe
            if ~isempty(o.ctFb)   % CHASSIS TILT AS THE BALANCER, as Gait.h (ct): struct T [s], ref, ref2 [mm], maxDeg
              q = o.ctFb; tl = deg2rad(q.maxDeg); rf = q.ref; if ~sgl, rf = q.ref2; end
              sd = -200*(-qdO(2*Ls - 1) - qdO(2*Ls) - imuR); ctSd = ctSd + dtC*(sd - ctSd)/0.1;
              if q.T > 0 && gN >= 1, ctI = max(min(ctI + dtC*(ccS - rf)*deg2rad(0.45)/q.T, tl), -tl); wantT = ctI + deg2rad(q.d)*ctSd;
              else, ctI = ctI - max(min(ctI, dtC*0.1), -dtC*0.1); wantT = ctI; end
              wantT = max(min(wantT, tl), -tl); ctPhi = ctPhi + max(min(wantT - ctPhi, dtC*1.0), -dtC*1.0);
              th([1 3]) = th([1 3]) - ctPhi; pRef = pRef + ctPhi;
            end
            if ~isempty(o.ccFb)
              q = o.ccFb; clim = deg2rad(q.maxDeg); dsOn = ~sgl && q.ds;
              if q.T > 0 && gN > 0 && ((sgl && ~(useClock && gc.fin)) || dsOn)   % not while a step is being finished (the foot coming down)
                if ccLeg ~= Ls, ccLeg = Ls; if ccBoth < 0.5, ccOff = 0; end, end
                rf = q.ref; if ~sgl, rf = q.ref2; end
                ccOff = max(min(ccOff + dtC*(ccS - rf)*deg2rad(0.4)/q.T, clim), -clim);
              else, ccOff = ccOff - max(min(ccOff, dtC*0.2), -dtC*0.2); end
              ccBoth = ccBoth + max(min(double(dsOn) - ccBoth, dtC*3), -dtC*3);
              if ccLeg > 0, th(2*ccLeg - 1) = th(2*ccLeg - 1) - ccOff; th(5 - 2*ccLeg) = th(5 - 2*ccLeg) - ccOff*ccBoth; end
            end
            if ~isempty(o.ldFb)
              q = o.ldFb; in = (imuP - pRef) - ldOut; ldLp = ldLp + dtC*(in - ldLp)/max(q.tau, dtC); llim = deg2rad(q.maxDeg);
              want = 0; if q.k > 0 && gN > 0 && ~sgl, want = max(min(q.k*(in - ldLp), llim), -llim); end
              stp = max(min(want - ldOut, dtC*1.5), -dtC*1.5); ldOut = ldOut + stp;
              th([1 3]) = th([1 3]) + ldOut; thd([1 3]) = thd([1 3]) + stp/dtC;
            end
          end
          dX = [imuP - flB - pRef; imuR - pRefd; (qO - th)'; (qdO - thd)'];
          du = -G.K(:, :, ik)*dX*o.lqrScale;      % lqrScale = the firmware's k_scale
          if isfield(o, 'lqrKneeScale') && ~(isfield(o, 'kneeSsOnly') && o.kneeSsOnly && mod(tau, G.Ts) < G.TdsS), du([2 4]) = du([2 4])*o.lqrKneeScale; end
        end
        if trimOn && fw && sq.on && t > tBal + o.fwStart(3)        % with the step sequence: whenever it stands in a standing pose
          if gc.mode == 0 && clockAtStand(gc) && walkReq == 0
            if abs(imuP - flT) < deg2rad(5) && abs(imuR) < deg2rad(10), stillT = stillT + dtC; else, stillT = 0; end
            if stillT > 1 && isempty(o.ctFb), lim = deg2rad(o.standTrimMax); trimK = max(min(trimK + o.standTrim*(imuP - flT)*dtC, lim), -lim); end
          else, stillT = 0; end
        elseif trimOn && fw && ~trimDone && t > tBal + o.fwStart(3)   % standing auto-trim of the knee zeros
          if walkReq > 0, trimDone = true; fprintf('stand trim: both knees %+.2f deg (th), frozen at t = %.2f s\n', rad2deg(trimK), t);
          else   % only while the robot is STILL (pitch within 5 deg, rate within 10 deg/s, for 1 s): the unlock leaves a lean of
                 % several degrees for a second or two, and a trim that follows that throws the robot over (robot, 2026-11-30)
            if abs(imuP - flT) < deg2rad(5) && abs(imuR) < deg2rad(10), stillT = stillT + dtC; else, stillT = 0; end
            if stillT > 1 && isempty(o.ctFb), lim = deg2rad(o.standTrimMax); trimK = max(min(trimK + o.standTrim*(imuP - flT)*dtC, lim), -lim); end
          end
        end
        gainNow = 1; bl = 0;
        if fw   % as the firmware: no balance while gliding from the rest pose, then a linear fade-in
          gainNow = min(1, max(0, (t - tBal)/o.fwStart(3)));
          ub = min(1, max(0, 1 - (t - o.fwStart(1))/o.fwStart(2))); bl = 10*ub^3 - 15*ub^4 + 6*ub^5;
        end
        du = max(min(du*gainNow, deg2rad(o.lqrMaxDeg)), -deg2rad(o.lqrMaxDeg)); duLog = du';
        uSend = th + du'; if bl > 0, uSend = uSend + bl*(thRest - uSend); end
        if o.quantDeg > 0, qz = deg2rad(o.quantDeg); uSend = round(uSend/qz)*qz; end
        qdd = o.servoWn^2*(uSend - qO) - 2*o.servoZeta*o.servoWn*qdO;
        qdO = qdO + dtC*qdd; qO = qO + dtC*qdO;
      end
      if nLink == 1, uLink = uSend; elseif mod(k + kLink, nLink) == 0, uLink = uSend; end   % I2C send (linkHz)
      if mod(k, nPwm) == 0, uHeld = uLink; end
      wnT = o.servoWn; if isfield(o, 'servoWnTrue'), wnT = o.servoWnTrue; end   % real servo faster/slower than the model
      uTrue = uHeld; if nDel > 0, uTrue = dBuf(dI, :); dBuf(dI, :) = uHeld; dI = mod(dI, nDel) + 1; end   % dead time
      qdd = wnT^2*(uTrue + zE + [0 trimK 0 trimK] - qS) - 2*o.servoZeta*wnT*qdS;
      qdS = qdS + dt*qdd; qdS = max(min(qdS, rateLim), -rateLim); qS = qS + dt*qdS;
      if nCtrl == 1 && nPwm == 1 && o.quantDeg == 0 && wnT == o.servoWn, qO = qS; qdO = qdS; end
      th = qS; thd = qdS;
    end
    if useBal
      % BALANCE CONTROLLER (IMU): torso pitch and pitch rate, 30 ms filter; correction through a 30 ms servo
      % lag, added to the knee (and optionally hip) of every leg that is on the floor. Bending a stance knee
      % moves the rocker centre ahead of / behind the hip, i.e. it works like an ankle.
      bP = bP + dt*(atan2(R(3, 2), R(2, 2)) - bP)/o.ctrlTau; bR = bR + dt*(w(1) - bR)/o.ctrlTau;
      u = max(min(o.balKp*bP + o.balKd*bR, o.balMax), -o.balMax);
      dcK = (o.balKnee*u - cK)/o.ctrlTau; cK = cK + dt*dcK; dcH = (o.balHip*u - cH)/o.ctrlTau; cH = cH + dt*dcH;
      [wg, dwg, js] = swingWeight(G, tau); dwg = dwg*s;
      for L = 1:2
        isSw = js == 2*L - 1; ws = 1 - isSw*wg; dws = -isSw*dwg;
        th(2*L) = th(2*L) + ws*cK; thd(2*L) = thd(2*L) + ws*dcK + dws*cK;
        th(2*L - 1) = th(2*L - 1) + ws*cH; thd(2*L - 1) = thd(2*L - 1) + ws*dcH + dws*cH;
      end
    end
    if usePlay
      dtauF = (tauJ - tauF)/sagT; tauF = tauF + dt*dtauF;
      ex = sign(tauF).*max(abs(tauF) - o.jointPlayT0, 0);              % load beyond the friction in the gear train
      pNew = max(min(pG + dt*ex/o.jointPlayB, jplay), -jplay);         % moves across the gap, stops at its ends
      pJd = (pNew - pG)/dt + jsag.*dtauF; pG = pNew; pJ = pG + jsag.*tauF;
      th = th + pJ; thd = thd + pJd;
    end
    if useRoll
      % 10 ms filter on the load: the friction part of it depends on the leg's own turning rate, and feeding that
      % straight back diverges
      tauRf = tauRf + dt*(tauR - tauRf)/0.01;
      rNew = rho + dt*(kRoll*tauRf - rho)/o.hipRollLag; rhod = (rNew - rho)/dt; rho = rNew;
    end
    C = config(th, thd, m, M, c0, I0, K, P0, rho, rhod);
    wT = C.Ic\(R'*Lw - C.h); w = R*wT;
    Ftot = M*gvec; Mtot = zeros(3, 1); Ff = zeros(3, 2); Mo = zeros(3, 2); slipV = 0; slipW = 0;
    arcNow = [nan nan]; tabNow = [nan nan];
    for L = 1:2
      rel = R*(C.s{L} - C.cT);
      X = c + rel;
      act = X(2, :) < 0;
      if ~any(act), continue, end
      ra = rel(:, act); Xa = X(:, act);
      Xd = v + cross(repmat(w, 1, size(ra, 2)), ra) + R*(C.sd{L}(:, act) - C.cTd);
      pen = -Xa(2, :);
      Fn = kA*Ar{L}(act).*pen.*(1 - alpha*Xd(2, :)); Fn = max(Fn, 0);
      vt = Xd([1 3], :); sp = sqrt(sum(vt.^2, 1));
      if isfield(o, 'padMu') && ~isnan(o.padMu), muv = mu + (o.padMu - mu)*Mdl.footPad{L}(act); else, muv = mu; end
      Ft = -muv.*Fn.*vt./sqrt(sp.^2 + vEps^2);
      F = [Ft(1, :); Fn; Ft(2, :)];
      Fs = sum(F, 2); Ftot = Ftot + Fs; Mtot = Mtot + sum(cross(ra, F), 2);
      Ff(:, L) = Fs; Mo(:, L) = sum(cross(Xa, F), 2);
      if o.log && mod(k, every) == 0 && sum(Fn) > 0.05
        arcNow(L) = sum(Fn.*Mdl.footArc{L}(act))/sum(Fn); tabNow(L) = sum(Fn(Mdl.footTab{L}(act)))/sum(Fn);
      end
      slipV = slipV + sum(Fn.*sp); slipW = slipW + sum(Fn);
    end
    if useRoll   % load moment on each leg about the fore-aft axis through its hip joint: foot forces and the leg's weight
      az = R(:, 3);
      for L = 1:2
        xr = c + R*([c0(1, 1 + L); 0; 0] - C.cT); rt = c + R*(C.d(:, 1 + L) - C.cT); rs = c + R*(C.d(:, 3 + L) - C.cT);
        Mr = Mo(:, L) - cross(xr, Ff(:, L)) + cross(rt - xr, m(1 + L)*gvec) + cross(rs - xr, m(3 + L)*gvec);
        tauR(L) = az'*Mr;
      end
    end
    if usePlay   % load torque on each joint about its axis (torso +X): foot forces and the weight of the leg below it
      ax = R(:, 1); xh = c - R*C.cT;
      for L = 1:2
        xk = xh + R*(C.Rh{L}*K); rt = c + R*(C.d(:, 1 + L) - C.cT); rs = c + R*(C.d(:, 3 + L) - C.cT);
        Mh = Mo(:, L) - cross(xh, Ff(:, L)) + cross(rt - xh, m(1 + L)*gvec) + cross(rs - xh, m(3 + L)*gvec);
        Mk = Mo(:, L) - cross(xk, Ff(:, L)) + cross(rs - xk, m(3 + L)*gvec);
        tauJ(2*L - 1) = ax'*Mh; tauJ(2*L) = ax'*Mk;
      end
    end
    if t >= tPush && t < tPush + o.push.dur
      pp = R*(c0(:, 1) - C.cT); Ftot = Ftot + o.push.F; Mtot = Mtot + cross(pp, o.push.F);
    end
    if slipW > 0, slip = slip + dt*slipV/slipW; end
    if isfield(o, 'debug') && mod(k, every*5) == 0 && t < o.debug
      fprintf('t %.3f  phi %+.4f  phiF %+.4f  wT %s  th %s  thd %s  c %s\n', t, atan2(R(3, 2), R(2, 2)), phiF, mat2str(wT', 3), mat2str(th, 4), mat2str(thd, 3), mat2str(1e3*c', 4));
    end
    % logging / fall checks every ms
    if mod(k, every) == 0
      up = R(:, 2); roll = rad2deg(atan2(up(1), up(2))); pitch = rad2deg(atan2(up(3), up(2)));
      if t > T0, maxRoll = max(maxRoll, abs(roll)); maxPitch = max(maxPitch, abs(pitch)); end
      if o.log
        li = li + 1; Lg.t(li) = t; Lg.c(:, li) = c; Lg.R(:, :, li) = R; Lg.th(li, :) = th; Lg.cT(:, li) = C.cT; Lg.tau(li) = tau;
        Lg.s(li) = s; Lg.walk(li) = walkReq; if useClock, Lg.mode(li) = gc.mode; end
        if servoLoop, Lg.du(li, :) = duLog; end
        Lg.pJ(li, :) = pJ; Lg.tauJ(li, :) = tauJ;
        Lg.rb(:, :, li) = c + R*(C.d - C.cT);
        for b = 1:5, Lg.Hb(:, b, li) = R*(C.Ib(:, :, b)*(wT + C.wrelV(:, b))); end
        Lg.rho(li, :) = rho;
        Lg.F(:, :, li) = Ff; Lg.Mo(:, :, li) = Mo; Lg.arc(li, :) = arcNow; Lg.tab(li, :) = tabNow;
        if mod(li, 5) == 1, battClr = min(battClr, battClearance(Mdl, th)); end
        if mod(li, 25) == 1 && isfield(Mdl, 'legS')
          [bl, lg] = legClearance(Mdl, th); battLat = min(battLat, bl); legGap = min(legGap, lg);
        end
        Fy = Ff(2, 1) + Ff(2, 2);
        if Fy > 0.05, Lg.cop(:, li) = [(Mo(3, 1) + Mo(3, 2))/Fy; 0; -(Mo(1, 1) + Mo(1, 2))/Fy]; end
      end
      tilt = acosd(min(1, R(2, 2)));
      hy = c(2) + R(2, :)*(hull - C.cT);
      % fallen = torso touches the floor, body has dropped 30 mm, or torso past 80 deg
      % (large torso tilts alone are allowed: the feedforward controller tilts it on purpose)
      if k == 0, c0y = c(2); end
      if tilt > 80 || min(hy) < 0.002 || c(2) < c0y - 0.030
        S.fell = true; S.tFall = t;
        if min(hy) < 0.002, S.fallWhy = sprintf('torso hit the floor, falling %s', ternary(abs(roll) > abs(pitch), 'sideways', 'fore-aft'));
        elseif tilt > 80, S.fallWhy = 'torso past 80 deg';
        else, S.fallWhy = sprintf('body dropped 30 mm, falling %s', ternary(abs(roll) > abs(pitch), 'sideways', 'fore-aft')); end
        break
      end
    end
    % semi-implicit Euler
    v = v + dt*Ftot/M; c = c + dt*v; Lw = Lw + dt*Mtot;
    R = expmSO3(w*dt)*R;
    if mod(k, 1000) == 0, [U, ~, W] = svd(R); R = U*W'; end
  end
  S.maxRoll = maxRoll; S.maxPitch = maxPitch; S.slip = slip; S.tEnd = t; S.battClr = battClr;
  S.battLat = battLat; S.legGap = legGap;
  fwd = R(:, 3); S.yawDeg = rad2deg(atan2(fwd(1), fwd(3)));
  S.dist = c(3);
  S.pkHip = nan; S.pkKnee = nan;
  if o.log
    f = fieldnames(Lg); for j = 1:numel(f), x = Lg.(f{j}); nd = ndims(x);
      if nd == 2 && size(x, 1) == nl, Lg.(f{j}) = x(1:li, :); elseif nd == 2, Lg.(f{j}) = x(:, 1:li); else, idx = repmat({':'}, 1, nd - 1); Lg.(f{j}) = x(idx{:}, 1:li); end
    end
    S.log = Lg; S.T0 = T0; S.Tr = Tr; S.tPush = tPush; S.o = o;
    [S.tqHip, S.tqKnee] = jointTorques(Lg, Mdl, gvec);
    w0 = Lg.t > T0 + Tr;
    S.pkHip = max(max(abs(S.tqHip(w0, :)))); S.pkKnee = max(max(abs(S.tqKnee(w0, :))));
  end
end

function [w, dw, j] = swingWeight(G, tau)
% weight of the swing-leg correction and its d/dtau; j = th index of the swing hip (0 in double support)
  Ts = G.Ts; step = floor(tau/Ts); tl = tau - step*Ts; Tss = Ts - G.TdsS;
  if tau <= 0 || tl < G.TdsS, w = 0; dw = 0; j = 0; return, end
  j = 3 - 2*mod(step, 2);                 % step 0: left stance -> right (th index 3) swings
  u = (tl - G.TdsS)/Tss; bl = 0.15;
  mjf = @(x) 10*x^3 - 15*x^4 + 6*x^5; mjd = @(x) 30*x^2 - 60*x^3 + 30*x^4;
  if u < bl, w = mjf(u/bl); dw = mjd(u/bl)/bl/Tss;
  elseif u > 1 - bl, w = mjf((1 - u)/bl); dw = -mjd((1 - u)/bl)/bl/Tss;
  else, w = 1; dw = 0; end
end

function [dB, dL, whoB, whoL] = legClearance(Mdl, th)
% sideways gaps [m] on a 3 mm (height x fore-aft) grid, torso frame: leg surface to battery box, and left leg
% to right leg (negative = overlap). Legs are sampled surface points (Mdl.legS), tabs trimmed as in the contact model.
  B = Mdl.battBox; h = 0.003; P = cell(1, 5); dB = inf; whoB = ''; whoL = '';
  nm = {'', 'thigh L', 'thigh R', 'shin/foot L', 'shin/foot R'};
  for b = 2:5
    V = Mdl.legS{b};
    if b <= 3, L = b - 1; P{b} = rotX(th(2*L - 1))*V;
    else, L = b - 3; P{b} = rotX(th(2*L - 1))*Mdl.K + rotX(th(2*L - 1) + th(2*L))*(V - Mdl.K); end
    in = P{b}(2, :) > B(2, 1) & P{b}(2, :) < B(2, 2) & P{b}(3, :) > B(3, 1) & P{b}(3, :) < B(3, 2);
    if any(in)
      x = P{b}(1, in); [g, j] = min(max(B(1, 1) - x, x - B(1, 2)));
      if g < 0   % inside in x too: how deep below the box top / above its bottom (the deepest point)
        y = P{b}(2, in); y = y(x > B(1, 1) & x < B(1, 2));
        dep = max(min(B(2, 2) - y, y - B(2, 1)));
        g = -min(-g, dep);       % overlap = the smaller of the side and the vertical penetration
      end
      if g < dB
        dB = g; q = P{b}(:, in); q = q(:, j);
        whoB = sprintf('%s point at x %.1f, height %.1f, fore-aft %.1f mm (box x %.1f..%.1f, height %.1f..%.1f, fore-aft %.1f..%.1f)', ...
                       nm{b}, 1e3*q, 1e3*B(1, :), 1e3*B(2, :), 1e3*B(3, :));
      end
    end
  end
  Lp = [P{2} P{4}]; Rp = [P{3} P{5}];          % left leg is at +X
  bL = [2*ones(1, size(P{2}, 2)) 4*ones(1, size(P{4}, 2))]; bR = [3*ones(1, size(P{3}, 2)) 5*ones(1, size(P{5}, 2))];
  [kL, ~, gl] = unique(round(Lp([2 3], :)'/h), 'rows'); [mnL, iL] = groupMin(gl, Lp(1, :)');
  [kR, ~, gr] = unique(round(Rp([2 3], :)'/h), 'rows'); [mxR, iR] = groupMin(gr, -Rp(1, :)'); mxR = -mxR;
  [tf, loc] = ismember(kL, kR, 'rows');
  dL = inf;
  if any(tf)
    d = inf(size(tf)); d(tf) = mnL(tf) - mxR(loc(tf)); [dL, c] = min(d);
    a = iL(c); b = iR(loc(c));
    whoL = sprintf('%s at (%.1f, %.1f, %.1f) vs %s at x %.1f mm', nm{bL(a)}, 1e3*Lp(:, a), nm{bR(b)}, 1e3*Rp(1, b));
  end
end

function [v, idx] = groupMin(g, x)
% per-group minimum of x and the index (into x) where it occurs
  [xs, o] = sortrows([g x], [1 2]); first = [true; diff(xs(:, 1)) ~= 0];
  v = xs(first, 2); idx = o(first);
end

function d = battClearance(Mdl, th)
% smallest gap [m] between the battery box and any leg vertex that passes under/over it (negative = collision)
  B = Mdl.battBox; d = inf; m = 0.0;
  for b = 2:5
    V = Mdl.legV{b};
    if b <= 3, L = b - 1; P = rotX(th(2*L - 1))*V;
    else, L = b - 3; P = rotX(th(2*L - 1))*Mdl.K + rotX(th(2*L - 1) + th(2*L))*(V - Mdl.K); end
    in = P(1, :) > B(1, 1) - m & P(1, :) < B(1, 2) + m & P(3, :) > B(3, 1) - m & P(3, :) < B(3, 2) + m;
    if any(in)
      y = P(2, in);
      gap = min([B(2, 1) - max(y(y < B(2, 2))), min(y(y > B(2, 1))) - B(2, 2)]);  % below or above
      inside = any(y >= B(2, 1) & y <= B(2, 2));
      if inside, gap = -1e-3; end
      if isempty(gap), continue, end
      d = min(d, gap);
    end
  end
end

function [tau, s] = tauWarp(t, T0, Tr, sf)
  if t < T0, tau = 0; s = 0;
  elseif t < T0 + Tr
    u = (t - T0)/Tr; s = sf*(10*u^3 - 15*u^4 + 6*u^5);
    tau = sf*Tr*(2.5*u^4 - 3*u^5 + u^6);                          % integral of min-jerk
  else, tau = sf*Tr/2 + sf*(t - T0 - Tr); s = sf;
  end
end

%% ---------------------------- walk / stand gait clock ----------------------------------
% The same state machine as firmware/biped_walker (GaitClock). The gait time tau runs at speed s
% (gait seconds per second, 1 = the planned 1.6 s/step).
%  STAND (0): s = 0, tau parked at the standing phase (standFrac of the double support).
%  START (1): s ramps 0 -> 1 with a minimum-jerk profile over rampT seconds.
%  WALK  (2): s = 1. When the walk command drops, pick the first standing phase at least decelD of gait
%             time ahead, keep walking until decelD before it, then
%  STOP  (3): s ramps 1 -> 0 (minimum jerk) so that tau lands exactly on that standing phase.
% A command that changes during START or STOP takes effect when the ramp has finished.
function gc = clockInit(G, o)
  tS0 = o.standFrac*G.TdsS;      % standing phase: fraction of the double support (0.5 = mid)
  gc = struct('Tc', G.Tc, 'Ts', G.Ts, 'tS0', tS0, 'Tr', o.rampT, 'Dd', o.decelD, ...
              'mode', 0, 'tau', tS0, 's', 0, 'u', 0, 'tau0', 0, 'Td', 1, 'target', NaN, 'stopPh', tS0, 'fin', false);
  if isfield(o, 'fwSeq') && ~isempty(o.fwSeq) && isfield(o.fwSeq, 'stopPh') && ~isempty(o.fwSeq.stopPh), gc.stopPh = o.fwSeq.stopPh; end
  if isfield(o, 'fwSeq') && ~isempty(o.fwSeq) && isfield(o.fwSeq, 'stopFrac') && ~isempty(o.fwSeq.stopFrac)   % stop this share of the way through the loading
    tTd = G.TdsS + G.Tlift + G.Tcarry + G.Tdown; gc.stopPh = tTd + o.fwSeq.stopFrac*(G.Ts - tTd);
  end
end

function tf = clockAtStand(gc)
  d = mod(gc.tau - gc.tS0, gc.Ts); tf = d < 1e-3 || d > gc.Ts - 1e-3;
end

function [gc, ok] = clockFinish(gc, Tf)
% the firmware's finish move (GaitClock::finish): from a stop inside a step, one minimum-jerk move to the next standing phase
  ok = gc.mode == 0 && ~clockAtStand(gc);
  if ok
    gc.target = gc.tS0 + ceil((gc.tau - gc.tS0)/gc.Ts)*gc.Ts;
    gc.mode = 3; gc.fin = true; gc.u = 0; gc.tau0 = gc.tau; gc.Td = max(0.2, Tf);
  end
end

function gc = clockStep(gc, dt, walk)
  mjf = @(x) 10*x^3 - 15*x^4 + 6*x^5; mji = @(x) 2.5*x^4 - 3*x^5 + x^6;   % min-jerk and its integral
  switch gc.mode
    case 0
      gc.s = 0;
      if walk, gc.mode = 1; gc.u = 0; gc.tau0 = gc.tau; end
    case 1
      gc.u = min(1, gc.u + dt/gc.Tr); u = gc.u;
      gc.s = mjf(u); gc.tau = gc.tau0 + gc.Tr*mji(u);
      if u >= 1, gc.mode = 2; end
    case 2
      gc.s = 1; gc.tau = gc.tau + dt;
      if walk
        gc.target = NaN;
      else
        if isnan(gc.target), x = gc.tau + gc.Dd; gc.target = gc.stopPh + ceil((x - gc.stopPh)/gc.Ts)*gc.Ts; end
        if gc.tau >= gc.target - gc.Dd
          gc.mode = 3; gc.u = 0; gc.tau0 = gc.tau; gc.Td = 2*(gc.target - gc.tau);
        end
      end
    case 3
      gc.u = min(1, gc.u + dt/gc.Td); u = gc.u;
      if gc.fin, gc.tau = gc.tau0 + (gc.target - gc.tau0)*mjf(u); gc.s = (gc.target - gc.tau0)*30*u^2*(1 - u)^2/gc.Td;
      else, gc.s = 1 - mjf(u); gc.tau = gc.tau0 + gc.Td*(u - mji(u)); end
      if u >= 1, gc.mode = 0; gc.tau = gc.target; gc.s = 0; gc.target = NaN; gc.fin = false; end
  end
  if gc.tau >= gc.Tc, gc.tau = gc.tau - gc.Tc; gc.tau0 = gc.tau0 - gc.Tc; gc.target = gc.target - gc.Tc; end
end

function C = config(th, thd, m, M, c0, I0, K, P0, rho, rhod)
% rho, rhod (optional): sideways turn of each leg about the fore-aft axis (+Z) through its hip joint, and its rate
  if nargin < 9, rho = [0 0]; rhod = [0 0]; end
  thh = [th(1) th(3)]; ths = [th(1) + th(2), th(3) + th(4)];
  dh = [thd(1) thd(3)]; ds = [thd(1) + thd(2), thd(3) + thd(4)];
  d = zeros(3, 5); dd = zeros(3, 5); Ib = I0; wrel = [0 dh ds]; wv = zeros(3, 5); zh = [0; 0; 1];
  d(:, 1) = c0(:, 1);
  C.s = cell(1, 2); C.sd = cell(1, 2); C.Rh = cell(1, 2); C.Rs = cell(1, 2);
  for L = 1:2
    Rh = rotX(thh(L)); Rs = rotX(ths(L)); kp = Rh*K;
    d(:, 1 + L) = Rh*c0(:, 1 + L); dd(:, 1 + L) = dh(L)*exc(d(:, 1 + L));
    r = Rs*(c0(:, 3 + L) - K); d(:, 3 + L) = kp + r; dd(:, 3 + L) = dh(L)*exc(kp) + ds(L)*exc(r);
    Ib(:, :, 1 + L) = Rh*I0(:, :, 1 + L)*Rh'; Ib(:, :, 3 + L) = Rs*I0(:, :, 3 + L)*Rs';
    rp = Rs*(P0{L} - K);
    C.s{L} = kp + rp; C.sd{L} = dh(L)*exc(kp) + ds(L)*exc(rp);
    C.Rh{L} = Rh; C.Rs{L} = Rs;
    wv(:, 1 + L) = [dh(L); 0; 0]; wv(:, 3 + L) = [ds(L); 0; 0];
    if rho(L) ~= 0 || rhod(L) ~= 0
      Rz = rotZ(rho(L)); hL = [c0(1, 1 + L); 0; 0];             % hip joint: on the hip axis, at the thigh's lateral position
      for b = [1 + L, 3 + L]
        r0 = Rz*(d(:, b) - hL); d(:, b) = hL + r0; dd(:, b) = Rz*dd(:, b) + rhod(L)*cross(zh, r0);
        Ib(:, :, b) = Rz*Ib(:, :, b)*Rz'; wv(:, b) = Rz*wv(:, b) + rhod(L)*zh;
      end
      s0 = Rz*(C.s{L} - hL); C.s{L} = hL + s0;
      C.sd{L} = Rz*C.sd{L} + rhod(L)*[-s0(2, :); s0(1, :); zeros(1, size(s0, 2))];   % zh x s0
    end
  end
  cT = d*m'/M; cTd = dd*m'/M;
  Ic = zeros(3); h = zeros(3, 1);
  for b = 1:5
    r = d(:, b) - cT; Ic = Ic + Ib(:, :, b) + m(b)*(r'*r*eye(3) - r*r');
    h = h + Ib(:, :, b)*wv(:, b) + m(b)*cross(r, dd(:, b) - cTd);
  end
  C.d = d; C.cT = cT; C.cTd = cTd; C.Ic = Ic; C.h = h; C.Ib = Ib; C.wrel = wrel; C.wrelV = wv;
end

function [tH, tK] = jointTorques(Lg, Mdl, gvec)
% Servo torques the simulated motion needed (Newton-Euler on each leg, from the logged motion and
% the simulated contact forces). 5 ms smoothing.
  t = Lg.t; dtl = mean(diff(t)); nl = numel(t); m = Mdl.m;
  sm = @(x) movmean(x, max(1, round(0.005/dtl)), 1);
  acc = zeros(size(Lg.rb)); dH = zeros(size(Lg.Hb));
  for b = 1:5
    for j = 1:3
      x = squeeze(Lg.rb(j, b, :)); acc(j, b, :) = sm(gradient(sm(gradient(x, dtl)), dtl));
      y = squeeze(Lg.Hb(j, b, :)); dH(j, b, :) = sm(gradient(y, dtl));
    end
  end
  tH = zeros(nl, 2); tK = zeros(nl, 2);
  for i = 1:nl
    R = Lg.R(:, :, i); c = Lg.c(:, i); cT = Lg.cT(:, i); ax = R(:, 1);
    hp = c - R*cT; th = Lg.th(i, :);
    for L = 1:2
      kp = c + R*(rotX(th(2*L - 1))*Mdl.K - cT);
      Fc = Lg.F(:, L, i); Mc = Lg.Mo(:, L, i);
      legB = [1 + L, 3 + L];
      mh = -(Mc - cross(hp, Fc)); mk = -(Mc - cross(kp, Fc));
      for b = legB
        rb = Lg.rb(:, b, i); f = m(b)*(acc(:, b, i) - gvec);
        mh = mh + cross(rb - hp, f) + dH(:, b, i);
        if b == 3 + L, mk = mk + cross(rb - kp, f) + dH(:, b, i); end
      end
      tH(i, L) = ax'*mh; tK(i, L) = ax'*mk;
    end
  end
end

%% ---------------------------------- LQR design -----------------------------------------
function p = R0pitch(R), p = atan2(R(3, 2), R(2, 2)); end

function [K, Ktau, info] = lqrTable(Mdl, G, o)
% Gain-scheduled LQR. At N phases of the gait cycle the planar (fore-aft) model of the robot rolling on
% its stance rocker is linearised numerically about the plan (torso level, joints on their planned path,
% servos modelled as 2nd-order position loops), and an LQR gain is computed.
%   state x = [torso pitch, pitch rate, 4 joint angles, 4 joint rates]   input u = 4 servo commands
%   cost: contact position on the stance sole (keeps it on the tab) >> torso pitch > joint deviations;
%   swing-leg commands cost lqrSwingPen times more than stance-leg commands.
  sf = 1.6/o.Tstep; N = 64; Ktau = (0:N-1)'*G.Tc/N; K = zeros(4, 10, N);
  slow = inf; ounst = 0; kn = zeros(N, 1);
  As = zeros(10, 10, N); Bs = zeros(10, 4, N); Qs = zeros(10, 10, N); Rs = zeros(4, 4, N); clEig = zeros(10, N); stL = zeros(N, 1); d0s = zeros(10, N); thds = zeros(4, N); thdds = zeros(4, N);
  for i = 1:N
    tau = Ktau(i); [th, thd] = gaitAt(G, tau); thd = thd*sf;
    L = 1 + mod(floor(tau/G.Ts), 2);                     % stance (or loading) leg in this step
    [pRef, pRefd] = pitchRefAt(G, tau);
    x0 = [pRef; pRefd*sf; th(:); thd(:)]; u0 = th(:);
    f = @(x, u) planarF(Mdl, x, u, L, o);
    A = zeros(10); B = zeros(10, 4); e = 1e-6;
    for j = 1:10, dx = zeros(10, 1); dx(j) = e; A(:, j) = (f(x0 + dx, u0) - f(x0 - dx, u0))/(2*e); end
    for j = 1:4, du = zeros(4, 1); du(j) = e; B(:, j) = (f(x0, u0 + du) - f(x0, u0 - du))/(2*e); end
    cb = zeros(1, 10); cb(1) = 1; cb(2 + 2*L - 1) = 1; cb(2 + 2*L) = 1;   % stance-foot pitch -> contact position
    wb = 1/((o.lqrArcMM/1000)/Mdl.Rf)^2;
    Q = wb*(cb'*cb) + diag([1/deg2rad(o.lqrPitchDeg)^2, 1/deg2rad(o.lqrRateDeg)^2, ...
        ones(1, 4)/deg2rad(o.lqrJointDeg)^2, ones(1, 4)/deg2rad(10*o.lqrJointDeg)^2]);
    pen = ones(1, 4); pen(2*(3 - L) - 1:2*(3 - L)) = o.lqrSwingPen;
    Rw = diag(pen/deg2rad(o.lqrInDeg)^2);
    if o.lqrTiltPen > 0
      % CHASSIS TILT AS THE BALANCE INPUT (2026-11-30): the cheap command is both hips TOGETHER, which turns the chassis
      % against the legs and leaves the swing leg where it is over the floor. Turning the hips against each other costs
      % lqrTiltPen times more; stance knee 1, swing knee lqrSwingPen. (Without this the cheap command is the stance hip
      % alone, which swings the chassis AND the folded swing leg.)
      hs = 2*L - 1; hw = 2*(3 - L) - 1; Tm = zeros(4);
      Tm(1, [hs hw]) = 0.5; Tm(2, hs) = -1; Tm(2, hw) = 1; Tm(3, 2*L) = 1; Tm(4, 2*(3 - L)) = 1;
      Rw = Tm'*diag([1 o.lqrTiltPen 1 o.lqrSwingPen])*Tm/deg2rad(o.lqrInDeg)^2;
    end
    K(:, :, i) = lqr(A, B, Q, Rw);
    slow = min(slow, min(abs(real(eig(A - B*K(:, :, i)))))); ounst = max(ounst, max(real(eig(A))));
    kn(i) = norm(K(:, :, i));
    As(:, :, i) = A; Bs(:, :, i) = B; Qs(:, :, i) = Q; Rs(:, :, i) = Rw; clEig(:, i) = eig(A - B*K(:, :, i)); stL(i) = L;
    % affine (drift) term of the deviation dynamics, dropped by the LQR design: d0 = f(x0, u0) - d/dt x0,
    % i.e. the torso pitch acceleration the plan causes with the torso level, and the servo tracking lag
    hh = 1e-3; [~, thdP] = gaitAt(G, mod(tau + hh, G.Tc)); [~, thdM] = gaitAt(G, mod(tau - hh, G.Tc));
    thdd = (thdP - thdM)/(2*hh)*sf^2;
    d0s(:, i) = f(x0, u0) - [0; 0; thd(:); thdd(:)]; thds(:, i) = thd(:); thdds(:, i) = thdd(:);
  end
  info = struct('slowest', slow, 'openUnst', ounst, 'kmin', min(kn), 'kmax', max(kn), ...
                'A', As, 'B', Bs, 'Q', Qs, 'R', Rs, 'clEig', clEig, 'stanceLeg', stL, 'd0', d0s, 'thd', thds, 'thdd', thdds);
end

function xd = planarF(Mdl, x, u, L, o)
% planar rigid-body dynamics of the robot rolling (no slip) on stance foot L, joints driven by servos
  phi = x(1); phid = x(2); q = x(3:6)'; qd = x(7:10)';
  qdd = o.servoWn^2*(u' - q) - 2*o.servoZeta*o.servoWn*qd;
  P = @(ph, qq) planarPos(Mdl, ph, qq, L);
  p0 = P(phi, q); e = 1e-6; h = 1e-4;
  Jp = (P(phi + e, q) - P(phi - e, q))/(2*e);
  aq = (P(phi, q + e*qdd) - P(phi, q - e*qdd))/(2*e);
  quad = (P(phi + phid*h, q + qd*h) + P(phi - phid*h, q - qd*h) - 2*p0)/h^2;
  a0 = aq + quad; g = [0; -9.81; 0];
  Ixx = squeeze(Mdl.I0(1, 1, :))';
  relacc = [0, qdd(1), qdd(3), qdd(1) + qdd(2), qdd(3) + qdd(4)];
  num = sum(Mdl.m.*sum((a0 - g).*Jp, 1)) + sum(Ixx.*relacc);
  den = sum(Mdl.m.*sum(Jp.^2, 1)) + sum(Ixx);
  xd = [phid; -num/den; qd'; qdd'];
end

function p = planarPos(Mdl, phi, q, L)
% world positions of the 5 body COMs with torso pitch phi and joint angles q, stance rocker L rolling on
% the floor (rocker centre at height Rf, advanced Rf*beta by rolling, beta = stance-foot pitch)
  K = Mdl.K; c0 = Mdl.c0;
  thh = [q(1) q(3)]; ths = [q(1) + q(2), q(3) + q(4)];
  d = zeros(3, 5); d(:, 1) = c0(:, 1);
  for j = 1:2
    Rh = rotX(thh(j)); Rs = rotX(ths(j)); kp = Rh*K;
    d(:, 1 + j) = Rh*c0(:, 1 + j); d(:, 3 + j) = kp + Rs*(c0(:, 3 + j) - K);
    if j == L, Cs = kp + Rs*(Mdl.arcC{j} - K); end
  end
  Rp = rotX(phi); beta = phi + ths(L);
  Cw = [0; Mdl.Rf; Mdl.Rf*beta];
  p = Rp*d - Rp*Cs + Cw;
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
function plotRun(S, G, Mdl, outDir, tag)
  Lg = S.log; t = Lg.t;
  up = squeeze(Lg.R(:, 2, :)); roll = rad2deg(atan2(up(1, :), up(2, :))); pitch = rad2deg(atan2(up(3, :), up(2, :)));
  f = figure('Visible', 'off', 'Position', [100 100 1000 1100], 'Color', 'w');
  tl = tiledlayout(f, 5, 1, 'TileSpacing', 'compact');
  nexttile; plot(t, roll, 'LineWidth', 1.2); hold on; plot(t, pitch, 'LineWidth', 1.2); yline(0, 'k:');
  shadeStart(S); ylabel('torso tilt [deg]'); legend('sideways (roll)', 'fore-aft (pitch)', 'Location', 'best'); grid on;
  title(sprintf('%s: torso tilt (tips over at ~35 deg)', strrep(tag, '_', ' ')));
  nexttile; plot(t, squeeze(Lg.F(2, 1, :)), t, squeeze(Lg.F(2, 2, :)), 'LineWidth', 1.0); shadeStart(S);
  ylabel('floor force [N]'); legend('left foot (+X)', 'right foot (-X)', 'Location', 'best'); grid on;
  title('Vertical floor force on each foot (weight 3.4 N)');
  nexttile; % lateral: centre of pressure vs centre of mass
  com = Lg.c; plot(t, 1e3*Lg.cop(1, :), '.', 'MarkerSize', 3); hold on; plot(t, 1e3*com(1, :), 'LineWidth', 1.2);
  shadeStart(S); ylabel('sideways X [mm]'); legend('centre of pressure', 'centre of mass', 'Location', 'best'); grid on;
  title('Sideways balance: the CoP must stay under the feet (stance foot outer edge 56 mm, tab tip 20 mm past the midline)');
  nexttile; plot(t, 1e3*Lg.arc(:, 1), t, 1e3*Lg.arc(:, 2), 'LineWidth', 1.1); hold on;
  yline([-21 21], 'k--', 'tab ends'); shadeStart(S); grid on; ylim([-50 50]);
  ylabel('contact along sole [mm]'); legend('left foot', 'right foot', 'Location', 'best');
  title('Where each foot touches along its rocker (the inward tab only exists between the dashed lines)');
  nexttile; plot(t, S.tqHip, t, S.tqKnee, 'LineWidth', 0.9); yline([0.1205 -0.1205], 'r--'); shadeStart(S);
  ylabel('servo torque [N m]'); xlabel('time [s]'); legend('hip L', 'hip R', 'knee L', 'knee R', 'allowable', 'Location', 'best'); grid on;
  title('Servo torque the simulated motion needs');
  exportgraphics(f, fullfile(outDir, ['physics_' tag '.png']), 'Resolution', 130); close(f);
  % snapshot strip
  f = figure('Visible', 'off', 'Position', [100 100 1400 520], 'Color', 'w');
  tAll = linspace(S.T0 + S.Tr, t(end), 7);
  if isfinite(S.tPush), tAll = sort([tAll S.tPush S.tPush + 0.3]); tAll = tAll(round(linspace(1, numel(tAll), 7))); end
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
  col = {[0.14 0.31 0.56], [0.85 0.71 0.17], [0.85 0.71 0.17], [0.85 0.71 0.17], [0.85 0.71 0.17]};
  for p = 1:numel(Mdl.mesh)
    V = Mdl.mesh(p).V; b = Mdl.mesh(p).body;
    switch b
      case 1, s = V;
      case {2, 3}, L = b - 1; s = rotX(th(2*L - 1))*V;
      case {4, 5}, L = b - 3; s = rotX(th(2*L - 1))*Mdl.K + rotX(th(2*L - 1) + th(2*L))*(V - Mdl.K);
    end
    W = c + R*(s - cT);
    % plot with X->x (sideways), Z->y (forward), Y->z (up)
    patch(ax, 'Faces', Mdl.mesh(p).F, 'Vertices', [W(1, :); W(3, :); W(2, :)]', 'FaceColor', col{b}, ...
          'EdgeColor', 'none', 'FaceLighting', 'gouraud', 'AmbientStrength', 0.45);
  end
  patch(ax, c(1) + [-0.15 0.15 0.15 -0.15], c(3) + [-0.2 -0.2 0.2 0.2], [0 0 0 0], [0.9 0.9 0.88], 'EdgeColor', 'none');
  camlight(ax, 'headlight');
  set(ax, 'XLimMode', 'manual'); %#ok<*NASGU>
  % axes ordering: x sideways, y forward, z up
  ax.DataAspectRatio = [1 1 1];
  ylim(ax, 'auto');
  ax.XLim = c(1) + [-0.12 0.12]; ax.YLim = c(3) + [-0.13 0.13]; ax.ZLim = [-0.005 0.25];
end

function animate(S, Mdl, file)
  Lg = S.log; t = Lg.t; fr = S.T0:0.04:t(end);
  f = figure('Visible', 'off', 'Position', [100 100 760 420], 'Color', 'w');
  a1 = subplot(1, 2, 1, 'Parent', f); a2 = subplot(1, 2, 2, 'Parent', f);
  if exist(file, 'file'), delete(file); end
  for j = 1:numel(fr)
    [~, i] = min(abs(t - fr(j)));
    drawRobot(a1, Lg, i, Mdl); view(a1, 90, 0); axis(a1, 'off'); title(a1, sprintf('side  t = %.2f s', t(i)), 'FontWeight', 'normal');
    drawRobot(a2, Lg, i, Mdl); view(a2, 0, 0); axis(a2, 'off'); title(a2, 'front', 'FontWeight', 'normal');
    if isfinite(S.tPush) && t(i) >= S.tPush && t(i) < S.tPush + 0.25
      title(a2, 'front  <- PUSH', 'Color', 'm', 'FontWeight', 'bold');
    end
    exportgraphics(f, file, 'Append', true, 'Resolution', 60);
  end
  close(f);
end

function plotCases(nom, runs, outDir)
  f = figure('Visible', 'off', 'Position', [100 100 1000 700], 'Color', 'w');
  tiledlayout(f, 2, 1, 'TileSpacing', 'compact');
  nexttile; hold on;
  all = [{struct('name', 'Nominal 1.6 s/step', 'r', nom)} num2cell(runs)];
  for j = 1:numel(all)
    r = all{j}.r; up = squeeze(r.log.R(:, 2, :)); plot(r.log.t, rad2deg(atan2(up(1, :), up(2, :))), 'DisplayName', all{j}.name);
  end
  ylabel('sideways tilt [deg]'); grid on; legend('Location', 'eastoutside', 'FontSize', 7); title('Sideways torso tilt, all cases');
  nexttile; hold on;
  for j = 1:numel(all)
    r = all{j}.r; up = squeeze(r.log.R(:, 2, :)); plot(r.log.t, rad2deg(atan2(up(3, :), up(2, :))), 'DisplayName', all{j}.name);
  end
  ylabel('fore-aft tilt [deg]'); xlabel('time [s]'); grid on; title('Fore-aft torso tilt, all cases');
  exportgraphics(f, fullfile(outDir, 'physics_cases.png'), 'Resolution', 130); close(f);
end

function plotPush(P, Mdl, outDir)
  f = figure('Visible', 'off', 'Position', [100 100 900 380], 'Color', 'w');
  ph = unique(P.Phase, 'stable'); dr = unique(P.Direction, 'stable');
  Y = zeros(numel(dr), numel(ph));
  for i = 1:numel(dr), for j = 1:numel(ph), Y(i, j) = P.Max_force_N_0p1s(strcmp(P.Direction, dr{i}) & strcmp(P.Phase, ph{j})); end, end
  bar(categorical(dr, dr), Y); legend(ph, 'Location', 'northeast'); grid on;
  ylabel('largest 0.1 s push survived [N]');
  yyaxis right; ylim([0 max(Y(:))*1.1]/(Mdl.M*9.81)*100); ylabel('% of body weight');
  title('Push recovery (open loop, no balance control)');
  exportgraphics(f, fullfile(outDir, 'physics_push_limits.png'), 'Resolution', 130); close(f);
end

function v = meshVolume(P, F)
  % volume of a closed triangle mesh (divergence theorem), in the units of P cubed
  v = sum(dot(P(F(:, 1), :), cross(P(F(:, 2), :), P(F(:, 3), :), 2), 2))/6;
end

function K = fixGains(K, Ktau, G, o)
% lqrFixed: replace the gain-scheduled LQR by fixed full-state gains (backup controller study, 2026-11-20)
%   ''       scheduled (64 phases, unchanged)
%   'mean'   one gain matrix: the mean over the whole gait cycle
%   'stance' two gain matrices: the mean over each step (the stance leg alternates, so the scheduled gains swap
%            left/right every step); still switched by gait phase, but constant within a step
if ~isfield(o, 'lqrFixed') || isempty(o.lqrFixed), return, end
switch o.lqrFixed
  case 'mean'
    Km = mean(K, 3); K = repmat(Km, 1, 1, size(K, 3));
  case 'stance'
    h = mod(Ktau, G.Tc) < G.Ts;                         % first step of the cycle vs second
    K1 = mean(K(:, :, h), 3); K2 = mean(K(:, :, ~h), 3);
    K(:, :, h) = repmat(K1, 1, 1, nnz(h)); K(:, :, ~h) = repmat(K2, 1, 1, nnz(~h));
  otherwise
    error('lqrFixed must be '''', ''mean'' or ''stance''');
end
end

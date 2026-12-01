function info = make_balanced_gait(name, varargin)
% MAKE_BALANCED_GAIT  a slow walking gait that keeps the robot's weight over its floor contact at every instant (2026-11-27).
%   make_balanced_gait('bal1')                 -> analysis/results_bal_bal1/viewer_data.json, gait_summary.txt, gait.png
%   make_balanced_gait('bal1', 'sag', 0)       options as name-value pairs, see the defaults below
%
% Why a new generator. biped_rocker_analysis.m plans the legs first and then reports where the weight ends up: on the
% robot as built (100 mm legs, 45 g shins) the weight is 10 to 30 mm away from the contact point during the swing, the
% robot rocks 9 to 27 deg on its sole to follow, the contact leaves the inward tab and the robot falls sideways. That
% happens in the physics sim with every controller, with and without the sideways give at the hips. Here the order is
% turned round: the weight comes first, and the stance leg bends a few degrees to put it there.
%
% The planar model (fore-aft plane, torso level) comes from the physics sim, so both use the same masses and soles:
%   physics_tipover_sim('modelout', <model options>)  ->  results_physics/<tag>/planar_model.mat
% Angles are the sim's joint rotations th (CAD pose = 0, + = the limb swings back); the gait angle is q = qcad - th.
%
% One step, with front leg F and rear leg B (then the same with the legs swapped):
%   rock    both feet roll without slipping, half the weight on each, the weight over the middle of the two contacts,
%           until B stands on the toe end of its sole. The contacts stay a few mm apart fore-aft, so it matters little
%           which foot carries how much.
%   lift    B's knee folds while B's thigh moves so that the point of B on the floor (its toe end) does not slide.
%           The toe is under the weight, so the load it still carries cannot tip the robot.
%   carry   B travels forward folded.
%   down    B unfolds and comes down on its landing spot, D ahead of F, to 'sag' above the floor.
%   load    B touches there, 'sag' short (the robot leans to the side of the foot that carries nothing: 7.5 deg
%           measured, 11 to 13 mm at the other hip). B comes down the last 'sag' mm while the weight target moves from
%           F's contact to the middle of the two contacts. The next step's rock starts from there.
% In single support (lift, carry, down) F's thigh leans so that the weight stays over F's contact, and that contact
% glides slowly from where the rock left it to where the next step's load phase wants it: both inside the tab.
%
% Checks printed and saved: joint speeds, knee range, floor and tab clearance of the swing foot (with the sag taken
% off), how far apart the two contacts are while both carry load, where the stance contact is on the tab.
o = struct('model', 'model_asbuilt', ...   % results_physics/<model>/planar_model.mat
           'D', 0.044, ...       % step: how far ahead of the other foot each foot lands [m] (the tabs are 42 mm long and overlap sideways)
           'sag', 0.011, ...     % drop of the unloaded side [m] (rigid hips: use a small value such as 0.002, not 0)
           'K', 82, ...          % knee fold of the swing leg [deg] (the servo allows 85.5)
           'H', 0.024, ...       % height above the floor at which the coming-down starts [m] (nominal, before the sag)
           'endM', 0.001, ...    % how far inside the usable sole's heel end the landing foot's contact is when the loading ends [m].
           ...                   % The stance contact is then about 59 mm further along ITS sole: with endM above about 8 mm that is past
           ...                   % the front end of its tab, which is fine once the landing foot carries more than about 40 %.
           'touchM', 0.004, ...  % how far inside the usable sole's heel end the landing foot first touches [m]
           'loadBias', 0, ...    % loading: the weight target is put this far AHEAD of the load-weighted contact in mid loading [m]. An
           ...                   % error forward is caught by the landing foot; an error backward runs the feet onto their heel ends.
           'toeM', 0.001, ...    % how far before the toe end of the rear sole the rock stops and the lift starts [m]. On its toe END a
           ...                   % foot cannot roll; with more than about a third of the weight on it the robot is then unstable
           ...                   % in pitch (weight x sole radius beats the pendulum; physics sim 2026-11-27), so leave room.
           'Tload', 0.4, 'Trock', 1.0, 'Tlift', 0.5, 'Tcarry', 0.7, 'Tdown', 0.6, ...   % phase times [s]
           'liftSplit', [], ...  % lift in two speeds: [share of Tlift, share of the fold] reached at the change, e.g. [0.3 0.6] = the
           ...                   % first 60 % of the fold in 30 % of the time (through the press on the toe end, where the robot is
           ...                   % not stable in pitch), the rest slowly (the foot unloads and the robot leans over to that side: done
           ...                   % fast, that lean arrives as a sideways kick; batch b7). Empty = one minimum-jerk move.
           'tuckH', 0, ...       % extra hip flex in mid carry [deg]
           'leanM', 0, ...       % purposeful lean: the standing foot's contact (= where the weight is) is put this much further
           ...                   % FORWARD along its sole through the lift and carry [m]. Without it the lift starts with the contact
           ...                   % 3.6 mm from the rear end of the tab (47 mm step): about 1 deg of backward pitch error drops it off.
           'leanIn', 0.3, ...    % ... reached after this share of the lift + carry time, then taken out again by the end of the carry
           'tilt', 0, ...        % planned CHASSIS TILT through the lift and carry [deg, + = top forward] (2026-11-30). Same shape in
           ...                   % time as leanM (in over leanIn, out by the end of the carry). The torso's weight (53 % of the robot)
           ...                   % sits 26 mm BELOW the hip axis, so tilting the top BACK swings it forward: 0.24 mm of the whole
           ...                   % robot's weight per degree. The legs keep their angles to the FLOOR; the hip servos turn by the tilt.
           'tiltDown', 0, ...    % chassis rotation while the lifted leg STRETCHES OUT [deg, + = top forward] (2026-11-30, user: "use the
           ...                   % rotation of the chassis to balance out the leg"): comes in over the coming-down (as the knee unfolds), goes
           ...                   % out over the loading on two feet. The legs keep their angles to the floor (planned with the chassis
           ...                   % level: the weight target is then off by 0.24 mm per degree, neglected); the hip servos turn by the tilt.
           'tiltDownFrom', 'down', ...   % where tiltDown comes in: 'down' = over the coming-down (the first version), 'carry' = over the
           ...                   % carry, full when the coming-down starts, 'lift' = from the middle of the lift to the end of the carry.
           ...                   % Robot 2026-11-30 18:46 with 'down': the pitch was already running backward when the tilt started
           ...                   % (user: "the tilt came in too late"); the knee does most of its unfolding in the carry.
           'tiltDownOut', 0, ... % where tiltDown goes out: 0 = over the loading (the first version). x > 0 = it is HELD through the loading
           ...                   % and goes out over the first x of the next step's rock (x <= standFrac keeps the standing pose level).
           ...                   % Robot 2026-11-30 19:04: the foot landed, and the robot fell backward while the tilt was going out.
           'tilt0', 0, ...       % constant chassis tilt through the whole gait, standing included [deg, + = top forward]
           'carryLag', 0.35, ... % carry: the thigh moves over the first (1 - carryLag) of it, the knee unfolds over the last (1 - carryLag)
           'N', 640, 'out', '');
for k = 1:2:numel(varargin), o.(varargin{k}) = varargin{k + 1}; end
here = fileparts(mfilename('fullpath'));
PM = load(fullfile(here, 'results_physics', o.model, 'planar_model.mat'));
PM.phi = deg2rad(o.tilt0);            % chassis tilt used by kin(); inside the planner all four angles are measured from the LEVEL frame
PM.sLo = PM.arcEnds(:, 1) + 0.0015; PM.sHi = PM.arcEnds(:, 2) - 0.0015;      % usable sole, clear of the tip rounding
outDir = fullfile(here, ['results_bal_' name]); if ~isempty(o.out), outDir = o.out; end
if ~exist(outDir, 'dir'), mkdir(outDir); end
fid = fopen(fullfile(outDir, 'gait_summary.txt'), 'w'); cl = onCleanup(@() fclose(fid));
say = @(varargin) sayBoth(fid, varargin{:});
say('Balanced gait %s (%s)\n', name, datestr(now, 'yyyy-mm-dd HH:MM'));
say('  step %.0f mm, sag %.1f mm, knee fold %.0f deg, coming down from %.0f mm\n', 1e3*o.D, 1e3*o.sag, o.K, 1e3*o.H);
% Order in the gait file: rock, lift, carry, down, load. The physics sim and the firmware take the first Tds of each
% step as double support and design the balance controller for the FRONT leg of that step from its first instant. So
% the step starts with the rock (half the weight on each foot), and the loading of the landing foot is the END of the
% step before, where the controller still balances on the old stance leg. (With the loading at the start of the step
% the controller steered the landing leg while it carried almost nothing, and the robot went over backward: b2, b3.)
% Timing of the two-foot part (loading, then rock): ONE smooth run of the hip over the old stance foot, minimum-jerk over
% Tload + Trock, not two stop-and-go moves. With two moves the hip was pushed to 75 mm/s and stopped twice; each push
% tips the robot back and each stop forward (about 1.8 x acceleration / g, in radians), and the robot was still rocking
% +-4 deg when the next foot lifted (batch b6). How the time splits between loading and rock follows from the path.
TDS = o.Tload + o.Trock; Rf = PM.Rf;
rkA = rockPath(PM, o, 1, 2); LA = dsLaw(PM, o, descend(PM, o, 2, 1, rkA.y(1, :)), rkA, 2);
uu = linspace(0, 1, 4001); tb = TDS*interp1(mj(uu), uu, (LA.xb - LA.x0)/(LA.x1 - LA.x0));       % the loading takes tb
Ts = TDS + o.Tlift + o.Tcarry + o.Tdown; Tds = TDS - tb; N = o.N; Nh = N/2;
PM0 = PM; PHI = PM.phi*ones(N, 1);
tt = (0:Nh - 1)'*Ts/Nh; TH = zeros(N, 4); G = zeros(N, 1); SEP = nan(N, 1); CLR = nan(N, 1); TAB = nan(N, 1); SST = nan(N, 1);
for stp = 1:2
  F = stp; B = 3 - stp;
  % ---- rock: the family "both feet down, equal height, feet D apart, weight over the middle of the contacts",
  %      followed from "B on its toe end" back to "F on its heel end"
  rk = rockPath(PM, o, F, B);
  sLift = Rf*sum(rk.y(end, 2*F - 1:2*F)); sLand = Rf*sum(rk.y(1, 2*B - 1:2*B));    % stance contact when the lift starts / at touch-down
  % ---- coming down on the spot (param g = lander's sole above the floor): stance B at sLand, lander F; ends on the rock's start
  dsc = descend(PM, o, B, F, rk.y(1, :));
  % the mirror pair (stance F, lander B) for the end of this step: same numbers with the legs swapped
  rk2 = rockPath(PM, o, B, F); sLand2 = Rf*sum(rk2.y(1, 2*F - 1:2*F));
  dsn = descend(PM, o, F, B, rk2.y(1, :)); sDown = Rf*sum(dsn.x(end, 1:2));                   % F's contact when B starts to come down
  L1 = dsLaw(PM, o, dsc, rk, B); L2 = dsLaw(PM, o, dsn, rk2, F);                              % hip travel through the two-foot parts
  if stp == 1
    kS = kin(PM, rk.y(1, :)); kE = kin(PM, rk.y(end, :)); qk = @(y) rad2deg(PM.q2cad - y([2 4]));
    say('  touch-down:  stance contact %+.1f mm along its sole, landing heel at %+.1f mm; knees stance %+.1f, lander %+.1f deg; contacts %.1f mm apart\n', ...
        1e3*sLand, 1e3*Rf*kS.ths(F), qk(rk.y(1, :))*[B == 1; B == 2], qk(rk.y(1, :))*[F == 1; F == 2], 1e3*(kS.C(2, F) - kS.C(2, B)));
    say('  lift-off:    stance contact %+.1f mm, leaving toe at %+.1f mm; knees stance %+.1f, leaving %+.1f deg; contacts %.1f mm apart   (+ knee = bent forward)\n', ...
        1e3*sLift, 1e3*Rf*kE.ths(B), qk(rk.y(end, :))*[F == 1; F == 2], qk(rk.y(end, :))*[B == 1; B == 2], 1e3*(kE.C(2, B) - kE.C(2, F)));
    say('  share of the weight on the front foot through the rock: %.2f..%.2f\n', min(rk.lam), max(rk.lam));
    say('  coming down: the path meets the start of the rock within %.2f deg%s\n', dsc.miss, ternS(dsc.ok, '', '   WARNING: the loading path did not solve everywhere'));
    iL = dsc.g <= o.sag + 1e-9; sSl = 1e3*Rf*(dsc.x(iL, 1) + dsc.x(iL, 2)); lamL = 0.5*(1 - dsc.g(iL)'/o.sag);
    say('  loading: stance contact %.1f..%.1f mm along its sole; off the front of its tab only while the landing foot carries more than %.0f %%; stance knee %.1f..%.1f deg\n', ...
        min(sSl), max(sSl), 100*min([lamL(sSl > 1e3*PM.tabEnds(B, 2)); 0.5]), min(rad2deg(PM.q2cad - dsc.x(iL, 2))), max(rad2deg(PM.q2cad - dsc.x(iL, 2))));
    xT = interp1(dsc.g, dsc.x, o.sag); kT = kin(PM, put(B, xT(1), xT(2), F, xT(3), xT(4)));
    say('  first touch (lander %.0f mm above the floor before the sag): stance contact %+.1f mm, lander''s contact %.1f mm ahead of it; lander knee %+.1f deg\n', ...
        1e3*o.sag, 1e3*Rf*kT.ths(B), 1e3*(kT.low(2, F) - kT.C(2, B)), rad2deg(PM.q2cad - xT(4)));
    say('  tab of the stance foot: %.1f..%.1f mm, so the margins are %.1f mm (lift-off) and %.1f mm (touch-down)\n', 1e3*PM.tabEnds(F, :), 1e3*(sLift - PM.tabEnds(F, 1)), 1e3*(PM.tabEnds(F, 2) - sLand2));
  end
  % ---- march through the step
  thS = zeros(Nh, 4); gl = zeros(Nh, 1); xl = [rk.y(end, 2*F - 1); rk.y(end, 2*B - 1)]; xc = []; carry = [];
  k0 = rk.y(end, 2*B); k1 = PM.q2cad + deg2rad(o.K); Tgl = o.Tlift + o.Tcarry;
  for i = 1:Nh
    t = tt(i);
    if t < Tds                          % rock
      xi = L1.x0 + (L1.x1 - L1.x0)*mj((tb + t)/TDS); xi = min(max(xi, L1.xr(1)), L1.xr(end));
      th = interp1(L1.xr, rk.y, xi, 'pchip');
      if o.tiltDownOut > 0, PHI((stp - 1)*Nh + i) = PM0.phi + deg2rad(o.tiltDown)*(1 - mj(t/(o.tiltDownOut*Tds))); end
    else
      ug = (t - Tds)/Tgl;
      sst = sLift + (sDown - sLift)*mj(ug);                                          % F's contact glides to where the coming-down wants it
      % purposeful lean (2026-11-29): the weight is carried leanM further FORWARD on the standing foot through the lift and
      % the carry. It comes in over the first leanIn of that time (the leaving toe is still on the floor then) and goes
      % out over the rest, so the coming-down starts where it always did.
      if o.leanM ~= 0, sst = sst + o.leanM*mj(ug/o.leanIn)*(1 - mj((ug - o.leanIn)/(1 - o.leanIn))); end
      PM = PM0; if ug < 1, PM.phi = PM0.phi + deg2rad(o.tilt)*mj(ug/o.leanIn)*(1 - mj((ug - o.leanIn)/(1 - o.leanIn))); end   % planned chassis tilt
      PHI((stp - 1)*Nh + i) = PM.phi;
      if t < Tds + o.Tlift              % lift: B folds, its floor point does not slide
        kB = k0 + (k1 - k0)*liftShare((t - Tds)/o.Tlift, o.liftSplit);
        xl = newton(@(x) liftRes(PM, o, F, B, x, kB, sst), xl); th = put(F, xl(1), sst/Rf - xl(1), B, xl(2), kB);
        [~, gl(i)] = liftRes(PM, o, F, B, xl, kB, sst);
        if strcmp(o.tiltDownFrom, 'lift'), PHI((stp - 1)*Nh + i) = PHI((stp - 1)*Nh + i) + deg2rad(o.tiltDown)*mj((t - Tds - 0.5*o.Tlift)/(0.5*o.Tlift + o.Tcarry)); end
      elseif t < Tds + Tgl              % carry: smooth in the joint angles, zero end speeds, the knee stays folded while the thigh goes forward
        if isempty(carry), carry.a = [xl(2) k1]; carry.b = dsn.x(end, 3:4); xc = xl(1); end
        u = (t - Tds - o.Tlift)/o.Tcarry; w = 1 - o.carryLag;
        hb = carry.a(1) + (carry.b(1) - carry.a(1))*mj(u/w) - deg2rad(o.tuckH)*sin(pi*u)^2; kb = carry.a(2) + (carry.b(2) - carry.a(2))*mj((u - o.carryLag)/w);
        xc = newton(@(x) balRes(PM, F, B, x, hb, kb, sst), xc); th = put(F, xc, sst/Rf - xc, B, hb, kb);
        if strcmp(o.tiltDownFrom, 'carry'), PHI((stp - 1)*Nh + i) = PHI((stp - 1)*Nh + i) + deg2rad(o.tiltDown)*mj(u);
        elseif strcmp(o.tiltDownFrom, 'lift'), PHI((stp - 1)*Nh + i) = PHI((stp - 1)*Nh + i) + deg2rad(o.tiltDown)*mj((t - Tds - 0.5*o.Tlift)/(0.5*o.Tlift + o.Tcarry)); end
      elseif t < Tds + Tgl + o.Tdown    % down: B comes down to sag above the floor; stance F
        u = mj((t - Tds - Tgl)/o.Tdown); g = o.H + u*(o.sag - o.H); x = interp1(dsn.g, dsn.x, g, 'pchip');
        th = put(F, x(1), x(2), B, x(3), x(4));
        PHI((stp - 1)*Nh + i) = PM0.phi + deg2rad(o.tiltDown)*ternN(strcmp(o.tiltDownFrom, 'down'), u, 1);
      else                              % load: B comes down the last sag and takes half the weight
        xi = L2.x0 + (L2.x1 - L2.x0)*mj((t - (Ts - tb))/TDS); xi = min(max(xi, L2.xl(1)), L2.xl(end));
        x = interp1(dsn.g, dsn.x, interp1(L2.xl, L2.gl, xi, 'pchip'), 'pchip');
        th = put(F, x(1), x(2), B, x(3), x(4));
        PHI((stp - 1)*Nh + i) = PM0.phi + deg2rad(o.tiltDown)*ternN(o.tiltDownOut > 0, 1, 1 - mj((t - (Ts - tb))/tb));
      end
    end
    thS(i, :) = th;
  end
  PM = PM0;
  TH((stp - 1)*Nh + (1:Nh), :) = thS;
  if stp == 1
    iL = find(tt >= Tds & tt < Tds + o.Tlift); iu = iL(find(gl(iL) > o.sag, 1));
    kfree = nan; if ~isempty(iu), kfree = rad2deg(thS(iu, 2*B) - PM.q2cad); end
    say('  lift: press %.1f mm at most; the foot is free of the floor at knee fold %.0f deg; at the end (%.0f deg) it is %.1f mm up, %.1f mm with the sag off\n', ...
        1e3*max(0, -min(gl(iL))), kfree, o.K, 1e3*gl(iL(end)), 1e3*(gl(iL(end)) - o.sag));
  end
  % ---- checks along the step
  for i = 1:Nh
    r = (stp - 1)*Nh + i; t = tt(i); PMc = PM0; PMc.phi = PHI(r); k = kin(PMc, thS(i, :));
    st = F; sw = B;
    floorY = k.C(1, st) - Rf; G(r) = k.low(1, sw) - floorY; SST(r) = Rf*k.ths(st);
    if t >= Tds + o.Tlift
      ss = linspace(PM.arcEnds(sw, 1), PM.arcEnds(sw, 2), 41); ang = ss/Rf - k.ths(sw);
      py = k.C(1, sw) - Rf*cos(ang) - floorY; pz = k.C(2, sw) + Rf*sin(ang);
      if t < Tds + Tgl, CLR(r) = min(py) - o.sag; end
      % the swing foot's tab over the stance foot's tab (4 mm thick, lying on the floor around the stance contact)
      zt = k.C(2, st) + (PM.tabEnds(st, :) - Rf*k.ths(st));
      on = ss >= PM.tabEnds(sw, 1) & ss <= PM.tabEnds(sw, 2) & pz > zt(1) - 0.001 & pz < zt(2) + 0.001;
      if any(on), TAB(r) = min(py(on)) - o.sag - 0.0052; end
    end
    if G(r) < o.sag - 1e-6 || t < Tds, SEP(r) = k.low(2, sw) - k.low(2, st); end
  end
end
% ---- joint angles in the gait convention, speeds
TH(:, [1 3]) = TH(:, [1 3]) - PHI;     % from the level frame to the hip SERVO angle: the thigh's angle to the floor is tilt + servo angle
cad = [PM.q1cad PM.q2cad PM.q1cad PM.q2cad]; Q = rad2deg(cad - TH); dt = Ts/Nh;
Qd = (circshift(Q, -1) - circshift(Q, 1))/(2*dt); Qdd = (circshift(Q, -1) - 2*Q + circshift(Q, 1))/dt^2;
t = (0:N - 1)'*Ts/Nh; tl = mod(t, Ts); ss = tl >= Tds;
say('  one step %.2f s (rock %.2f, lift %.2f, carry %.2f, down %.2f, load %.2f), %.1f mm/s\n', Ts, Tds, o.Tlift, o.Tcarry, o.Tdown, tb, 1e3*o.D/Ts);
say('  two-foot part: the hip travels %.1f mm over the old stance foot in %.2f s, peak %.0f mm/s, peak acceleration %.2f m/s^2\n', ...
    1e3*(LA.x1 - LA.x0), TDS, 1e3*1.875*(LA.x1 - LA.x0)/TDS, 5.7735*(LA.x1 - LA.x0)/TDS^2);
say('  joint range [deg]: hips %.1f..%.1f, knees %.1f..%.1f (servo allows -85.5..+15)\n', min(min(Q(:, [1 3]))), max(max(Q(:, [1 3]))), min(min(Q(:, [2 4]))), max(max(Q(:, [2 4]))));
say('  peak joint speed %.0f deg/s (hip %.0f, knee %.0f), peak acceleration %.0f deg/s^2\n', max(abs(Qd(:))), max(max(abs(Qd(:, [1 3])))), max(max(abs(Qd(:, [2 4])))), max(abs(Qdd(:))));
say('  stance contact from the lift to the end of the loading: %.1f..%.1f mm along the sole\n', 1e3*min(SST(ss)), 1e3*max(SST(ss)));
say('  swing foot over the floor during the carry, sag taken off: lowest %.1f mm\n', 1e3*min(CLR));
say('  swing tab over the stance tab, sag taken off: lowest %.1f mm (negative = they touch)\n', 1e3*min(TAB));
say('  deepest press of a loaded foot below the floor: %.1f mm\n', 1e3*max(0, -min(G)));
say('  the two contacts while both carry load: %.1f to %.1f mm apart fore-aft\n', 1e3*min(SEP), 1e3*max(SEP));
% ---- the gait file the physics sim reads
supp = zeros(N, 1); supp(ss) = 1 + (t(ss) >= Ts);
J = struct();
J.params = struct('L1', 0.1, 'L2', 0.1, 'R', Rf, 'Tc', 2*Ts, 'step', o.D, 'e', o.D*Tds/Ts, 'Tss', Ts - Tds, 'Tds', Tds, ...
                  'mass', sum(PM.m), 'balanced', true, 'standFrac', 0.5, 'options', o);
J.cols = {'t', 'pct', 'supp', 'qLh', 'qLk', 'qRh', 'qRk', 'gap_mm', 'pitch_deg'};      % pitch_deg: the planned chassis tilt (+ = top forward)
J.data = [t, 100*t/(2*Ts), supp, Q, 1e3*G, rad2deg(PHI)];
if any(PHI ~= 0), say('  planned chassis tilt: %.1f..%.1f deg (+ = top forward), fastest %.0f deg/s\n', rad2deg(min(PHI)), rad2deg(max(PHI)), rad2deg(max(abs(diff(PHI))))/dt); end
f = fopen(fullfile(outDir, 'viewer_data.json'), 'w'); fwrite(f, jsonencode(J)); fclose(f);
say('  standing pose: the middle of the rock; sim option ''standFrac'', %.4f\n', J.params.standFrac);
say('  written: %s\n', fullfile(outDir, 'viewer_data.json'));
info = struct('Q', Q, 't', t, 'gap', G, 'clr', CLR, 'tab', TAB, 'sep', SEP, 'sst', SST, 'Ts', Ts, 'Tds', Tds, 'standFrac', J.params.standFrac);
% ---- figure
fg = figure('Visible', 'off', 'Position', [50 50 1100 800]);
subplot(3, 1, 1); plot(t, Q, 'LineWidth', 1.2); grid on; legend('left hip', 'left knee', 'right hip', 'right knee', 'Location', 'best'); ylabel('joint angle [deg]');
title(sprintf('Balanced gait %s: step %.0f mm in %.2f s', name, 1e3*o.D, Ts), 'Interpreter', 'none');
subplot(3, 1, 2); plot(t, 1e3*G, 'LineWidth', 1.2); hold on; plot(t, 1e3*CLR, 'LineWidth', 1.2); yline(1e3*o.sag, ':'); grid on; ylim([-8 60]);
legend('other foot above the floor (nominal)', 'swing sole, sag taken off', 'sag', 'Location', 'best'); ylabel('mm');
subplot(3, 1, 3); plot(t, 1e3*SST, 'LineWidth', 1.2); hold on; yline(1e3*PM.tabEnds(1, 1), ':'); yline(1e3*PM.tabEnds(1, 2), ':'); grid on;
legend('stance contact along the sole', 'tab ends', 'Location', 'best'); xlabel('t [s]'); ylabel('mm');
exportgraphics(fg, fullfile(outDir, 'gait.png'), 'Resolution', 110); close(fg);
end

% =====================================================================================================================
function rk = rockPath(PM, o, F, B)
% Both feet down, y = [th of all four joints], lam = F's share of the weight. Conditions:
%   height    F's sole is sag*(1 - 2*lam) above B's floor (the robot leans toward the lighter foot)
%   spacing   the feet are D apart (both roll without slipping)
%   weight    over the point between the contacts that the shares give
%   rock      the two soles roll together: (shin angle F) - (shin angle B) stays what it is at lift-off
% The path starts at lift-off (B's contact at its toe end, half the weight on each) and is followed back until F's
% contact is at its heel end; lam comes out near 0.5 all the way. (With lam fixed at exactly 0.5 the family breaks in
% two near its middle, where it meets a second family, "legs spread evenly about the hip".)
% Returned in time order, from touch-down to lift-off.
  Rf = PM.Rf; sBe = PM.sHi(B) - o.toeM; sFs = PM.sLo(F) + o.endM;
  y = put(F, deg2rad(2), deg2rad(-6.5), B, deg2rad(10.8), sBe/Rf - deg2rad(10.8))';
  y = newton(@(y) [rockRes(PM, o, F, B, y, 0.5); Rf*(y(2*B - 1) + y(2*B)) - sBe], y);
  d0 = (y(2*F - 1) + y(2*F)) - (y(2*B - 1) + y(2*B));
  ps = linspace(sBe/Rf, sFs/Rf - d0, 161); z = [y; 0.5]; Z = zeros(numel(ps), 5);
  for i = 1:numel(ps)
    z = newton(@(z) [rockRes(PM, o, F, B, z(1:4), z(5)); (z(2*F - 1) + z(2*F)) - (z(2*B - 1) + z(2*B)) - d0; z(2*B - 1) + z(2*B) - ps(i)], z);
    Z(i, :) = z';
  end
  rk.p = fliplr(ps); rk.y = flipud(Z(:, 1:4)); rk.lam = flipud(Z(:, 5));
end

function L = dsLaw(PM, o, dsc, rk, St)
% hip travel over the old stance foot St (hip position minus that foot's centre) along the loading (dsc, g = sag..0)
% and the rock that follows (rk): xl by gl for the loading, xr for the rock's states, x0 / xb / x1 = first touch /
% start of the rock / lift-off
  W = 3 - St; il = find(dsc.g <= o.sag + 1e-12); xl = zeros(numel(il), 1);
  for k = 1:numel(il), x = dsc.x(il(k), :); q = kin(PM, put(St, x(1), x(2), W, x(3), x(4))); xl(k) = PM.Rf*q.ths(St) - q.C(2, St); end
  xr = zeros(size(rk.y, 1), 1);
  for k = 1:numel(xr), q = kin(PM, rk.y(k, :)); xr(k) = PM.Rf*q.ths(St) - q.C(2, St); end
  [xl, od] = sort(xl); gl = dsc.g(il(od))';
  if any(diff(xl) <= 0) || any(diff(xr) <= 0) || any(diff(gl) >= 0), warning('make_balanced_gait:dsLaw', 'the hip does not move steadily forward through the two-foot part'); end
  L = struct('xl', xl, 'gl', gl, 'xr', xr, 'x0', xl(1), 'xb', xr(1), 'x1', xr(end));
end

function S = descend(PM, o, St, W, y0)
% Lander W comes down on its spot D ahead of stance St, by the height g of W's sole above the floor.
% Conditions at every height: the height itself; W's lowest sole point stays over its landing spot (no slip once it
% touches); the weight is where the load shares put it (W's share is 0.5*(1 - g/sag), 0 above the sag).
% That leaves one freedom:
%   first touch (g = sag)     W touches with its contact touchM inside the heel end of its sole. That puts the two
%                             contacts as close together as the geometry allows (about 22 mm instead of 35 to 50), and a
%                             wrong load share then moves the weight target least.
%   loading   (sag -> 0)      W's contact moves evenly along its sole from there to where the rock starts (only a few mm:
%                             the foot stays where it landed) while the hip comes forward over the stance foot.
%   in the air (H -> sag)     St's knee keeps the angle it has at first touch.
% Tried and dropped for the loading: St's contact held still (no path: the weight target drags the hip forward over W,
% and W never unloads), St's knee held (the contact wanders 20 mm back and forth), St's contact moved evenly or as a
% power of the share done (no solution near the end), and the gentlest path by minimum-norm Newton (it lets the stance
% contact run 15 mm BACK first; in the physics sim that put it off the back of its tab, batches b2 to b5).
% Returned by rising g: columns [thSt_h thSt_k thW_h thW_k].
  Rf = PM.Rf; zEnd = [y0(2*St - 1); y0(2*St); y0(2*W - 1); y0(2*W)];
  [~, g0] = dscRes(PM, o, St, W, [zEnd(1); zEnd(3); zEnd(4)], 0, zEnd(2), []);
  sWT = PM.sLo(W) + o.touchM; sWL = Rf*(zEnd(3) + zEnd(4));
  f4 = @(z, g, sW) [dscRes(PM, o, St, W, [z(1); z(3); z(4)], g, z(2), []); Rf*(z(3) + z(4)) - sW];
  zT = newton(@(z) f4(z, o.sag, sWT), [-0.15; 0.15; sWT/Rf - 0.37; 0.37]); kS = zT(2);
  gu = unique([o.sag:0.00025:o.H, o.H]); gd = unique([g0, g0:0.00025:o.sag]); gd = fliplr(gd(gd < o.sag));
  Xu = zeros(numel(gu), 4); x = [zT(1); zT(3); zT(4)];
  for i = 1:numel(gu), x = newton(@(x) dscRes(PM, o, St, W, x, gu(i), kS, []), x); Xu(i, :) = [x(1) kS x(2) x(3)]; end
  n = numel(gd); Xd = zeros(n, 4); z = zT; S.ok = true;
  for i = 1:n
    sW = sWT + (sWL - sWT)*(o.sag - gd(i))/(o.sag - g0);
    [z, rs] = newtonR(@(z) f4(z, gd(i), sW), z);
    if rs > 1e-8, S.ok = false; end
    Xd(i, :) = z';
  end
  S.g = [fliplr(gd) gu]; S.x = [flipud(Xd); Xu];
  S.miss = rad2deg(max(abs(S.x(1, :) - zEnd')));    % should be 0: the path ends on the rock's first state
end

function r = rockRes(PM, o, F, B, y, lam)
  k = kin(PM, y(:)');
  r = [k.C(1, F) - k.C(1, B) - o.sag*(1 - 2*lam);
       PM.Rf*(k.ths(F) - k.ths(B)) - (k.C(2, F) - k.C(2, B)) + o.D;
       k.com(2) - ((1 - lam)*k.C(2, B) + lam*k.C(2, F))];
end

function r = dscRes4(PM, o, S, W, z, gT)
  r = dscRes(PM, o, S, W, [z(1); z(3); z(4)], gT, z(2), []);
end

function [r, g] = dscRes(PM, o, S, W, x, gT, kS, sS)
% S's knee given (kS) or S's contact given (sS)
  if isempty(kS), kS = sS/PM.Rf - x(1); end
  k = kin(PM, put(S, x(1), kS, W, x(2), x(3)));
  g = k.low(1, W) - (k.C(1, S) - PM.Rf);
  lam = min(1, max(0, 0.5*(1 - gT/o.sag)));
  bias = o.loadBias*sin(pi*min(1, 2*lam));                 % 0 at first touch and when the loading ends
  r = [g - gT;
       PM.Rf*k.ths(S) - k.C(2, S) + k.low(2, W) - o.D - k.sc(W);
       k.com(2) - ((1 - lam)*k.C(2, S) + lam*k.low(2, W)) - bias];
end

function [r, g] = liftRes(PM, o, F, B, x, kB, sF)
  k = kin(PM, put(F, x(1), sF/PM.Rf - x(1), B, x(2), kB));
  g = k.low(1, B) - (k.C(1, F) - PM.Rf);
  lam = min(1, max(0, 0.5*(1 - g/o.sag)));
  r = [sF - k.C(2, F) + k.low(2, B) + o.D - k.sc(B);
       k.com(2) - ((1 - lam)*k.C(2, F) + lam*k.low(2, B))];
end

function r = balRes(PM, F, B, x, hB, kB, sF)
  k = kin(PM, put(F, x, sF/PM.Rf - x, B, hB, kB));
  r = k.com(2) - k.C(2, F);
end

function th = put(a, ah, ak, b, bh, bk)
  th = zeros(1, 4); th(2*a - 1) = ah; th(2*a) = ak; th(2*b - 1) = bh; th(2*b) = bk;
end

function k = kin(PM, th)
% planar kinematics, hip frame, torso level: rows are [y up; z forward]
  rot = @(a) [cos(a) -sin(a); sin(a) cos(a)];
  d = zeros(2, 5); d(:, 1) = rot(PM.phi)*PM.c0(:, 1); k.C = zeros(2, 2); k.low = zeros(2, 2); k.ths = zeros(1, 2); k.sc = zeros(1, 2);
  for j = 1:2
    Rh = rot(th(2*j - 1)); ts = th(2*j - 1) + th(2*j); Rs = rot(ts); kp = Rh*PM.K;
    d(:, 1 + j) = Rh*PM.c0(:, 1 + j); d(:, 3 + j) = kp + Rs*(PM.c0(:, 3 + j) - PM.K);
    k.C(:, j) = kp + Rs*(PM.arcC(:, j) - PM.K); k.ths(j) = ts;
    sc = min(max(PM.Rf*ts, PM.sLo(j)), PM.sHi(j)); a = sc/PM.Rf - ts;       % the sole point nearest the floor
    k.sc(j) = sc; k.low(:, j) = k.C(:, j) + PM.Rf*[-cos(a); sin(a)];
  end
  k.com = d*PM.m(:)/sum(PM.m);
end

function Jm = numJac(f, x)
  r = f(x); n = numel(x); Jm = zeros(numel(r), n); e = 1e-7;
  for j = 1:n, dx = zeros(n, 1); dx(j) = e; Jm(:, j) = (f(x + dx) - f(x - dx))/(2*e); end
end

function x = newton(f, x)
  x = x(:);
  for it = 1:40
    r = f(x); if norm(r) < 1e-11, return, end
    dxn = -numJac(f, x)\r; s = 1; if norm(dxn) > 0.1, s = 0.1/norm(dxn); end
    x = x + s*dxn;
  end
  if norm(f(x)) > 1e-7, warning('make_balanced_gait:newton', 'not converged, residual %.2e', norm(f(x))); end
end

function [x, rs] = newtonR(f, x)
% Newton's method that returns the residual instead of warning
  x = x(:);
  for it = 1:40
    r = f(x); if norm(r) < 1e-11, break, end
    dxn = -numJac(f, x)\r; s = 1; if norm(dxn) > 0.1, s = 0.1/norm(dxn); end
    if any(~isfinite(dxn)), break, end
    x = x + s*dxn;
  end
  rs = norm(f(x));
end

function x = projNewton(f, x)
% onto f(x) = 0 by the smallest change of x (more unknowns than conditions)
  x = x(:);
  for it = 1:60
    r = f(x); if norm(r) < 1e-11, return, end
    Jm = numJac(f, x); dxn = -Jm'*((Jm*Jm')\r); s = 1; if norm(dxn) > 0.05, s = 0.05/norm(dxn); end
    x = x + s*dxn;
  end
  if norm(f(x)) > 1e-7, warning('make_balanced_gait:newton', 'projection not converged, residual %.2e', norm(f(x))); end
end

function y = liftShare(u, sp)
% share of the knee fold done at share u of the lift time
  if isempty(sp), y = mj(u); return, end
  u = min(1, max(0, u)); d1 = sp(2)/sp(1); d2 = (1 - sp(2))/(1 - sp(1)); v = 2*d1*d2/(d1 + d2);     % slope where the two cubics meet
  if u < sp(1), w = sp(1); s = u/w; y = (3*s^2 - 2*s^3)*sp(2) + (s^3 - s^2)*w*v;
  else, w = 1 - sp(1); s = (u - sp(1))/w; y = (2*s^3 - 3*s^2 + 1)*sp(2) + (s^3 - 2*s^2 + s)*w*v + (3*s^2 - 2*s^3); end
end

function y = mj(x), x = min(1, max(0, x)); y = 10*x.^3 - 15*x.^4 + 6*x.^5; end

function v = ternN(c, a, b), if c, v = a; else, v = b; end, end

function s = ternS(c, a, b), if c, s = a; else, s = b; end, end

function sayBoth(fid, varargin), fprintf(varargin{:}); fprintf(fid, varargin{:}); end

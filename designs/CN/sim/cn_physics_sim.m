function out = cn_physics_sim(opts)
% cn_physics_sim - 3D rigid-body physics simulation of the STABLE CN biped (floating base + 4 servo joints).
%   Dynamics : Featherstone spatial-vector algebra; composite-rigid-body mass matrix + recursive Newton-Euler bias,
%              floating 6-DOF torso, revolute hips and knees about the lateral (Y) axis; reflected servo rotor inertia.
%   Contact  : ground plane z = 0. Each foot = rocker sole (R = L1 + L2, +/-55 mm arc) sampled as 5 lateral lines and
%              the inward tab (+/-21 mm arc) as 9 lines; each line contacts at its lowest point (exact for a circular
%              arc in 3D). Compliant normal force (spring-damper, no pull) + regularised Coulomb friction (mu).
%   Servos   : position servo per joint, tau = Kp*(q_ref - q) - Kd*qd, limited by the stall torque and the
%              torque-speed line of the chosen servo (kit-class micro by default).
%   Control  : joint references from the gait plan (cn_rocker_analysis results_rocker), optional IMU torso-pitch
%              hold on both hips (as proposed in the plan). Nothing in the model assumes the robot stays upright.
% opts fields (all optional): T (s), dt, mode ('walk' | 'stand'), imu (true/false), push = [t0 dur Fx Fy] (N, world,
%   applied at the torso COM), tilt0 = [pitch roll] deg initial tilt about the hip-level contact, settle (s)
% Units SI. Angles: positive rotation about +Y (left) pitches the nose DOWN; the plan's q (+ = forward) maps to -q.
if nargin < 1, opts = struct(); end
d = @(f, v) getfield_default(opts, f, v);
T = d('T', 6); dt = d('dt', 1e-4); mode = d('mode', 'walk'); imu = d('imu', true); push = d('push', []);
tilt0 = d('tilt0', [0 0]); settle = d('settle', 0.6); mu = d('mu', 0.6); logEvery = d('logEvery', 50);
imuKp = d('imuKp', 1.0); imuKd = d('imuKd', 0.05);   % IMU torso-pitch hold: hip offset [rad] per rad and per rad/s
here = fileparts(mfilename('fullpath'));
S = load(fullfile(here, 'sim_model.mat')); B = S.B;
if isfield(opts, 'elecDrop')                       % design study: hang the 93 g electronics stack lower by elecDrop [m]
  me = 0.093; c0 = B.torso.c(:); mt = B.torso.m; dz = -opts.elecDrop; ce = c0 + [0;0;dz]*me/mt;   % COM shift
  B.torso.I = B.torso.I + me*(1 - me/mt)*diag([dz^2 dz^2 0]); B.torso.c = ce';                 % parallel-axis increase
end
G = load(fullfile(fileparts(here), 'analysis', d('plan', 'results_rocker'), 'loads.mat'));
qplan = -[G.A.th1(:,1) G.A.th2(:,1) G.A.th1(:,2) G.A.th2(:,2)];   % [Lhip Lknee Rhip Rknee], sim sign
Tc = 2*(G.G.Tss + G.G.Tds); np = size(qplan, 1); tp = (0:np-1)'*Tc/np;
% ---- servo (kit-class micro, as recommended) ----
srv = d('servo', struct('tau', 2.8*0.0981, 'wnl', (pi/3)/0.09, 'Kp', 5.0, 'Kd', 0.02, 'J', 5e-5));
% ---- model ----
g = 9.81; Yj = B.Yj; L1 = B.L1; L2 = B.L2; R = B.R;
parent = [0 1 2 1 4];                                     % 1 torso, 2 L thigh, 3 L shin, 4 R thigh, 5 R shin
rtree = {[0;0;0], [0; Yj; 0], [0;0;-L1], [0; -Yj; 0], [0;0;-L1]};
bod = {B.torso, B.thighL, B.shinL, B.thighR, B.shinR};
Ib = cell(1,5); for i = 1:5, Ib{i} = mcI(bod{i}.m, bod{i}.c(:), bod{i}.I); end
Sj = [0;1;0;0;0;0];
% contact lines in the shin frames (origin = knee): centre of curvature, half-angle limit
lines = cell(1,5);
for k = [3 5]
  sg = 1; if k == 5, sg = -1; end                        % left foot: tab towards -Y; right foot: towards +Y
  dySole = linspace(-B.wHalf, B.wHalf, 5); dyTab = -sg*linspace(B.wHalf + 0.004, B.tabIn, 9);
  dy = [dySole dyTab]; lim = [repmat(B.arcHalf/R, 1, 5) repmat(B.tabT/R, 1, 9)];
  lines{k} = struct('c', [zeros(1,14); dy; (-L2 + R)*ones(1,14)], 'lim', lim, 'isTab', [false(1,5) true(1,9)]);
end
% ---- initial state ----
q = qplan(1,:)'; if isfield(opts, 'q0'), q = opts.q0(:); end
if strcmp(mode, 'ctrl')                                   % sensor-triggered world-frame controller (cn_walk_ctrl)
  Pw = d('P', cn_walk_params()); cs = []; FnPrev = [1.5 1.5];
  qc0 = [-(Pw.T + Pw.e)/Pw.R; 0; Pw.T/Pw.R; 0]; q = qc0;   % double-support start: left front, right rear, both straight
end
qd = zeros(4,1);
Rb = eye(3); pb = [0; 0; 0];
[pb(3), Rb] = initialPose(q, Rb, tilt0);
vb = zeros(6,1);
nlog = ceil(T/dt/logEvery) + 2; L = struct('t', zeros(nlog,1), 'pb', zeros(nlog,3), 'rpy', zeros(nlog,3), 'q', zeros(nlog,4), ...
  'qref', zeros(nlog,4), 'tau', zeros(nlog,4), 'Fn', zeros(nlog,2), 'cop', zeros(nlog,4), 'com', zeros(nlog,3), 'tabUse', zeros(nlog,2), ...
  'minOther', zeros(nlog,1), 'slip', zeros(nlog,2), 'vcom', zeros(nlog,3), 'Ft', zeros(nlog,4), 'thEq', zeros(nlog,1), 'phase', zeros(nlog,1));
li = 0; fell = false; tFall = NaN; why = '';
bristle = {[], [], zeros(2,14), [], zeros(2,14)}; kT = 3e3; cT = 2;   % friction bristle stiffness [N/m] per line, damping
nsteps = round(T/dt);
for it = 0:nsteps
  t = it*dt;
  % ---- reference ----
  if strcmp(mode, 'walk') && t > settle, tg = mod(t - settle, Tc); else, tg = 0; end
  qr = interp1(tp, qplan, tg, 'linear', 'extrap')'; if isfield(opts, 'q0') && ~strcmp(mode, 'walk'), qr = opts.q0(:); end
  [pitch, rollA] = torsoAngles(Rb); wt = Rb*vb(1:3);
  if imu, qr([1 3]) = qr([1 3]) + imuKp*pitch + imuKd*wt(2); end
  if strcmp(mode, 'ctrl')
    if t < settle, qr = qc0; else, [qr, cs] = cn_walk_ctrl(cs, t, [pitch wt(2)], FnPrev, q, Pw); end
  end
  % ---- kinematics ----
  [E, r, v] = kin(q, qd, Rb, pb, vb);
  if it == 0 && isfield(opts, 'printKin'), fprintf('q = %s | torso pitch %.3f | L knee rel hip (x,z) = (%.1f, %.1f) mm | L shin z-axis world = %s\n', mat2str(q',3), torsoAngles(Rb), 1e3*(r{3}(1)-pb(1)), 1e3*(r{3}(3)-pb(3)), mat2str(E{3}(3,:),3)); end
  % ---- contact ----
  fext = cell(1,5); for i = 1:5, fext{i} = zeros(6,1); end
  Fn = [0 0]; cop = zeros(2,2); tabF = [0 0]; slip = [0 0]; Ftl = zeros(2,2);
  for k = [3 5]
    if isfield(opts, 'noGround'), break; end
    Ln = lines{k}; Ew = E{k}'; ax = Ew(:,2); down = -Ew(:,3);
    cW = r{k} + Ew*Ln.c;                                          % line centres in world
    dvec = [0;0;-1] - ax*ax(3)*(-1); dvec = dvec/norm(dvec);      % lowest direction in the arc plane
    phi = atan2(dot(cross(down, dvec), ax), dot(down, dvec));
    fsum = zeros(3,1); msum = zeros(3,1); fz = 0; xw = [0 0];
    for j = 1:size(Ln.c, 2)
      ph = max(-Ln.lim(j), min(Ln.lim(j), phi));
      dj = cos(ph)*down + sin(ph)*cross(ax, down);              % rotate 'down' by ph about ax
      pc = cW(:,j) + R*dj; pen = -pc(3);
      if pen <= 0, bristle{k}(:,j) = 0; continue; end
      w_i = Ew*v{k}(1:3); vO = Ew*v{k}(4:6); vp = vO + cross(w_i, pc - r{k});
      kN = 6e3; cN = 25;
      N = max(0, kN*pen - cN*vp(3));
      % bristle (stick-slip) friction: tangential spring on the accumulated slip of the material point,
      % capped at mu*N (pure rolling = zero material slip = no resistance). Stable at this time step.
      vt = vp(1:2); nv = norm(vt);
      s = bristle{k}(:,j) + vt*dt; Ft = -kT*s - cT*vt;
      if norm(Ft) > mu*N
        Ft = Ft*(mu*N/norm(Ft)); s = -(Ft + cT*vt)/kT;          % sliding: bristle sits at the friction limit
      end
      bristle{k}(:,j) = s;
      F = [Ft(1); Ft(2); N];
      fsum = fsum + F; msum = msum + cross(pc - r{k}, F);
      fz = fz + N; xw = xw + N*pc(1:2)'; if Ln.isTab(j), tabF((k-1)/2) = tabF((k-1)/2) + N; end
      if isfield(opts, 'debugAt') && abs(t - opts.debugAt) < dt/2, fprintf('  foot %d line %2d pc (%.1f %.1f %.2f) mm pen %.2f mm N %.2f\n', k, j, 1e3*pc, 1e3*pen, N); end
      slip((k-1)/2) = max(slip((k-1)/2), nv);
    end
    fext{k} = [E{k}*msum; E{k}*fsum];
    Fn((k-1)/2) = fz; if fz > 0, cop((k-1)/2,:) = xw/fz; end; Ftl((k-1)/2,:) = fsum(1:2)';
  end
  if strcmp(mode, 'ctrl'), FnPrev = Fn; end
  % ---- test force on the left shin at its sole point (dynamics check) ----
  if isfield(opts, 'shinPush') && t >= opts.shinPush(1) && t < opts.shinPush(1) + opts.shinPush(2)
    pc = r{3} + E{3}'*[0; 0; -L2]; F = opts.shinPush(3:5)';
    fext{3} = fext{3} + [E{3}*cross(pc - r{3}, F); E{3}*F];
  end
  % ---- external push on the torso COM ----
  if ~isempty(push) && t >= push(1) && t < push(1) + push(2)
    pcom = r{1} + E{1}'*B.torso.c(:); F = [push(3); push(4); 0];
    fext{1} = fext{1} + [E{1}*cross(pcom - r{1}, F); E{1}*F];
  end
  % ---- servos ----
  tau = zeros(4,1);
  for j = 1:4
    tc = srv.Kp*(qr(j) - q(j)) - srv.Kd*qd(j);
    tmax = srv.tau*max(0, 1 - max(0, sign(tc)*qd(j))/srv.wnl);
    tau(j) = max(-tmax, min(tmax, tc));
  end
  % ---- log ----
  if mod(it, logEvery) == 0
    li = li + 1; [pitch, rollA, yawA] = torsoAngles(Rb);
    com = r{1} + E{1}'*B.torso.c(:); mtot = B.torso.m; vc = zeros(3,1);
    for i = 2:5, pci = r{i} + E{i}'*bod{i}.c(:); com = (com*mtot + pci*bod{i}.m)/(mtot + bod{i}.m); mtot = mtot + bod{i}.m; end
    L.t(li) = t; L.pb(li,:) = pb'; L.rpy(li,:) = rad2deg([rollA pitch yawA]); L.q(li,:) = q'; L.qref(li,:) = qr'; L.tau(li,:) = tau';
    L.Fn(li,:) = Fn; L.cop(li,:) = cop(:)'; L.com(li,:) = com'; L.tabUse(li,:) = tabF; L.slip(li,:) = slip; L.Ft(li,:) = Ftl(:)';
    if strcmp(mode, 'ctrl') && isstruct(cs), L.thEq(li) = cs.thEq; L.phase(li) = find(strcmp(cs.phase, {'DS_ROLL','DS_WAIT','LIFT','SWING','LAND'})); end
    L.minOther(li) = min([r{1}(3) r{2}(3) r{4}(3)]);
  end
  % ---- fall detection ----
  [pitch, rollA] = torsoAngles(Rb);
  if ~isfield(opts, 'noGround') && (abs(pitch) > deg2rad(d('fallPitch', 40)) || abs(rollA) > deg2rad(40) || pb(3) < d('fallHip', 0.15))
    fell = true; tFall = t; why = sprintf('torso pitch %.0f deg, roll %.0f deg, hip height %.0f mm', rad2deg(pitch), rad2deg(rollA), 1e3*pb(3)); break;
  end
  % ---- dynamics ----
  [H, C] = dynamics(q, qd, Rb, pb, vb, fext);
  H(7:10,7:10) = H(7:10,7:10) + srv.J*eye(4);
  acc = H \ ([zeros(6,1); tau] - C);
  vb = vb + acc(1:6)*dt; qd = qd + acc(7:10)*dt; q = q + qd*dt;
  w = vb(1:3); th = norm(w)*dt;
  if th > 0, kx = w/norm(w); Kx = skew(kx); Rb = Rb*(eye(3) + sin(th)*Kx + (1 - cos(th))*Kx*Kx); end
  pb = pb + Rb*vb(4:6)*dt;
  [U, ~, V] = svd(Rb); Rb = U*V';
end
fn = fieldnames(L); for i = 1:numel(fn), L.(fn{i}) = L.(fn{i})(1:li,:); end
out = struct('log', L, 'fell', fell, 'tFall', tFall, 'why', why, 'opts', opts, 'B', B);
if strcmp(mode, 'ctrl'), out.ctrl = cs; end

% =================== nested functions ===================
  function [E, r, v] = kin(q, qd, Rb, pb, vb)
    E = cell(1,5); r = cell(1,5); v = cell(1,5);
    E{1} = Rb'; r{1} = pb; v{1} = vb;
    for i = 2:5
      p = parent(i); EJ = roty(q(i-1));
      E{i} = EJ*E{p}; r{i} = r{p} + E{p}'*rtree{i};
      X = [EJ zeros(3); zeros(3) EJ]*plxT(rtree{i});
      v{i} = X*v{p} + Sj*qd(i-1);
    end
  end
  function [H, C] = dynamics(q, qd, Rb, pb, vb, fext)
    Xup = cell(1,5); v = cell(1,5); a = cell(1,5); f = cell(1,5);
    Xup{1} = [Rb' zeros(3); -Rb'*skew(pb) Rb'];
    v{1} = vb; a{1} = Xup{1}*[0;0;0;0;0;g];
    f{1} = Ib{1}*a{1} + crf(v{1})*Ib{1}*v{1} - fext{1};
    for i = 2:5
      p = parent(i); EJ = roty(q(i-1)); Xup{i} = [EJ zeros(3); zeros(3) EJ]*plxT(rtree{i});
      v{i} = Xup{i}*v{p} + Sj*qd(i-1);
      a{i} = Xup{i}*a{p} + crm(v{i})*Sj*qd(i-1);
      f{i} = Ib{i}*a{i} + crf(v{i})*Ib{i}*v{i} - fext{i};
    end
    C = zeros(10,1);
    for i = 5:-1:2, C(5+i) = Sj'*f{i}; p = parent(i); f{p} = f{p} + Xup{i}'*f{i}; end
    C(1:6) = f{1};
    Ic = Ib; for i = 5:-1:2, p = parent(i); Ic{p} = Ic{p} + Xup{i}'*Ic{i}*Xup{i}; end
    H = zeros(10); H(1:6,1:6) = Ic{1};
    for i = 2:5
      F = Ic{i}*Sj; H(5+i,5+i) = Sj'*F; j = i;
      while parent(j) > 1, F = Xup{j}'*F; j = parent(j); H(5+i,5+j) = F'*Sj; H(5+j,5+i) = H(5+i,5+j); end
      F = Xup{j}'*F; H(1:6,5+i) = F; H(5+i,1:6) = F';
    end
  end
  function [z0, Rb0] = initialPose(q, Rb0, tilt)
    % place the robot so the lowest contact point touches z = 0 (+0.1 mm), optionally tilted about the contact
    Rb0 = roty_w(deg2rad(tilt(1)))*rotx_w(deg2rad(tilt(2)));
    [E, r] = kin(q, zeros(4,1), Rb0, [0;0;0], zeros(6,1)); zmin = inf;
    for k = [3 5]
      Ew = E{k}';
      for j = 1:size(lines{k}.c, 2)
        cW = r{k} + Ew*lines{k}.c(:,j); ax = Ew(:,2); down = -Ew(:,3);
        dvec = [0;0;-1] + ax*ax(3); dvec = dvec/norm(dvec);
        phi = max(-lines{k}.lim(j), min(lines{k}.lim(j), atan2(dot(cross(down, dvec), ax), dot(down, dvec))));
        pc = cW + R*(cos(phi)*down + sin(phi)*cross(ax, down)); zmin = min(zmin, pc(3));
      end
    end
    z0 = -zmin - 0.0004;   % start 0.4 mm into the floor (close to the static deflection)
  end
end

function v = getfield_default(s, f, v0), if isfield(s, f), v = s.(f); else, v = v0; end, end
function S = skew(x), S = [0 -x(3) x(2); x(3) 0 -x(1); -x(2) x(1) 0]; end
function E = roty(t), c = cos(t); s = sin(t); E = [c 0 -s; 0 1 0; s 0 c]; end      % coordinate transform (Featherstone)
function R = roty_w(t), c = cos(t); s = sin(t); R = [c 0 s; 0 1 0; -s 0 c]; end   % active rotation about +Y
function R = rotx_w(t), c = cos(t); s = sin(t); R = [1 0 0; 0 c -s; 0 s c]; end
function X = plxT(r), X = [eye(3) zeros(3); -skew(r) eye(3)]; end
function X = crm(v), X = [skew(v(1:3)) zeros(3); skew(v(4:6)) skew(v(1:3))]; end
function X = crf(v), X = -crm(v)'; end
function I = mcI(m, c, Ic), C = skew(c); I = [Ic + m*(C*C') m*C; m*C' m*eye(3)]; end
function [pitch, roll, yaw] = torsoAngles(R)
  % pitch about +Y (nose down positive), roll about +X, from the body->world rotation
  pitch = asin(max(-1, min(1, -R(3,1)))); roll = atan2(R(3,2), R(3,3)); yaw = atan2(R(2,1), R(1,1));
end














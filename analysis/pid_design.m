function pid_design(opt)
% PID_DESIGN  Tune a fixed-gain PID balance controller for the short light-leg biped on the saved
% linear models of the LQR design (results_physics/lqr_gains/lqr_gains.mat), then compare it with the LQR.
%
% Controller (same structure as physics_tipover_sim 'pidOn'):
%   v = [Kp_hip; Kp_knee]*pitch + [Ki_hip; Ki_knee]*int(pitch) + [Kd_hip; Kd_knee]*pitch rate
%   added to the planned hip / knee angle of each leg on the floor ('floor') or of the stance leg only ('stance').
%   pitch and pitch rate from the IMU through a 10 ms filter; controller at 200 Hz, servo refresh 50 Hz.
%
% Design model: linear TIME-VARYING deviation dynamics around the gait plan, per phase (64 phases):
%   de/dt = A(tau) e + B(tau) du + d0(tau)
% d0 is the affine term: the torso pitch acceleration the plan itself causes plus the servo tracking lag.
% It is what drives the robot over, so the gains are tuned on 3 gait cycles of this forced response,
% minimising the LQR's own cost  J = int(e'Qe + du'R du) dt  (contact position on the sole >> pitch > joints).
if nargin < 1, opt = struct(); end
d = struct('legs', {{'floor', 'stance'}}, 'cycles', 3, 'starts', 6, 'maxEval', 1200, 'tag', 'pid_design', 'wnHz', [4.5 6 8]);
f = fieldnames(opt); for j = 1:numel(f), d.(f{j}) = opt.(f{j}); end
here = fileparts(mfilename('fullpath'));
if ~isfield(d, 'lqrTag'), d.lqrTag = 'lqr_gains'; end     % which saved model set (physics_tipover_sim 'savelqr' tag)
S = load(fullfile(here, 'results_physics', d.lqrTag, 'lqr_gains.mat')); L = S.lqr;
out = fullfile(here, 'results_physics', d.tag); if ~exist(out, 'dir'), mkdir(out); end
fid = fopen(fullfile(out, 'pid_design.txt'), 'w'); c = onCleanup(@() fclose(fid));
say = @(varargin) fprintf_both(fid, varargin{:});
say('PID balance controller design on the saved LQR linear models (%s)\n', datestr(now, 'yyyy-mm-dd HH:MM'));
say('Model: %d phases, gait cycle %.2f s; forced LTV response over %d cycles; ctrl 200 Hz, servo refresh 50 Hz, IMU filter %.0f ms\n\n', ...
    numel(L.tau), L.gaitTc, d.cycles, 1e3*L.options.imuTau);

M = buildLtv(L, L.servoWn, d.cycles);
Ms = cell(1, numel(d.wnHz)); for m = 1:numel(d.wnHz), Ms{m} = buildLtv(L, 2*pi*d.wnHz(m), d.cycles); end
say('Gains tuned for the mean cost over servo speeds %s Hz (the controller has no model of the servos)\n', mat2str(d.wnHz));
Jol = ltvRun(M, 'open', [], 'floor');
Jlqr = ltvRun(M, 'lqr', [], 'floor');
say('Reference, same model and cost:\n  open loop (plan only): %s\n  gain-scheduled LQR:    %s\n\n', descr(Jol), descr(Jlqr));

avgP = [-0.442 0.021]; avgD = [-0.276 0.345];
best = struct('J', inf);
rng(1);
for li = 1:numel(d.legs)
  legs = d.legs{li};
  x0s = [zeros(1, 6); [0.5*avgP 0 0 0.5*avgD]; [avgP 0 0 avgD]; [-0.2 0 0 0 -0.05 0.1]];
  while size(x0s, 1) < d.starts, x0s(end+1, :) = [-0.4*rand 0.2*randn -0.5*rand 0.2*randn -0.3*rand 0.3*randn]; end %#ok<AGROW>
  for s = 1:size(x0s, 1)
    fun = @(g) ltvCost(Ms, g, legs);
    [g, J] = fminsearch(fun, x0s(s, :), optimset('MaxFunEvals', d.maxEval, 'MaxIter', d.maxEval, 'TolX', 1e-4, 'TolFun', 1e-3));
    r = ltvRun(M, 'pid', g, legs);
    say('  legs %-6s start %d -> Kp [%+.3f %+.3f] Ki [%+.3f %+.3f] Kd [%+.3f %+.3f]: %s\n', legs, s, g([1 2 3 4 5 6]), descr(r));
    if J < best.J, best = struct('J', J, 'g', g, 'legs', legs, 'r', r); end
  end
end
g = best.g;
say('\nBEST: legs %s, Kp [%+.4f %+.4f]  Ki [%+.4f %+.4f]  Kd [%+.4f %+.4f]  (hip, knee; rad per rad, rad per rad s, rad per rad/s)\n', best.legs, g);
say('  %s\n  cost vs LQR: %.2f x\n\n', descr(best.r), best.r.J/Jlqr.J);

% robustness: servos faster / slower than designed, and a push (pitch-rate kick) at mid single support
say('Robustness of the best PID vs the LQR (same LTV model):\n');
for wnHz = [4.5 6 8]
  Mw = buildLtv(L, 2*pi*wnHz, d.cycles);
  say('  servo %.1f Hz: PID %s\n                LQR %s\n', wnHz, descr(ltvRun(Mw, 'pid', g, best.legs)), descr(ltvRun(Mw, 'lqr', [], 'floor')));
end
for kick = [0.5 1.0]
  say('  pitch-rate kick %.1f rad/s at t = 4.0 s: PID %s\n                                       LQR %s\n', kick, ...
      descr(ltvRun(M, 'pid', g, best.legs, kick)), descr(ltvRun(M, 'lqr', [], 'floor', kick)));
end
% frozen-phase stability with the PID (12 states: 10 + IMU filter pitch/rate, integrator)
mx = -inf;
for i = 1:numel(L.tau), mx = max(mx, max(real(eig(clMat(L, i, g, best.legs))))); end
say('  frozen-phase closed-loop poles: largest real part %.2f 1/s (negative = every phase stable when frozen)\n', mx);

pid = struct('Kp', g(1:2), 'Ki', g(3:4), 'Kd', g(5:6), 'legs', best.legs, 'iMaxDeg', 10, 'outMaxDeg', L.options.lqrMaxDeg, ...
             'units', 'rad per rad (Kp), rad per rad*s (Ki), rad per rad/s (Kd); sim joint coordinates th (hip, knee)', ...
             'cost', best.r.J, 'costLqr', Jlqr.J, 'created', datestr(now, 'yyyy-mm-dd HH:MM'));
save(fullfile(out, 'pid_gains.mat'), 'pid', 'Jol', 'Jlqr');
plotCompare(M, g, best.legs, out);
say('\nSaved pid_gains.mat and pid_vs_lqr_ltv.png in %s\n', out);
end

%% --------------------------------------------------------------------------------------------
function fprintf_both(fid, varargin), fprintf(varargin{:}); fprintf(fid, varargin{:}); end

function s = descr(r)
  if r.fell, s = sprintf('DIVERGES at %.2f s (cost %.3g)', r.tFail, r.J);
  else, s = sprintf('cost %.3g, pitch peak %.1f deg, contact travel peak %.1f mm, correction peak %.1f deg', r.J, r.pk, r.cpk, r.upk); end
end

function M = buildLtv(L, wn, cycles)
% per-millisecond model arrays; servo speed wn re-applied to the servo rows (and to the pitch row, which
% depends on the joint accelerations: the pitch row is linear in qdd = wn^2 (u - q) - 2 zeta wn qd)
  N = numel(L.tau); z = L.servoZeta; wn0 = L.servoWn;
  A = L.A; B = L.B; D0 = L.d0;
  Aobs = L.A(3:10, 3:10, :); Bobs = L.B(3:10, :, :); Dobs = L.d0(3:10, :);   % the LQR observer keeps the 6 Hz model
  if abs(wn - wn0) > 1e-9
    for i = 1:N
      cq = B(2, :, i)/wn0^2;                              % d(pitch acc)/d(qdd)
      % drift: the servo lag while following the plan changes with wn (qdd at the plan = -2 zeta wn thd)
      D0(7:10, i) = -2*z*wn*L.planThd(:, i) - L.planThdd(:, i);
      D0(2, i) = D0(2, i) + cq*(-2*z*(wn - wn0)*L.planThd(:, i));
      old = [0 0 -wn0^2*ones(1, 4) -2*z*wn0*ones(1, 4)]; new = [0 0 -wn^2*ones(1, 4) -2*z*wn*ones(1, 4)];
      for j = 1:4
        A(2, 2 + j, i) = A(2, 2 + j, i) - cq(j)*(old(2 + j) - new(2 + j));
        A(2, 6 + j, i) = A(2, 6 + j, i) - cq(j)*(old(6 + j) - new(6 + j));
      end
      B(2, :, i) = cq*wn^2;
      A(7:10, 3:6, i) = -wn^2*eye(4); A(7:10, 7:10, i) = -2*z*wn*eye(4); B(7:10, :, i) = wn^2*eye(4);
    end
  end
  dt = 1e-3; n = round(cycles*L.gaitTc/dt); t = (0:n-1)'*dt; tau = mod(t, L.gaitTc);
  ik = mod(round(tau/(L.gaitTc/N)), N) + 1;
  % d0 linearly interpolated between phases (periodic)
  tp = [L.tau; L.gaitTc];
  d0 = interp1(tp, [D0, D0(:, 1)]', tau)'; d0o = interp1(tp, [Dobs, Dobs(:, 1)]', tau)';
  % leg weights: 'floor' = 1 on the floor, swing leg fades out/in over 15% of its swing; 'stance' = LQR stance leg
  lwF = ones(n, 2); lwS = zeros(n, 2);
  for k = 1:n
    [w, j] = swingW(L, tau(k)); if j == 1, lwF(k, 1) = 1 - w; elseif j == 3, lwF(k, 2) = 1 - w; end
    Ls = 1 + mod(floor(tau(k)/L.gaitTs), 2); lwS(k, Ls) = 1;
  end
  M = struct('A', A, 'B', B, 'Aobs', Aobs, 'Bobs', Bobs, 'd0o', d0o, 'K', L.K, 'Q', L.Q, 'R', L.R, 'ik', ik, 'd0', d0, 'dt', dt, 'n', n, 't', t, ...
             'lwF', lwF, 'lwS', lwS, 'imuTau', L.options.imuTau, 'uMax', deg2rad(L.options.lqrMaxDeg), 'stL', L.stanceLeg, 'Rf', 0.150);
end

function [w, j] = swingW(L, tau)
  Ts = L.gaitTs; Tds = L.gaitTds; step = floor(tau/Ts); tl = tau - step*Ts; Tss = Ts - Tds;
  if tl < Tds, w = 0; j = 0; return, end
  j = 3 - 2*mod(step, 2); u = (tl - Tds)/Tss; bl = 0.15; mj = @(x) 10*x^3 - 15*x^4 + 6*x^5;
  if u < bl, w = mj(u/bl); elseif u > 1 - bl, w = mj((1 - u)/bl); else, w = 1; end
end

function J = ltvCost(Ms, g, legs)
% mean cost over the models in Ms (nominal and off-nominal servo speeds)
  J = 0; for m = 1:numel(Ms), r = ltvRun(Ms{m}, 'pid', g, legs); J = J + r.J/numel(Ms); end
end

function [r, P, C] = ltvRun(M, mode, g, legs, kick)
% forced linear time-varying response; returns cost, peaks, divergence (and pitch / contact traces)
% The LQR runs on its servo observer (eO: the servo model fed with the 200 Hz commands, as in the firmware);
% the real servo (e(3:10)) only sees the command every 20 ms.
  if nargin < 5, kick = 0; end
  e = zeros(10, 1); eO = zeros(8, 1); pf = 0; rf = 0; zI = 0; du = zeros(4, 1); uH = du; J = 0; pk = 0; cpk = 0; upk = 0;
  iLim = inf; if strcmp(mode, 'pid') && max(abs(g(3:4))) > 0, iLim = deg2rad(10)/max(abs(g(3:4))); end
  if strcmp(legs, 'stance'), LW = M.lwS; else, LW = M.lwF; end
  rec = nargout > 1; if rec, P = nan(M.n, 1); C = P; end
  r.fell = false; r.tFail = nan;
  for k = 1:M.n
    i = M.ik(k);
    if kick > 0 && abs(M.t(k) - 4.0) < M.dt/2, e(2) = e(2) + kick; end
    pf = pf + M.dt*(e(1) - pf)/M.imuTau; rf = rf + M.dt*(e(2) - rf)/M.imuTau;
    if mod(k - 1, 5) == 0                         % 200 Hz controller
      switch mode
        case 'pid'
          zI = max(min(zI + 0.005*pf, iLim), -iLim);
          v = [g(1)*pf + g(3)*zI + g(5)*rf; g(2)*pf + g(4)*zI + g(6)*rf];
          du = [LW(k, 1)*v; LW(k, 2)*v];
        case 'lqr'
          du = -M.K(:, :, i)*[pf; rf; eO];
        case 'lqrTrue'
          du = -M.K(:, :, i)*[pf; rf; e(3:10)];
        otherwise
          du = zeros(4, 1);
      end
      du = max(min(du, M.uMax), -M.uMax);
    end
    if mod(k - 1, 20) == 0, uH = du; end             % 50 Hz servo refresh
    J = J + M.dt*(e'*M.Q(:, :, i)*e + uH'*M.R(:, :, i)*uH);
    Ls = M.stL(i); cp = M.Rf*(e(1) + e(2 + 2*Ls - 1) + e(2 + 2*Ls));
    pk = max(pk, abs(e(1))); cpk = max(cpk, abs(cp)); upk = max(upk, max(abs(uH)));
    if rec, P(k) = rad2deg(e(1)); C(k) = 1e3*cp; end
    eO = eO + M.dt*(M.Aobs(:, :, i)*eO + M.Bobs(:, :, i)*du + M.d0o(:, k));
    e = e + M.dt*(M.A(:, :, i)*e + M.B(:, :, i)*uH + M.d0(:, k));
    if ~all(isfinite(e)) || abs(e(1)) > 0.8
      r.fell = true; r.tFail = M.t(k); J = 1e6*(1 + (M.n - k)/M.n); break
    end
  end
  r.J = J; r.pk = rad2deg(pk); r.cpk = 1e3*cpk; r.upk = rad2deg(upk);
end

function Acl = clMat(L, i, g, legs)
% frozen-phase closed loop: states [e(10); pitch filter; rate filter; integrator]
  A = L.A(:, :, i); B = L.B(:, :, i); tf = L.options.imuTau; tau = L.tau(i);
  if strcmp(legs, 'stance'), Ls = L.stanceLeg(i); lw = [Ls == 1, Ls == 2];
  else, [w, j] = swingW(L, tau); lw = [1 - (j == 1)*w, 1 - (j == 3)*w]; end
  G = [g(1) g(5) g(3); g(2) g(6) g(4)];          % rows hip/knee; cols pitch filt, rate filt, integral
  Bu = B*[lw(1)*G; lw(2)*G];                       % 10 x 3
  Acl = zeros(13); Acl(1:10, 1:10) = A; Acl(1:10, 11:13) = Bu;
  Acl(11, 1) = 1/tf; Acl(11, 11) = -1/tf; Acl(12, 2) = 1/tf; Acl(12, 12) = -1/tf; Acl(13, 11) = 1;
end

function plotCompare(M, g, legs, out)
  [~, P1, C1] = ltvRun(M, 'open', [], legs); [~, P2, C2] = ltvRun(M, 'lqr', [], 'floor'); [~, P3, C3] = ltvRun(M, 'pid', g, legs);
  f = figure('Visible', 'off', 'Position', [100 100 1000 600], 'Color', 'w'); tl = tiledlayout(f, 2, 1);
  ax = nexttile(tl); hold(ax, 'on'); grid(ax, 'on');
  plot(ax, M.t(1:numel(P1)), P1, 'DisplayName', 'open loop'); plot(ax, M.t(1:numel(P2)), P2, 'DisplayName', 'LQR');
  plot(ax, M.t(1:numel(P3)), P3, 'LineWidth', 1.4, 'DisplayName', 'PID'); ylabel(ax, 'torso pitch [deg]'); legend(ax);
  title(ax, 'Linear time-varying model, gait disturbance only (3 cycles)');
  ax = nexttile(tl); hold(ax, 'on'); grid(ax, 'on');
  plot(ax, M.t(1:numel(C1)), C1); plot(ax, M.t(1:numel(C2)), C2); plot(ax, M.t(1:numel(C3)), C3, 'LineWidth', 1.4);
  ylabel(ax, 'contact travel on the sole [mm]'); xlabel(ax, 'time [s]');
  exportgraphics(f, fullfile(out, 'pid_vs_lqr_ltv.png'), 'Resolution', 130); close(f);
end

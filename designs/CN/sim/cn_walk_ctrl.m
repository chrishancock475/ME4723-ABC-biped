function [qr, cs] = cn_walk_ctrl(cs, t, imu, Fn, qm, P)
% cn_walk_ctrl - sensor-triggered, balance-planned gait controller for the stable CN biped (rocker-tab feet).
% Inputs : cs   controller state ([] on the first call)    t  time [s]
%          imu  [pitch pitchRate] of the torso (+ = nose down, rad, rad/s)
%          Fn   [left right] foot loads from foot sensors [N]
%          qm   measured joint angles [Lhip Lknee Rhip Rknee] (servo sign)
%          P    parameters (cn_walk_params)
% Output : qr   joint references [Lhip Lknee Rhip Rknee] (servo sign, + = foot moves backward) [rad]
%
% Physics behind the design (found with the 3D simulation, cn_physics_sim):
%  * With R = L1 + L2 rockers the contact is always under the hip, so the robot only stays where it is if its centre
%    of mass is under the hip. A plan that ignores this puts the COM up to 13 mm off and the robot rolls ~10 deg.
%    -> STATIC-BALANCE FEEDFORWARD: every tick the controller computes the torso tilt that puts the COM under the hip
%       for the planned leg angles (torso = counterweight) and commands the stance hip so the stance leg sits at its
%       planned world angle with the torso at that tilt.
%  * Holding the legs fixed in the world by FEEDBACK of the IMU pitch is unstable (wheel under a hanging pendulum), so
%    the stance side uses only the model-based tilt; the IMU is used for the swing leg (world frame) and for the
%    rocking check before lift-off.
% Gait per step (S = front/stance foot, W = rear/swing foot); every phase starts and ends at rest:
%   DS_ROLL  both straight legs roll the hip forward e        DS_WAIT  until rocking settled and W unloaded
%   LIFT     hip forward d1; W keeps its shin pitch, thigh swings back -> foot rises straight up
%   SWING    W swings to the landing pre-pose                 LAND     hip forward d1; W lowers straight down
if isempty(cs)
  cs = struct('phase', 'DS_ROLL', 't0', t, 'S', 1, 'steps', 0, 'log', {{}}, 'thEq', 0, 'tStart', t);
end
R = P.R; L1 = P.L1; T = P.T; e = P.e; d1 = P.d1;
pS0 = (T + e)/R;  pS1 = T/R; pLo = -(T + e)/R;                     % plan sign (+ = forward)
tau = t - cs.t0; S = cs.S; W = 3 - S; th = imu(1);
% rocking rate: stance leg world angle psi = torso pitch + stance hip angle (servo sign); rate filtered
psi = th + qm(2*S-1);
if ~isfield(cs, 'psiPrev') || isempty(cs.psiPrev) || cs.Sprev ~= S, cs.psiPrev = psi; cs.tPrev = t; cs.psiDot = 0; cs.Sprev = S; end
if t > cs.tPrev, rd = (psi - cs.psiPrev)/(t - cs.tPrev); a = min(1, (t - cs.tPrev)/P.tauRate); cs.psiDot = cs.psiDot + a*(rd - cs.psiDot); end
cs.psiPrev = psi; cs.tPrev = t;
worldW = true;
switch cs.phase
  case 'DS_ROLL'
    u = mj(tau/P.Tds);
    aS = pS0 + (pS1 - pS0)*u; kS = 0; aW = -T/R + (pLo + T/R)*u; kW = 0; worldW = false;
    if tau >= P.Tds, cs = next(cs, 'DS_WAIT', t); end
  case 'DS_WAIT'
    aS = pS1; kS = 0; aW = pLo; kW = 0; worldW = false;
    settled = abs(imu(2)) < P.rateThr && Fn(W) < P.wLoad*P.W && tau > P.minWait;
    if settled || tau > P.maxWait, cs = next(cs, 'LIFT', t); end
  case 'LIFT'
    u = mj(tau/P.Tlift); D = d1*u;
    aS = pS1 - D/R; kS = 0;
    q1 = asin(sin(pLo) - D/L1); aW = q1; kW = pLo - q1;
    if tau >= P.Tlift, cs = next(cs, 'SWING', t); end
  case 'SWING'
    u = mj(tau/P.Tswing);
    aS = pS1 - d1/R; kS = 0;
    [aW, kW] = swingPose(u, P);
    if tau >= P.Tswing, cs = next(cs, 'LAND', t); end
  case 'LAND'
    u = mj(tau/P.Tland); D = d1*(1 - u);
    aS = pS1 - (d1 + d1*u)/R; kS = 0;
    q1 = asin(sin(pS0) + D/L1); aW = q1; kW = pS0 - q1;
    if tau >= P.Tland && (Fn(W) > P.touchLoad*P.W || tau > P.Tland + P.maxLandWait)
      cs.S = W; cs.steps = cs.steps + 1; cs = next(cs, 'DS_ROLL', t);
    end
end
% ---- world angles (servo sign: + = rotation about +Y, foot backward) ----
alS = -aS; beS = -(aS + kS); alW = -aW; beW = -(aW + kW);
% ---- static-balance feedforward: torso tilt that puts the COM under the hip ----
M = P.mass;                                     % torso / thigh / shin masses [kg] and COM offsets [m]
legMom = @(al, be) M.thigh*(M.thighUp*sin(al)) - M.shin*(L1*sin(al) + M.shinDown*sin(be));   % sum m*x (x fwd)
thEq = (M.torso*M.torsoFwd + legMom(alS, beS) + legMom(alW, beW))/(M.torso*M.torsoDown);
thEq = max(-P.thMax, min(P.thMax, thEq)) * min(1, (t - cs.tStart)/P.ffRamp); cs.thEq = thEq;   % ramped in at start-up
% swing leg reference: the model tilt while the foot can touch the floor (LIFT/LAND: IMU feedback there is unstable),
% blended to the MEASURED pitch while the foot is in the air (SWING), so it clears the floor even if the body is off-plan
wImu = 0; if strcmp(cs.phase, 'SWING') && P.swingIMU, us = tau/P.Tswing; wImu = mj(min(us, 1 - us)/0.2); end
thW = thEq + wImu*(th - thEq);
q = zeros(4,1);
rock = P.kRock*cs.psiDot*(~worldW);                % rocking damping, double support only (destabilises single support)
q(2*S-1) = alS - thEq + rock; q(2*S) = beS - alS;
if ~worldW, q(2*W-1) = alW - thEq + rock; end       % double support: both legs
q(2*W-1) = alW - thW;                       q(2*W) = beW - alW;
qr = q;
end

function [q1, q2] = swingPose(u, P)
  R = P.R; L1 = P.L1; T = P.T; e = P.e; d1 = P.d1;
  pLo = -(T + e)/R; pS0 = (T + e)/R;
  qa = asin(sin(pLo) - d1/L1); qb = asin(sin(pS0) + d1/L1);
  A = [qa, pLo - qa]; B = [qb, pS0 - qb];
  Wp = P.swingWay;
  uu = [0; Wp(:,1); 1]; Q1 = [A(1); deg2rad(Wp(:,2)); B(1)]; Q2 = [A(2); deg2rad(Wp(:,3)); B(2)];
  q1 = pchip(uu, Q1, u); q2 = pchip(uu, Q2, u);
end

function cs = next(cs, ph, t), cs.log{end+1} = sprintf('%.2f %s', t, ph); cs.phase = ph; cs.t0 = t; end
function s = mj(u), u = min(1, max(0, u)); s = 10*u.^3 - 15*u.^4 + 6*u.^5; end






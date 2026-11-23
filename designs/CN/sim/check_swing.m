function r = check_swing(P, doPrint)
% check_swing - geometric check of one controller step with the body upright: swing-foot clearance (sole and tab)
% over the floor and over the stance tab, through LIFT, SWING and LAND. Heights in mm.
if nargin < 1 || isempty(P), P = cn_walk_params(); end
if nargin < 2, doPrint = true; end
R = P.R; L1 = P.L1; phiM = P.arcHalf/R; phiT = P.tabT/R; tabThk = 0.0035;
cs = []; t = 0; dt = 0.004; hipx = 0; minFloor = inf; minTab = inf; minLift = inf; prev = 'DS_ROLL'; maxTh = 0; P.ffRamp = 1e-6;
rows = [];
while true
  if isempty(cs), qm = [-(P.T+P.e)/P.R 0 P.T/P.R 0]; end
  thIn = 0; if ~isempty(cs), thIn = cs.thEq; end                    % assume the torso follows the balance model
  [qr, cs] = cn_walk_ctrl(cs, t, [thIn 0], [3 0], qm, P); qm = qr';     % ideal tracking      % upright, rear foot unloaded
  if cs.steps >= 1, break; end
  S = 1; W = 2;                                        % first step: left = stance
  aS = -(qr(2*S-1) + thIn); aW = -(qr(2*W-1) + thIn); kW = -qr(2*W);   % world angles, plan sign
  pW = aW + kW;
  % stance contact (straight leg) is under the hip; its foot pitch aS -> arc position of contact = -R*aS
  % swing foot: centre of curvature relative to the hip, lowest arc point and lowest tab point
  c = L1*[sin(aW) - sin(pW), cos(pW) - cos(aW)];
  hSole = 1e3*(c(2) + R*(1 - cos(max(0, abs(pW) - phiM))));
  hTab  = 1e3*(c(2) + R*(1 - cos(max(0, abs(pW) - phiT))));
  % x-range of the swing tab vs the stance tab (both relative to the hip)
  sw = c(1) + R*sin(pW + [-phiT phiT]); st = R*sin(aS + [-phiT phiT]);
  overlap = min(max(sw), max(st)) > max(min(sw), min(st));
  ph = cs.phase; maxTh = max(maxTh, abs(cs.thEq));
  if any(strcmp(ph, {'LIFT', 'SWING', 'LAND'}))
    if strcmp(ph, 'SWING') && (t - cs.t0) > 0.2*P.Tswing && (t - cs.t0) < 0.8*P.Tswing, minFloor = min(minFloor, hSole); end
    minLift = min(minLift, hSole);
    if overlap, minTab = min(minTab, hTab - 1e3*tabThk); end
  end
  rows(end+1,:) = [t hSole hTab overlap]; %#ok<AGROW>
  if strcmp(cs.phase, 'DS_WAIT'), t = t + max(dt, P.minWait); else, t = t + dt; end
end
r = struct('minSwingFloor', minFloor, 'minAnyLiftLand', minLift, 'minOverTab', minTab, 'rows', rows, 'maxThEq', rad2deg(maxTh));
if doPrint
  fprintf('swing sole above floor (SWING phase) min %.2f mm | during LIFT/SWING/LAND min %.2f mm | swing tab over stance tab min %.2f mm\n', ...
    minFloor, minLift, minTab);
end
end





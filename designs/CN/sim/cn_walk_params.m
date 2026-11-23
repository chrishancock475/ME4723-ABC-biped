function P = cn_walk_params(varargin)
% cn_walk_params - geometry, timing and gains for cn_walk_ctrl (override with name/value pairs)
S = load(fullfile(fileparts(mfilename('fullpath')), 'sim_model.mat')); B = S.B;
P.R = B.R; P.L1 = B.L1; P.L2 = B.L2; P.arcHalf = B.arcHalf; P.tabT = B.tabT;
P.T = 0.017;              % stance roll half-range in single support (tab is +/-21 mm: 4 mm margin)
P.e = 0.016;              % double-support roll (step length 2T + e = 50 mm)
P.d1 = P.T;               % hip advance during LIFT and during LAND (2*d1 = single-support roll 2T)
P.Tds = 1.0; P.Tlift = 0.9; P.Tswing = 1.6; P.Tland = 0.9;   % s per phase (slow gait: 12 steps / 683 mm in 60 s without a fall)
P.rateThr = deg2rad(3);   % DS_WAIT: |pitch rate| below this ...
P.wLoad = 0.35;           % ... and the rear foot carries less than this fraction of the weight
P.minWait = 0.10; P.maxWait = 1.5;
P.W = 0.3036*9.81;
P.kWorld = 0.0;           % stance/DS hip correction per rad of LOW-PASSED torso pitch (1 = full world frame)
P.tauLP = 0.3;            % low-pass time constant [s]
P.kdStance = 0.0;         % (unused)
P.ffRamp = 1.0;           % balance feedforward ramped in over this time at start-up [s]
P.kRock = -0.3;            % stance/DS hip offset per rad/s of ROCKING rate (stance leg world angle)
P.tauRate = 0.02;         % rate filter [s]
P.swingIMU = true;        % swing leg referenced to the measured IMU pitch (true) or to the balance model tilt (false)
P.kdSwing = 0.0;          % swing hip command offset per rad/s of pitch rate
P.touchLoad = 0.15;       % LAND: touchdown when the swing foot carries this fraction of the weight ...
P.maxLandWait = 0.4;      % ... or after this extra time
% mass model for the static-balance feedforward (from sim_model.mat: voxelised CAD)
P.mass = struct('torso', B.torso.m, 'torsoFwd', B.torso.c(1), 'torsoDown', -B.torso.c(3), 'thigh', B.thighL.m, 'thighUp', B.thighL.c(3), ...
  'shin', B.shinL.m, 'shinDown', -B.shinL.c(3));
P.thMax = deg2rad(35);    % limit on the planned torso counterweight tilt
P.swingWay = [0.30 -26 -10;    % [u  thigh(deg, + fwd)  knee(deg, - = folded back)]: high-clearance path from search_swing.m
              0.60  50 -80];   % (~5 mm floor clearance; needs ~29-35 deg torso counterweight tilt)
for i = 1:2:numel(varargin), P.(varargin{i}) = varargin{i+1}; end
if isfield(P, 'elecDrop'), P.mass.torsoDown = P.mass.torsoDown + P.elecDrop*0.093/P.mass.torso; end   % design study
end











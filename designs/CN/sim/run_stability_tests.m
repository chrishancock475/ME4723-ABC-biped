% run_stability_tests.m - physics-simulation stability tests of the stable CN design (cn_physics_sim.m)
% Writes results/sim_stability_tests.txt and a summary .mat. All tests use the kit-class micro servo model.
here = fileparts(mfilename('fullpath')); out = fullfile(here, 'results'); if ~exist(out, 'dir'), mkdir(out); end
fid = fopen(fullfile(out, 'sim_stability_tests.txt'), 'w'); say = @(varargin) fprintf_both(fid, varargin{:});
m = 0.3036; W = m*9.81;
G = load(fullfile(fileparts(here), 'analysis', 'results_rocker', 'loads.mat'));
qDS = -[G.A.th1(1,1) G.A.th2(1,1) G.A.th1(1,2) G.A.th2(1,2)];          % double-support pose of the gait (feet staggered)
qOne = [0 0 -deg2rad(30) deg2rad(60)];                                   % stand on the LEFT foot, right leg held up (thigh 30 deg fwd, knee folded 60: leg COM near the hip line)
qOneBad = [0 0 -deg2rad(15) deg2rad(60)];                                % same with the thigh only 15 deg forward (leg COM 6 mm behind)
R = {};
say('Physics simulation stability tests - stable CN design (%s)\n\n', datestr(now, 'yyyy-mm-dd HH:MM'));
% 1. tilt release on both feet (straight legs), no control
for th = [8 10 12 13 15]
  o = cn_physics_sim(struct('T', 3, 'mode', 'stand', 'imu', false, 'q0', [0 0 0 0], 'tilt0', [th 0], 'logEvery', 100));
  R(end+1,:) = {sprintf('Released from %d deg fore-aft tilt (both feet)', th), ~o.fell, peak(o, 2)}; %#ok<SAGROW>
end
% 2. pushes on both feet (gait double-support pose), 50 ms at the torso COM
for p = {[0.3 1 0], [0.3 -1 0], [0.3 0 1], [0.45 1 0], [0.6 1 0], [0.3 0 1]*2}
  v = p{1}; k = v(1); F = k*W*[v(2) v(3)]/norm(v(2:3)); dur = 0.05; if numel(v) == 3 && norm(v(2:3)) > 1.5, dur = 0.10; end
  o = cn_physics_sim(struct('T', 3, 'mode', 'stand', 'imu', false, 'q0', qDS, 'push', [0.5 dur F], 'logEvery', 100));
  dirn = 'forward'; if F(1) < 0, dirn = 'backward'; elseif F(2) ~= 0, dirn = 'sideways'; end
  R(end+1,:) = {sprintf('Push %.2f BW x %.0f ms %s (both feet)', k, dur*1e3, dirn), ~o.fell, max(peak(o, 2), peak(o, 1))}; %#ok<SAGROW>
end
% 3. single support on the left foot's rocker + tab (the redesign's key claim), then sideways pushes
o = cn_physics_sim(struct('T', 3, 'mode', 'stand', 'imu', false, 'q0', qOne, 'logEvery', 100));
R(end+1,:) = {'Stand on one foot for 3 s (on the rocker tab)', ~o.fell, max(peak(o, 1), peak(o, 2))};
o2 = cn_physics_sim(struct('T', 3, 'mode', 'stand', 'imu', false, 'q0', qOneBad, 'logEvery', 100));
R(end+1,:) = {'One foot, lifted leg held with thigh only 15 deg forward', ~o2.fell, max(peak(o2, 1), peak(o2, 2))};
L = o.log; say('One-foot stance: tab carries %.2f of %.2f N at the end; roll %.1f deg, pitch %.1f deg\n', L.tabUse(end,1), L.Fn(end,1), L.rpy(end,1), L.rpy(end,2));
for dv = [0.05 0.11 0.15]                                                 % sideways COM speed change [m/s]
  F = m*dv/0.05;
  for sgn = [-1 1]
    o = cn_physics_sim(struct('T', 3, 'mode', 'stand', 'imu', false, 'q0', qOne, 'push', [1.0 0.05 0 sgn*F], 'logEvery', 100));
    side = 'outward'; if sgn < 0, side = 'inward (towards the lifted leg)'; end
    R(end+1,:) = {sprintf('One foot, sideways push %.2f m/s %s', dv, side), ~o.fell, peak(o, 1)}; %#ok<SAGROW>
  end
end
say('\n%-62s %-8s %s\n', 'Test', 'Result', 'Peak tilt [deg]');
for i = 1:size(R,1), say('%-62s %-8s %.1f\n', R{i,1}, resStr(R{i,2}), R{i,3}); end
save(fullfile(out, 'sim_stability_tests.mat'), 'R'); fclose(fid);

function s = resStr(ok), if ok, s = 'RECOVERS'; else, s = 'FALLS'; end, end
function p = peak(o, col), p = max(abs(o.log.rpy(:, col))); end
function fprintf_both(fid, varargin), fprintf(varargin{:}); fprintf(fid, varargin{:}); end


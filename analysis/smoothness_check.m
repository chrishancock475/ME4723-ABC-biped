%% smoothness_check.m - preliminary look at how smooth the current gait keyframes are
% Reads results_abs/viewer_data.json (10 ms samples of the nominal rocker gait) and reports, per servo:
% peak speed, peak acceleration, peak jerk, how often the joint stops, and torque jumps.
if ~exist('folder', 'var'), folder = 'results_abs'; end
fprintf('\n=== %s ===\n', folder);
V = jsondecode(fileread(fullfile(fileparts(mfilename('fullpath')), folder, 'viewer_data.json')));
D = V.data; c = @(n) find(strcmp(V.cols, n));
t = D(:, c('t')); dt = t(2) - t(1); Tc = V.params.Tc;
names = {'L hip','L knee','R hip','R knee'}; qc = {'qLh','qLk','qRh','qRk'}; tc = {'tLh','tLk','tRh','tRk'};
pd = @(x) (circshift(x,-1) - circshift(x,1))/(2*dt);      % periodic central difference
fprintf('Cycle %.1f s, samples every %.0f ms\n', Tc, dt*1e3);
fprintf('%-7s %10s %12s %12s %10s %14s\n', 'Servo', 'speed', 'accel', 'jerk', 'stops', 'torque jump');
fprintf('%-7s %10s %12s %12s %10s %14s\n', '', 'deg/s', 'deg/s^2', 'deg/s^3', 'per cycle', 'N m per 10 ms');
for j = 1:4
  q = D(:, c(qc{j})); w = pd(q); a = pd(w); jk = pd(a);
  moving = abs(w) > 2;                                   % "moving" = faster than 2 deg/s
  stops = sum(diff([moving; moving(1)]) == -1);
  tq = D(:, c(tc{j})); dtq = max(abs(diff([tq; tq(1)])));
  fprintf('%-7s %10.1f %12.0f %12.0f %10d %14.3f\n', names{j}, max(abs(w)), max(abs(a)), max(abs(jk)), stops, dtq);
end
hip = D(:, c('hipx')); vh = pd(hip - (2*V.params.step/Tc)*t) + 2*V.params.step/Tc;
fprintf('Body (hip) speed: mean %.1f mm/s, min %.1f, max %.1f mm/s\n', 1e3*mean(vh), 1e3*min(vh), 1e3*max(vh));

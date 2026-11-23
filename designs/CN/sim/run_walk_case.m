function run_walk_case(name)
% run_walk_case - one robustness case of the sensor-triggered walking controller (default params from cn_walk_params).
% Writes results\walk_<name>.txt and results\walk_<name>.mat
here = fileparts(mfilename('fullpath')); P = cn_walk_params();
o = struct('T', 60, 'mode', 'ctrl', 'imu', false, 'settle', 0.3, 'P', P, 'logEvery', 200, 'fallPitch', 60, 'fallHip', 0.215);
W = 0.3036*9.81;
switch name
  case 'nominal'
  case 'push_fwd',  o.push = [20.0 0.2  0.10*W 0];      % 0.1 x body weight for 0.2 s, forward
  case 'push_back', o.push = [20.0 0.2 -0.10*W 0];
  case 'push_side', o.push = [20.0 0.2 0 0.10*W];
  case 'push_fwd_s',  o.push = [20.0 0.1  0.03*W 0];   % small pushes: 0.03 x body weight for 0.1 s
  case 'push_back_s', o.push = [20.0 0.1 -0.03*W 0];
  case 'push_side_s', o.push = [20.0 0.1 0 0.03*W];
  case 'mu05', o.mu = 0.5;
  case 'mu07', o.mu = 0.7;
  case 'mu04', o.mu = 0.4;
  case 'mu09', o.mu = 0.9;
  case 'servo80', o.servo = struct('tau', 0.8*2.8*0.0981, 'wnl', (pi/3)/0.09, 'Kp', 5.0, 'Kd', 0.02, 'J', 5e-5);
  case 'fast', o.P = cn_walk_params('Tds', 0.7, 'Tlift', 0.7, 'Tswing', 1.2, 'Tland', 0.7);
end
r = cn_physics_sim(o); L = r.log; st = r.ctrl.steps;
s = sprintf('%-9s fell=%d at %5.2f s | steps %2d | hip x %4.0f mm | pitch %5.1f..%4.1f deg | |yaw| max %4.1f | |roll| max %4.1f', ...
  name, r.fell, r.tFall, st, 1e3*L.pb(end,1), min(L.rpy(:,2)), max(L.rpy(:,2)), max(abs(L.rpy(:,3))), max(abs(L.rpy(:,1))));
fprintf('%s\n', s);
fid = fopen(fullfile(here, 'results', ['walk_' name '.txt']), 'w'); fprintf(fid, '%s\n', s); fclose(fid);
save(fullfile(here, 'results', ['walk_' name '.mat']), 'L', 'st', '-v7');
end


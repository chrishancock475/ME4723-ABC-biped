% sweep_ctrl.m - sweep stance-correction gains of cn_walk_ctrl in the physics sim
cases = {0, 0.3, 0; 0.5, 0.3, 0; 1.0, 0.3, 0; 1.0, 0.6, 0; 1.0, 0.3, 0.05; 1.0, 0.3, -0.05; 0.5, 0.3, 0.05};
for k = 1:size(cases, 1)
  P = cn_walk_params('kWorld', cases{k,1}, 'tauLP', cases{k,2}, 'kdStance', cases{k,3});
  o = cn_physics_sim(struct('T', 14, 'mode', 'ctrl', 'imu', false, 'settle', 0.3, 'P', P, 'logEvery', 200));
  L = o.log; st = 0; if isstruct(o.ctrl), st = o.ctrl.steps; end
  fprintf('kWorld %.1f tauLP %.1f kd %+.2f: fell=%d at %5.2f | steps %d | hip x %5.0f mm | pitch %5.1f..%4.1f | yaw %4.1f | roll %4.1f\n', ...
    cases{k,1}, cases{k,2}, cases{k,3}, o.fell, o.tFall, st, 1e3*L.pb(end,1), min(L.rpy(:,2)), max(L.rpy(:,2)), max(abs(L.rpy(:,3))), max(abs(L.rpy(:,1))));
end

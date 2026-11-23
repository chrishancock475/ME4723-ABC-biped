% thigh_cn.m - Thigh-2 (assembly-placed) in the thigh frame: s along hip->knee, w across, x lateral
d = 'C:\Users\drago\Documents\ME4723 Biped Analysis\designs\CN'; sa = fullfile(d, 'stl_assembly');
hip = [933.9 1379.2]; knee = [1001.1 1315.9]; L1 = norm(knee - hip); u = (knee - hip)/L1; n = [-u(2) u(1)];
f = figure('Position', [50 50 1400 650], 'Color', 'w', 'Visible', 'off');
items = {'Thigh-2', [.3 .6 .3]; 'ServoMotor_2-1', [.9 .6 .1]; 'ServO2_Stabilizer-1', [.6 .3 .7]; 'MotorSideChassis-1', [.8 .4 .3]; 'Shin_Axle-2', [.2 .6 .9]; 'Foot-3__Ankle-Connector-1', [.7 .1 .2]};
for v = 1:2
  subplot(1, 2, v); hold on;
  for i = 1:size(items, 1)
    TR = stlread(fullfile(sa, [items{i,1} '.stl'])); Q = TR.Points;
    s = (Q(:,2:3) - hip)*u.'; w = (Q(:,2:3) - hip)*n.';
    if v == 1, V = [w s]; else, V = [Q(:,1) s]; end
    patch('Faces', TR.ConnectivityList, 'Vertices', V, 'FaceColor', items{i,2}, 'EdgeColor', 'none', 'FaceAlpha', 0.35);
    if i == 1
      fprintf('Thigh: s %.1f..%.1f, w %.1f..%.1f, x %.1f..%.1f\n', min(s), max(s), min(w), max(w), min(Q(:,1)), max(Q(:,1)));
      % cross-section widths along s (in w and x)
      for ss = -20:10:100, k = abs(s - ss) < 2; if any(k), fprintf('  s=%4d: w %.1f..%.1f  x %.1f..%.1f\n', ss, min(w(k)), max(w(k)), min(Q(k,1)), max(Q(k,1))); end, end
    end
  end
  plot(0, 0, 'k+', 'MarkerSize', 15); plot(0, L1, 'k+', 'MarkerSize', 15);
  set(gca, 'YDir', 'reverse'); axis equal; grid on;
  if v == 1, xlabel('w across thigh [mm]'); else, xlabel('x lateral [mm]'); end; ylabel('s from hip along thigh [mm]');
end
legend(items(:,1), 'Interpreter', 'none', 'Location', 'eastoutside');
exportgraphics(f, fullfile(d, 'inspection', 'thigh_frame.png'), 'Resolution', 100);

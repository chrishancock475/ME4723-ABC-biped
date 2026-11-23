function render_revC(padTop)
% RENDER_REVC  Close-up pictures of the rev C battery mount: chassis (closed floor, raised standoffs), Motor
% Carrier + Nano on the standoffs, 18650 holder under the floor held by one M3 flat-head screw + nut.
% Coordinates: chassis part frame (mm): X lateral, Y up (floor top = 0), Z fore-aft. Placement as in
% build_chassis_revC.ps1. Output: new_parts/revC_battery_mount.png
if nargin < 1, padTop = 6.0; end
np = fullfile(fileparts(mfilename('fullpath')), 'new_parts');
flip = diag([1 -1 -1]); I3 = eye(3);
P = {  % file, rotation, translation (mm), colour, alpha, name
  'chassis_revC.STL',          I3,   [0 0 0],                       [0.80 0.80 0.82], 0.35, 'chassis rev C'
  'arduino_motor_carrier.STL', flip, [0 padTop + 1.6 0],            [0.10 0.45 0.55], 1.0,  'Motor Carrier'
  'arduino_nano33iot.STL',     flip, [-0.5 padTop + 1.6 + 13.4 0],  [0.15 0.55 0.75], 1.0,  'Nano 33 IoT'
  'holder_screw.STL',          I3,   [0 -5 0],                      [0.15 0.15 0.15], 1.0,  '18650 holder + cell'
  'm3_screw.STL',              I3,   [0 -6.5 0],                    [0.85 0.65 0.10], 1.0,  'M3x10 flat head'
  'm3_nut.STL',                I3,   [0 0 0],                       [0.85 0.65 0.10], 1.0,  'M3 nut'};
f = figure('Visible', 'off', 'Position', [100 100 1500 700], 'Color', 'w');
tl = tiledlayout(f, 1, 2, 'TileSpacing', 'compact', 'Padding', 'compact');
for v = 1:2
  ax = nexttile(tl); hold(ax, 'on'); axis(ax, 'equal'); axis(ax, 'off');
  for i = 1:size(P, 1)
    TR = stlread(fullfile(np, P{i, 1})); V = TR.Points; if max(abs(V(:))) < 1, V = V*1000; end   % m -> mm
    V = (P{i, 2}*V')' + P{i, 3}; F = TR.ConnectivityList;
    if v == 2   % cutaway: keep the triangles behind the mid plane Z = 0 (section through the screw)
      c = (V(F(:, 1), 3) + V(F(:, 2), 3) + V(F(:, 3), 3))/3; F = F(c > 0, :);
    end
    a = P{i, 5}; if v == 2 && i == 1, a = 0.9; end
    patch(ax, 'Faces', F, 'Vertices', V(:, [1 3 2]), 'FaceColor', P{i, 4}, 'EdgeColor', 'none', 'FaceAlpha', a, 'DisplayName', P{i, 6});
  end
  camlight(ax, 'headlight'); lighting(ax, 'gouraud'); material(ax, 'dull');
  if v == 1
    view(ax, -35, 22); title(ax, 'Battery under the closed floor, one M3 screw through its centre', 'FontWeight', 'normal');
    legend(ax, 'Location', 'southoutside', 'NumColumns', 3);
  else
    view(ax, 0, 0); xlim(ax, [-46 46]); zlim(ax, [-27 26]);
    title(ax, sprintf('Section through the screw: standoffs raised to %.0f mm, pins clear the floor', padTop), 'FontWeight', 'normal');
  end
end
exportgraphics(f, fullfile(np, 'revC_battery_mount.png'), 'Resolution', 140); close(f);
fprintf('wrote %s\n', fullfile(np, 'revC_battery_mount.png'));
end

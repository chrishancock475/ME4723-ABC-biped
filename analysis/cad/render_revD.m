function render_revD()
% RENDER_REVD  Pictures of assembly rev D: lightened rev C chassis, boards on the 6 mm standoffs, battery holder
% on the printed drop bracket (battery centre 110 mm below the hip), both M3 screw joints, legs straight.
% Chassis frame (mm): X lateral, Y up (floor top = 0), Z fore-aft. Output: new_parts/revD_assembly.png
np = fullfile(fileparts(mfilename('fullpath')), 'new_parts'); here = fileparts(fileparts(mfilename('fullpath')));
flip = diag([1 -1 -1]); I3 = eye(3); Ry = [0 0 1; 0 1 0; -1 0 0];
yFb = -5; yPl = yFb - 3 - 61 - 3;
P = {  % file, rotation, translation (chassis frame, mm), colour, alpha, name
  'chassis_revC_light.STL',    I3,   [0 0 0],              [0.80 0.80 0.82], 0.45, 'chassis rev C light'
  'arduino_motor_carrier.STL', flip, [0 7.6 0],            [0.10 0.45 0.55], 1.0,  'Motor Carrier'
  'arduino_nano33iot.STL',     flip, [-0.5 21.0 0],        [0.15 0.55 0.75], 1.0,  'Nano 33 IoT'
  'drop_bracket_v3.STL',       I3,   [0 yFb 0],            [0.90 0.45 0.10], 1.0,  'drop bracket v3 (print)'
  'holder_screw_v3.STL',       Ry,   [0 yPl 0],            [0.15 0.15 0.15], 1.0,  '18650 holder + cell'
  'm3_screw.STL',              I3,   [0 yPl-1.5 18],       [0.85 0.70 0.15], 1.0,  '2x M3x10 countersunk (battery)'
  'm3_screw.STL',              I3,   [0 yPl-1.5 -18],      [0.85 0.70 0.15], 1.0,  ''
  'm3_nut.STL',                I3,   [0 yPl+3 18],         [0.85 0.70 0.15], 1.0,  'M3 nuts'
  'm3_nut.STL',                I3,   [0 yPl+3 -18],        [0.85 0.70 0.15], 1.0,  ''
  'm3x8_cap.STL',              I3,   [20 yFb-3 0],         [0.75 0.75 0.80], 1.0,  '2x M3x8 socket head (chassis)'
  'm3x8_cap.STL',              I3,   [-20 yFb-3 0],        [0.75 0.75 0.80], 1.0,  ''
  'm3_nut.STL',                I3,   [20 -2.5 0],          [0.85 0.70 0.15], 1.0,  ''
  'm3_nut.STL',                I3,   [-20 -2.5 0],         [0.85 0.70 0.15], 1.0,  ''};
% legs and hip/knee servos from the assembly transforms (positions relative to the chassis origin)
txt = fileread(fullfile(here, 'cad', 'assembly_transforms.json'), 'Encoding', 'UTF-8');
asm = jsondecode(txt(txt ~= char(65279))); nm = {asm.name};     % (the file starts with a byte-order mark)
ch = asm(strcmp(nm, 'arduino chassis-1')); o0 = ch.pos(:)';
L = {'thigh_opt.STL', 'thigh linkage-1'; 'thigh_opt.STL', 'thigh linkage-2'; 'shin_ch5_fillets.stl', 'shin and foot linkage ch2-1'; 'shin_ch5_fillets.stl', 'shin and foot linkage ch2-2'};
f = figure('Visible', 'off', 'Position', [100 100 1600 760], 'Color', 'w');
tl = tiledlayout(f, 1, 2, 'TileSpacing', 'compact', 'Padding', 'compact');
for v = 1:2
  ax = nexttile(tl); hold(ax, 'on'); axis(ax, 'equal'); axis(ax, 'off');
  for i = 1:size(P, 1)
    TR = stlread(fullfile(np, P{i, 1})); V = TR.Points; if max(abs(V(:))) < 1, V = V*1000; end
    V = (P{i, 2}*V')' + P{i, 3}; F = TR.ConnectivityList;
    if v == 2, c = (V(F(:, 1), 3) + V(F(:, 2), 3) + V(F(:, 3), 3))/3; F = F(c > -0.5, :); end   % front section: keep Z > 0 (camera at -Z)
    a = P{i, 5}; if v == 2 && i == 1, a = 0.9; end
    h = patch(ax, 'Faces', F, 'Vertices', V(:, [1 3 2]), 'FaceColor', P{i, 4}, 'EdgeColor', 'none', 'FaceAlpha', a);
    if isempty(P{i, 6}), h.HandleVisibility = 'off'; else, h.DisplayName = P{i, 6}; end
  end
  if v == 1
    for k = 1:size(L, 1)
      c = asm(strcmp(nm, L{k, 2})); TR = stlread(fullfile(np, L{k, 1}));
      V = (reshape(c.rot, 3, 3)*TR.Points' + c.pos(:))' - o0;
      h = patch(ax, 'Faces', TR.ConnectivityList, 'Vertices', V(:, [1 3 2]), 'FaceColor', [0.85 0.71 0.17], 'EdgeColor', 'none', 'FaceAlpha', 0.35);
      if k == 1, h.DisplayName = 'legs (100 mm, as in the CAD)'; else, h.HandleVisibility = 'off'; end
    end
    view(ax, -35, 15); title(ax, 'Rev D: lightened chassis, battery on the drop bracket (110 mm below the hip)', 'FontWeight', 'normal');
    legend(ax, 'Location', 'southoutside', 'NumColumns', 4);
  else
    view(ax, 0, 0); xlim(ax, [-48 48]); ylim(ax, [-40 40]); zlim(ax, [-97 45]);    % front section through the chassis screws
    title(ax, {'Front section: long plate up, 2 screws (X \pm20) into flush nuts in the floor;', 'small plate down, 2 screws (Z \pm18) into the battery holder'}, 'FontWeight', 'normal');
  end
  camlight(ax, 'headlight'); lighting(ax, 'gouraud'); material(ax, 'dull');
end
exportgraphics(f, fullfile(np, 'revD_assembly.png'), 'Resolution', 130); close(f);
fprintf('wrote %s\n', fullfile(np, 'revD_assembly.png'));
end

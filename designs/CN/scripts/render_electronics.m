% render_electronics.m - torso + kit electronics as placed in cad_copy (assembly coordinates, up = -Y)
d = fileparts(fileparts(mfilename('fullpath'))); sa = fullfile(d, 'stl_assembly');
np = 'C:\Users\drago\Documents\ME4723 Biped Analysis\analysis\cad\new_parts';
R = [0 0 1; 0 -1 0; 1 0 0];
items = {fullfile(sa, 'Chassis-1.stl'), [], [], [.15 .3 .55]; fullfile(sa, 'MotorSideChassis-1.stl'), [], [], [.15 .3 .55];
  fullfile(sa, 'MirrorMotorSideChassis-3.stl'), [], [], [.15 .3 .55]; fullfile(sa, 'ServoMotor_2-1.stl'), [], [], [.15 .15 .15];
  fullfile(sa, 'ServoMotor_2-2.stl'), [], [], [.15 .15 .15]; fullfile(sa, 'Thigh-1.stl'), [], [], [.72 .7 .63]; fullfile(sa, 'Thigh-2.stl'), [], [], [.72 .7 .63];
  fullfile(np, 'kit_18650.STL'), R, [0 986.7 1363.6], [.48 .25 .63]; fullfile(np, 'arduino_motor_carrier.STL'), R, [0 993.0 1363.6], [.06 .5 .43];
  fullfile(np, 'arduino_nano33iot.STL'), R, [0 1006.4 1363.1], [.1 .37 .54]};
f = figure('Position', [50 50 1300 520], 'Color', 'w', 'Visible', 'off');
vw = {[0 -90], [-90 0], [-35 -25]}; ttl = {'Front view (looking along walking direction)', 'Side view', '3D'};
for v = 1:3
  subplot(1, 3, v); hold on;
  for i = 1:size(items, 1)
    TR = stlread(items{i,1}); Pt = TR.Points;
    if ~isempty(items{i,2}), Pt = Pt*items{i,2} + items{i,3}; end
    patch('Faces', TR.ConnectivityList, 'Vertices', [Pt(:,1) -Pt(:,2) -Pt(:,3)], 'FaceColor', items{i,4}, 'EdgeColor', 'none', 'FaceAlpha', 0.9);
  end
  axis equal; grid on; camlight; lighting gouraud; title(ttl{v});
  if v == 1, view(0, 0); xlabel('lateral x [mm]'); zlabel('forward'); ylabel('up -y [mm]'); view(2); xlim([-75 75]); ylim([-1020 -890]);
  elseif v == 2, view(0, 0); camup([0 1 0]); view([1 0 0]); ylim([-1020 -890]); zlim([-1420 -1300]); ylabel('up [mm]'); zlabel('forward -z [mm]');
  else, view(3); end
end
annotation('textbox', [0.01 0.01 0.98 0.06], 'String', 'Blue = CN chassis tray and side plates, black = hip servos, grey = thighs (knee servo in the top). Purple = 18650 in holder strapped under the floor, green = Nano Motor Carrier on standoffs below it, dark blue = Nano 33 IoT. No interference (only the Nano-in-socket contact).', 'EdgeColor', 'none', 'FontSize', 9);
exportgraphics(f, fullfile(d, 'cad_copy', 'images', 'electronics_layout.png'), 'Resolution', 110);

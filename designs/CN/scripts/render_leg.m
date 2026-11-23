% render_leg.m - side view (Y-Z) and front view (X-Y) of the +x leg, one colour per part
d = 'C:\Users\drago\Documents\ME4723 Biped Analysis\designs\CN';
names = {'Chassis-1','MotorSideChassis-1','ServoMotor_2-1','ServO2_Stabilizer-1','Thigh-2','Shin_Axle-2', ...
         'Foot-3__Ankle-Connector-1','Foot-3__ROBOT_FOOT_1-1','Foot-3__Foot_stabby_fixer-1'};
C = lines(numel(names));
f = figure('Position', [50 50 1600 800], 'Color', 'w', 'Visible', 'off');
for v = 1:2
  subplot(1, 2, v); hold on;
  for i = 1:numel(names)
    TR = stlread(fullfile(d, 'stl_assembly', [names{i} '.stl']));
    h(i) = patch('Faces', TR.ConnectivityList, 'Vertices', TR.Points, 'FaceColor', C(i,:), 'EdgeColor', 'none', 'FaceAlpha', 0.55); %#ok<SAGROW>
  end
  plot3(60, 1001.1, 1315.9, 'k+', 'MarkerSize', 14, 'LineWidth', 2);   % knee axle
  plot3(60, 1109, 1347.2, 'kx', 'MarkerSize', 14, 'LineWidth', 2);     % ankle boss
  axis equal; grid on; xlabel x; ylabel y; zlabel z;
  if v == 1, view(90, 0); set(gca, 'YDir', 'reverse'); title('side (Y-Z), +y drawn downward'); legend(h, names, 'Interpreter', 'none', 'Location', 'southoutside');
  else, view(0, -90); title('front-ish (X-Y)'); end
end
exportgraphics(f, fullfile(d, 'inspection', 'leg_render.png'), 'Resolution', 100);
% servo STL: print extreme points to find the output shaft
TR = stlread(fullfile(d, 'stl_assembly', 'ServoMotor_2-1.stl')); p = TR.Points;
[~, i] = max(p(:,1)); fprintf('servo max x point: %.1f %.1f %.1f\n', p(i,:));
sel = p(:,1) > max(p(:,1)) - 4; fprintf('servo shaft tip region centre (x>max-4): y %.1f..%.1f  z %.1f..%.1f  mean (%.1f, %.1f)\n', ...
  min(p(sel,2)), max(p(sel,2)), min(p(sel,3)), max(p(sel,3)), mean(p(sel,2)), mean(p(sel,3)));
TR = stlread(fullfile(d, 'stl_assembly', 'ServO2_Stabilizer-1.stl')); p = TR.Points;
fprintf('stabilizer centroid (%.1f %.1f %.1f)\n', mean(p));

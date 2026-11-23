% geom_cn.m - leg geometry of CN's design from the assembly-placed STLs (mm)
d = 'C:\Users\drago\Documents\ME4723 Biped Analysis\designs\CN'; sa = fullfile(d, 'stl_assembly');
rd = @(n) stlread(fullfile(sa, [n '.stl']));
hip  = [933.9 1379.2];            % (y, z) servo output shaft, axis along x  (from ServoMotor_2-1 mesh)
knee = [1001.1 1315.9];           % (y, z) knee axle hole in Ankle-Connector (r 1.48)
ank  = mean([1110.8 1347.7; 1107.2 1346.7]);   % ankle boss (r 7.5) centre
L1 = norm(knee - hip); Lka = norm(ank - knee);
u = (ank - knee)/Lka; n = [-u(2) u(1)];   % shin axis (down the shin) and its normal, in (y,z)
fprintf('L1 hip->knee %.1f mm, knee->ankle boss %.1f mm, shin tilt %.1f deg from y\n', L1, Lka, atan2d(u(2), u(1)));
th = (knee - hip)/L1; fprintf('thigh tilt %.1f deg from y\n', atan2d(th(2), th(1)));
% foot + ankle connector + fixer in shin coordinates: s along shin from knee, w across (fore-aft when shin vertical)
P = []; for nm = {'Foot-3__ROBOT_FOOT_1-1', 'Foot-3__Ankle-Connector-1', 'Foot-3__Foot_stabby_fixer-1'}
  TR = rd(nm{1}); P = [P; TR.Points]; end %#ok<AGROW>
TRf = rd('Foot-3__ROBOT_FOOT_1-1'); F = TRf.Points;
s = (F(:,2:3) - knee)*u.'; w = (F(:,2:3) - knee)*n.';
fprintf('foot: s (down shin) %.1f..%.1f mm, w (fore-aft) %.1f..%.1f mm, x %.1f..%.1f\n', min(s), max(s), min(w), max(w), min(F(:,1)), max(F(:,1)));
% sole profile: lowest point (max s) in 2 mm bins of w
edges = floor(min(w)):2:ceil(max(w)); prof = nan(numel(edges)-1, 1);
for i = 1:numel(edges)-1, k = w >= edges(i) & w < edges(i+1); if any(k), prof(i) = max(s(k)); end, end
wc = edges(1:end-1) + 1;
disp('sole profile: w [mm] -> s_max [mm] (distance below knee along shin)');
disp([wc(:) prof]);
% sole contact footprint: points within 1 mm of the lowest
L2 = max(s); c = s > L2 - 1.0;
fprintf('L2 knee->sole %.1f mm; flat contact patch (within 1 mm): w %.1f..%.1f, x %.1f..%.1f\n', L2, min(w(c)), max(w(c)), min(F(c,1)), max(F(c,1)));
c3 = s > L2 - 3.0; fprintf('  within 3 mm: w %.1f..%.1f, x %.1f..%.1f\n', min(w(c3)), max(w(c3)), min(F(c3,1)), max(F(c3,1)));
% lateral layout (x)
for nm = {'Thigh-2', 'Foot-3__Ankle-Connector-1', 'Foot-3__ROBOT_FOOT_1-1', 'ServoMotor_2-1', 'Chassis-1', 'MotorSideChassis-1'}
  TR = rd(nm{1}); fprintf('%-28s x %.1f..%.1f\n', nm{1}, min(TR.Points(:,1)), max(TR.Points(:,1)));
end
% height: hip above sole with straight legs
fprintf('Straight-leg hip height = L1 + L2 = %.1f mm\n', L1 + L2);
% top of robot relative to hip (most negative y = highest)
allf = dir(fullfile(sa, '*.stl')); ymin = inf; ymaxB = -inf;
for i = 1:numel(allf), TR = stlread(fullfile(sa, allf(i).name));
  if ~contains(allf(i).name, 'Foot') && ~contains(allf(i).name, 'Thigh') && ~contains(allf(i).name, 'Shin'), ymin = min(ymin, min(TR.Points(:,2))); ymaxB = max(ymaxB, max(TR.Points(:,2))); end, end
fprintf('torso top %.1f mm above hip, torso bottom %.1f mm below hip\n', hip(1) - ymin, ymaxB - hip(1));
% Thigh part in its own frame
TR = stlread(fullfile(d, 'stl_parts', 'Thigh.stl'));
f = figure('Position', [50 50 1500 500], 'Color', 'w', 'Visible', 'off'); vv = {[0 90], [0 0], [90 0]};
for v = 1:3, subplot(1,3,v); patch('Faces', TR.ConnectivityList, 'Vertices', TR.Points, 'FaceColor', [.4 .6 .3], 'EdgeColor', 'none');
  axis equal; view(vv{v}); camlight; lighting gouraud; grid on; xlabel x; ylabel y; zlabel z; end
exportgraphics(f, fullfile(d, 'inspection', 'thigh_part_render.png'), 'Resolution', 90);
% shin+foot side view in shin frame
f = figure('Position', [50 50 600 700], 'Color', 'w', 'Visible', 'off'); hold on;
for nm = {'Foot-3__ROBOT_FOOT_1-1', 'Foot-3__Ankle-Connector-1'}
  TR = rd(nm{1}); Q = TR.Points; q = [(Q(:,2:3) - knee)*n.', -(Q(:,2:3) - knee)*u.'];
  plot(q(:,1), q(:,2), '.', 'MarkerSize', 2);
end
axis equal; grid on; xlabel('fore-aft w [mm]'); ylabel('up from knee [mm]'); title('shin + foot, shin vertical');
exportgraphics(f, fullfile(d, 'inspection', 'shin_foot_profile.png'), 'Resolution', 100);

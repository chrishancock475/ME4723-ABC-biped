% make_print_stls.m - collect CN's printed parts (part coordinates, mm, fine quality) into stl_print/
% Thigh.SLDPRT contains the knee-servo body (7.5 cm3 closed shell); it is removed from the printable thigh STL.
d = fileparts(fileparts(mfilename('fullpath'))); src = fullfile(d, 'stl_parts'); dst = fullfile(d, 'stl_print');
if ~exist(dst, 'dir'), mkdir(dst); end
copyList = {'Chassis', 'MotorSideChassis', 'MirrorMotorSideChassis', 'ServO2_Stabilizer', 'Ankle-Connector', 'ROBOT_FOOT_1', 'Foot_stabby_fixer'};
for i = 1:numel(copyList), copyfile(fullfile(src, [copyList{i} '.stl']), fullfile(dst, [copyList{i} '.stl'])); end
TR = stlread(fullfile(src, 'Thigh.stl'));
[P, ~, ic] = uniquetol(TR.Points, 1e-6, 'ByRows', true, 'DataScale', 1); T = ic(TR.ConnectivityList);
G = graph([T(:,1); T(:,2); T(:,3)], [T(:,2); T(:,3); T(:,1)]); comp = conncomp(G); fc = comp(T(:,1)); keep = true(size(T,1), 1);
for c = 1:max(fc)
  Tc = T(fc == c, :); a = P(Tc(:,1),:); b = P(Tc(:,2),:); cc = P(Tc(:,3),:); v = abs(sum(dot(a, cross(b, cc, 2), 2))/6)/1000;
  fprintf('Thigh shell %d: %.2f cm3\n', c, v);
  if abs(v - 7.51) < 0.05, keep(fc == c) = false; fprintf('  -> knee servo body, removed\n'); end
end
stlwrite(triangulation(T(keep,:), P), fullfile(dst, 'Thigh_printed.stl'));
fs = dir(fullfile(dst, '*.stl')); tot = 0;
for i = 1:numel(fs)
  TR = stlread(fullfile(dst, fs(i).name)); a = TR.Points(TR.ConnectivityList(:,1),:); b = TR.Points(TR.ConnectivityList(:,2),:); cc = TR.Points(TR.ConnectivityList(:,3),:);
  v = abs(sum(dot(a, cross(b, cc, 2), 2))/6)/1000; tot = tot + v; fprintf('%-28s %6.2f cm3\n', fs(i).name, v);
end
fprintf('one of each: %.1f cm3\n', tot);

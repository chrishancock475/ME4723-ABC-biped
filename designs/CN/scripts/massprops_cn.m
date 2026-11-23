% massprops_cn.m - volume and centroid of each component (assembly-placed STLs), expressed in
% leg/torso frames: x forward, z up, lateral y (= assembly x). Forward = assembly -z, up = assembly -y.
d = 'C:\Users\drago\Documents\ME4723 Biped Analysis\designs\CN'; sa = fullfile(d, 'stl_assembly');
hip = [933.9 1379.2]; knee = [1001.1 1315.9];   % (asm y, asm z)
L1 = norm(knee - hip); uT = (knee - hip)/L1;     % down the thigh
ank = mean([1110.8 1347.7; 1107.2 1346.7]); uS = (ank - knee)/norm(ank - knee);   % down the shin
fs = dir(fullfile(sa, '*.stl'));
fprintf('%-34s %8s | %s\n', 'component', 'vol cm3', 'centroid');
out = struct();
for i = 1:numel(fs)
  TR = stlread(fullfile(sa, fs(i).name)); [V, c] = volcen(TR.Points, TR.ConnectivityList);
  nm = erase(fs(i).name, '.stl');
  % torso frame: fwd = -(z - hipz), up = -(y - hipy), lateral = x
  ct = [-(c(3) - hip(2)), c(1), -(c(2) - hip(1))];
  % thigh frame: s along thigh from hip, w across (positive = forward when thigh vertical)
  sT = (c(2:3) - hip)*uT.'; sS = (c(2:3) - knee)*uS.'; wS = (c(2:3) - knee)*[-uS(2) uS(1)].';
  fprintf('%-34s %8.2f | torso fwd %6.1f lat %6.1f up %6.1f | thigh s %6.1f | shin s %6.1f w %6.1f\n', nm, V/1000, ct, sT, sS, wS);
end
function [V, c] = volcen(P, T)   % signed-tetrahedron volume and centroid of a closed mesh
  a = P(T(:,1),:); b = P(T(:,2),:); cc = P(T(:,3),:);
  v = dot(a, cross(b, cc, 2), 2)/6; V = sum(v); c = sum(v.*(a + b + cc)/4, 1)/V; V = abs(V);
end

%% cn_voxel_fea.m  -  3D voxel FEA (printed ABS) of CN's load-bearing leg parts
% Same method as analysis/voxel_fea.m (8-node hex voxels from the exact SolidWorks geometry, isotropic ABS,
% robust peak = 99.5th-percentile von Mises). Geometry: per-component STLs exported from CN's assembly
% (assembly coordinates), moved into leg frames: X = lateral, Y = across the link (w), Z = along the link (s, mm).
% Parts:  Thigh (the two 3.3 mm side plates + horn adapter; the knee-servo body inside Thigh.SLDPRT is removed)
%         Shin + foot (Ankle-Connector + ROBOT_FOOT_1 + fixer, bolted together = one rigid part)
% Loads (W = robot weight, e = lever from the leg line to the body midline in single support):
%   A  sideways bending, pure moment W*e (scaled x1.05 gait / x2 footfall / x3 fall for the FoS checks)
%   B  knee servo stall x1.5 (MG92B 0.343 N m), as in Chris's FEA
%   C  (shin) fall onto the toe, 3W upward on the toe 10 mm of the sole
clear; clc; close all;
here = fileparts(mfilename('fullpath')); root = fileparts(here); sa = fullfile(root, 'stl_assembly');
out = fullfile(here, 'results_fea'); if ~exist(out, 'dir'), mkdir(out); end
fid = fopen(fullfile(out, 'voxel_fea_results.txt'), 'w'); say = @(varargin) fprintf_both(fid, varargin{:});
E = 1800; nu = 0.35; Sxy = 30;
R = load(fullfile(here, 'results', 'workspace_summary.mat'));
W = R.T_servo.Robot_mass_kg(R.bs)*9.81; e = 49.6; tauStall = 0.343e3;     % N, mm, N mm
say('CN design voxel FEA (ABS E = %.0f MPa, strength %.0f MPa along layers). W = %.2f N, lateral lever e = %.1f mm\n', E, Sxy, W, e);
hip = [933.9 1379.2]; knee = [1001.1 1315.9]; ank = [1109.0 1347.2];
uT = (knee - hip)/norm(knee - hip); uS = (ank - knee)/norm(ank - knee);
toFrame = @(Pa, org, u) [Pa(:,1) - 48.0, (Pa(:,2:3) - org)*[-u(2); u(1)], (Pa(:,2:3) - org)*u.'];
res = {};

%% ---------------- THIGH ----------------
TR = stlread(fullfile(sa, 'Thigh-2.stl')); [Pt, Tt] = dropServoShell(TR, hip, uT);
Pt = toFrame(Pt, hip, uT); h = 0.55;
[V, n] = voxelizeShells(Pt, Tt, h);
[nodes, elems] = mesh_from_voxels(V, n, h);
say('\nThigh (plates only): %d voxels of %.2f mm = %.1f cm3 (CAD printed shells 17.0 cm3)\n', nnz(V), h, nnz(V)*h^3/1000);
K = assemble(elems, size(nodes,1), E, nu, h);
fixN = find(hypot(nodes(:,2), nodes(:,3)) <= 10);                  % hip: horn plate + hub region
kn = find(hypot(nodes(:,2), nodes(:,3) - 92.3) <= 6);               % knee fork around the axle
LT = 92.3;
cases = {'A sideways bending, moment W*e', @() torqueAbout(nodes, kn, [0 1 0], [0 0 92.3], W*e), 1, 'lat';
         'B knee servo stall x1.5 (0.515 N m)', @() torqueAbout(nodes, kn, [1 0 0], [0 0 92.3], 1.5*tauStall), 1.5, 'stall'};
for c = 1:size(cases,1)
  u = solve(K, cases{c,2}(), fixN); [vm, ~] = stresses(elems, nodes, u, E, nu, h); U = reshape(u, 3, []).';
  s995 = prctile(vm, 99.5); smax = max(vm); dK = mean(abs(U(kn,1))); dmax = max(sqrt(sum(U.^2,2)));
  say('  %-40s von Mises 99.5%%: %6.2f MPa  max %6.2f | max disp %.3f mm | knee lateral disp %.3f mm | FoS %.1f\n', cases{c,1}, s995, smax, dmax, dK, Sxy/s995);
  res(end+1,:) = {'Thigh', cases{c,1}, s995, smax, dmax, Sxy/s995}; %#ok<SAGROW>
  if c == 1, thighTilt = endRotation(nodes, U, find(nodes(:,3) >= 80 & nodes(:,3) <= 98), 3); sigThighLat = s995; end
  if c == 2, thighKneeSag = mean(abs(U(kn,2))); end
  if c == 2, sigThighStall = s995; end
end
plotPart(nodes, elems, vm, fullfile(out, 'thigh_stall_vm.png'), 'Thigh, knee stall x1.5: von Mises [MPa]');
say('  sideways tilt from thigh flex under W*e: %.2f deg (rotation of the knee end)\n', thighTilt);
say('  fore-aft knee deflection: %.2f mm at 1.5x stall -> %.2f mm at the gait peak knee torque 0.107 N m\n', thighKneeSag, thighKneeSag*107/515);

%% ---------------- SHIN + FOOT ----------------
P = []; T = [];
for nm = {'Foot-3__Ankle-Connector-1', 'Foot-3__ROBOT_FOOT_1-1', 'Foot-3__Foot_stabby_fixer-1'}
  TR = stlread(fullfile(sa, [nm{1} '.stl'])); T = [T; TR.ConnectivityList + size(P,1)]; P = [P; TR.Points]; %#ok<AGROW>
end
Ps = toFrame(P, knee, uS); h = 0.6;   % 0.8 mm under-predicted the sideways bending 3x (see fea_check_shinbar.m)
[V, n] = voxelizeShells(Ps, T, h);
[nodes, elems] = mesh_from_voxels(V, n, h);
say('\nShin + foot: %d voxels of %.1f mm = %.1f cm3 (CAD 29.9 cm3)\n', nnz(V), h, nnz(V)*h^3/1000);
K = assemble(elems, size(nodes,1), E, nu, h);
fixN = find(hypot(nodes(:,2), nodes(:,3)) <= 6.5);                 % knee eye around the axle
zs = max(nodes(:,3)); sole = find(nodes(:,3) >= zs - 1.2);         % bottom layer of the sole
fwd = -nodes(:,2); toe = sole(fwd(sole) >= max(fwd(sole)) - 10);
LS = 151.4;
cases = {'A sideways bending, moment W*e', @() torqueAbout(nodes, sole, [0 1 0], [0 0 zs], W*e) + forceOn(nodes, sole, [0 0 -W]), 1, 'lat';
         'B knee servo stall x1.5 (0.515 N m)', @() torqueAbout(nodes, sole, [1 0 0], [0 0 zs], 1.5*tauStall), 1.5, 'stall';
         'C fall onto the toe (3W)', @() forceOn(nodes, toe, [0 0 -3*W]), 1.2, 'fall'};
for c = 1:size(cases,1)
  u = solve(K, cases{c,2}(), fixN); [vm, ~] = stresses(elems, nodes, u, E, nu, h); U = reshape(u, 3, []).';
  s995 = prctile(vm, 99.5); smax = max(vm); dS = mean(abs(U(sole,1))); dmax = max(sqrt(sum(U.^2,2)));
  say('  %-40s von Mises 99.5%%: %6.2f MPa  max %6.2f | max disp %.3f mm | sole lateral disp %.3f mm | FoS %.1f\n', cases{c,1}, s995, smax, dmax, dS, Sxy/s995);
  res(end+1,:) = {'Shin + foot', cases{c,1}, s995, smax, dmax, Sxy/s995}; %#ok<SAGROW>
  if c == 1, shinTilt = endRotation(nodes, U, find(nodes(:,3) >= 120 & nodes(:,3) <= 145), 3); sigShinLat = s995; plotPart(nodes, elems, vm, fullfile(out, 'shin_lateral_vm.png'), 'Shin + foot, sideways W*e: von Mises [MPa]'); end
  if c == 2, sigShinStall = s995; end
  if c == 3, sigShinFall = s995; end
end
say('  sideways tilt from shin flex under W*e: %.2f deg (rotation of the ankle/foot)\n', shinTilt);
Ib = 10.2*5.4^3/12; say('  hand check: shin bar 5.4 x 10.2 mm over 112 mm -> %.2f deg\n', rad2deg(W*e*112/(E*Ib)));

%% ---------------- SUMMARY vs targets ----------------
T = cell2table(res, 'VariableNames', {'Part', 'LoadCase', 'VonMises_p995_MPa', 'VonMises_max_MPa', 'MaxDisp_mm', 'FoS_vs_30MPa'});
writetable(T, fullfile(out, 'voxel_fea_results.csv'));
say('\n=== Safety factors vs plan targets (linear scaling of case A) ===\n');
chk = {'Thigh', sigThighLat; 'Shin + foot', sigShinLat};
for i = 1:2
  s = chk{i,2};
  say('  %-12s LC2 gait (1.05 W e): FoS %.1f (3.3) | LC3 footfall (2 W e): FoS %.1f (2.0) | LC6 fall (3 W e): FoS %.1f (1.2)\n', ...
      chk{i,1}, Sxy/(1.05*s), Sxy/(2*s), Sxy/(3*s));
end
say('  Thigh knee stall x1.5: FoS %.1f (1.5) | Shin knee stall x1.5: FoS %.1f (1.5) | Shin fall on toe: FoS %.1f (1.2)\n', ...
    Sxy/sigThighStall, Sxy/sigShinStall, Sxy/sigShinFall);
say('  Total sideways tilt from link flex under body weight: %.2f deg (Chris''s design: 2.5 original, 1.5 optimized)\n', thighTilt + shinTilt);
% hand checks of items not in the voxel model
say('\n=== Hand checks ===\n');
d = 3; Mpin = 2*W*5; say('  Knee pin d = 3 mm, footfall 2W with ~5 mm lever: bending %.1f MPa (ABS pin FoS %.1f; use a steel M3 pin/shoulder bolt)\n', 32*Mpin/(pi*d^3), Sxy/(32*Mpin/(pi*d^3)));
say('  Knee pin in torsion if it carries the knee stall torque: %.0f MPa -> must NOT transmit torque (printed or steel)\n', 16*tauStall/(pi*d^3));
Ist = 15*3.3^3/12; say('  Thigh lower strap 15 x 3.3 mm, gait knee torque 0.107 N m: %.1f MPa (FoS %.1f vs 3.3)\n', 107*1.65/Ist, Sxy/(107*1.65/Ist));
fclose(fid);

%% ---------------- functions ----------------
function fprintf_both(fid, varargin), fprintf(varargin{:}); fprintf(fid, varargin{:}); end

function [P2, T2] = dropServoShell(TR, hip, u)
% remove the servo-shaped shell (7.5 cm3, entirely above the hip) from the Thigh mesh
  [P, ~, ic] = uniquetol(TR.Points, 1e-6, 'ByRows', true, 'DataScale', 1); T = ic(TR.ConnectivityList);
  G = graph([T(:,1); T(:,2); T(:,3)], [T(:,2); T(:,3); T(:,1)]); comp = conncomp(G); fc = comp(T(:,1));
  keep = true(size(T,1),1);
  for c = 1:max(fc)
    idx = unique(T(fc == c, :)); s = (P(idx,2:3) - hip)*u.';
    if max(s) < -5 && numel(idx) > 300, keep(fc == c) = false; end
  end
  T2 = T(keep, :); P2 = P;
end

function [V, n] = voxelizeShells(P, T, h)
% voxelise each closed shell separately (ray parity) and OR them: works for overlapping bodies
  [Pu, ~, ic] = uniquetol(P, 1e-6, 'ByRows', true, 'DataScale', 1); T = ic(T);
  G = graph([T(:,1); T(:,2); T(:,3)], [T(:,2); T(:,3); T(:,1)]); comp = conncomp(G); fc = comp(T(:,1));
  lo = floor(min(Pu)/h)*h - h; hi = ceil(max(Pu)/h)*h + h;
  gx = lo(1)+h/2:h:hi(1); gy = lo(2)+h/2:h:hi(2); gz = lo(3)+h/2:h:hi(3);
  V = false(numel(gx), numel(gy), numel(gz));
  for c = unique(fc)
    Tc = T(fc == c, :); if size(Tc,1) < 4, continue; end
    A = Pu(Tc(:,1),:); B = Pu(Tc(:,2),:); C = Pu(Tc(:,3),:);
    d = (B(:,2)-A(:,2)).*(C(:,3)-A(:,3)) - (C(:,2)-A(:,2)).*(B(:,3)-A(:,3));
    ylo = min([A(:,2) B(:,2) C(:,2)], [], 2); yhi = max([A(:,2) B(:,2) C(:,2)], [], 2);
    zlo = min([A(:,3) B(:,3) C(:,3)], [], 2); zhi = max([A(:,3) B(:,3) C(:,3)], [], 2);
    for j = find(gy >= min(ylo) & gy <= max(yhi))
      y = gy(j) + 1e-7; cy = ylo <= y & yhi >= y; if ~any(cy), continue; end
      for k = find(gz >= min(zlo) & gz <= max(zhi))
        z = gz(k) + 2e-7; cc = cy & zlo <= z & zhi >= z; if ~any(cc), continue; end
        l1 = ((B(cc,2)-y).*(C(cc,3)-z) - (C(cc,2)-y).*(B(cc,3)-z))./d(cc);
        l2 = ((C(cc,2)-y).*(A(cc,3)-z) - (A(cc,2)-y).*(C(cc,3)-z))./d(cc);
        l3 = 1 - l1 - l2; hit = l1 >= 0 & l2 >= 0 & l3 >= 0 & abs(d(cc)) > 1e-12;
        if ~any(hit), continue; end
        Ac = A(cc,:); Bc = B(cc,:); Cc = C(cc,:);
        xs = uniquetol(sort(l1(hit).*Ac(hit,1) + l2(hit).*Bc(hit,1) + l3(hit).*Cc(hit,1)), 1e-6);
        for q = 1:2:numel(xs)-1, V(gx > xs(q) & gx < xs(q+1), j, k) = true; end
      end
    end
  end
  CC = bwconncomp(V, 6); [~, big] = max(cellfun(@numel, CC.PixelIdxList));
  V(:) = false; V(CC.PixelIdxList{big}) = true;
  n.x0 = gx(1) - h/2; n.y0 = gy(1) - h/2; n.z0 = gz(1) - h/2;
end

function [nodes, elems] = mesh_from_voxels(V, n, h)
  [nx, ny, nz] = size(V); [I, J, K] = ind2sub(size(V), find(V));
  off = [0 0 0; 1 0 0; 1 1 0; 0 1 0; 0 0 1; 1 0 1; 1 1 1; 0 1 1];
  corners = zeros(numel(I), 8);
  for c = 1:8, corners(:, c) = sub2ind([nx+1, ny+1, nz+1], I + off(c,1), J + off(c,2), K + off(c,3)); end
  [u, ~, map] = unique(corners(:)); elems = reshape(map, [], 8);
  [a, b, cc] = ind2sub([nx+1, ny+1, nz+1], u);
  nodes = [n.x0 + (a-1)*h, n.y0 + (b-1)*h, n.z0 + (cc-1)*h];
end

function [D, Bc] = matD(E, nu, h)
  D = E/((1+nu)*(1-2*nu)) * [1-nu nu nu 0 0 0; nu 1-nu nu 0 0 0; nu nu 1-nu 0 0 0; 0 0 0 (1-2*nu)/2 0 0; 0 0 0 0 (1-2*nu)/2 0; 0 0 0 0 0 (1-2*nu)/2];
  Bc = h;
end

function Ke = hexKe(E, nu, h)
  D = matD(E, nu, h);
  xi = [-1 1 1 -1 -1 1 1 -1; -1 -1 1 1 -1 -1 1 1; -1 -1 -1 -1 1 1 1 1].';
  g = [-1 1]/sqrt(3); Ke = zeros(24);
  for a = g, for b = g, for c = g
    dN = 1/8 * [xi(:,1).*(1+xi(:,2)*b).*(1+xi(:,3)*c), xi(:,2).*(1+xi(:,1)*a).*(1+xi(:,3)*c), xi(:,3).*(1+xi(:,1)*a).*(1+xi(:,2)*b)] * (2/h);
    B = zeros(6, 24);
    for i = 1:8, B(:, 3*i-2:3*i) = [dN(i,1) 0 0; 0 dN(i,2) 0; 0 0 dN(i,3); dN(i,2) dN(i,1) 0; 0 dN(i,3) dN(i,2); dN(i,3) 0 dN(i,1)]; end
    Ke = Ke + B.'*D*B * (h/2)^3;
  end, end, end
end

function K = assemble(elems, nn, E, nu, h)
  Ke = hexKe(E, nu, h); dof = zeros(size(elems,1), 24);
  for i = 1:8, dof(:, 3*i-2:3*i) = 3*elems(:,i) - [2 1 0]; end
  iK = kron(dof, ones(24,1)).'; jK = kron(dof, ones(1,24)).'; sK = repmat(Ke(:), 1, size(elems,1));
  K = sparse(iK(:), jK(:), sK(:), 3*nn, 3*nn); K = (K + K.')/2;
end

function u = solve(K, f, fixN)
% direct sparse solve with fill-reducing reordering (backslash -> CHOLMOD); residual reported as a check
  n = size(K,1); fixed = [3*fixN-2; 3*fixN-1; 3*fixN]; free = setdiff(1:n, fixed); u = zeros(n, 1); Kf = K(free, free);
  u(free) = Kf \ f(free);
  fprintf('    (direct solve, %d dof, relative residual %.1e)\n', numel(free), norm(Kf*u(free) - f(free))/norm(f(free)));
end

function th = endRotation(nodes, U, s, axisCol)
% rotation (deg) of the loaded end: slope of the lateral displacement (col 1) along the link axis (col 3)
  p = polyfit(nodes(s, axisCol), U(s, 1), 1); th = rad2deg(abs(p(1)));
end

function [vm, sig] = stresses(elems, nodes, u, E, nu, h)
  D = matD(E, nu, h);
  xi = [-1 1 1 -1 -1 1 1 -1; -1 -1 1 1 -1 -1 1 1; -1 -1 -1 -1 1 1 1 1].'; dN = 1/8 * xi * (2/h);
  B = zeros(6, 24);
  for i = 1:8, B(:, 3*i-2:3*i) = [dN(i,1) 0 0; 0 dN(i,2) 0; 0 0 dN(i,3); dN(i,2) dN(i,1) 0; 0 dN(i,3) dN(i,2); dN(i,3) 0 dN(i,1)]; end
  dof = zeros(size(elems,1), 24); for i = 1:8, dof(:, 3*i-2:3*i) = 3*elems(:,i) - [2 1 0]; end
  sig = (D*B*u(dof).').';
  vm = sqrt(0.5*((sig(:,1)-sig(:,2)).^2 + (sig(:,2)-sig(:,3)).^2 + (sig(:,3)-sig(:,1)).^2) + 3*sum(sig(:,4:6).^2, 2));
end

function f = torqueAbout(nodes, s, a, c, T)
% torque T about axis a through point c, spread over nodes s as a rigid-rotation force field
  a = a/norm(a); r = nodes(s,:) - c; r = r - (r*a.')*a; fdir = cross(repmat(a, numel(s), 1), r, 2);
  k = T/sum(sum(r.^2, 2)); f = zeros(3*size(nodes,1), 1);
  f(3*s-2) = k*fdir(:,1); f(3*s-1) = k*fdir(:,2); f(3*s) = k*fdir(:,3);
end

function f = forceOn(nodes, s, F)
  f = zeros(3*size(nodes,1), 1); f(3*s-2) = F(1)/numel(s); f(3*s-1) = F(2)/numel(s); f(3*s) = F(3)/numel(s);
end

function plotPart(nodes, elems, vm, file, ttl)
  ctr = (nodes(elems(:,1),:) + nodes(elems(:,7),:))/2;
  f = figure('Position', [50 50 900 500], 'Color', 'w', 'Visible', 'off');
  subplot(1,2,1); scatter(ctr(:,2), ctr(:,3), 4, vm, 'filled'); axis equal; set(gca, 'YDir', 'reverse'); xlabel('w [mm]'); ylabel('s [mm]'); colorbar; clim([0 prctile(vm, 99.5)]); title(ttl);
  subplot(1,2,2); scatter(ctr(:,1), ctr(:,3), 4, vm, 'filled'); axis equal; set(gca, 'YDir', 'reverse'); xlabel('lateral [mm]'); ylabel('s [mm]'); colorbar; clim([0 prctile(vm, 99.5)]);
  exportgraphics(f, file, 'Resolution', 100);
end

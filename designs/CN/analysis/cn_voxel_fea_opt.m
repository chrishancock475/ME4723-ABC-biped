%% cn_voxel_fea_opt.m  -  voxel FEA check of the STABLE, optimized CN legs (printed ABS)
% Parts (from BIPED ASSEMBLY CN stable.SLDASM, assembly coordinates -> leg frames, mm):
%   Thigh stable   : CN's two 3.3 mm plates + the new 3 x 3.3 mm strap rib (knee-servo body removed)
%   Shin + foot    : CN shin bar stable (10 x 6 mm bar) + CN rocker tab foot (R 243.7 mm sole, 3.5 mm tab)
% Loads (W = robot weight from results_rocker): realistic single support = W pushing up on the TAB under the body
% midline (gives the sideways moment through the real geometry); x2 footfall, x3 fall by linear scaling;
% knee servo stall x1.5 (MG92B); fall onto the rocker tip 3W; weight W on the tab tip (LC5).
% Same method as cn_voxel_fea.m (0.6 mm voxels max, direct solver, 99.5th-percentile von Mises).
clear; clc; close all;
here = fileparts(mfilename('fullpath')); root = fileparts(here); sa = fullfile(root, 'stl_stable_assembly');
out = fullfile(here, 'results_fea_opt'); if ~exist(out, 'dir'), mkdir(out); end
fid = fopen(fullfile(out, 'voxel_fea_opt_results.txt'), 'w'); say = @(varargin) fprintf_both(fid, varargin{:});
E = 1800; nu = 0.35; Sxy = 30; rho = 1.04e-3;
L = load(fullfile(here, 'results_rocker', 'loads.mat')); W = L.A.Mtot*9.81; tauStall = 0.343e3;
say('Stable CN design, voxel FEA (ABS E %.0f MPa, %.0f MPa strength). W = %.2f N\n', E, Sxy, W);
hip = [933.9 1379.2]; knee = [1001.1 1315.9]; uS = [0.96040 0.27860];
uT = (knee - hip)/norm(knee - hip);
toFrame = @(Pa, org, u, x0) [Pa(:,1) - x0, (Pa(:,2:3) - org)*[-u(2); u(1)], (Pa(:,2:3) - org)*u.'];
res = {};

%% ---------------- THIGH (stable) ----------------
TR = stlread(fullfile(sa, 'Thigh_stable-2.stl')); [Pt, Tt] = dropServoShell(TR, hip, uT);
Pt = toFrame(Pt, hip, uT, 48.0); h = 0.55;
[V, n] = voxelizeShells(Pt, Tt, h); [nodes, elems] = mesh_from_voxels(V, n, h);
ctr = (nodes(elems(:,1),:) + nodes(elems(:,7),:))/2;
say('\nThigh stable: %d voxels of %.2f mm = %.2f cm3, COM %.1f mm below the hip along the thigh\n', nnz(V), h, nnz(V)*h^3/1000, mean(ctr(:,3)));
volThigh = nnz(V)*h^3/1000; sThigh = mean(ctr(:,3));
K = assemble(elems, size(nodes,1), E, nu, h);
fixN = find(hypot(nodes(:,2), nodes(:,3)) <= 10); kn = find(hypot(nodes(:,2), nodes(:,3) - 92.3) <= 6);
F = [torqueAbout(nodes, kn, [0 1 0], [0 0 92.3], W*49.6), torqueAbout(nodes, kn, [1 0 0], [0 0 92.3], 1.5*tauStall)];
U = solveMany(K, F, fixN);
for c = 1:2
  [vm, ~] = stresses(elems, nodes, U(:,c), E, nu, h); Uc = reshape(U(:,c), 3, []).'; s995 = prctile(vm, 99.5);
  if c == 1
    tiltT = endRotation(nodes, Uc, find(nodes(:,3) >= 80 & nodes(:,3) <= 98), 3); sigTlat = s995;
    say('  sideways W*e: %.2f MPa (99.5%%) | knee-end tilt %.2f deg | footfall x2 FoS %.1f (2.0), gait FoS %.1f (3.3), fall x3 FoS %.1f (1.2)\n', ...
        s995, tiltT, Sxy/(2*s995), Sxy/(1.05*s995), Sxy/(3*s995));
  else
    dK = mean(abs(Uc(kn,2))); sigTst = s995;
    say('  knee stall x1.5: %.2f MPa | FoS %.1f (1.5) | knee fore-aft deflection %.2f mm -> %.2f mm at brisk-gait knee torque 63 N mm (limit 1.0)\n', ...
        s995, Sxy/s995, dK, dK*63/(1.5*tauStall));
    plotPart(nodes, elems, vm, fullfile(out, 'thigh_stable_stall_vm.png'), 'Thigh stable, knee stall x1.5: von Mises [MPa]');
  end
  res(end+1,:) = {'Thigh stable', c, s995, max(vm)}; %#ok<SAGROW>
end

%% ---------------- SHIN BAR + ROCKER TAB FOOT ----------------
P = []; T = [];
for nm = {'CN_shin_bar_stable-1', 'CN_rocker_tab_foot-1'}
  TR = stlread(fullfile(sa, [nm{1} '.stl'])); T = [T; TR.ConnectivityList + size(P,1)]; P = [P; TR.Points]; %#ok<AGROW>
end
Ps = toFrame(P, knee, uS, 45.9); h = 0.6;
% the shin plug sits in the foot socket with 0.2 mm clearance and a 3.2 mm cross pin: modelled as BONDED by filling
% the socket cavity (lateral +/-6.4, w +/-6.4, s 121.7..142 mm)
[V, n] = voxelizeShells(Ps, T, h, [-6.4 6.4 -6.4 6.4 121.7 142]); [nodes, elems] = mesh_from_voxels(V, n, h);
ctr = (nodes(elems(:,1),:) + nodes(elems(:,7),:))/2;
volShin = nnz(V)*h^3/1000; sShin = mean(ctr(:,3)); fShin = -mean(ctr(:,2)); latShin = mean(ctr(:,1));
say('\nShin bar + rocker tab foot: %d voxels of %.1f mm = %.2f cm3 | COM %.1f mm below the knee, %.1f mm forward, %.1f mm lateral (- = inward)\n', ...
    nnz(V), h, volShin, sShin, fShin, latShin);
K = assemble(elems, size(nodes,1), E, nu, h);
fixN = find(hypot(nodes(:,2), nodes(:,3)) <= 6.5);
zs = max(nodes(:,3)); low = nodes(:,3) >= zs - 1.5;
tabMid = find(low & nodes(:,1) <= -45.9 + 5 & nodes(:,1) >= -45.9 - 5);          % tab under the body midline
tabTip = find(nodes(:,1) <= min(nodes(:,1)) + 10 & nodes(:,3) >= zs - 5);         % last 10 mm of the tab
fwd = -nodes(:,2); toeN = find(nodes(:,3) >= zs - 12 & fwd >= max(fwd) - 6 & abs(nodes(:,1)) < 12.3);   % rocker toe tip
sole = find(low & abs(nodes(:,1)) < 12.3);
F = [forceOn(nodes, tabMid, [0 0 -W]), torqueAbout(nodes, sole, [1 0 0], [0 0 zs], 1.5*tauStall), ...
     forceOn(nodes, toeN, [0 0 -3*W]), forceOn(nodes, tabTip, [0 0 -W])];
U = solveMany(K, F, fixN); names = {'single support, W on the tab under the midline', 'knee stall x1.5', 'fall onto the rocker toe (3W)', 'weight on the tab tip (LC5)'};
for c = 1:4
  [vm, ~] = stresses(elems, nodes, U(:,c), E, nu, h); Uc = reshape(U(:,c), 3, []).'; s995 = prctile(vm, 99.5);
  switch c
    case 1
      tiltS = endRotation(nodes, Uc, find(nodes(:,3) >= 100 & nodes(:,3) <= 120), 3); sigSlat = s995;
      say('  %s: %.2f MPa | shin tilt %.2f deg | gait FoS %.1f (3.3), footfall x2 FoS %.1f (2.0), fall x3 FoS %.1f (1.2)\n', ...
          names{c}, s995, tiltS, Sxy/(1.05*s995), Sxy/(2*s995), Sxy/(3*s995));
      plotPart(nodes, elems, vm, fullfile(out, 'shin_foot_single_support_vm.png'), 'Shin bar + rocker tab foot, single support on the tab: von Mises [MPa]');
    case 2
      say('  %s: %.2f MPa | FoS %.1f (1.5)\n', names{c}, s995, Sxy/s995);
    case 3
      say('  %s: %.2f MPa | FoS %.1f (1.2) | toe deflection %.2f mm\n', names{c}, s995, Sxy/s995, mean(abs(Uc(toeN,3))));
    case 4
      say('  %s: %.2f MPa | FoS %.1f (3.3) | tab tip deflection %.2f mm (limit 1.0)\n', names{c}, s995, Sxy/s995, mean(abs(Uc(tabTip,3))));
  end
  res(end+1,:) = {'Shin + foot', c, s995, max(vm)}; %#ok<SAGROW>
end
say('\nTotal sideways tilt from link flex, single support: %.2f deg (thigh %.2f + shin %.2f; limit 1.5; CN original 3.2; Chris 1.5)\n', tiltT + tiltS, tiltT, tiltS);
say('Printed masses (ABS 1.04 g/cm3; fill 0.85 thigh, 0.70 shin+foot): thigh %.1f g, shin + foot %.1f g each\n', volThigh*1.04*0.85 + 1.30*1.04*0.85, volShin*1.04*0.70);
save(fullfile(out, 'fea_opt.mat'), 'volThigh', 'sThigh', 'volShin', 'sShin', 'fShin', 'latShin', 'tiltT', 'tiltS', 'res');
fclose(fid);

function U = solveMany(K, F, fixN)
% one factorisation, several load cases
  n = size(K,1); fixed = [3*fixN-2; 3*fixN-1; 3*fixN]; free = setdiff(1:n, fixed);
  dK = decomposition(K(free, free), 'chol'); U = zeros(n, size(F,2)); U(free,:) = dK\F(free,:);
  fprintf('    (direct solve, %d dof, %d load cases)\n', numel(free), size(F,2));
end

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

function [V, n] = voxelizeShells(P, T, h, fillBox)
  if nargin < 4, fillBox = []; end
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
  if ~isempty(fillBox)
    V(gx >= fillBox(1) & gx <= fillBox(2), gy >= fillBox(3) & gy <= fillBox(4), gz >= fillBox(5) & gz <= fillBox(6)) = true;
  end
  CC = bwconncomp(V, 6); [nv, big] = max(cellfun(@numel, CC.PixelIdxList));
  if numel(CC.PixelIdxList) > 1, fprintf('    kept the largest solid (%d of %d voxels)\n', nv, nnz(V)); end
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



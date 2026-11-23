%% voxel_fea.m  -  3D linear-static FEA of the printed links in ABS (original vs optimized)
% SOLIDWORKS Simulation is not licensed on this PC, so this script does the FEA itself:
%  1. read the exact STL exported from each SOLIDWORKS part (part coordinates, mm),
%  2. fill it with cubic voxels (h = 0.8 mm) -> 8-node hexahedral elements,
%  3. assemble K (isotropic ABS), apply the fixture and load, solve K u = f,
%  4. report von Mises stress and displacement.
% Voxel models have stair-stepped surfaces, so the single highest element stress is inflated at
% curved edges and at the fixture/load. We report the 99.5th-percentile stress (robust peak) and
% the maximum, and check the original thigh against plate (beam) theory.
% Units: mm, N, MPa.

clear; clc; close all;
here = fileparts(mfilename('fullpath')); out = fullfile(here, 'results_opt'); if ~exist(out, 'dir'), mkdir(out); end
fid = fopen(fullfile(out, 'voxel_fea_results.txt'), 'w'); say = @(varargin) fprintf_both(fid, varargin{:});
E = 1800; nu = 0.35; Sxy = 30;          % printed ABS: modulus, Poisson, strength along layers
W = 3.68;                               % robot weight [N]
h = 0.8;                                % voxel size [mm]
np = fullfile(here, 'cad', 'new_parts'); tp = fullfile(here, 'cad', 'team_parts');
parts = struct( ...
  'name', {'Thigh original', 'Thigh optimized', 'Shin+foot original (ch3)', 'Shin+foot optimized (ch4)'}, ...
  'file', {fullfile(tp, 'thigh.STL'), fullfile(np, 'thigh_opt.STL'), fullfile(np, 'shin_foot_ch3_rocker_tab.STL'), fullfile(np, 'shin_ch4_opt.STL')}, ...
  'kind', {'thigh', 'thigh', 'shin', 'shin'});
res = {};
for p = 1:numel(parts)
  hp = h; if strcmp(parts(p).kind, 'shin'), hp = 1.0; end   % coarser grid for the larger shin+foot
  [V, n] = voxelize(parts(p).file, hp);
  say('\n%s: %d voxels of %.1f mm (%.1f cm3 vs CAD)\n', parts(p).name, nnz(V), hp, nnz(V)*hp^3/1000);
  [nodes, elems, nid] = mesh_from_voxels(V, n, hp);
  K = assemble(elems, size(nodes,1), E, nu, hp);
  if strcmp(parts(p).kind, 'thigh')
    % thigh: hip pivot at z = 100 (fixed: servo horn disc r <= 8 mm). The knee servo body is bolted
    % to the thigh through two screw holes on the centre line at z = -9 and z = +20 mm; loads go in there.
    fixN = find(hypot(nodes(:,1), nodes(:,3) - 100) <= 8);
    cases = {
      'A sideways bending (2W footfall, 57.5 mm lever)', @(nd) lateralTip(nd, 2*W*57.5/63);
      'B knee servo stall x1.5 (0.41 N m)',               @(nd) torqueAt(nd, 0.41e3, 5.5)};
  else
    % shin: knee pivot at z = 100 (fixed horn disc), rocker sole at z = 0, tab at y < -10
    fixN = find(hypot(nodes(:,1), nodes(:,3) - 100) <= 8);
    cases = {
      'A footfall on the tab (2W, moment-matched)', @(nd) tabLoad(nd, 2*W*43.5/38);
      'B fall through the sole (3W)',               @(nd) soleLoad(nd, 3*W)};
  end
  for c = 1:size(cases, 1)
    f = cases{c, 2}(nodes);
    u = solve(K, f, fixN);
    [vm, ~] = stresses(elems, nodes, u, E, nu, hp);
    U = reshape(u, 3, []).';
    s995 = prctile(vm, 99.5); smax = max(vm);
    dmax = max(sqrt(sum(U.^2, 2)));
    res(end+1, :) = {parts(p).name, cases{c,1}, s995, smax, dmax, Sxy/s995, nnz(V)*hp^3/1000}; %#ok<AGROW>
    say('  %-48s  von Mises 99.5%%: %6.2f MPa  max: %6.2f MPa  | max displacement %.3f mm | FoS %.1f\n', ...
        cases{c,1}, s995, smax, dmax, Sxy/s995);
  end
end
T = cell2table(res, 'VariableNames', {'Part', 'LoadCase', 'VonMises_p995_MPa', 'VonMises_max_MPa', 'MaxDisp_mm', 'FoS_vs_30MPa', 'Volume_cm3'});
writetable(T, fullfile(out, 'voxel_fea_results.csv'));
% plate-theory check for the original thigh, case A: tip deflection of a 40 x 5 plate cantilever
I0 = 40*5^3/12; F = 2*W*57.5/63; L = 100;
say('\nCheck: plate theory tip deflection of the original thigh in case A = %.3f mm (F L^3 / 3 E I)\n', F*L^3/(3*E*I0));
fclose(fid);

%% ---------------- functions ----------------
function fprintf_both(fid, varargin), fprintf(varargin{:}); fprintf(fid, varargin{:}); end

function [V, n] = voxelize(file, h)
  TR = stlread(file); P = TR.Points; Tc = TR.ConnectivityList;
  lo = floor(min(P)/h)*h - h; hi = ceil(max(P)/h)*h + h;
  gx = lo(1)+h/2:h:hi(1); gy = lo(2)+h/2:h:hi(2); gz = lo(3)+h/2:h:hi(3);
  V = false(numel(gx), numel(gy), numel(gz));
  A = P(Tc(:,1),:); B = P(Tc(:,2),:); C = P(Tc(:,3),:);
  for j = 1:numel(gy)
    for k = 1:numel(gz)
      y = gy(j) + 1e-7; z = gz(k) + 2e-7;      % tiny offsets avoid hitting edges exactly
      % 2D barycentric test in the y-z plane, then x of the ray hit
      d = (B(:,2)-A(:,2)).*(C(:,3)-A(:,3)) - (C(:,2)-A(:,2)).*(B(:,3)-A(:,3));
      l1 = ((B(:,2)-y).*(C(:,3)-z) - (C(:,2)-y).*(B(:,3)-z))./d;
      l2 = ((C(:,2)-y).*(A(:,3)-z) - (A(:,2)-y).*(C(:,3)-z))./d;
      l3 = 1 - l1 - l2;
      hit = l1 >= 0 & l2 >= 0 & l3 >= 0 & abs(d) > 1e-12;
      if ~any(hit), continue; end
      xs = sort(l1(hit).*A(hit,1) + l2(hit).*B(hit,1) + l3(hit).*C(hit,1));
      xs = uniquetol(xs, 1e-6);
      for q = 1:2:numel(xs)-1
        V(gx > xs(q) & gx < xs(q+1), j, k) = true;
      end
    end
  end
  % keep only the largest face-connected solid (drops loose voxel islands that make K singular)
  CC = bwconncomp(V, 6); [~, big] = max(cellfun(@numel, CC.PixelIdxList));
  V(:) = false; V(CC.PixelIdxList{big}) = true;
  n.x0 = gx(1) - h/2; n.y0 = gy(1) - h/2; n.z0 = gz(1) - h/2;
end

function [nodes, elems, nid] = mesh_from_voxels(V, n, h)
  [nx, ny, nz] = size(V);
  nid = zeros(nx+1, ny+1, nz+1);
  [I, J, K] = ind2sub(size(V), find(V));
  off = [0 0 0; 1 0 0; 1 1 0; 0 1 0; 0 0 1; 1 0 1; 1 1 1; 0 1 1];
  corners = zeros(numel(I), 8);
  for c = 1:8
    li = sub2ind([nx+1, ny+1, nz+1], I + off(c,1), J + off(c,2), K + off(c,3));
    corners(:, c) = li;
  end
  [u, ~, map] = unique(corners(:));
  elems = reshape(map, [], 8);
  [a, b, cc] = ind2sub([nx+1, ny+1, nz+1], u);
  nodes = [n.x0 + (a-1)*h, n.y0 + (b-1)*h, n.z0 + (cc-1)*h];
end

function Ke = hexKe(E, nu, h)
  D = E/((1+nu)*(1-2*nu)) * [1-nu nu nu 0 0 0; nu 1-nu nu 0 0 0; nu nu 1-nu 0 0 0; 0 0 0 (1-2*nu)/2 0 0; 0 0 0 0 (1-2*nu)/2 0; 0 0 0 0 0 (1-2*nu)/2];
  xi = [-1 1 1 -1 -1 1 1 -1; -1 -1 1 1 -1 -1 1 1; -1 -1 -1 -1 1 1 1 1].';
  g = [-1 1]/sqrt(3); Ke = zeros(24);
  for a = g, for b = g, for c = g
    dN = 1/8 * [xi(:,1).*(1+xi(:,2)*b).*(1+xi(:,3)*c), xi(:,2).*(1+xi(:,1)*a).*(1+xi(:,3)*c), xi(:,3).*(1+xi(:,1)*a).*(1+xi(:,2)*b)];
    dN = dN * (2/h);                       % d/dx = d/dxi * 2/h
    B = zeros(6, 24);
    for i = 1:8
      B(:, 3*i-2:3*i) = [dN(i,1) 0 0; 0 dN(i,2) 0; 0 0 dN(i,3); dN(i,2) dN(i,1) 0; 0 dN(i,3) dN(i,2); dN(i,3) 0 dN(i,1)];
    end
    Ke = Ke + B.'*D*B * (h/2)^3;
  end, end, end
end

function K = assemble(elems, nn, E, nu, h)
  Ke = hexKe(E, nu, h);
  dof = zeros(size(elems,1), 24);
  for i = 1:8, dof(:, 3*i-2:3*i) = 3*elems(:,i) - [2 1 0]; end
  iK = kron(dof, ones(24,1)).'; jK = kron(dof, ones(1,24)).';
  sK = repmat(Ke(:), 1, size(elems,1));
  K = sparse(iK(:), jK(:), sK(:), 3*nn, 3*nn);
  K = (K + K.')/2;
end

function u = solve(K, f, fixN)
  n = size(K,1); fixed = [3*fixN-2; 3*fixN-1; 3*fixN]; free = setdiff(1:n, fixed);
  u = zeros(n, 1);
  Kf = K(free, free);
  try
    R = chol(Kf); u(free) = R \ (R.' \ f(free));
  catch
    L = ichol(Kf, struct('type', 'ict', 'droptol', 1e-3, 'diagcomp', 0.1));
    [u(free), ~] = pcg(Kf, f(free), 1e-8, 4000, L, L.');
  end
end

function [vm, sig] = stresses(elems, nodes, u, E, nu, h)
  D = E/((1+nu)*(1-2*nu)) * [1-nu nu nu 0 0 0; nu 1-nu nu 0 0 0; nu nu 1-nu 0 0 0; 0 0 0 (1-2*nu)/2 0 0; 0 0 0 0 (1-2*nu)/2 0; 0 0 0 0 0 (1-2*nu)/2];
  xi = [-1 1 1 -1 -1 1 1 -1; -1 -1 1 1 -1 -1 1 1; -1 -1 -1 -1 1 1 1 1].';
  dN = 1/8 * xi * (2/h);                    % gradients at the element centre
  B = zeros(6, 24);
  for i = 1:8
    B(:, 3*i-2:3*i) = [dN(i,1) 0 0; 0 dN(i,2) 0; 0 0 dN(i,3); dN(i,2) dN(i,1) 0; 0 dN(i,3) dN(i,2); dN(i,3) 0 dN(i,1)];
  end
  dof = zeros(size(elems,1), 24);
  for i = 1:8, dof(:, 3*i-2:3*i) = 3*elems(:,i) - [2 1 0]; end
  sig = (D*B*u(dof).').';
  vm = sqrt(0.5*((sig(:,1)-sig(:,2)).^2 + (sig(:,2)-sig(:,3)).^2 + (sig(:,3)-sig(:,1)).^2) + 3*sum(sig(:,4:6).^2, 2));
end

% ---- loads (each returns a global force vector) ----
function s = kneeScrews(nodes)               % nodes around the two knee-servo screw holes (r <= 4 mm)
  s = find(hypot(nodes(:,1), nodes(:,3) + 9) <= 4 | hypot(nodes(:,1), nodes(:,3) - 20) <= 4);
end
function f = lateralTip(nodes, F)            % sideways (part -Y) force through the knee-servo screws
  s = kneeScrews(nodes);
  f = zeros(3*size(nodes,1), 1); f(3*s-1) = -F/numel(s);
end
function f = torqueAt(nodes, T, zc)          % torque about the part Y axis through (0, zc), via the screws
  rx = nodes(:,1); rz = nodes(:,3) - zc;
  s = kneeScrews(nodes); r = hypot(rx, rz);
  f = zeros(3*size(nodes,1), 1);
  k = T / sum(r(s).^2);                      % rigid-rotation distribution: f = k * (r x e_y)
  f(3*s-2) =  k*rz(s); f(3*s) = -k*rx(s);
end
function f = tabLoad(nodes, F)               % upward force spread over the tab (y < -11, z < 7)
  s = find(nodes(:,2) < -11 & nodes(:,3) < 7);
  f = zeros(3*size(nodes,1), 1); f(3*s) = F/numel(s);
end
function f = soleLoad(nodes, F)              % upward force on the lowest layer of the rocker sole
  zs = 200 - sqrt(max(0, 200^2 - nodes(:,1).^2));   % sole surface height at x
  s = find(nodes(:,3) <= zs + 1.0 & nodes(:,2) >= -10.5 & abs(nodes(:,1)) <= 40);
  f = zeros(3*size(nodes,1), 1); f(3*s) = F/numel(s);
end

%% material_fea.m  -  load and deformation of the rev L leg links in four printed materials (2026-12-04)
% User: "run structural load and deformation tests to compare the performance of abs, pla, and chopped fiber abs, and
% chopped fiber nylon". Method and functions from voxel_fea.m (SolidWorks Simulation is not licensed here): the exact
% print STL filled with 0.8 / 1.0 mm cubic voxels -> 8-node hex elements, isotropic linear-elastic, sparse solve.
% Parts: thigh 104-K (hip horn fixed, loads through the two knee-servo screws) and left shin 105-M (knee horn fixed,
% loads on the foot). Each part is meshed once; K is assembled and factorised once per material.
% LIMITS: isotropic and linear. Printed parts are weaker ACROSS layers (Z) than along them (XY), so the margin is given
% against both strengths. Stress does not depend on E in a linear isotropic model (nu only, a few %), deformation goes
% as 1/E: what separates the materials is stiffness, strength, mass, creep and heat. Material values are typical
% datasheet values for printed, 100 % infill specimens (see MATS below), NOT measured on our printer.
% Units: mm, N, MPa.  Output: results_materials/material_fea_results.txt and .csv
clc;
if ~exist('onlyParts', 'var'), onlyParts = 1:2; end      % 1 thigh, 2 shin; e.g. matlab -batch "onlyParts = 2; material_fea"
here = fileparts(mfilename('fullpath')); out = fullfile(here, 'results_materials'); if ~exist(out, 'dir'), mkdir(out); end
fid = fopen(fullfile(out, sprintf('material_fea_results_%s.txt', strjoin(string(onlyParts), '_'))), 'w'); say = @(varargin) fprintf_both(fid, varargin{:});
m = 0.483; W = m*9.81;                  % robot as rev L (model_revL: 483.2 g)
% name, E [MPa], nu, tensile XY [MPa], tensile Z (across layers) [MPa], density [g/cm3], heat deflection [C], creep
MATS = struct( ...
  'name', {'ABS', 'PLA', 'ABS-CF (Inland)', 'PA-CF (nylon CF, dry)', 'PA-CF (nylon CF, humid)'}, ...
  'E',    {2000,  3500,  3500,              6000,                    3500}, ...
  'nu',   {0.35,  0.36,  0.35,              0.36,                    0.38}, ...
  'Sxy',  {35,    55,    40,                90,                      60}, ...
  'Sz',   {20,    30,    18,                40,                      30}, ...
  'rho',  {1.04,  1.24,  1.10,              1.17,                    1.17}, ...
  'hdt',  {90,    55,    95,                150,                     120});
h = 0.8;
np = fullfile(here, '..', 'STL for printing');
parts = struct('name', {'Thigh 104-K', 'Shin 105-M (left)'}, ...
  'file', {fullfile(np, '104-K thigh linkage nut wells CF (print 2).STL'), fullfile(np, '105-M shin left nut wells CF (print 1).STL')}, ...
  'kind', {'thigh', 'shin'});
res = {};
say('Robot %.3f kg, weight W = %.2f N. Fixture: the servo horn disc (r <= 8 mm) at the link''s upper hub.\n', m, W);
for p = onlyParts
  hp = h; if strcmp(parts(p).kind, 'shin'), hp = 1.0; end
  [V, n] = voxelize(parts(p).file, hp);
  vol = nnz(V)*hp^3/1000;
  say('\n%s: %d voxels of %.1f mm (%.1f cm3)\n', parts(p).name, nnz(V), hp, vol);
  [nodes, elems] = mesh_from_voxels(V, n, hp);
  fixN = find(hypot(nodes(:,1), nodes(:,3) - 100) <= 8);
  if strcmp(parts(p).kind, 'thigh')
    lev = 100 - mean([-9.1 19.9]);           % hip axis to the knee screws' middle [mm]
    cases = {
      'A one-foot stance, 0.2 N m sideways (the 7 deg lean)', @(nd) lateralTip(nd, 0.2e3/lev), 'tilt';
      'B footfall 2W sideways (57.5 mm lever)',               @(nd) lateralTip(nd, 2*W*57.5/63), 'tilt';
      'C knee servo stall x1.5 (0.41 N m)',                   @(nd) torqueAt(nd, 0.41e3, 5.5), 'disp';
      'D side fall 5W sideways at the knee',                  @(nd) lateralTip(nd, 5*W), 'tilt'};
  else
    cases = {
      'A one-foot stance, W on the inward tab',               @(nd) tabLoad(nd, W*43.5/38), 'disp';
      'B footfall 2W on the tab (moment-matched)',            @(nd) tabLoad(nd, 2*W*43.5/38), 'disp';
      'C fall through the sole 3W',                           @(nd) soleLoad(nd, 3*W), 'disp';
      'D side fall 5W on the tab',                            @(nd) tabLoad(nd, 5*W*43.5/38), 'disp'};
  end
  F = cell(size(cases, 1), 1); for c = 1:size(cases, 1), F{c} = cases{c, 2}(nodes); end
  kneeN = kneeScrews(nodes);
  for q = 1:numel(MATS)
    M = MATS(q);
    K = assemble(elems, size(nodes,1), M.E, M.nu, hp);
    n0 = size(K,1); fixed = [3*fixN-2; 3*fixN-1; 3*fixN]; free = setdiff(1:n0, fixed); Kf = K(free, free); clear K
    try, R = chol(Kf); useChol = true;                 % direct; the shin can run out of memory here
    catch, R = []; useChol = false; Lp = ichol(Kf, struct('type', 'ict', 'droptol', 1e-3, 'diagcomp', 0.1)); end
    for c = 1:size(cases, 1)
      u = zeros(n0, 1);
      if useChol, u(free) = R \ (R.' \ F{c}(free));
      else, [u(free), fl, rr] = pcg(Kf, F{c}(free), 1e-8, 6000, Lp, Lp.'); if fl, say('  (pcg flag %d, residual %.1e)\n', fl, rr); end, end
      vm = stresses(elems, nodes, u, M.E, M.nu, hp);
      U = reshape(u, 3, []).';
      s995 = prctile(vm, 99.5); dmax = max(sqrt(sum(U.^2, 2)));
      tilt = NaN; if strcmp(cases{c,3}, 'tilt'), tilt = atand(abs(mean(U(kneeN, 2))) / lev); end
      mass = vol*M.rho;
      res(end+1, :) = {parts(p).name, cases{c,1}, M.name, M.E, dmax, tilt, s995, M.Sxy/s995, M.Sz/s995, mass}; %#ok<AGROW>
      say('  %-52s %-24s max disp %7.3f mm%s | von Mises 99.5%% %5.2f MPa | FoS XY %5.1f, Z %5.1f | %5.1f g solid\n', ...
          cases{c,1}, M.name, dmax, ternary(isnan(tilt), '', sprintf(' (knee end turned %.2f deg)', tilt)), s995, M.Sxy/s995, M.Sz/s995, mass);
    end
  end
end
T = cell2table(res, 'VariableNames', {'Part', 'LoadCase', 'Material', 'E_MPa', 'MaxDisp_mm', 'KneeTilt_deg', 'VonMises_p995_MPa', 'FoS_XY', 'FoS_Z', 'SolidMass_g'});
writetable(T, fullfile(out, sprintf('material_fea_results_%s.csv', strjoin(string(onlyParts), '_'))));
fclose(fid);
function v = ternary(c, a, b), if c, v = a; else, v = b; end, end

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

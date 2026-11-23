% fea_check_shinbar.m - validation: Ankle-Connector bar alone, knee eye fixed, pure sideways moment on the
% ankle eye; compare the voxel FEA rotation with beam theory (uses the functions in cn_voxel_fea.m via copies)
here = fileparts(mfilename('fullpath')); sa = fullfile(fileparts(here), 'stl_assembly');
src = fileread(fullfile(here, 'cn_voxel_fea.m')); k = strfind(src, '%% ---------------- functions');
fn = fullfile(tempdir, 'cnfea_funcs.m'); fid = fopen(fn, 'w'); fprintf(fid, '%s', ['function cnfea_funcs' newline 'end' newline src(k:end)]); fclose(fid);
% (functions are local to that file, so re-declare the few needed here instead)
knee = [1001.1 1315.9]; ank = [1109.0 1347.2]; uS = (ank - knee)/norm(ank - knee);
TR = stlread(fullfile(sa, 'Foot-3__Ankle-Connector-1.stl'));
P = [TR.Points(:,1) - 48, (TR.Points(:,2:3) - knee)*[-uS(2); uS(1)], (TR.Points(:,2:3) - knee)*uS.'];
run_check(P, TR.ConnectivityList, 0.8);
% full shin + foot (shell-wise voxelisation as in cn_voxel_fea), moment at the sole; rotation at the ankle eye and foot
Pa = []; Ta = [];
for nm = {'Foot-3__Ankle-Connector-1', 'Foot-3__ROBOT_FOOT_1-1', 'Foot-3__Foot_stabby_fixer-1'}
  R = stlread(fullfile(sa, [nm{1} '.stl'])); Ta = [Ta; R.ConnectivityList + size(Pa,1)]; Pa = [Pa; R.Points]; %#ok<AGROW>
end
Pa = [Pa(:,1) - 48, (Pa(:,2:3) - knee)*[-uS(2); uS(1)], (Pa(:,2:3) - knee)*uS.'];
full_check(Pa, Ta, 0.6);

function full_check(P, T, h)
  E = 1800; nu = 0.35; M = 140.4;
  [V, n] = voxShells(P, T, h); [nodes, elems] = meshv(V, n, h); K = asm(elems, size(nodes,1), E, nu, h);
  fixN = find(hypot(nodes(:,2), nodes(:,3)) <= 6.5); zs = max(nodes(:,3)); ld = find(nodes(:,3) >= zs - 1.2);
  a = [0 1 0]; c = [0 0 zs]; r = nodes(ld,:) - c; r(:,2) = 0; fd = cross(repmat(a, numel(ld), 1), r, 2);
  kk = M/sum(sum(r.^2, 2)); f = zeros(3*size(nodes,1), 1); f(3*ld-2) = kk*fd(:,1); f(3*ld) = kk*fd(:,3);
  nn = size(K,1); fixed = [3*fixN-2; 3*fixN-1; 3*fixN]; free = setdiff(1:nn, fixed); u = zeros(nn,1); u(free) = K(free,free)\f(free);
  U = reshape(u, 3, []).';
  for zr = [40 60; 95 105; 120 145]'
    s = find(nodes(:,3) > zr(1) & nodes(:,3) < zr(2)); p = polyfit(nodes(s,3), U(s,1), 1);
    fprintf('full model h %.1f: rotation in z %d..%d = %.2f deg; mean lateral disp %.2f mm\n', h, zr, rad2deg(abs(p(1))), mean(U(s,1)));
  end
  % lateral extent of the solid at a few heights (is anything bridging the bar?)
  ctr = (nodes(elems(:,1),:) + nodes(elems(:,7),:))/2;
  for z = [30 60 90 110 118]
    sl = abs(ctr(:,3) - z) < h/2; fprintf('  slice z=%d: %d voxels, x %.1f..%.1f, w %.1f..%.1f\n', z, nnz(sl), min(ctr(sl,1)), max(ctr(sl,1)), min(ctr(sl,2)), max(ctr(sl,2)));
  end
end

function [V, n] = voxShells(P, T, h)
  [Pu, ~, ic] = uniquetol(P, 1e-6, 'ByRows', true, 'DataScale', 1); T = ic(T);
  G = graph([T(:,1); T(:,2); T(:,3)], [T(:,2); T(:,3); T(:,1)]); comp = conncomp(G); fc = comp(T(:,1));
  lo = floor(min(Pu)/h)*h - h; hi = ceil(max(Pu)/h)*h + h;
  gx = lo(1)+h/2:h:hi(1); gy = lo(2)+h/2:h:hi(2); gz = lo(3)+h/2:h:hi(3); V = false(numel(gx), numel(gy), numel(gz));
  for c = unique(fc)
    Tc = T(fc == c, :); if size(Tc,1) < 4, continue; end
    [Vc, ~] = voxOnGrid(Pu, Tc, gx, gy, gz); V = V | Vc;
  end
  CC = bwconncomp(V, 6); [~, big] = max(cellfun(@numel, CC.PixelIdxList)); V(:) = false; V(CC.PixelIdxList{big}) = true;
  n.x0 = gx(1) - h/2; n.y0 = gy(1) - h/2; n.z0 = gz(1) - h/2;
end
function [V, n] = voxOnGrid(P, T, gx, gy, gz)
  V = false(numel(gx), numel(gy), numel(gz)); n = [];
  A = P(T(:,1),:); B = P(T(:,2),:); C = P(T(:,3),:);
  d = (B(:,2)-A(:,2)).*(C(:,3)-A(:,3)) - (C(:,2)-A(:,2)).*(B(:,3)-A(:,3));
  for j = 1:numel(gy), for k = 1:numel(gz)
    y = gy(j) + 1e-7; z = gz(k) + 2e-7;
    l1 = ((B(:,2)-y).*(C(:,3)-z) - (C(:,2)-y).*(B(:,3)-z))./d; l2 = ((C(:,2)-y).*(A(:,3)-z) - (A(:,2)-y).*(C(:,3)-z))./d; l3 = 1 - l1 - l2;
    hit = l1 >= 0 & l2 >= 0 & l3 >= 0 & abs(d) > 1e-12; if ~any(hit), continue; end
    xs = uniquetol(sort(l1(hit).*A(hit,1) + l2(hit).*B(hit,1) + l3(hit).*C(hit,1)), 1e-6);
    for q = 1:2:numel(xs)-1, V(gx > xs(q) & gx < xs(q+1), j, k) = true; end
  end, end
end

function run_check(P, T, h)
  E = 1800; nu = 0.35; M = 140.4;
  src = fileread(fullfile(fileparts(mfilename('fullpath')), 'cn_voxel_fea.m')); %#ok<NASGU>
  [V, n] = vox(P, T, h);
  [nodes, elems] = meshv(V, n, h);
  K = asm(elems, size(nodes,1), E, nu, h);
  fixN = find(hypot(nodes(:,2), nodes(:,3)) <= 6.5);
  ld = find(hypot(nodes(:,2), nodes(:,3) - 108.2) <= 6.5);      % ankle eye
  a = [0 1 0]; c = [0 0 108.2]; r = nodes(ld,:) - c; r(:,2) = 0; fd = cross(repmat(a, numel(ld), 1), r, 2);
  kk = M/sum(sum(r.^2, 2)); f = zeros(3*size(nodes,1), 1); f(3*ld-2) = kk*fd(:,1); f(3*ld) = kk*fd(:,3);
  nn = size(K,1); fixed = [3*fixN-2; 3*fixN-1; 3*fixN]; free = setdiff(1:nn, fixed); u = zeros(nn,1); u(free) = K(free,free)\f(free);
  U = reshape(u, 3, []).';
  s = find(nodes(:,3) > 95 & nodes(:,3) < 105); p = polyfit(nodes(s,3), U(s,1), 1);
  % beam theory along the actual section: integrate M/(E I(z)) from the fixed eye to z = 100 using voxel slices
  zz = unique(round(nodes(:,3)/h)*h); th = 0;
  ctr = (nodes(elems(:,1),:) + nodes(elems(:,7),:))/2;
  for z = 7:h:100
    sl = abs(ctr(:,3) - z) < h/2; if ~any(sl), continue; end
    x = ctr(sl,1); A = nnz(sl)*h^2; xc = mean(x); I = sum((x - xc).^2)*h^2 + nnz(sl)*h^4/12;
    th = th + M*h/(E*I);
  end
  fprintf('h = %.2f mm: %d voxels, %.2f cm3 | FEA rotation %.2f deg, beam theory on the same voxel sections %.2f deg\n', ...
    h, nnz(V), nnz(V)*h^3/1000, rad2deg(abs(p(1))), rad2deg(th));
end

function [V, n] = vox(P, T, h)
  lo = floor(min(P)/h)*h - h; hi = ceil(max(P)/h)*h + h;
  gx = lo(1)+h/2:h:hi(1); gy = lo(2)+h/2:h:hi(2); gz = lo(3)+h/2:h:hi(3);
  V = false(numel(gx), numel(gy), numel(gz));
  A = P(T(:,1),:); B = P(T(:,2),:); C = P(T(:,3),:);
  d = (B(:,2)-A(:,2)).*(C(:,3)-A(:,3)) - (C(:,2)-A(:,2)).*(B(:,3)-A(:,3));
  for j = 1:numel(gy), for k = 1:numel(gz)
    y = gy(j) + 1e-7; z = gz(k) + 2e-7;
    l1 = ((B(:,2)-y).*(C(:,3)-z) - (C(:,2)-y).*(B(:,3)-z))./d; l2 = ((C(:,2)-y).*(A(:,3)-z) - (A(:,2)-y).*(C(:,3)-z))./d; l3 = 1 - l1 - l2;
    hit = l1 >= 0 & l2 >= 0 & l3 >= 0 & abs(d) > 1e-12; if ~any(hit), continue; end
    xs = uniquetol(sort(l1(hit).*A(hit,1) + l2(hit).*B(hit,1) + l3(hit).*C(hit,1)), 1e-6);
    for q = 1:2:numel(xs)-1, V(gx > xs(q) & gx < xs(q+1), j, k) = true; end
  end, end
  CC = bwconncomp(V, 6); [~, big] = max(cellfun(@numel, CC.PixelIdxList)); V(:) = false; V(CC.PixelIdxList{big}) = true;
  n.x0 = gx(1) - h/2; n.y0 = gy(1) - h/2; n.z0 = gz(1) - h/2;
end
function [nodes, elems] = meshv(V, n, h)
  [nx, ny, nz] = size(V); [I, J, K] = ind2sub(size(V), find(V));
  off = [0 0 0; 1 0 0; 1 1 0; 0 1 0; 0 0 1; 1 0 1; 1 1 1; 0 1 1]; corners = zeros(numel(I), 8);
  for c = 1:8, corners(:, c) = sub2ind([nx+1, ny+1, nz+1], I + off(c,1), J + off(c,2), K + off(c,3)); end
  [u, ~, map] = unique(corners(:)); elems = reshape(map, [], 8);
  [a, b, cc] = ind2sub([nx+1, ny+1, nz+1], u); nodes = [n.x0 + (a-1)*h, n.y0 + (b-1)*h, n.z0 + (cc-1)*h];
end
function K = asm(elems, nn, E, nu, h)
  D = E/((1+nu)*(1-2*nu)) * [1-nu nu nu 0 0 0; nu 1-nu nu 0 0 0; nu nu 1-nu 0 0 0; 0 0 0 (1-2*nu)/2 0 0; 0 0 0 0 (1-2*nu)/2 0; 0 0 0 0 0 (1-2*nu)/2];
  xi = [-1 1 1 -1 -1 1 1 -1; -1 -1 1 1 -1 -1 1 1; -1 -1 -1 -1 1 1 1 1].'; g = [-1 1]/sqrt(3); Ke = zeros(24);
  for a = g, for b = g, for c = g
    dN = 1/8 * [xi(:,1).*(1+xi(:,2)*b).*(1+xi(:,3)*c), xi(:,2).*(1+xi(:,1)*a).*(1+xi(:,3)*c), xi(:,3).*(1+xi(:,1)*a).*(1+xi(:,2)*b)] * (2/h);
    B = zeros(6, 24); for i = 1:8, B(:, 3*i-2:3*i) = [dN(i,1) 0 0; 0 dN(i,2) 0; 0 0 dN(i,3); dN(i,2) dN(i,1) 0; 0 dN(i,3) dN(i,2); dN(i,3) 0 dN(i,1)]; end
    Ke = Ke + B.'*D*B*(h/2)^3;
  end, end, end
  dof = zeros(size(elems,1), 24); for i = 1:8, dof(:, 3*i-2:3*i) = 3*elems(:,i) - [2 1 0]; end
  iK = kron(dof, ones(24,1)).'; jK = kron(dof, ones(1,24)).'; sK = repmat(Ke(:), 1, size(elems,1));
  K = sparse(iK(:), jK(:), sK(:), 3*nn, 3*nn); K = (K + K.')/2;
end

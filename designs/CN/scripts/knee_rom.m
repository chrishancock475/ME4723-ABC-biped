% knee_rom.m - knee range-of-motion clash check: CN shin bar stable vs Thigh stable, rotating the shin about the knee axle
d = fileparts(fileparts(mfilename('fullpath'))); sa = fullfile(d, 'stl_stable_assembly'); h = 0.4;
knee = [1001.1 1315.9]; hip = [933.9 1379.2]; u1 = (knee - hip)/norm(knee - hip); uS = [0.96040 0.27860];
q1cad = atan2(-u1(2), u1(1)); q2cad = atan2(-uS(2), uS(1)) - q1cad;     % + = forward, (y down, z back)
T = stlread(fullfile(sa, 'Thigh_stable-2.stl')); S = stlread(fullfile(sa, 'CN_shin_bar_stable-1.stl'));
VT = vox(T.Points, T.ConnectivityList, h); VS = vox(S.Points, S.ConnectivityList, h);
fprintf('thigh %.2f cm3, shin bar %.2f cm3 (voxel %.1f mm)\n', VT.n*h^3/1000, VS.n*h^3/1000, h);
fprintf('knee angle q2 (0 = straight, - = folded back): overlap volume\n');
for q2 = -90:5:20
  a = -(deg2rad(q2) - q2cad);                         % rotation of the shin relative to its CAD pose (as in the viewer)
  P = VS.c; y = P(:,2) - knee(1); z = P(:,3) - knee(2);
  Q = [P(:,1), knee(1) + y*cos(a) - z*sin(a), knee(2) + y*sin(a) + z*cos(a)];
  ix = round((Q - VT.o)/h) + 1; ok = all(ix >= 1, 2) & all(ix <= size(VT.V), 2);
  hit = false(size(ok)); hit(ok) = VT.V(sub2ind(size(VT.V), ix(ok,1), ix(ok,2), ix(ok,3)));
  fprintf('  q2 = %4d deg: %.3f cm3\n', q2, nnz(hit)*h^3/1000);
end
function R = vox(P, T, h)
  [Pu, ~, ic] = uniquetol(P, 1e-6, 'ByRows', true, 'DataScale', 1); T = ic(T);
  G = graph([T(:,1); T(:,2); T(:,3)], [T(:,2); T(:,3); T(:,1)]); comp = conncomp(G); fc = comp(T(:,1));
  lo = floor(min(Pu)/h)*h - h; hi = ceil(max(Pu)/h)*h + h;
  gx = lo(1):h:hi(1); gy = lo(2):h:hi(2); gz = lo(3):h:hi(3); V = false(numel(gx), numel(gy), numel(gz));
  for c = unique(fc)
    Tc = T(fc == c, :); if size(Tc,1) < 4, continue; end
    A = Pu(Tc(:,1),:); B = Pu(Tc(:,2),:); C = Pu(Tc(:,3),:);
    dd = (B(:,2)-A(:,2)).*(C(:,3)-A(:,3)) - (C(:,2)-A(:,2)).*(B(:,3)-A(:,3));
    for j = 1:numel(gy), for k = 1:numel(gz)
      y = gy(j) + 1e-7; z = gz(k) + 2e-7;
      l1 = ((B(:,2)-y).*(C(:,3)-z) - (C(:,2)-y).*(B(:,3)-z))./dd; l2 = ((C(:,2)-y).*(A(:,3)-z) - (A(:,2)-y).*(C(:,3)-z))./dd; l3 = 1 - l1 - l2;
      hit = l1 >= 0 & l2 >= 0 & l3 >= 0 & abs(dd) > 1e-12; if ~any(hit), continue; end
      xs = uniquetol(sort(l1(hit).*A(hit,1) + l2(hit).*B(hit,1) + l3(hit).*C(hit,1)), 1e-6);
      for q = 1:2:numel(xs)-1, V(gx > xs(q) & gx < xs(q+1), j, k) = true; end
    end, end
  end
  [I, J, K] = ind2sub(size(V), find(V)); R.V = V; R.o = lo; R.c = [gx(I).' gy(J).' gz(K).']; R.n = nnz(V);
end

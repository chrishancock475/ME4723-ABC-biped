% thigh_bodies.m - split the Thigh-2 mesh into closed shells (one per solid body), report each in the thigh frame
d = 'C:\Users\drago\Documents\ME4723 Biped Analysis\designs\CN';
TR = stlread(fullfile(d, 'stl_assembly', 'Thigh-2.stl'));
hip = [933.9 1379.2]; knee = [1001.1 1315.9]; L1 = norm(knee - hip); u = (knee - hip)/L1; n = [-u(2) u(1)];
[Pu, ~, ic] = uniquetol(TR.Points, 1e-6, 'ByRows', true, 'DataScale', 1); T = ic(TR.ConnectivityList);
G = graph([T(:,1); T(:,2); T(:,3)], [T(:,2); T(:,3); T(:,1)]); comp = conncomp(G);
fc = comp(T(:,1));
f = figure('Position', [50 50 1200 600], 'Color', 'w', 'Visible', 'off'); C = lines(max(fc));
for c = 1:max(fc)
  Tc = T(fc == c, :); Q = Pu; s = (Q(:,2:3) - hip)*u.'; w = (Q(:,2:3) - hip)*n.';
  a = Pu(Tc(:,1),:); b = Pu(Tc(:,2),:); cc = Pu(Tc(:,3),:); vol = abs(sum(dot(a, cross(b, cc, 2), 2))/6)/1000;
  idx = unique(Tc(:));
  vv = dot(a, cross(b, cc, 2), 2)/6; cen = sum(vv.*(a + b + cc)/4, 1)/sum(vv);
  fprintf('   centroid: s %.1f  w %.1f  x %.1f\n', (cen(2:3) - hip)*u.', (cen(2:3) - hip)*n.', cen(1));
  fprintf('shell %d: %d tris, vol %.2f cm3 | s %.1f..%.1f  w %.1f..%.1f  x %.1f..%.1f\n', c, size(Tc,1), vol, ...
    min(s(idx)), max(s(idx)), min(w(idx)), max(w(idx)), min(Q(idx,1)), max(Q(idx,1)));
  subplot(1,2,1); hold on; patch('Faces', Tc, 'Vertices', [w s Q(:,1)], 'FaceColor', C(c,:), 'EdgeColor', 'none', 'FaceAlpha', 0.5);
  subplot(1,2,2); hold on; patch('Faces', Tc, 'Vertices', [Q(:,1) s w], 'FaceColor', C(c,:), 'EdgeColor', 'none', 'FaceAlpha', 0.5);
end
subplot(1,2,1); axis equal; set(gca, 'YDir', 'reverse'); xlabel('w'); ylabel('s'); grid on; title('side');
subplot(1,2,2); axis equal; set(gca, 'YDir', 'reverse'); xlabel('x lateral'); ylabel('s'); grid on; title('front');
exportgraphics(f, fullfile(d, 'inspection', 'thigh_bodies.png'), 'Resolution', 100);

% render_asm.m - draw CN's assembly from the per-component STLs (assembly coordinates, mm)
d = 'C:\Users\drago\Documents\ME4723 Biped Analysis\designs\CN';
fs = dir(fullfile(d, 'stl_assembly', '*.stl'));
cols = lines(numel(fs));
f = figure('Position', [50 50 1500 600], 'Color', 'w', 'Visible', 'off');
views = {[0 0], [90 0], [0 90], [-37.5 30]}; ttl = {'view along -Y? (az0 el0: X-Z)', 'az90 (Y-Z)', 'top (X-Y)', 'iso'};
for v = 1:4
  subplot(1, 4, v); hold on;
  for i = 1:numel(fs)
    TR = stlread(fullfile(fs(i).folder, fs(i).name));
    patch('Faces', TR.ConnectivityList, 'Vertices', TR.Points, 'FaceColor', cols(i,:), 'EdgeColor', 'none', 'FaceAlpha', 0.8);
    if v == 1
      p = TR.Points; fprintf('%-38s min (%7.1f %7.1f %7.1f) max (%7.1f %7.1f %7.1f)\n', fs(i).name, min(p), max(p));
    end
  end
  axis equal; view(views{v}); camlight; lighting gouraud; xlabel x; ylabel y; zlabel z; title(ttl{v}); grid on;
end
exportgraphics(f, fullfile(d, 'inspection', 'asm_render.png'), 'Resolution', 110);

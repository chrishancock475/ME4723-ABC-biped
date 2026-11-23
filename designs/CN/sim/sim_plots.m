% sim_plots.m - figure of the physics-simulated walking attempt (slow stop-and-go gait, open loop)
here = fileparts(mfilename('fullpath')); out = fullfile(here, 'results'); if ~exist(out, 'dir'), mkdir(out); end
o = cn_physics_sim(struct('T', 6, 'mode', 'walk', 'plan', 'results_rocker_slowA', 'imu', false, 'logEvery', 50));
L = o.log; G = load(fullfile(fileparts(here), 'analysis', 'results_rocker_slowA', 'loads.mat')); Ts = G.G.Tss + G.G.Tds; settle = 0.6;
C = [0 114 178; 213 94 0; 0 158 115; 120 120 120]/255;
f = figure('Position', [100 100 900 620], 'Color', 'w', 'Visible', 'off');
ax1 = subplot(2,1,1); hold on;
shade(ax1, settle, Ts, G.G.Tds, L.t(end), [-45 50]);
plot(L.t, L.rpy(:,2), 'Color', C(1,:), 'LineWidth', 1.5); plot(L.t, L.rpy(:,1), 'Color', C(2,:), 'LineWidth', 1.5); plot(L.t, L.rpy(:,3), 'Color', C(3,:), 'LineWidth', 1.5);
yline(12.9, ':', 'rocker run-out 12.9\circ', 'Color', [.4 .4 .4]); yline(-12.9, ':', 'Color', [.4 .4 .4]);
ylabel('Torso angle [deg]'); legend({'pitch', 'roll (sideways)', 'yaw (turn)'}, 'Location', 'northwest'); grid on; ylim([-45 50]);
title(sprintf('Physics sim: slow stop-and-go walk (3.2 s/step), open-loop joint playback - falls at %.1f s', o.tFall));
ax2 = subplot(2,1,2); hold on;
shade(ax2, settle, Ts, G.G.Tds, L.t(end), [0 3.5]);
plot(L.t, L.Fn(:,1), 'Color', C(1,:), 'LineWidth', 1.5); plot(L.t, L.Fn(:,2), 'Color', C(2,:), 'LineWidth', 1.5);
plot(L.t, L.tabUse(:,1), '--', 'Color', C(1,:)); plot(L.t, L.tabUse(:,2), '--', 'Color', C(2,:));
ylabel('Foot load [N]'); xlabel('Time [s]'); grid on; ylim([0 3.5]);
legend({'left foot', 'right foot', 'left tab', 'right tab'}, 'Location', 'northwest');
text(2.45, 3.2, 'standing on the left tab alone', 'FontSize', 9);
exportgraphics(f, fullfile(out, 'sim_walk_slow_open_loop.png'), 'Resolution', 150);

function shade(ax, settle, Ts, Tds, tEnd, yl)
  % grey = double support, white = single support (planned timing)
  for s = 0:10
    t0 = settle + s*Ts; if t0 > tEnd, break; end
    patch(ax, [t0 t0+Tds t0+Tds t0], [yl(1) yl(1) yl(2) yl(2)], [.9 .9 .9], 'EdgeColor', 'none', 'HandleVisibility', 'off');
  end
end

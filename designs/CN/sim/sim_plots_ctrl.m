% sim_plots_ctrl.m - figure of the closed-loop (sensor-triggered) walk, from results\walk_nominal.mat (run_walk_case)
here = fileparts(mfilename('fullpath')); out = fullfile(here, 'results');
S = load(fullfile(out, 'walk_nominal.mat')); L = S.L;
C = [0 114 178; 213 94 0; 0 158 115; 120 120 120]/255;
f = figure('Position', [100 100 900 820], 'Color', 'w', 'Visible', 'off');
subplot(3,1,1); hold on;
plot(L.t, L.rpy(:,2), 'Color', C(1,:), 'LineWidth', 1.2); plot(L.t, rad2deg(L.thEq), '--', 'Color', C(4,:), 'LineWidth', 1);
plot(L.t, L.rpy(:,1), 'Color', C(2,:), 'LineWidth', 1.2);
ylabel('Torso angle [deg]'); legend({'pitch (measured)', 'planned counterweight tilt', 'roll (sideways)'}, 'Location', 'southwest'); grid on;
title(sprintf('Physics sim: sensor-triggered walk, %d steps, %.0f mm in %.0f s, no fall', S.st, 1e3*L.pb(end,1), L.t(end)));
subplot(3,1,2); hold on;
plot(L.t, L.Fn(:,1), 'Color', C(1,:), 'LineWidth', 1.2); plot(L.t, L.Fn(:,2), 'Color', C(2,:), 'LineWidth', 1.2);
ylabel('Foot load [N]'); grid on; legend({'left foot', 'right foot'}, 'Location', 'northwest'); ylim([0 3.5]);
subplot(3,1,3); hold on;
plot(L.t, 1e3*L.pb(:,1), 'Color', C(1,:), 'LineWidth', 1.2); plot(L.t, 1e3*L.pb(:,2), 'Color', C(2,:), 'LineWidth', 1.2);
yyaxis right; plot(L.t, L.rpy(:,3), 'Color', C(3,:), 'LineWidth', 1.2); ylabel('Yaw (heading) [deg]'); ax = gca; ax.YColor = C(3,:);
yyaxis left; ylabel('Hip position [mm]'); xlabel('Time [s]'); grid on;
legend({'forward x', 'sideways y', 'yaw'}, 'Location', 'northwest');
exportgraphics(f, fullfile(out, 'sim_walk_ctrl.png'), 'Resolution', 150);

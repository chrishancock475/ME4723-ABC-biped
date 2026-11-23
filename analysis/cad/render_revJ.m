function render_revJ()
% RENDER_REVJ  Pictures of the full-hardware assembly (rev J) from per-component STLs in assembly coordinates
% (export_revJ_stls.ps1): the whole robot, close-ups of the joints and board screws, and the rest pose.
% Colours: printed parts orange, servos blue, servo horns white, screws and nuts dark grey, boards green, battery holder grey.
here = fileparts(mfilename('fullpath')); out = fullfile(here, 'renders_revJ');
A = loadSet(fullfile(out, 'stl_revJ')); B = loadSet(fullfile(out, 'stl_revJ_rest'));
iso = [-1 0.75 1.2];        % camera directions in assembly axes (X lateral, Y up, Z fore-aft)
shoot(A, iso, [], 'revJ_isometric.png', 'Rev J with every screw and nut (legs straight down)');
shoot(A, [0 0.05 1], [], 'revJ_front.png', 'Rev J, front');
shoot(A, [1 0.05 0], [], 'revJ_side.png', 'Rev J, side');
shoot(A, [-1 0.35 0.5], [612 662; 885 935; 1272 1334], 'revJ_left_hip_joint.png', 'Hip joint: horn on the servo spline, 2 x M2x8 + nuts, horn screw; hip servo tab M2x10 + nuts');
shoot(A, [1 0.3 0.6], [598 662; 785 845; 1276 1326], 'revJ_left_knee_joint.png', 'Knee joint: horn in the shin pocket, M2x8 + nuts; knee servo tabs M2x10 + nuts on the thigh');
shoot(A, [0 1 0], [640 736; 860 900; 1270 1336], 'revJ_boards_top.png', 'Motor Carrier: 4 x M2.5x16 from the top');
shoot(A, [0 -1 0], [640 736; 840 880; 1270 1336], 'revJ_chassis_bottom.png', 'Under the floor: M2.5 nuts, bracket M3 screws');
shoot(B, [1 0.05 0], [], 'revJ_rest_pose_side.png', 'Rest pose: legs straight, hips +-7.5 deg (feet tabs 10 mm apart)');
shoot(B, [0 0.05 1], [], 'revJ_rest_pose_front.png', 'Rest pose, front');
shoot(B, iso, [], 'revJ_rest_pose_isometric.png', 'Rest pose');
fprintf('renders in %s\n', out);

  function shoot(S, vw, lim, file, ttl)
    f = figure('Visible', 'off', 'Color', 'w', 'Position', [100 100 1100 900]); ax = axes(f); hold(ax, 'on');
    for k = 1:numel(S)
      patch(ax, 'Faces', S(k).F, 'Vertices', S(k).V, 'FaceColor', S(k).c, 'EdgeColor', 'none', 'FaceLighting', 'gouraud', ...
            'AmbientStrength', 0.45, 'DiffuseStrength', 0.7, 'SpecularStrength', 0.15);
    end
    axis(ax, 'equal'); axis(ax, 'off');
    if ~isempty(lim), xlim(ax, lim(1, :)); ylim(ax, lim(2, :)); zlim(ax, lim(3, :)); end
    view(ax, vw); camproj(ax, 'orthographic');
    if abs(vw(2)) > 0.99*norm(vw), camup(ax, [0 0 1]); else, camup(ax, [0 1 0]); end
    camlight(ax, 'headlight'); camlight(ax, 30, 40); title(ax, ttl, 'FontSize', 13, 'FontWeight', 'normal');
    exportgraphics(f, fullfile(out, file), 'Resolution', 110); close(f);
  end
end

function S = loadSet(dir)
  L = dir_(dir); S = struct('F', {}, 'V', {}, 'c', {});
  for i = 1:numel(L)
    n = L(i).name; tr = stlread(fullfile(dir, n));
    S(end + 1) = struct('F', tr.ConnectivityList, 'V', tr.Points, 'c', colourOf(n)); %#ok<AGROW>
  end
end
function L = dir_(d), L = dir(fullfile(d, '*.STL')); end
function c = colourOf(n)
  if contains(n, 'ServoMotor'), c = [0.25 0.45 0.85];
  elseif contains(n, 'servo horn') && ~contains(n, 'screw'), c = [0.97 0.97 0.97];
  elseif ~isempty(regexp(n, ' 20[1-9]-A ', 'once')), c = [0.2 0.2 0.22];
  elseif contains(n, 'Arduino'), c = [0.1 0.55 0.45];
  elseif contains(n, 'XT30'), c = [0.85 0.75 0.1];
  elseif contains(n, '103-C'), c = [0.6 0.6 0.6];
  else, c = [0.95 0.55 0.2];
  end
end

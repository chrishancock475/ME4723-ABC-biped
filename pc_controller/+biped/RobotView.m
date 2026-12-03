classdef RobotView < handle
    % ROBOTVIEW  2D picture of the robot from its own sensors: the IMU's pitch and roll and the four joint angles.
    %   v = biped.RobotView(parent)            builds a side view and a front view in a uigridlayout / tab
    %   v.update(pitch, roll, q, src)          pitch, roll [deg]; q = [lh lk rh rk] team joint angles [deg]; src: text
    %   s = biped.RobotView.solve(pitch, roll, q)   the forward kinematics alone (no drawing)
    %   [qh, qk, ok] = biped.RobotView.ik(x, y)     joint angles that put the end of the shin at (x forward, y up) [mm]
    %
    % Three sources (the drop-down at the top; v.setMode):
    %   "live"     the connected robot: its IMU and its commanded joint angles (the app calls update)
    %   "plan"     a gait plan played back (viewer_data.json of analysis/make_balanced_gait.m). Nothing is sent to the robot.
    %   "sandbox"  joint angles and tilt set by hand, with the foot positions read out. Nothing is sent to the robot.
    %
    % Forward kinematics as analysis/foot_contact_fk.py (2026-12-02), which was checked against the simulation's true
    % foot loads (it agrees 95 to 99 % of the time; it calls a touch-down late rather than early):
    %   thigh 100 mm, shin 100 mm, sole R 200 mm centred 200 mm up the shin line, sole arc -46.6 .. +46.6 mm (+ = toe);
    %   q hip and q hip + q knee are the thigh's and the shin's angles from the torso's down axis, + = far end forward;
    %   pitch + = torso top forward; roll - = right side down. On one leg the torso sags toward the lifted side, so that
    %   side's hip is lower by ROLL_LEVER x sin(roll). The lower foot stands on the floor; the other foot's height above
    %   the floor is its clearance, and under ON_MM it counts as on the ground.
    % Geometry only: commanded angles, rigid links, no joint play (1 deg of play at a hip moves a foot about 3 mm).
    %
    % The foot tab (2026-12-03): each sole carries an inward tab, the only part of the foot under the robot's midline.
    % On one foot the robot can only balance sideways while the contact is on that tab, so the picture marks the tab on
    % each sole and the text gives the contact's distance to the tab's two ends (the margin).
    properties (Constant)
        LTH = 100; LSH = 100; R = 200          % thigh, shin, sole radius [mm]
        SOLE = [-46.6 46.6]                    % sole arc [mm along the sole, + = toe]
        S0 = 1.68                              % [mm] the sole's zero point is this far toward the toe from where the shin line (joint
                                               % angles 0) meets the sole: the sole's centre line is 0.48 deg off the CAD shin line
                                               % (physics_tipover_sim.m q2cad). With it the contact is in the gait planner's own
                                               % coordinate, the one the tab ends -22.9 .. +18.7 are given in.
        ROLL_LEVER = 60                        % [mm] fitted to the simulation (foot_contact_fk.py --lever)
        ON_MM = 3                              % clearance under which a foot counts as on the ground [mm]
        HIP_Y = 58                             % hip (thigh centre) from the midline [mm], front view
        TORSO = [-38 38 -22 88]                % torso box in the side view: [back front below above] the hip axis [mm]
        COL_L = [0.85 0.33 0.10]; COL_R = [0.00 0.45 0.74]      % left leg, right leg
        % foot tabs [mm along the sole]: the shins on the robot, and the shins designed with the tab 4 mm toward the heel
        TABS = struct('name', {"Shins on the robot (105-J / 111-A): tab -22.9 .. +18.7 mm", "Shins 105-L / 111-B: tab 4 mm to the heel, -26.9 .. +14.7 mm"}, ...
                      'tab', {[-22.9 18.7], [-26.9 14.7]})
        DEFAULT_PLAN = "results_bal_Bd48"      % folder in analysis/ with the gait on the robot (2026-12-02)
    end
    properties
        AxSide; AxFront; Lbl
        Tab = [-22.9 18.7]                     % the foot tab drawn and used for the margins [mm along the sole]
    end
    properties (SetAccess = private)
        Mode = "live"
        Plan = []                              % struct: name, t, q (n x 4), pitch, supp, Tc
        PlanT = 0                              % time in the plan [s]
        Playing = false
        Last = []                              % the pose drawn last (solve's output, with margin fields)
        C = struct()                           % the controls
    end
    properties (Access = private)
        h = struct()
        tmr = []
        tPlay = []
    end

    methods (Static)
        function s = solve(pitch, roll, q, stance)
            % S = SOLVE(PITCH, ROLL, Q): side-view points [mm] (x forward, y up, floor at y = 0) and foot states.
            %   SOLVE(..., STANCE): 1 / 2 = the left / right foot is the one standing on the floor, whatever the geometry
            %   says (a gait plan names its standing foot; the other may then be drawn a little under the floor). 0 = lowest.
            %   s.hip(k, :), s.knee(k, :), s.ankle(k, :), s.sole{k} (n x 2), s.clear(k) [mm], s.on(k), s.contact(k) [mm on
            %   the sole of foot k's lowest point, + = toe], s.hipH [mm]; k = 1 left, 2 right.
            d2r = pi/180; th = pitch*d2r;
            g = (linspace(biped.RobotView.SOLE(1), biped.RobotView.SOLE(2), 61) + biped.RobotView.S0)/biped.RobotView.R;   % angle from the shin line
            rel = cell(1, 2); depth = zeros(1, 2); cont = zeros(1, 2);
            for k = 1:2
                a = q(2*k - 1)*d2r - th; b = (q(2*k - 1) + q(2*k))*d2r - th;     % thigh and shin from the vertical
                kn = biped.RobotView.LTH*[sin(a), -cos(a)];
                c = kn + (biped.RobotView.LSH - biped.RobotView.R)*[sin(b), -cos(b)];                      % centre of the sole's circle
                so = c + biped.RobotView.R*[sin(b + g'), -cos(b + g')];
                rel{k} = struct('knee', kn, 'ankle', kn + biped.RobotView.LSH*[sin(b), -cos(b)], 'sole', so, 'c', c, 'b', b);
                [ymin, i] = min(so(:, 2)); depth(k) = -ymin; cont(k) = g(i)*biped.RobotView.R - biped.RobotView.S0;
                if i > 1 && i < 61, cont(k) = -b*biped.RobotView.R - biped.RobotView.S0; depth(k) = biped.RobotView.R - c(2); end   % exact: the point under the centre
            end
            sag = biped.RobotView.ROLL_LEVER/2*sin(roll*d2r)*[1 -1];                         % roll -: the right hip is lower
            dAdj = depth + sag; H = max(dAdj); forced = nargin > 3 && any(stance == [1 2]);
            if forced, H = dAdj(stance); end
            on = (H - dAdj) < biped.RobotView.ON_MM; if forced, on = (1:2) == stance; end
            s = struct('hipH', H, 'clear', H - dAdj, 'on', on, 'contact', cont, 'pitch', pitch, 'roll', roll);
            s.hip = zeros(2, 2); s.knee = zeros(2, 2); s.ankle = zeros(2, 2); s.sole = cell(1, 2); s.centre = zeros(2, 2); s.shin = zeros(1, 2);
            for k = 1:2
                hp = [0, H - sag(k)];
                s.hip(k, :) = hp; s.knee(k, :) = hp + rel{k}.knee; s.ankle(k, :) = hp + rel{k}.ankle; s.sole{k} = hp + rel{k}.sole;
                s.centre(k, :) = hp + rel{k}.c; s.shin(k) = rel{k}.b;
            end
            % where each foot's end of the shin is from its own hip, in the torso's frame (x forward, y up): the leg alone
            s.foot = zeros(2, 2);
            for k = 1:2
                a = q(2*k - 1)*d2r; b = (q(2*k - 1) + q(2*k))*d2r;
                s.foot(k, :) = [biped.RobotView.LTH*sin(a) + biped.RobotView.LSH*sin(b), -biped.RobotView.LTH*cos(a) - biped.RobotView.LSH*cos(b)];
            end
            % torso box, turned by the pitch about the hip axis (drawn at the mean hip height)
            T = biped.RobotView.TORSO; box = [T(1) T(3); T(2) T(3); T(2) T(4); T(1) T(4); T(1) T(3)];
            Rm = [cos(th) sin(th); -sin(th) cos(th)];                          % top forward for pitch +
            s.torso = box*Rm + [0, H];
            s.nose = [T(2) 60; T(2) + 16 60]*Rm + [0, H];                     % small mark on the front face
        end

        function [qh, qk, ok] = ik(x, y)
            % joint angles [deg] that put the end of the shin at (x forward, y up) from the hip [mm], knee as this
            % robot's (shin swung back, qk <= 0). ok = false when the point is out of reach (as docs/curriculum leg_ik).
            L1 = biped.RobotView.LTH; L2 = biped.RobotView.LSH;
            c = (x^2 + y^2 - L1^2 - L2^2)/(2*L1*L2); qh = NaN; qk = NaN; ok = abs(c) <= 1;
            if ~ok, return, end
            k = -acos(c); qk = k*180/pi;
            qh = (atan2(x, -y) - atan2(L2*sin(k), L1 + L2*cos(k)))*180/pi;
        end

        function P = loadPlan(file)
            % a gait plan: viewer_data.json written by analysis/make_balanced_gait.m (columns t, supp, qLh .. qRk, pitch_deg)
            d = jsondecode(fileread(file)); cols = string(d.cols); D = d.data;
            if iscell(D), D = cell2mat(cellfun(@(r) r(:)', D, 'UniformOutput', false)); end
            col = @(n) D(:, cols == n);
            P = struct('t', col("t"), 'q', [col("qLh") col("qLk") col("qRh") col("qRk")], 'supp', col("supp"), 'pitch', zeros(size(D, 1), 1));
            if any(cols == "pitch_deg"), P.pitch = col("pitch_deg"); end
            assert(size(P.q, 2) == 4 && numel(P.t) > 2, 'not a gait plan: columns t, qLh, qLk, qRh, qRk are needed');
            P.Tc = P.t(end) + (P.t(end) - P.t(end - 1)); P.step = NaN;
            if isfield(d, 'params') && isfield(d.params, 'step'), P.step = 1000*d.params.step; end
            [~, P.name] = fileparts(fileparts(file));
        end
    end

    methods
        function v = RobotView(parent)
            g = uigridlayout(parent, [4 2]); g.RowHeight = {26, 26, '1x', 84}; g.ColumnWidth = {'1.6x', '1x'}; g.Padding = [6 4 6 4]; g.RowSpacing = 4;
            v.buildControls(g);
            v.AxSide = uiaxes(g); v.AxSide.Layout.Row = 3; v.AxSide.Layout.Column = 1;
            v.AxFront = uiaxes(g); v.AxFront.Layout.Row = 3; v.AxFront.Layout.Column = 2;
            v.Lbl = uilabel(g, 'Text', 'no data yet: connect to the robot', 'FontSize', 12, 'VerticalAlignment', 'top', 'WordWrap', 'on');
            v.Lbl.Layout.Row = 4; v.Lbl.Layout.Column = [1 2];
            for ax = [v.AxSide v.AxFront]
                hold(ax, 'on'); axis(ax, 'equal'); grid(ax, 'on'); ax.Toolbar.Visible = 'off'; disableDefaultInteractivity(ax);
                ylim(ax, [-25 320]); ylabel(ax, 'height [mm]');
            end
            xlim(v.AxSide, [-190 190]); xlim(v.AxFront, [-130 130]);
            title(v.AxSide, 'Side view  (front of the robot to the right)'); xlabel(v.AxSide, 'forward [mm]');
            title(v.AxFront, 'Front view  (looking at the robot''s front)'); xlabel(v.AxFront, 'robot''s right  <-   [mm]   ->  robot''s left');
            col = {biped.RobotView.COL_L, biped.RobotView.COL_R}; nm = {'left leg', 'right leg'};
            for ax = [v.AxSide v.AxFront], patch(ax, [-400 400 400 -400], [0 0 -25 -25], [0.80 0.80 0.80], 'EdgeColor', 'none', 'HandleVisibility', 'off'); end
            v.h.torso = patch(v.AxSide, NaN, NaN, [0.75 0.75 0.78], 'EdgeColor', [0.2 0.2 0.2], 'LineWidth', 1.2, 'FaceAlpha', 0.7, 'HandleVisibility', 'off');
            v.h.nose = plot(v.AxSide, NaN, NaN, 'k-', 'LineWidth', 3, 'HandleVisibility', 'off');
            for k = [2 1]                                   % right leg first: the left leg is the near one in this view
                v.h.sole(k) = plot(v.AxSide, NaN, NaN, '-', 'Color', col{k}, 'LineWidth', 6, 'HandleVisibility', 'off');
                v.h.tab(k) = plot(v.AxSide, NaN, NaN, '-', 'Color', [0.1 0.1 0.1], 'LineWidth', 2.5, 'DisplayName', 'foot tab');
                v.h.leg(k) = plot(v.AxSide, NaN, NaN, '-o', 'Color', col{k}, 'LineWidth', 4, 'MarkerSize', 7, 'MarkerFaceColor', 'w', 'DisplayName', nm{k});
                v.h.touch(k) = plot(v.AxSide, NaN, NaN, 'v', 'Color', 'k', 'MarkerFaceColor', col{k}, 'MarkerSize', 9, 'HandleVisibility', 'off');
            end
            legend(v.AxSide, [v.h.leg(1) v.h.leg(2) v.h.tab(1)], 'Location', 'northwest');
            v.h.ftorso = patch(v.AxFront, NaN, NaN, [0.75 0.75 0.78], 'EdgeColor', [0.2 0.2 0.2], 'LineWidth', 1.2, 'FaceAlpha', 0.7);
            for k = 1:2
                v.h.fleg(k) = plot(v.AxFront, NaN, NaN, '-', 'Color', col{k}, 'LineWidth', 4);
                v.h.ffoot(k) = plot(v.AxFront, NaN, NaN, '-', 'Color', col{k}, 'LineWidth', 6);
            end
            v.setMode("live");
        end

        function delete(v)
            if ~isempty(v.tmr) && isvalid(v.tmr), stop(v.tmr); delete(v.tmr); end
        end

        function tf = isLive(v), tf = v.Mode == "live"; end

        % ---------------------------------------------------------------- sources
        function setMode(v, m)
            % "live" (the robot), "plan" (a gait plan played back) or "sandbox" (angles set by hand)
            m = string(m); assert(any(m == ["live" "plan" "sandbox"]));
            v.pause(); v.Mode = m; modes = ["live" "plan" "sandbox"];
            v.C.Source.Value = v.C.Source.Items{modes == m};
            for k = 1:3, for r = 1:2, v.C.Stack(k, r).Visible = matlab.lang.OnOffSwitchState(modes(k) == m); end, end
            switch m
                case "live", v.Lbl.Text = 'waiting for the robot''s readings (connect to the robot)';
                case "plan"
                    if isempty(v.Plan)
                        f = fullfile(biped.RobotView.repoRoot(), 'analysis', biped.RobotView.DEFAULT_PLAN, 'viewer_data.json');
                        if isfile(f), try, v.openPlan(f); catch err, v.Lbl.Text = ['could not read the gait plan: ' err.message]; end
                        else, v.Lbl.Text = 'no gait plan loaded: press "Open plan..." and pick a viewer_data.json in analysis/results_bal_*'; end
                    else, v.drawPlan();
                    end
                case "sandbox", v.drawSandbox();
            end
        end

        function setTab(v, tab)
            % the foot tab [rear front] in mm along the sole (+ = toe) used for the picture and the margins
            v.Tab = tab; i = find(arrayfun(@(t) isequal(t.tab, tab), biped.RobotView.TABS), 1);
            if ~isempty(i), v.C.Tab.Value = v.C.Tab.Items{i}; end
            switch v.Mode
                case "plan", if ~isempty(v.Plan), v.drawPlan(); end
                case "sandbox", v.drawSandbox();
                otherwise, if ~isempty(v.Last), v.update(v.Last.pitch, v.Last.roll, v.Last.q, v.Last.src); end
            end
        end

        function openPlan(v, file)
            v.pause(); v.Plan = biped.RobotView.loadPlan(file); v.PlanT = 0;
            v.C.Time.Limits = [0 v.Plan.Tc]; v.C.Time.Value = 0;
            v.C.PlanName.Text = sprintf('%s: one cycle (two steps) of %.2f s', v.Plan.name, v.Plan.Tc);
            v.drawPlan();
        end
        function setPlanTime(v, t)
            if isempty(v.Plan), return, end
            v.PlanT = mod(t, v.Plan.Tc); v.C.Time.Value = v.PlanT; v.drawPlan();
        end
        function play(v)
            if isempty(v.Plan) || v.Mode ~= "plan", return, end
            v.Playing = true; v.C.Play.Text = 'Pause'; v.tPlay = tic;
            if isempty(v.tmr) || ~isvalid(v.tmr)
                v.tmr = timer('ExecutionMode', 'fixedSpacing', 'Period', 0.06, 'BusyMode', 'drop', 'TimerFcn', @(~, ~) v.onPlay(), 'Name', 'biped-view');
            end
            if strcmp(v.tmr.Running, 'off'), start(v.tmr); end
        end
        function pause(v)
            v.Playing = false;
            if isfield(v.C, 'Play') && isvalid(v.C.Play), v.C.Play.Text = 'Play'; end
            if ~isempty(v.tmr) && isvalid(v.tmr), stop(v.tmr); end
        end

        function setSandbox(v, pitch, roll, q)
            % sandbox pose: pitch, roll [deg], q = [lh lk rh rk] [deg] (clipped to the spinners' ranges)
            vals = [pitch roll q(:)'];
            for k = 1:6, L = v.C.Spin(k).Limits; v.C.Spin(k).Value = min(L(2), max(L(1), vals(k))); end
            if v.Mode == "sandbox", v.drawSandbox(); end
        end
        function ok = sandboxIk(v, leg)
            % put leg 1 (left) or 2 (right) so that the end of its shin is at the (x, y) typed in the two fields
            [qh, qk, ok] = biped.RobotView.ik(v.C.IkX.Value, v.C.IkY.Value);
            if ok
                Lh = v.C.Spin(1 + 2*leg).Limits; Lk = v.C.Spin(2 + 2*leg).Limits;
                ok = qh >= Lh(1) && qh <= Lh(2) && qk >= Lk(1) && qk <= Lk(2);
            end
            if ~ok
                v.C.IkMsg.Text = sprintf('(%.0f, %.0f) mm is out of reach: the leg is 200 mm long and the knee folds one way only', v.C.IkX.Value, v.C.IkY.Value);
                v.C.IkMsg.FontColor = [0.8 0 0]; return
            end
            v.C.Spin(1 + 2*leg).Value = round(qh, 1); v.C.Spin(2 + 2*leg).Value = round(qk, 1);
            v.drawSandbox();
        end

        % ---------------------------------------------------------------- drawing
        function s = update(v, pitch, roll, q, src, stance)
            % draw the robot; returns the solved pose (empty when there is nothing to draw). stance: see solve
            s = [];
            if nargin < 5, src = ""; end
            if nargin < 6, stance = 0; end
            if any(isnan([pitch roll q])), v.Lbl.Text = 'no data yet: connect to the robot'; return, end
            s = biped.RobotView.solve(pitch, roll, q, stance);
            set(v.h.torso, 'XData', s.torso(:, 1), 'YData', s.torso(:, 2));
            set(v.h.nose, 'XData', s.nose(:, 1), 'YData', s.nose(:, 2));
            gt = (linspace(v.Tab(1), v.Tab(2), 21)' + biped.RobotView.S0)/biped.RobotView.R;
            for k = 1:2
                P = [s.hip(k, :); s.knee(k, :); s.ankle(k, :)];
                set(v.h.leg(k), 'XData', P(:, 1), 'YData', P(:, 2));
                set(v.h.sole(k), 'XData', s.sole{k}(:, 1), 'YData', s.sole{k}(:, 2));
                tb = s.centre(k, :) + biped.RobotView.R*[sin(s.shin(k) + gt), -cos(s.shin(k) + gt)];
                set(v.h.tab(k), 'XData', tb(:, 1), 'YData', tb(:, 2));
                [~, i] = min(s.sole{k}(:, 2));
                if s.on(k), set(v.h.touch(k), 'XData', s.sole{k}(i, 1), 'YData', -9);
                else, set(v.h.touch(k), 'XData', NaN, 'YData', NaN); end
            end
            % front view: seen from the front, the robot's left is on the picture's right. Torso rolled, legs hang from the
            % hips, each foot at its clearance. roll -: right side down.
            r = roll*pi/180; sgn = [1 -1];                 % lateral position: left +, right -
            hy = s.hipH + sgn.*(-biped.RobotView.ROLL_LEVER/2*sin(r));   % hip heights (as solve)
            w = 76; tb = [-w -18; w -18; w 90; -w 90; -w -18];
            Rr = [cos(r) -sin(r); sin(r) cos(r)];          % roll -: the right side (picture left) goes down
            tb = tb*Rr + [0, s.hipH];
            set(v.h.ftorso, 'XData', tb(:, 1), 'YData', tb(:, 2));
            for k = 1:2
                x0 = sgn(k)*biped.RobotView.HIP_Y; fx = sgn(k)*43.5;
                set(v.h.fleg(k), 'XData', [x0 fx], 'YData', [hy(k) s.clear(k) + 6]);
                set(v.h.ffoot(k), 'XData', sort(fx + sgn(k)*[-37.5 12.5]), 'YData', s.clear(k) + [3 3]);   % sole 25 mm wide + 25 mm of the inward tab
            end
            % text: where each foot is, and the contact's margin to the two ends of its tab
            s.rear = s.contact - v.Tab(1); s.front = v.Tab(2) - s.contact; s.margin = min(s.rear, s.front);
            s.q = q; s.src = src;
            nm = ["Left foot" "Right foot"]; t = strings(1, 2); one = sum(s.on) == 1; warn = false;
            for k = 1:2
                if s.on(k)
                    if s.margin(k) >= 0, m = sprintf('on its tab: %.1f mm to the rear end, %.1f mm to the front end', s.rear(k), s.front(k));
                    elseif s.rear(k) < 0, m = sprintf('%.1f mm BEHIND its tab', -s.rear(k));
                    else, m = sprintf('%.1f mm AHEAD of its tab', -s.front(k)); end
                    t(k) = sprintf('%s: ON THE GROUND at %+.1f mm along the sole, %s', nm(k), s.contact(k), m);
                    if one && s.margin(k) < 0, warn = true; end
                elseif s.clear(k) < 0
                    t(k) = sprintf('%s: pressing on the floor (%.0f mm under it in this ideal picture; the robot leans sideways instead)', nm(k), -s.clear(k));
                else
                    t(k) = sprintf('%s: %.0f mm above the ground', nm(k), s.clear(k));
                end
            end
            if warn, note = "ON ONE FOOT AND OFF ITS TAB: the robot tips over sideways from here.";
            elseif one, note = "On one foot: the contact must stay on the tab (black on the sole).";
            else, note = "On two feet the tabs do not matter yet: they do the moment one foot lifts.";
            end
            v.Lbl.FontColor = [0 0 0]; if warn, v.Lbl.FontColor = [0.8 0 0]; end
            v.Lbl.Text = sprintf('%s\n%s\n%s  pitch %+.1f, roll %+.1f deg, hips %.0f mm up. Joints [deg]: left hip %+.1f, knee %+.1f; right hip %+.1f, knee %+.1f\n%s', ...
                t(1), t(2), note, pitch, roll, s.hipH, q(1), q(2), q(3), q(4), src);
            v.Last = s;
        end
    end

    methods (Access = private)
        function buildControls(v, g)
            c = uigridlayout(g, [1 3]); c.Layout.Row = 1; c.Layout.Column = [1 2]; c.Padding = [0 0 0 0]; c.ColumnWidth = {150, 330, '1x'};
            v.C.Source = uidropdown(c, 'Items', {'Live robot', 'Gait plan (playback)', 'Sandbox (set by hand)'}, ...
                'Tooltip', 'What the picture shows. Gait plan and Sandbox send nothing to the robot.', 'ValueChangedFcn', @(~, ~) v.onSource());
            v.C.Tab = uidropdown(c, 'Items', cellstr([biped.RobotView.TABS.name]), 'Tooltip', 'Which foot tab is drawn and used for the margins', ...
                'ValueChangedFcn', @(~, ~) v.onTab());
            a = uigridlayout(c, [1 1]); a.Padding = [0 0 0 0];                 % row 1, right: one strip per source
            b = uigridlayout(g, [1 1]); b.Layout.Row = 2; b.Layout.Column = [1 2]; b.Padding = [0 0 0 0];   % row 2
            S = gobjects(3, 2);
            % live
            S(1, 1) = uigridlayout(a, [1 1]); S(1, 1).Padding = [0 0 0 0]; S(1, 1).Layout.Row = 1; S(1, 1).Layout.Column = 1;
            uilabel(S(1, 1), 'Text', 'The robot''s own tilt and commanded joint angles, about 10 times a second.');
            S(1, 2) = uigridlayout(b, [1 1]); S(1, 2).Padding = [0 0 0 0]; S(1, 2).Layout.Row = 1; S(1, 2).Layout.Column = 1;
            uilabel(S(1, 2), 'Text', 'Black on each sole: the foot tab. On one foot the robot balances sideways only while it touches the floor there.', 'FontColor', [0.3 0.3 0.3]);
            % plan
            S(2, 1) = uigridlayout(a, [1 4]); S(2, 1).Padding = [0 0 0 0]; S(2, 1).ColumnWidth = {95, 70, 105, '1x'}; S(2, 1).Layout.Row = 1; S(2, 1).Layout.Column = 1;
            uibutton(S(2, 1), 'Text', 'Open plan...', 'Tooltip', 'A viewer_data.json written by analysis/make_balanced_gait.m (folders analysis/results_bal_*)', ...
                'ButtonPushedFcn', @(~, ~) v.onOpenPlan());
            v.C.Play = uibutton(S(2, 1), 'Text', 'Play', 'ButtonPushedFcn', @(~, ~) v.onPlayBtn());
            v.C.Speed = uidropdown(S(2, 1), 'Items', {'real speed', 'half speed', '1/4 speed', '1/10 speed'}, 'ItemsData', [1 0.5 0.25 0.1], 'Value', 0.5);
            v.C.PlanName = uilabel(S(2, 1), 'Text', 'no plan loaded');
            S(2, 2) = uigridlayout(b, [1 2]); S(2, 2).Padding = [0 0 0 0]; S(2, 2).ColumnWidth = {150, '1x'}; S(2, 2).Layout.Row = 1; S(2, 2).Layout.Column = 1;
            uilabel(S(2, 2), 'Text', 'Time in the plan (drag):');
            v.C.Time = uislider(S(2, 2), 'Limits', [0 1], 'MajorTicks', [], 'MinorTicks', [], 'ValueChangingFcn', @(~, e) v.onScrub(e.Value), ...
                'ValueChangedFcn', @(s, ~) v.onScrub(s.Value));
            % sandbox
            nm = {'pitch', 'roll', 'L hip', 'L knee', 'R hip', 'R knee'}; lim = [-20 20; -15 15; -30 60; -85 15; -30 60; -85 15]; val = [0 0 7.5 0 -7.5 0];
            S(3, 1) = uigridlayout(a, [1 12]); S(3, 1).Padding = [0 0 0 0]; S(3, 1).ColumnSpacing = 3; S(3, 1).Layout.Row = 1; S(3, 1).Layout.Column = 1;
            S(3, 1).ColumnWidth = repmat({'fit', 58}, 1, 6);
            for k = 1:6
                uilabel(S(3, 1), 'Text', nm{k}, 'HorizontalAlignment', 'right');
                v.C.Spin(k) = uispinner(S(3, 1), 'Limits', lim(k, :), 'Value', val(k), 'Step', 1, 'ValueDisplayFormat', '%.1f', ...
                    'ValueChangingFcn', @(~, e) v.onSpin(k, e.Value), 'ValueChangedFcn', @(~, ~) v.drawSandbox());
            end
            S(3, 2) = uigridlayout(b, [1 7]); S(3, 2).Padding = [0 0 0 0]; S(3, 2).ColumnWidth = {'fit', 60, 'fit', 60, 80, 80, '1x'}; S(3, 2).Layout.Row = 1; S(3, 2).Layout.Column = 1;
            uilabel(S(3, 2), 'Text', 'Inverse kinematics: put the end of a shin at x (forward) [mm]');
            v.C.IkX = uieditfield(S(3, 2), 'numeric', 'Value', 0, 'Limits', [-200 200]);
            uilabel(S(3, 2), 'Text', 'y (up, from the hip) [mm]');
            v.C.IkY = uieditfield(S(3, 2), 'numeric', 'Value', -180, 'Limits', [-200 200]);
            uibutton(S(3, 2), 'Text', 'Left leg', 'ButtonPushedFcn', @(~, ~) v.sandboxIk(1));
            uibutton(S(3, 2), 'Text', 'Right leg', 'ButtonPushedFcn', @(~, ~) v.sandboxIk(2));
            v.C.IkMsg = uilabel(S(3, 2), 'Text', '');
            v.C.Stack = S;
        end

        function onSource(v)
            modes = ["live" "plan" "sandbox"]; v.setMode(modes(strcmp(v.C.Source.Items, v.C.Source.Value)));
        end
        function onTab(v)
            v.setTab(biped.RobotView.TABS(strcmp(v.C.Tab.Items, v.C.Tab.Value)).tab);
        end
        function onOpenPlan(v)
            v.pause();
            [f, p] = uigetfile({'viewer_data.json;*.json', 'Gait plan (viewer_data.json)'}, 'Open a gait plan', fullfile(biped.RobotView.repoRoot(), 'analysis'));
            if isequal(f, 0), return, end
            try, v.openPlan(fullfile(p, f)); catch err, v.Lbl.Text = ['could not read the gait plan: ' err.message]; end
        end
        function onPlayBtn(v)
            if v.Playing, v.pause(); else, v.play(); end
        end
        function onScrub(v, t)
            v.pause(); v.PlanT = t; v.drawPlan();
        end
        function onPlay(v)
            try
                if ~v.Playing || isempty(v.Plan) || ~isvalid(v.Lbl), v.pause(); return, end
                dt = toc(v.tPlay); v.tPlay = tic;
                v.PlanT = mod(v.PlanT + min(dt, 0.3)*v.C.Speed.Value, v.Plan.Tc);
                v.C.Time.Value = v.PlanT; v.drawPlan(); drawnow limitrate
            catch err
                v.pause(); fprintf(2, 'RobotView playback: %s\n', err.message);
            end
        end
        function onSpin(v, k, val)
            % while a spinner's arrow is held: draw with the value it is passing through
            p = arrayfun(@(s) s.Value, v.C.Spin); p(k) = val; v.drawSandbox(p);
        end

        function drawPlan(v)
            P = v.Plan; if isempty(P), return, end
            n = numel(P.t); x = v.PlanT/P.Tc*n; i = min(n, floor(x) + 1); j = mod(i, n) + 1; f = x - (i - 1);
            q = (1 - f)*P.q(i, :) + f*P.q(j, :); pitch = (1 - f)*P.pitch(i) + f*P.pitch(j);
            ph = ["both feet carry the robot" "the plan stands on the LEFT foot" "the plan stands on the RIGHT foot"];
            src = sprintf('GAIT PLAN %s, t = %.2f s of %.2f s (%.0f %%): %s. Ideal geometry, no sideways sag. Nothing is sent to the robot.', ...
                P.name, v.PlanT, P.Tc, 100*v.PlanT/P.Tc, ph(min(3, max(1, round(P.supp(i)) + 1))));
            v.update(pitch, 0, q, src, round(P.supp(i)));
        end
        function drawSandbox(v, p)
            if nargin < 2, p = arrayfun(@(s) s.Value, v.C.Spin); end
            s = biped.RobotView.solve(p(1), p(2), p(3:6));
            v.C.IkMsg.FontColor = [0 0 0];
            v.C.IkMsg.Text = sprintf('Forward kinematics: left (%+.1f, %+.1f), right (%+.1f, %+.1f) mm', s.foot(1, :), s.foot(2, :));
            v.update(p(1), p(2), p(3:6), "SANDBOX: angles set by hand. Nothing is sent to the robot.");
        end
    end

    methods (Static, Access = private)
        function d = repoRoot()
            d = fileparts(fileparts(fileparts(mfilename('fullpath'))));    % +biped -> pc_controller -> the repository
        end
    end
end

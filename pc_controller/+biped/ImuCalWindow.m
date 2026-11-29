classdef ImuCalWindow < handle
    % IMUCALWINDOW  Step-by-step IMU calibration with pictures (Controller window: "IMU calibration...").
    %   Walks through the firmware's gyro bias (g), gyro scale (gt: 90 deg turns, two per sensor axis, as test_imu c,
    %   giving gs_x / gs_y / gs_z) and IMU orientation (o with the robot roughly upright, then o f with the robot
    %   lying flat on its front: the front-down pose is the exact one, 2026-11-29)
    %   commands (firmware/biped_walker/README.md, calibration step 4), shows a live side view of the torso from the
    %   robot's telemetry, checks that leaning forward reads positive pitch, then saves (l, psave).
    %   Opened by biped.ControllerApp.openImuCal; the app forwards every robot line to onLine and every telemetry
    %   sample to onTele. The robot stays locked throughout (o and g need no unlock).
    properties (Constant)
        STEPS = ["Get ready" "Gyro bias" "Gyro scale (90°)" "Upright" "Flat on its front" "Check and save"]
        TURNS_PER_AXIS = 2         % gyro scale: good 90 deg turns needed per sensor axis
        SCALE_OK = [0.95 1.05]     % gyro scale: plausible result (test_imu c)
        TIP_LO = 60                % on its front: at least this far from the upright reading [deg] (firmware o f: 60)
        TIP_HI = 90                % lying flat on its front
        UP_DEG = 8                 % step 6: standing upright must read within this of 0 [deg] (the robot's real lean)
        GYRO_S = 2.0               % firmware config.h GYRO_CAL_S
        STILL_DEG = 0.6            % "still": pitch and roll spread over the last second below this
        CHECK_DEG = 12             % step 5: a lean of this much must read positive
        THIGH = 50                 % drawing sizes [mm] (104 / 105: 100 mm legs)
        SHIN = 50
    end
    properties
        Fig
        AutoConfirm = false        % tests: answer the "record anyway?" questions with yes
    end
    properties (SetAccess = private)
        Step = 1
        LevelRef = [NaN NaN]       % pitch / roll reported when the level reading was taken
        Checks = [false false]     % step 5: [level reads ~0, forward lean reads positive]
        Saved = false
        Turns = zeros(0, 2)        % gyro scale: accepted turns [sensor axis 1-3, ratio gravity angle / gyro angle]
        NewScale = nan(1, 3)       % gyro scale: gs_x / gs_y / gs_z sent to the robot
    end
    properties (Access = private)
        app                        % biped.ControllerApp
        h = struct()               % UI handles
        hist = zeros(0, 3)         % [time pitch roll], last 3 s
        t0
        gyroStart = NaN            % tic time of the g command (progress ring)
        tmr = []
        posStart = NaN             % step 5: since when the lean reads above +CHECK_DEG
        negStart = NaN
        levStart = NaN
        waitFor = ""               % robot line that finishes the current action
        sentAt = 0                 % when the current action was sent
        scaleRun = false           % gyro scale: keep sending gt until every axis has its turns
        psetLeft = 0               % gyro scale: pset replies still to come
        wasConnected = false       % link state last shown (the window may open before Connect)
    end

    methods
        function w = ImuCalWindow(app, visible)
            if nargin < 2, visible = 'on'; end
            w.app = app; w.t0 = tic;
            w.build(visible);
            w.tmr = timer('ExecutionMode', 'fixedSpacing', 'Period', 0.1, 'BusyMode', 'drop', ...
                          'TimerFcn', @(~, ~) w.onTimer(), 'Name', 'biped-imu-cal');
            start(w.tmr);
            w.goStep(1);
        end
        function delete(w)
            if ~isempty(w.tmr) && isvalid(w.tmr), stop(w.tmr); delete(w.tmr); end
            if ~isempty(w.Fig) && isvalid(w.Fig), delete(w.Fig); end
        end
        function tf = isOpen(w), tf = ~isempty(w.Fig) && isvalid(w.Fig); end
        function press(w), w.onAction(); end            % the step's main button (tests)
        function skip(w), w.goStep(w.Step + 1); end     % Skip > (tests)
        function s = noteText(w), s = string(w.h.Note.Text); end
        function tf = scaleDoneTest(w), tf = w.scaleDone() && w.waitFor == ""; end   % (tests)
        function tf = actEnabled(w), tf = logical(w.h.Act.Enable); end                % (tests)

        % ------------------------------------------------------------ from the app
        function onTele(w, pitch, roll, ~)
            if ~w.isOpen() || isnan(pitch), return, end
            t = toc(w.t0);
            w.hist(end + 1, :) = [t pitch roll];
            w.hist(w.hist(:, 1) < t - 3, :) = [];
            w.drawLive();
            if w.Step == 6, w.checkSigns(t, pitch); end
        end

        function onLine(w, line)
            if ~w.isOpen(), return, end
            line = string(line);
            if startsWith(line, "T"), return, end
            if contains(line, "hold first")
                w.goStep(1); w.note("The robot is running: it must hold first. Press Hold (h).", 'bad'); return
            end
            switch w.waitFor
                case "ok h"
                    if line == "ok h", w.waitFor = ""; w.goStep(2); end
                case "gyro"
                    if line == "done"
                        w.waitFor = ""; w.gyroStart = NaN; w.drawPicture();
                        w.goStep(3); w.note("Gyro bias measured.", 'good');
                    end
                case "level"
                    if startsWith(line, "level recorded")
                        w.waitFor = ""; w.LevelRef = w.meanTilt(); w.goStep(5);
                    elseif startsWith(line, "tilt too small")
                        % an old level reading was still waiting on the robot: it took this o as the tilt and reset
                        w.waitFor = "";
                        w.note("The robot had an old level reading pending and has now cleared it. Press Record level again.", 'bad');
                    end
                case "tilt"
                    if startsWith(line, "IMU orientation set")
                        w.waitFor = ""; w.goStep(6); w.note("Orientation set. Now check it.", 'good');
                    elseif startsWith(line, "tilt too small")
                        w.waitFor = ""; w.goStep(4);
                        w.note("Tilt too small: the robot must lie flat on its front for the second reading. Start again from upright.", 'bad');
                    end
                case "gt"
                    if startsWith(line, "gt ")
                        w.onTurn(line);
                    end
                case "pset"
                    if line == "ok pset"
                        w.psetLeft = w.psetLeft - 1;
                        if w.psetLeft <= 0
                            w.waitFor = ""; w.goStep(4);
                            w.note(sprintf("New gyro scale sent: X %.4f  Y %.4f  Z %.4f (saved with the rest at the end).", w.NewScale), 'good');
                        end
                    elseif startsWith(line, "err pset")
                        w.waitFor = ""; w.note("The robot refused the gyro scale: " + line, 'bad'); w.refreshButtons();
                    end
                case "psave"
                    if line == "ok psave"
                        w.waitFor = ""; w.Saved = true; w.app.send('pget ori');
                        w.note("Saved on the robot: the orientation is kept after a restart (ori = 1).", 'good');
                        w.drawPicture(); w.refreshButtons();
                    elseif startsWith(line, "err psave")
                        w.waitFor = ""; w.note("The robot refused to save: " + line, 'bad'); w.refreshButtons();
                    end
            end
        end
    end

    methods (Access = private)
        % ------------------------------------------------------------ layout
        function build(w, visible)
            w.Fig = uifigure('Name', 'IMU calibration', 'Position', [200 90 900 600], 'Visible', visible, ...
                             'Color', [1 1 1], 'CloseRequestFcn', @(~, ~) delete(w));
            g = uigridlayout(w.Fig, [5 1]); g.RowHeight = {34, '1x', 62, 50, 80}; g.BackgroundColor = [1 1 1];
            % step tracker
            s = uigridlayout(g, [1 6]); s.Padding = [0 0 0 0]; s.BackgroundColor = [1 1 1];
            for k = 1:6
                w.h.StepLbl(k) = uilabel(s, 'Text', sprintf('%d  %s', k, w.STEPS(k)), 'HorizontalAlignment', 'center', ...
                                         'FontSize', 13, 'BackgroundColor', [0.94 0.94 0.94]);
            end
            % pictures: what to do | live torso | level bubble
            p = uigridlayout(g, [1 3]); p.Padding = [0 0 0 0]; p.ColumnWidth = {'1x', '1x', 230}; p.BackgroundColor = [1 1 1];
            w.h.Pic = w.makeAxes(p, 'What to do');
            w.h.Live = w.makeAxes(p, 'Live: robot''s pitch reading');
            r = uigridlayout(p, [4 1]); r.RowHeight = {'1x', 24, 24, 24}; r.Padding = [0 0 0 0]; r.BackgroundColor = [1 1 1];
            w.h.Bub = w.makeAxes(r, 'Tilt seen from above');
            sl = uigridlayout(r, [1 2]); sl.ColumnWidth = {22, '1x'}; sl.Padding = [0 0 0 0]; sl.BackgroundColor = [1 1 1];
            w.h.Lamp = uilamp(sl, 'Color', [0.7 0.7 0.7]);
            w.h.Still = uilabel(sl, 'Text', 'no telemetry yet');
            w.h.Num = uilabel(r, 'Text', 'pitch -   roll -', 'FontName', 'Consolas', 'FontSize', 13);
            w.h.Tip = uilabel(r, 'Text', '', 'FontName', 'Consolas', 'FontSize', 13);
            % instructions
            w.h.Text = uilabel(g, 'Text', '', 'WordWrap', 'on', 'FontSize', 14, 'VerticalAlignment', 'top');
            % buttons
            b = uigridlayout(g, [1 5]); b.Padding = [0 0 0 0]; b.ColumnWidth = {80, '1x', 230, 90, 80}; b.BackgroundColor = [1 1 1];
            w.h.Back = uibutton(b, 'Text', '< Back', 'ButtonPushedFcn', @(~, ~) w.goStep(w.Step - 1));
            w.h.Note = uilabel(b, 'Text', '', 'WordWrap', 'on', 'FontWeight', 'bold');
            w.h.Act = uibutton(b, 'Text', '-', 'FontWeight', 'bold', 'FontSize', 14, 'ButtonPushedFcn', @(~, ~) w.onAction());
            w.h.Next = uibutton(b, 'Text', 'Skip >', 'ButtonPushedFcn', @(~, ~) w.goStep(w.Step + 1));
            w.h.Close = uibutton(b, 'Text', 'Close', 'ButtonPushedFcn', @(~, ~) delete(w));
            w.h.Log = uitextarea(g, 'Editable', 'off', 'Value', {''}, 'FontName', 'Consolas');
            % live drawing: level ghost, tip band, robot
            ax = w.h.Live;
            w.h.LiveBand = w.wedge(ax, w.TIP_LO, w.TIP_HI, [0.2 0.7 0.3], 0);
            drawBiped(ax, 0, [0.85 0.85 0.85]);                 % ghost at level
            w.h.LiveBot = drawBiped(ax, 0, []);
            w.h.LiveTxt = text(ax, 0, 128, '', 'HorizontalAlignment', 'center', 'FontSize', 14, 'FontWeight', 'bold');
            forwardArrow(ax);
            % bubble: circle, rings, dot
            ax = w.h.Bub; th = linspace(0, 2*pi, 90);
            for rr = [10 20 30 40], plot(ax, rr*cos(th), rr*sin(th), 'Color', [0.85 0.85 0.85]); end
            plot(ax, [-42 42], [0 0], 'Color', [0.85 0.85 0.85]); plot(ax, [0 0], [-42 42], 'Color', [0.85 0.85 0.85]);
            text(ax, 0, 47, 'forward', 'HorizontalAlignment', 'center', 'FontSize', 9);
            text(ax, -47, 0, 'left', 'HorizontalAlignment', 'center', 'FontSize', 9, 'Rotation', 90);
            text(ax, 30, -38, '10 deg / ring', 'FontSize', 8, 'Color', [0.5 0.5 0.5], 'HorizontalAlignment', 'center');
            w.h.BubDot = plot(ax, NaN, NaN, 'o', 'MarkerSize', 16, 'MarkerFaceColor', [0.15 0.45 0.85], 'MarkerEdgeColor', 'none');
            w.h.BubRef = plot(ax, NaN, NaN, '+', 'MarkerSize', 14, 'LineWidth', 2, 'Color', [0.2 0.6 0.3]);
            axis(ax, [-50 50 -50 50]);
        end

        function ax = makeAxes(~, parent, ttl)
            ax = uiaxes(parent); hold(ax, 'on'); axis(ax, 'equal'); ax.XTick = []; ax.YTick = [];
            ax.XColor = 'none'; ax.YColor = 'none'; ax.Color = [1 1 1]; ax.Toolbar.Visible = 'off';
            disableDefaultInteractivity(ax); title(ax, ttl, 'FontWeight', 'normal');
            axis(ax, [-135 135 -150 140]);
        end

        function hp = wedge(~, ax, a0, a1, col, alpha)
            % sector at the hip between a0 and a1 deg of forward tip (0 = straight up, + toward forward = +x)
            a = linspace(a0, a1, 30) * pi/180; R = 125;
            hp = patch(ax, [0 R*sin(a) 0], [0 R*cos(a) 0], col, 'EdgeColor', 'none', 'FaceAlpha', alpha);
        end

        % ------------------------------------------------------------ steps
        function goStep(w, k)
            k = max(1, min(6, k));
            if any(w.waitFor == ["level" "tilt" "pset"]), w.waitFor = ""; end
            w.scaleRun = false;
            w.Step = k; w.posStart = NaN; w.negStart = NaN; w.levStart = NaN;
            if k == 6, w.Checks = [false false]; w.Saved = false; end
            if k == 3 && w.app.Connected && ~all(cellfun(@(n) isKey(w.app.Params, n), {'gs_x', 'gs_y', 'gs_z'}))
                w.app.send('plist');                 % the current gyro scale (the new one is relative to it)
            end
            txt = [ ...
                "Hold the robot by its chassis, or stand it on the table with its feet free. Press Hold: the servos hold the rest pose and the robot stays locked. The robot must not be walking for o and g. Keep your fingers away from the legs."
                "Put the robot down on the table and let go of it. Press Measure: the robot averages its gyro for 2 s. Do not touch the robot or the table until the ring is full. (This also runs at every power-up; Skip if it was still then.)"
                sprintf("Turn the whole robot 90 deg about a HORIZONTAL axis, holding it still 1 s before and after each turn: tip it onto its front and back up, onto its side and back up, and lay it on its back, roll it onto its side and back. Press Start: the app finds which sensor axis each turn was about and needs %d good turns per axis.", w.TURNS_PER_AXIS)
                "Stand the robot UPRIGHT on the table, as straight as you can by eye. It does not have to be exactly level: this reading only tells the robot roughly which way is up (and sets the sideways zero). Hold it still (green lamp) and press Record upright."
                "Lay the robot FLAT ON ITS FRONT on a level table (top toward the walking direction, the way the feet point), as in the picture. This is the exact reading: pitch 0 will be exactly 90 deg from this pose, so nothing may prop the robot up or let it rock. Hold it still (green lamp) and press Record front down."
                sprintf("Check the result. 1: stand the robot upright - pitch must read near 0 (within %d deg; it now shows how the robot really leans). 2: lean it forward - pitch must go POSITIVE and the live drawing must lean the same way as the robot. Then press Save. If it leans the wrong way, press Back and redo both readings.", w.UP_DEG)];
            w.h.Text.Text = txt(k);
            w.note("", 'none');
            for j = 1:6
                if j < k, c = [0.82 0.93 0.82]; s = "✓ "; elseif j == k, c = [0.15 0.45 0.85]; s = ""; else, c = [0.94 0.94 0.94]; s = ""; end
                w.h.StepLbl(j).BackgroundColor = c; w.h.StepLbl(j).Text = sprintf('%s%d  %s', s, j, w.STEPS(j));
                w.h.StepLbl(j).FontColor = ternary(j == k, [1 1 1], [0.2 0.2 0.2]);
                w.h.StepLbl(j).FontWeight = ternary(j == k, 'bold', 'normal');
            end
            w.drawPicture(); w.drawLive(); w.refreshButtons();
        end

        function refreshButtons(w)
            labels = ["Hold  (h)" "Measure gyro bias  (g)" "Start 90° turns  (gt)" "Record upright  (o)" "Record front down  (o f)" "Save on robot  (l, psave)"];
            w.h.Act.Text = labels(w.Step);
            busy = w.waitFor ~= "";
            con = w.app.Connected;
            canAct = con && ~busy;
            if w.Step == 3
                if w.scaleRun, w.h.Act.Text = "Stop after this turn"; canAct = con;
                elseif w.scaleDone(), w.h.Act.Text = "Use new scale  (pset gs_*)"; end
            end
            if w.Step == 6, canAct = canAct && all(w.Checks) && ~w.Saved; end
            w.h.Act.Enable = matlab.lang.OnOffSwitchState(canAct);
            w.h.Back.Enable = matlab.lang.OnOffSwitchState(w.Step > 1 && ~busy && w.Step ~= 5);   % the robot holds the level reading
            w.h.Next.Enable = matlab.lang.OnOffSwitchState(any(w.Step == [1 2 3]) && ~busy);
            w.h.Act.BackgroundColor = ternary(canAct, [0.15 0.45 0.85], [0.96 0.96 0.96]);
            w.h.Act.FontColor = ternary(canAct, [1 1 1], [0.5 0.5 0.5]);
            if ~con, w.note("Not connected: connect in the Controller window.", 'bad'); end
        end

        function onAction(w)
            if ~w.app.Connected, w.refreshButtons(); return, end
            switch w.Step
                case 1
                    w.waitFor = "ok h"; w.app.send('h');
                case 2
                    w.waitFor = "gyro"; w.gyroStart = toc(w.t0); w.app.send('g');
                    w.note("Measuring - hands off...", 'none');
                case 3
                    if w.scaleRun
                        w.scaleRun = false; w.note("Stopping after the current turn...", 'none');
                    elseif w.scaleDone()
                        w.applyScale(); return
                    else
                        w.scaleRun = true; w.sendTurn();
                    end
                case 4
                    if ~w.isStill() && ~w.confirm("The robot is moving. Record the upright reading anyway?"), return, end
                    w.waitFor = "level"; w.app.send('o');
                case 5
                    tip = w.tipAngle();
                    if ~w.isStill() && ~w.confirm("The robot is moving. Record the front-down reading anyway?"), return, end
                    % (only too small is checked: near 90 deg the robot's pitch / roll reading before calibration is unreliable)
                    if ~isnan(tip) && tip < w.TIP_LO - 5 && ...
                            ~w.confirm(sprintf("The robot looks tipped only about %.0f deg. It must lie flat on its front (90). Record it anyway?", tip))
                        return
                    end
                    w.waitFor = "tilt"; w.app.send('o f');
                case 6
                    w.waitFor = "psave"; w.app.send('l'); w.app.send('psave');
                    w.note("Saving...", 'none');
            end
            w.refreshButtons();
        end

        % ------------------------------------------------------------ gyro scale (gt, 90 deg turns)
        function sendTurn(w)
            w.waitFor = "gt"; w.sentAt = toc(w.t0); w.app.send('gt');
            w.note("Waiting for a turn: hold still 1 s, turn 90 deg, hold still 1 s...", 'none');
            w.refreshButtons();
        end

        function tf = scaleDone(w)
            tf = all(arrayfun(@(k) sum(w.Turns(:, 1) == k), 1:3) >= w.TURNS_PER_AXIS);
        end

        function onTurn(w, line)
            % gt <gyro x y z deg> <gravity before x y z> <after x y z>  (sensor axes, gyro already x the current gs_*)
            % As test_imu c: the turn's axis is the largest gyro component; the reference angle is how far gravity
            % turned about that axis (projected on the plane normal to it).
            v = str2double(split(strtrim(extractAfter(line, 3))));
            w.waitFor = "";
            if numel(v) ~= 9 || any(isnan(v))
                if contains(line, "none"), w.note("No turn seen in 15 s. Press Start to go on.", 'bad');
                else, w.note("Could not read the robot's answer: " + line, 'bad'); end
                w.scaleRun = false; w.refreshButtons(); return
            end
            ang = v(1:3)'; g0 = v(4:6)'; g1 = v(7:9)'; ax = 'XYZ';
            [~, k] = max(abs(ang)); tot = norm(ang);
            purity = abs(ang(k)) / max(tot, 1e-3);
            gk = abs(g0(k)) / max(norm(g0), 1e-3);
            p0 = g0; p1 = g1; p0(k) = 0; p1(k) = 0;
            accAng = acosd(max(-1, min(1, dot(p0, p1) / max(norm(p0)*norm(p1), 1e-9))));
            msg = sprintf("Turn about %s: gyro %.1f deg, gravity %.1f deg", ax(k), abs(ang(k)), accAng);
            if accAng < 45 || accAng > 135
                w.note(msg + " - not used: turn about 90 deg", 'bad');
            elseif purity < 0.92
                w.note(msg + sprintf(" - not used: the turn mixed axes (%.0f %% on %s); turn about one edge", 100*purity, ax(k)), 'bad');
            elseif gk > 0.6
                w.note(msg + " - not used: that axis was too close to vertical at the start", 'bad');
            elseif sum(w.Turns(:, 1) == k) >= w.TURNS_PER_AXIS
                w.note(msg + " - " + ax(k) + " is already done: turn about another axis", 'none');
            else
                w.Turns(end + 1, :) = [k accAng / abs(ang(k))];
                w.note(msg + sprintf(" - ratio %.4f", w.Turns(end, 2)), 'good');
            end
            if w.scaleDone()
                w.scaleRun = false;
                w.note("All axes done. Press Use new scale.", 'good');
            elseif w.scaleRun
                w.sendTurn();
            end
            w.drawPicture(); w.refreshButtons();
        end

        function applyScale(w)
            old = nan(1, 3); names = {'gs_x', 'gs_y', 'gs_z'};
            for k = 1:3, if isKey(w.app.Params, names{k}), old(k) = w.app.Params(names{k}); end, end
            if any(isnan(old))
                w.app.send('plist'); w.note("Reading the current gyro scale from the robot - press again in a moment.", 'bad'); return
            end
            r = arrayfun(@(k) mean(w.Turns(w.Turns(:, 1) == k, 2)), 1:3);
            new = old .* r;
            if any(new < w.SCALE_OK(1) | new > w.SCALE_OK(2)) && ...
                    ~w.confirm(sprintf("The new scale X %.4f  Y %.4f  Z %.4f is outside %.2f-%.2f. Use it anyway?", new, w.SCALE_OK))
                return
            end
            w.NewScale = new; w.psetLeft = 3; w.waitFor = "pset"; w.sentAt = toc(w.t0);
            for k = 1:3, w.app.send(sprintf('pset %s %.4f', names{k}, new(k))); end
            w.refreshButtons();
        end

        function drawTurns(w, ax)
            % three ways to turn the robot 90 deg about a horizontal axis (each tipped onto the floor about its
            % edge), and the progress per sensor axis
            sc = 0.3; F = 30;                                   % drawing scale, floor height
            scenes = {
                'side', -1, [22 -104],  -88, 'onto its front';
                'front', -1, [40 -104],   0, 'onto its side';
                'side',  1, [-12 -104],  88, 'on its back, then roll'};
            g = [0.86 0.86 0.86];
            for i = 1:3
                cx = scenes{i, 4} + 24*scenes{i, 2}; piv = scenes{i, 3}; dirn = scenes{i, 2};   % ghost off-centre, away from the fall
                base = makehgtform('translate', [cx F + 104*sc 0], 'scale', sc);
                gh = hgtransform('Parent', ax, 'Matrix', base);                       % upright ghost
                if scenes{i, 1} == "side", drawBiped(gh, 0, g); else, greyed(drawFront(gh, 0), g); end
                tip = base * makehgtform('translate', [piv 0]) * makehgtform('zrotate', dirn*pi/2) * makehgtform('translate', [-piv 0]);
                th = hgtransform('Parent', ax, 'Matrix', tip);                         % tipped 90 deg onto the floor
                if scenes{i, 1} == "side", drawBiped(th, 0, []); else, drawFront(th, 0); end
                plot(ax, scenes{i, 4} + [-42 42], [F F], 'Color', [0.45 0.45 0.45], 'LineWidth', 1.5);
                pv = [cx F] + sc*(piv + [0 104]);                                       % pivot on the floor
                R = 40; if dirn < 0, aa = linspace(10, 70, 25); else, aa = linspace(-10, -70, 25); end
                aa = aa*pi/180; xs = pv(1) + R*sin(aa); ys = pv(2) + R*cos(aa);
                plot(ax, xs, ys, '-', 'Color', [0.1 0.5 0.2], 'LineWidth', 2);
                d = [xs(end) - xs(end - 1), ys(end) - ys(end - 1)]; d = d / norm(d); n = [-d(2) d(1)];
                patch(ax, xs(end) + [7*d(1) -3.5*n(1) 3.5*n(1)], ys(end) + [7*d(2) -3.5*n(2) 3.5*n(2)], [0.1 0.5 0.2], 'EdgeColor', 'none');
                if i == 3
                    text(ax, cx - 40, F + 14, '⟲', 'FontSize', 22, 'Color', [0.1 0.5 0.2], 'HorizontalAlignment', 'center');
                end
                text(ax, scenes{i, 4}, F - 10, scenes{i, 5}, 'HorizontalAlignment', 'center', 'FontSize', 9, 'Color', [0.25 0.25 0.25]);
            end
            text(ax, 0, 128, '90° and back up   -   hold still 1 s at each end', 'HorizontalAlignment', 'center', 'FontSize', 11, 'FontWeight', 'bold');
            axn = 'XYZ';
            for k = 1:3
                y = -38 - 26*(k - 1); r = w.Turns(w.Turns(:, 1) == k, 2)'; n = numel(r);
                text(ax, -128, y, sprintf('sensor %s', axn(k)), 'FontSize', 12, 'FontWeight', 'bold');
                for j = 1:w.TURNS_PER_AXIS
                    if j <= n, fc = [0.1 0.65 0.25]; else, fc = [1 1 1]; end
                    plot(ax, -58 + 15*(j - 1), y, 'o', 'MarkerSize', 11, 'MarkerFaceColor', fc, 'MarkerEdgeColor', [0.4 0.4 0.4]);
                end
                if n, text(ax, -30, y, sprintf('%.4f ', r), 'FontSize', 11, 'FontName', 'Consolas'); end
                if ~any(isnan(w.NewScale)), text(ax, 68, y, sprintf('gs %.4f', w.NewScale(k)), 'FontSize', 11, 'FontName', 'Consolas', 'Color', [0 0.5 0]); end
            end
        end

        function tf = confirm(w, msg)
            if w.AutoConfirm, tf = true; return, end
            tf = uiconfirm(w.Fig, msg, 'IMU calibration', 'Options', {'Record', 'Cancel'}, ...
                           'DefaultOption', 2, 'CancelOption', 2) == "Record";
        end

        function note(w, s, kind)
            same = string(w.h.Note.Text) == string(s);
            w.h.Note.Text = s;
            switch kind
                case 'good', w.h.Note.FontColor = [0 0.5 0];
                case 'bad', w.h.Note.FontColor = [0.8 0 0];
                otherwise, w.h.Note.FontColor = [0.2 0.2 0.2];
            end
            if s ~= "" && ~same
                v = [string(datetime('now', 'Format', 'HH:mm:ss')) + "  " + s; string(w.h.Log.Value)];
                w.h.Log.Value = v(1:min(end, 100));
            end
        end

        % ------------------------------------------------------------ measurements
        function m = meanTilt(w)
            m = [NaN NaN]; if isempty(w.hist), return, end
            r = w.hist(:, 1) >= w.hist(end, 1) - 1;
            m = mean(w.hist(r, 2:3), 1);
        end
        function tf = isStill(w)
            tf = false; if size(w.hist, 1) < 5, return, end
            r = w.hist(:, 1) >= w.hist(end, 1) - 1;
            tf = toc(w.t0) - w.hist(end, 1) < 0.5 && all(max(w.hist(r, 2:3), [], 1) - min(w.hist(r, 2:3), [], 1) < w.STILL_DEG);
        end
        function a = tipAngle(w)
            % step 4: tilt since the level reading. Before the orientation is set the robot's axes may be off, so this
            % is the size of the change, not its direction.
            a = NaN; if isempty(w.hist) || any(isnan(w.LevelRef)), return, end
            d = w.hist(end, 2:3) - w.LevelRef; a = hypot(d(1), d(2));
        end

        function checkSigns(w, t, pitch)
            if abs(pitch) < w.UP_DEG, if isnan(w.levStart), w.levStart = t; end, else, w.levStart = NaN; end
            if pitch > w.CHECK_DEG, if isnan(w.posStart), w.posStart = t; end, else, w.posStart = NaN; end
            if pitch < -w.CHECK_DEG, if isnan(w.negStart), w.negStart = t; end, else, w.negStart = NaN; end
            before = w.Checks;
            if ~isnan(w.levStart) && t - w.levStart > 0.5 && w.isStill(), w.Checks(1) = true; end
            if ~isnan(w.posStart) && t - w.posStart > 0.5, w.Checks(2) = true; end
            if ~isnan(w.negStart) && t - w.negStart > 0.5 && ~w.Checks(2)
                w.note("Pitch reads NEGATIVE: if you are leaning the robot FORWARD, the orientation is wrong. Press Back and redo.", 'bad');
            end
            if ~isequal(before, w.Checks)
                if all(w.Checks), w.note("Both checks passed. Press Save.", 'good');
                elseif w.Checks(1), w.note("Upright reads near 0. Now lean it forward.", 'good');
                else, w.note("Forward lean reads positive. Now stand it upright.", 'good'); end
                w.drawPicture(); w.refreshButtons();
            end
        end

        function onTimer(w)
            try
                if ~w.isOpen(), return, end
                if ~isnan(w.gyroStart), w.drawRing(min(1, (toc(w.t0) - w.gyroStart) / w.GYRO_S)); end
                if w.waitFor == "gyro" && toc(w.t0) - w.gyroStart > w.GYRO_S + 4
                    w.waitFor = ""; w.gyroStart = NaN; w.note("No 'done' from the robot. Try again.", 'bad'); w.refreshButtons();
                end
                if w.waitFor == "gt" && toc(w.t0) - w.sentAt > 40      % the robot gives up after 15 + 15 s
                    w.waitFor = ""; w.scaleRun = false; w.note("No answer to gt from the robot. Press Start to try again.", 'bad'); w.refreshButtons();
                end
                if w.waitFor == "ok h" || w.waitFor == "level" || w.waitFor == "tilt" || w.waitFor == "psave"
                    % no answer: let the user try again (the robot's printout is in the Controller log)
                    if isempty(w.hist) || toc(w.t0) - w.hist(end, 1) > 4, w.waitFor = ""; w.refreshButtons(); end
                end
                if ~isempty(w.hist) && toc(w.t0) - w.hist(end, 1) > 1, w.drawLive(); end
                con = w.app.Connected;                    % follow the link: connecting after opening the window
                if con ~= w.wasConnected
                    w.wasConnected = con;
                    if con, w.note("", 'none'); end
                    w.refreshButtons();
                end
            catch err
                fprintf(2, 'ImuCalWindow timer: %s\n', err.message);
            end
        end

        % ------------------------------------------------------------ drawing
        function drawPicture(w)
            ax = w.h.Pic; cla(ax); hold(ax, 'on');
            switch w.Step
                case 1
                    drawBiped(ax, 0, []); forwardArrow(ax);
                    badge(ax, 0, 120, 'LOCKED  -  holding rest pose', [0.75 0.4 0]);
                    handIcon(ax, -60, 80);
                case 2
                    floorLine(ax, -103); drawBiped(ax, 0, []); forwardArrow(ax);
                    noTouch(ax, -95, 95); badge(ax, 20, 125, 'hands off  2 s', [0.75 0 0]);
                    w.h.Ring = gobjects(0); w.drawRing(ternary(isnan(w.gyroStart), 0, min(1, (toc(w.t0) - w.gyroStart) / w.GYRO_S)));
                case 3
                    w.drawTurns(ax);
                case 4
                    drawBiped(ax, 0, []); forwardArrow(ax);
                    floorLine(ax, -103);
                    badge(ax, 0, 125, 'upright, by eye is enough', [0.2 0.6 0.3]);
                case 5
                    w.wedge(ax, w.TIP_LO, w.TIP_HI, [0.2 0.7 0.3], 0.18);
                    drawBiped(ax, 0, [0.85 0.85 0.85]);
                    drawBiped(ax, 90, []);
                    arcArrow(ax, 105, 5, 85);
                    plot(ax, [0 0], [0 125], '--', 'Color', [0.6 0.6 0.6]);
                    plot(ax, [0 125], [0 0], '-', 'Color', [0.2 0.6 0.3], 'LineWidth', 1.5);
                    text(ax, 70, 100, 'flat on its front', 'FontSize', 13, 'FontWeight', 'bold', 'Color', [0.1 0.5 0.2]);
                    text(ax, 70, 84, '(the exact reading)', 'FontSize', 10, 'Color', [0.1 0.5 0.2]);
                    text(ax, -125, 125, 'top toward the walking direction', 'FontSize', 10, 'Color', [0.3 0.3 0.3]);
                    forwardArrow(ax);
                case 6
                    drawBiped(ax, 0, [0.85 0.85 0.85]); drawBiped(ax, 20, []);
                    arcArrow(ax, 100, 3, 18);
                    text(ax, 60, 110, 'pitch  +', 'FontSize', 15, 'FontWeight', 'bold', 'Color', [0.1 0.5 0.2]);
                    forwardArrow(ax);
                    items = ["level reads ~0" "forward lean reads +"];
                    for k = 1:2
                        if w.Checks(k), m = '✓'; c = [0 0.55 0]; else, m = '○'; c = [0.5 0.5 0.5]; end
                        text(ax, -128, 128 - 18*(k - 1), sprintf('%s  %s', m, items(k)), 'FontSize', 12, 'Color', c, 'FontWeight', 'bold');
                    end
                    if w.Saved, badge(ax, 0, -135, 'saved on the robot  (ori = 1)', [0 0.55 0]); end
            end
            axis(ax, [-135 135 -150 140]);
        end

        function drawRing(w, frac)
            if w.Step ~= 2 || ~w.isOpen(), return, end
            ax = w.h.Pic;
            if ~isfield(w.h, 'Ring') || isempty(w.h.Ring) || ~isvalid(w.h.Ring(1))
                th = linspace(0, 2*pi, 80); cx = 95; cy = 88; r = 24; R = gobjects(1, 3);
                R(1) = patch(ax, cx + r*cos(th), cy + r*sin(th), [0.93 0.93 0.93], 'EdgeColor', [0.7 0.7 0.7]);
                R(2) = patch(ax, NaN, NaN, [0.15 0.45 0.85], 'EdgeColor', 'none');
                R(3) = text(ax, cx, cy, '', 'HorizontalAlignment', 'center', 'FontWeight', 'bold');
                w.h.Ring = R;
            end
            cx = 95; cy = 88; r = 24;
            a = pi/2 - linspace(0, 2*pi*frac, max(2, round(80*frac)));
            if frac > 0, set(w.h.Ring(2), 'XData', [cx cx + r*cos(a) cx], 'YData', [cy cy + r*sin(a) cy]);
            else, set(w.h.Ring(2), 'XData', NaN, 'YData', NaN); end
            if frac >= 1 && w.waitFor ~= "gyro", s = '✓'; elseif frac > 0, s = sprintf('%.1f s', max(0, w.GYRO_S*(1 - frac))); else, s = '2 s'; end
            w.h.Ring(3).String = s;
        end

        function drawLive(w)
            if ~w.isOpen(), return, end
            stale = isempty(w.hist) || toc(w.t0) - w.hist(end, 1) > 1;
            w.h.LiveBand.FaceAlpha = 0;
            if stale
                w.h.Lamp.Color = [0.7 0.7 0.7]; w.h.Still.Text = 'no telemetry';
                w.h.LiveTxt.String = ternary(any(w.waitFor == ["gt" "gyro"]), 'robot measuring...', 'no telemetry');
                w.h.LiveTxt.Color = [0.5 0.5 0.5];
                return
            end
            p = w.hist(end, 2); r = w.hist(end, 3);
            showP = p;
            if w.Step == 5 && ~any(isnan(w.LevelRef)), showP = p - w.LevelRef(1); end    % tip since the level reading
            setBipedPitch(w.h.LiveBot, showP);
            if w.Step == 5
                tip = w.tipAngle(); inBand = tip >= w.TIP_LO;
                w.h.LiveBand.FaceAlpha = ternary(inBand, 0.35, 0.12);
                w.h.LiveTxt.String = sprintf('tip  %.0f deg', tip);
                w.h.LiveTxt.Color = ternary(inBand, [0 0.55 0], [0.75 0.4 0]);
                w.h.Tip.Text = sprintf('tip since level %5.1f', tip);
            else
                w.h.LiveTxt.String = sprintf('pitch  %+.1f', p);
                w.h.LiveTxt.Color = ternary(w.Step == 6 && p > w.CHECK_DEG, [0 0.55 0], ...
                                    ternary(w.Step == 6 && p < -w.CHECK_DEG, [0.8 0 0], [0.15 0.15 0.15]));
                w.h.Tip.Text = '';
            end
            % bubble: the dot shows which way the top leans (pitch + = forward = up, roll + = left)
            set(w.h.BubDot, 'XData', max(-45, min(45, -r)), 'YData', max(-45, min(45, p)));
            if w.Step == 5 && ~any(isnan(w.LevelRef)), set(w.h.BubRef, 'XData', -w.LevelRef(2), 'YData', w.LevelRef(1));
            else, set(w.h.BubRef, 'XData', NaN, 'YData', NaN); end
            w.h.Num.Text = sprintf('pitch %+6.1f  roll %+6.1f', p, r);
            if w.isStill(), w.h.Lamp.Color = [0.1 0.75 0.2]; w.h.Still.Text = 'still';
            else, w.h.Lamp.Color = [0.95 0.6 0.1]; w.h.Still.Text = 'moving - hold it still'; end
        end
    end
end

% ================================================================ drawing helpers (mm, hip pivot at the origin)
function t = drawBiped(ax, pitchDeg, col)
    % side view of the robot, forward = +x. col = [] for full colour, or one colour for a ghost.
    t = hgtransform('Parent', ax);
    ghost = ~isempty(col);
    c = @(full) ternary(ghost, col, full);
    ec = ternary(ghost, col*0.9, [0.25 0.25 0.25]);
    L1 = biped.ImuCalWindow.THIGH; L2 = biped.ImuCalWindow.SHIN;
    P = @(x, y, fc, varargin) patch('Parent', t, 'XData', x, 'YData', y, 'FaceColor', fc, varargin{:});
    % bracket and battery (hung 70 mm below the hip, behind the legs)
    P([-3 3 3 -3], [-60 -60 0 0], c([0.75 0.75 0.75]), 'EdgeColor', 'none');
    rectangle('Parent', t, 'Position', [-11 -81 22 22], 'Curvature', [1 1], 'FaceColor', c([0.3 0.55 0.85]), 'EdgeColor', ec);
    % far leg (right) then near leg (left): hips -7.5 / +7.5 deg (rest pose), knees 0
    legs = {[-7.5 0], [0.62 0.62 0.62]; [7.5 0], [0.35 0.35 0.35]};
    for k = 1:2
        q = legs{k, 1}; lc = c(legs{k, 2});
        knee = L1*[sind(q(1)) -cosd(q(1))]; ank = knee + L2*[sind(q(1) + q(2)) -cosd(q(1) + q(2))];
        line('Parent', t, 'XData', [0 knee(1) ank(1)], 'YData', [0 knee(2) ank(2)], 'Color', lc, 'LineWidth', 7);
        line('Parent', t, 'XData', knee(1), 'YData', knee(2), 'Marker', 'o', 'MarkerSize', 7, 'MarkerFaceColor', lc, 'MarkerEdgeColor', ec);
        P(ank(1) + [-12 22 22 -12], ank(2) + [-4 -4 0 0], lc, 'EdgeColor', ec);   % foot, toe forward
    end
    % chassis with the boards, IMU on the Nano
    P([-45 45 45 -45], [0 0 55 55], c([0.93 0.79 0.45]), 'EdgeColor', ec, 'LineWidth', 1.2);
    P([-36 36 36 -36], [8 8 20 20], c([0.0 0.45 0.45]), 'EdgeColor', 'none');       % motor carrier
    P([-22 22 22 -22], [26 26 34 34], c([0.0 0.55 0.6]), 'EdgeColor', 'none');      % Nano
    if ~ghost
        P([-5 5 5 -5], [27 27 33 33], [0.1 0.1 0.1], 'EdgeColor', 'none');          % IMU chip
        text(0, 43, 'IMU', 'Parent', t, 'HorizontalAlignment', 'center', 'FontSize', 8, 'Color', [0.2 0.2 0.2]);
    end
    line('Parent', t, 'XData', 0, 'YData', 0, 'Marker', 'o', 'MarkerSize', 8, 'MarkerFaceColor', c([0.2 0.2 0.2]), 'MarkerEdgeColor', 'none');
    setBipedPitch(t, pitchDeg);
end

function t = drawFront(parent, rollDeg)
    % front view of the robot (looking at its front), for the gyro scale pictures
    t = hgtransform('Parent', parent);
    ec = [0.25 0.25 0.25];
    for x = [-28 28]
        line('Parent', t, 'XData', [x x], 'YData', [0 -100], 'Color', [0.35 0.35 0.35], 'LineWidth', 7);
        patch('Parent', t, 'XData', x + [-12 12 12 -12], 'YData', [-104 -104 -100 -100], 'FaceColor', [0.35 0.35 0.35], 'EdgeColor', ec);
    end
    rectangle('Parent', t, 'Position', [-33 -79 66 20], 'Curvature', [1 1], 'FaceColor', [0.3 0.55 0.85], 'EdgeColor', ec);
    patch('Parent', t, 'XData', [-46 46 46 -46], 'YData', [0 0 55 55], 'FaceColor', [0.93 0.79 0.45], 'EdgeColor', ec, 'LineWidth', 1.2);
    t.Matrix = makehgtform('zrotate', -rollDeg*pi/180);
end

function greyed(t, g)
    set(findobj(t, 'Type', 'patch'), 'FaceColor', g, 'EdgeColor', g); set(findobj(t, 'Type', 'line'), 'Color', g);
    set(findobj(t, 'Type', 'rectangle'), 'FaceColor', g, 'EdgeColor', g);
end

function setBipedPitch(t, pitchDeg)
    % + pitch = top forward = clockwise on screen (forward is +x)
    t.Matrix = makehgtform('zrotate', -pitchDeg*pi/180);
end

function forwardArrow(ax)
    plot(ax, [-40 40], [-128 -128], '-', 'Color', [0.3 0.3 0.3], 'LineWidth', 1.5);
    patch(ax, [40 30 30], [-128 -123 -133], [0.3 0.3 0.3], 'EdgeColor', 'none');
    text(ax, 0, -140, 'walking direction', 'HorizontalAlignment', 'center', 'FontSize', 9, 'Color', [0.3 0.3 0.3]);
end

function arcArrow(ax, R, a0, a1)
    a = linspace(a0, a1, 30) * pi/180;
    plot(ax, R*sin(a), R*cos(a), '-', 'Color', [0.1 0.5 0.2], 'LineWidth', 2.5);
    e = a(end); d = [cos(e) -sin(e)];             % tangent, clockwise
    p = R*[sin(e) cos(e)]; n = [-d(2) d(1)];
    patch(ax, p(1) + [8*d(1) -4*n(1) 4*n(1)], p(2) + [8*d(2) -4*n(2) 4*n(2)], [0.1 0.5 0.2], 'EdgeColor', 'none');
end

function spiritLevel(ax, x, y, ~)
    rectangle(ax, 'Position', [x - 40 y - 1 80 12], 'Curvature', 0.4, 'FaceColor', [0.95 0.85 0.2], 'EdgeColor', [0.4 0.35 0.1]);
    rectangle(ax, 'Position', [x - 14 y + 2 28 6], 'Curvature', 1, 'FaceColor', [0.75 0.95 0.75], 'EdgeColor', [0.3 0.5 0.3]);
    rectangle(ax, 'Position', [x - 4 y + 3 8 4], 'Curvature', 1, 'FaceColor', [1 1 1], 'EdgeColor', 'none');
    plot(ax, [x - 6 x - 6], [y + 2 y + 8], 'k-'); plot(ax, [x + 6 x + 6], [y + 2 y + 8], 'k-');
end

function badge(ax, x, y, s, col)
    text(ax, x, y, s, 'HorizontalAlignment', 'center', 'FontSize', 12, 'FontWeight', 'bold', 'Color', col, ...
         'BackgroundColor', [1 1 1], 'EdgeColor', col, 'Margin', 4);
end

function floorLine(ax, y)
    patch(ax, [-130 130 130 -130], [y y y - 8 y - 8], [0.88 0.88 0.88], 'EdgeColor', 'none');
    plot(ax, [-130 130], [y y], 'Color', [0.5 0.5 0.5], 'LineWidth', 1.5);
end

function noTouch(ax, x, y)
    % open hand with a red "no" circle
    handIcon(ax, x, y);
    th = linspace(0, 2*pi, 60);
    plot(ax, x + 20*cos(th), y + 20*sin(th), '-', 'Color', [0.8 0 0], 'LineWidth', 3);
    plot(ax, x + [-14 14], y + [-14 14], '-', 'Color', [0.8 0 0], 'LineWidth', 3);
end

function handIcon(ax, x, y)
    sk = [0.98 0.82 0.68]; ed = [0.55 0.4 0.3];
    rectangle(ax, 'Position', [x - 9 y - 12 18 16], 'Curvature', 0.5, 'FaceColor', sk, 'EdgeColor', ed);
    for k = 0:3, rectangle(ax, 'Position', [x - 9 + 4.6*k y + 1 4 12], 'Curvature', 1, 'FaceColor', sk, 'EdgeColor', ed); end
    rectangle(ax, 'Position', [x - 15 y - 6 8 4], 'Curvature', 1, 'FaceColor', sk, 'EdgeColor', ed);
end

function v = ternary(c, a, b)
    if c, v = a; else, v = b; end
end

classdef ControllerApp < handle
    % CONTROLLERAPP  Window for driving the Team ABC biped over Bluetooth LE (pc_controller/SPEC.md v0.3).
    %   app = biped.ControllerApp(link, logDir)              link: biped.BleLink (robot) or biped.SimLink
    %   app = biped.ControllerApp(link, logDir, 'Visible', false)   (headless, for tests)
    %   The robot is the authority: the buttons follow the state it reports, and it refuses anything not allowed.
    properties (Constant)
        KEEPALIVE_S = 1.0          % 'k' to the robot while connected (SPEC 5: 1 s; robot locks after 3 s of silence)
        REPLY_TIMEOUT_S = 0.5      % no ok / err within this -> "no reply"
        BATT_WARN_V = 3.5          % battery warning level (single 18650 cell)
        CHART_S = 10               % strip chart length
        % commands the robot answers only with printout (no ok / err): never wait for a reply to these
        NO_REPLY = ["cal" "j" "q" "p" "o" "g" "kp" "ki" "kd" "gains" "legs" "t" "?" "help"]
        SLOW = ["plist" "pget" "pset" "psave" "pload" "pdef" "map" "center" "ver" "ota"]   % replies queue behind printout: wait up to 3 s
        MOTOR_MAX_DEG = 85         % Motors window: servo angle range from mid travel (firmware SERVO_MIN_US / MAX_US = 1500 -+ 950 us)
        MOTOR_TX_S = 0.12          % Motors window: at most one slider update per motor every 0.12 s (Bluetooth drops faster writes)
        OTA_CHUNK = 128            % firmware update: data bytes per Bluetooth write (+ 4-byte offset)
        JOINT_LABELS = ["Left hip" "Left knee" "Right hip" "Right knee"]
        JOINT_CODES = ["lh" "lk" "rh" "rk"]
        CONN_PARAMS = ["con_lh" "con_lk" "con_rh" "con_rk"]
        REV_PARAMS = ["rev_lh" "rev_lk" "rev_rh" "rev_rk"]   % servo direction reversed (firmware Joints::rev)
    end
    properties
        Link                       % biped.BleLink or biped.SimLink
        Fig
        RobotName = "ABC-Biped"
    end
    properties (SetAccess = private)
        Connected = false
        RobotState = "-"           % from the telemetry line
        Locked = true
        Batt = NaN
        Pitch = NaN
        Roll = NaN
        LastReply = ""
        LastEvent = ""
        LogFile = ""
        Btn = struct()             % buttons by name
        Lbl = struct()
        % control constants on the robot (Tuning window; firmware Params.h)
        Params                     % containers.Map name -> value, as last reported by the robot ("pv" lines)
        ParamNames = strings(0)    % in the robot's order
        ParamsStatus = ""          % "saved" / "unsaved" (robot's values vs its flash), from "pend"
        Edited = strings(0)        % names edited in the table but not yet confirmed by the robot
        Tune = struct()            % Tuning window handles
        FwVersion = ""             % last "ver <name> <size> <crc> <build>" line from the robot
        Mot = struct()             % Motors window handles
        MotorDeg = nan(1, 4)       % Motors window: last angle sent to each motor [deg from mid travel] (NaN = not set / limp)
        Imu = []                   % IMU calibration window (biped.ImuCalWindow)
    end
    properties (Access = private)
        tmr = []
        tick = 0
        pending = struct('cmd', "", 't', 0)
        wantConnected = false
        lastReconnect = 0
        misses = 0
        lastTx = -inf
        fid = -1
        t0
        hist = zeros(0, 3)         % [pc_time pitch roll]
        ax
        hPitch
        hRoll
        lastDraw = 0
        logBox
        editVals                   % containers.Map name -> value typed in the table
        connShown = nan(1, 4)      % robot wiring last copied into the drop-downs (so a user's pick is not overwritten)
        otaReply = ""              % last "ok ota" / "err ota ..." line
        otaStatus = ""             % last "ota <state> ..." line (reply to a plain "ota")
        motorWant = nan(1, 4)      % Motors window: slider values not sent yet
        lastMotorTx = -inf
    end

    methods
        function app = ControllerApp(link, logDir, varargin)
            p = inputParser; p.addParameter('Visible', true); p.parse(varargin{:});
            app.Link = link; app.t0 = tic;
            app.Params = containers.Map('KeyType', 'char', 'ValueType', 'double');
            app.editVals = containers.Map('KeyType', 'char', 'ValueType', 'double');
            link.LineFcn = @(line) app.onLine(line);
            if ~exist(logDir, 'dir'), mkdir(logDir); end
            app.LogFile = string(fullfile(logDir, "session_" + string(datetime('now', 'Format', 'yyyyMMdd_HHmmss')) + ".csv"));
            app.fid = fopen(app.LogFile, 'w');
            if app.fid > 0, fprintf(app.fid, 'pc_time_s,dir,text\n'); end
            app.buildUi(p.Results.Visible);
            app.tmr = timer('ExecutionMode', 'fixedSpacing', 'Period', 0.25, 'BusyMode', 'drop', ...
                            'TimerFcn', @(~, ~) app.onTimer(), 'Name', 'biped-controller');
            start(app.tmr);
            app.refresh();
        end

        function delete(app)
            if ~isempty(app.tmr) && isvalid(app.tmr), stop(app.tmr); delete(app.tmr); end
            try, app.Link.disconnect(); catch, end
            if isa(app.Link, 'biped.SimLink') && isvalid(app.Link), delete(app.Link); end   % stop the simulated robot too
            if app.fid > 0, fclose(app.fid); app.fid = -1; end
            if isfield(app.Tune, 'Fig') && isvalid(app.Tune.Fig), delete(app.Tune.Fig); end
            if isfield(app.Mot, 'Fig') && isvalid(app.Mot.Fig), delete(app.Mot.Fig); end
            if ~isempty(app.Imu) && isvalid(app.Imu), delete(app.Imu); end
            if ~isempty(app.Fig) && isvalid(app.Fig), delete(app.Fig); end
        end

        % ---------------------------------------------------------------- connection
        function connect(app)
            app.wantConnected = true;
            app.setStatus("scanning for " + app.RobotName + "...");
            drawnow;
            try
                app.Link.connect(app.RobotName);
                app.Connected = true;
                app.log('info', "connected" + sprintf(" (RSSI %g dBm)", app.Link.Rssi));
                app.setStatus("connected");
                app.send('i');
            catch err
                app.Connected = false;
                app.setStatus("not connected: " + err.message);
                app.log('info', "connect failed: " + err.message);
            end
            app.lastReconnect = toc(app.t0);
            app.refresh();
        end

        function disconnect(app)
            app.wantConnected = false;
            app.Connected = false; app.RobotState = "-";        % first, so the timer stops sending during the release
            try, app.Link.disconnect(); catch, end
            app.log('info', "disconnected by user"); app.setStatus("disconnected");
            app.refresh();
        end

        % ---------------------------------------------------------------- commands
        function send(app, cmd)
            % send one command line; replies arrive in onLine
            cmd = string(cmd);
            if ~app.Connected, app.setReply("not connected - nothing sent"); return, end
            try
                app.Link.send(cmd);
                app.lastTx = toc(app.t0);
                app.log('tx', cmd);
                w = lower(strtok(cmd));          % replies name the command word only ("ok pset")
                if w ~= "k" && ~any(w == app.NO_REPLY), app.pending = struct('cmd', w, 't', toc(app.t0)); end
            catch err
                app.linkLost("send failed: " + err.message);
            end
        end
        function estop(app)
            app.send('x');            % immediate; never waits for the keep-alive
        end

        % ---------------------------------------------------------------- motors (one servo at a time, firmware sa / center)
        function openMotors(app)
            % the Motors window: a slider per servo (angle from the middle of its travel) and a Home button per servo
            if isfield(app.Mot, 'Fig') && isvalid(app.Mot.Fig), figure(app.Mot.Fig); return, end
            app.buildMotors();
            if app.Connected && ~all(arrayfun(@(k) isKey(app.Params, char(app.CONN_PARAMS(k))) && isKey(app.Params, char(app.REV_PARAMS(k))), 1:4))
                app.send('plist');
            end
            app.refreshMotors();
        end
        function setMotor(app, k, deg)
            % move motor k (1-4 = left hip, left knee, right hip, right knee) to deg from mid travel (sent within 0.12 s)
            deg = round(max(-app.MOTOR_MAX_DEG, min(app.MOTOR_MAX_DEG, double(deg))));
            app.motorWant(k) = deg;
            if isfield(app.Mot, 'Fig') && isvalid(app.Mot.Fig), app.Mot.Slider(k).Value = deg; app.Mot.Edit(k).Value = deg; end
            app.flushMotors();
        end
        function homeMotor(app, k)
            % motor k to the middle of its travel (firmware "center <joint>"); k = 0: every motor
            app.motorWant(:) = NaN;
            if k == 0, app.send('center'); app.MotorDeg(:) = 0; ks = 1:4;
            else, app.send(sprintf('center %s', app.JOINT_CODES(k))); app.MotorDeg(k) = 0; ks = k; end
            app.lastMotorTx = toc(app.t0);
            if isfield(app.Mot, 'Fig') && isvalid(app.Mot.Fig)
                for j = ks, app.Mot.Slider(j).Value = 0; app.Mot.Edit(j).Value = 0; end
            end
            app.refreshMotors();
        end
        function leaveMotors(app)
            % back to the rest pose with every servo powered (h)
            app.send('h'); app.motorWant(:) = NaN; app.MotorDeg(:) = NaN; app.refreshMotors();
        end
        function setReversed(app, k, tf)
            % motor k turns the other way: + and - swap for that joint everywhere (walking, standing and the sliders).
            % Firmware param rev_<joint>; Save on robot keeps it. A motor already at an angle is re-sent so it obeys at once.
            app.send(sprintf('pset %s %d', app.REV_PARAMS(k), double(logical(tf))));
            if ~isnan(app.MotorDeg(k)), app.motorWant(k) = app.MotorDeg(k); app.MotorDeg(k) = NaN; end
            app.refreshMotors();
        end
        function rest(app)
            % the low-power rest pose (firmware h: stop, balance off, glide into the rest pose), then lock
            app.send('h'); app.send('l');
        end
    end
    methods (Access = private)
        function flushMotors(app)
            % send the newest slider value of each motor, at most every MOTOR_TX_S
            if ~app.Connected || all(isnan(app.motorWant)), return, end
            t = toc(app.t0);
            if t - app.lastMotorTx < app.MOTOR_TX_S, return, end
            for k = find(~isnan(app.motorWant))
                if app.motorWant(k) ~= app.MotorDeg(k) || isnan(app.MotorDeg(k))
                    app.send(sprintf('sa %s %d', app.JOINT_CODES(k), app.motorWant(k)));
                    app.MotorDeg(k) = app.motorWant(k);
                end
                app.motorWant(k) = NaN;
            end
            app.lastMotorTx = t;
            app.refreshMotors();
        end
        function buildMotors(app)
            vis = 'on'; if ~isempty(app.Fig) && isvalid(app.Fig), vis = app.Fig.Visible; end
            M.Fig = uifigure('Name', 'Motors - one servo at a time', 'Position', [200 120 860 380], 'Visible', vis);
            g = uigridlayout(M.Fig, [7 7]); g.RowHeight = {56, 44, 44, 44, 44, 40, '1x'};
            g.ColumnWidth = {90, 60, '1x', 70, 80, 90, 90};
            h = uilabel(g, 'Text', ['Angle of each servo from the middle of its travel (0 = 1500 us), -85 to +85 deg. + should swing ' ...
                'the joint FORWARD (hip: thigh forward; knee: shin forward). If it goes the other way, tick Reversed for that servo, ' ...
                'then Save on robot. The zeros and joint limits are NOT applied here, so watch that a leg does not hit the chassis. ' ...
                'A servo stays limp until you move or home it. The robot is locked while you do this; Leave goes to the rest pose.'], ...
                'WordWrap', 'on'); h.Layout.Column = [1 7];
            for k = 1:4
                uilabel(g, 'Text', app.JOINT_LABELS(k), 'FontWeight', 'bold');
                M.Conn(k) = uilabel(g, 'Text', '-', 'Tooltip', 'Connector this joint is on (change it in Tuning > Wiring)');
                M.Slider(k) = uislider(g, 'Limits', [-app.MOTOR_MAX_DEG app.MOTOR_MAX_DEG], 'Value', 0, ...
                    'MajorTicks', -80:20:80, 'MinorTicks', -85:5:85, ...
                    'ValueChangingFcn', @(~, e) app.setMotor(k, e.Value), 'ValueChangedFcn', @(s, ~) app.setMotor(k, s.Value));
                M.Edit(k) = uieditfield(g, 'numeric', 'Limits', [-app.MOTOR_MAX_DEG app.MOTOR_MAX_DEG], 'Value', 0, ...
                    'ValueDisplayFormat', '%.0f deg', 'ValueChangedFcn', @(s, ~) app.setMotor(k, s.Value));
                M.Home(k) = uibutton(g, 'Text', 'Home', 'Tooltip', 'This servo to the middle of its travel (1500 us)', ...
                    'ButtonPushedFcn', @(~, ~) app.homeMotor(k));
                M.Rev(k) = uicheckbox(g, 'Text', 'Reversed', 'Tooltip', ...
                    'Swap + and - for this servo (walking, standing and this slider). Save on robot keeps it.', ...
                    'ValueChangedFcn', @(s, ~) app.setReversed(k, s.Value));
                M.State(k) = uilabel(g, 'Text', 'limp');
            end
            M.HomeAll = uibutton(g, 'Text', 'Home all', 'FontWeight', 'bold', 'Tooltip', 'Every servo to the middle of its travel', ...
                'ButtonPushedFcn', @(~, ~) app.homeMotor(0));
            M.HomeAll.Layout.Row = 6; M.HomeAll.Layout.Column = [1 2];
            M.Leave = uibutton(g, 'Text', 'Leave (rest pose)', 'Tooltip', 'Every servo powered, into the rest pose (h)', ...
                'ButtonPushedFcn', @(~, ~) app.leaveMotors());
            M.Leave.Layout.Row = 6; M.Leave.Layout.Column = 3;
            M.Save = uibutton(g, 'Text', 'Save on robot', 'Tooltip', ...
                'Store the directions (and every other setting) in the robot''s flash, so they are kept after a restart', ...
                'ButtonPushedFcn', @(~, ~) app.send('psave'));
            M.Save.Layout.Row = 6; M.Save.Layout.Column = [4 5];
            M.Status = uilabel(g, 'Text', ''); M.Status.Layout.Row = 6; M.Status.Layout.Column = [6 7];
            app.Mot = M;
        end
        function refreshMotors(app)
            if ~isfield(app.Mot, 'Fig') || ~isvalid(app.Mot.Fig), return, end
            M = app.Mot; en = matlab.lang.OnOffSwitchState(app.Connected);
            manual = app.RobotState == "CAL";
            % the robot left motor mode (h, reset, ...); give a fresh command 1 s for the telemetry to show CAL
            if ~manual && app.RobotState ~= "-" && toc(app.t0) - app.lastMotorTx > 1, app.MotorDeg(:) = NaN; end
            for k = 1:4
                M.Slider(k).Enable = en; M.Edit(k).Enable = en; M.Home(k).Enable = en;
                c = char(app.CONN_PARAMS(k));
                if isKey(app.Params, c), M.Conn(k).Text = sprintf('C%d', round(app.Params(c))); else, M.Conn(k).Text = '-'; end
                r = char(app.REV_PARAMS(k)); M.Rev(k).Enable = matlab.lang.OnOffSwitchState(app.Connected && isKey(app.Params, r));
                if isKey(app.Params, r), M.Rev(k).Value = app.Params(r) >= 0.5; end
                if isnan(app.MotorDeg(k)), M.State(k).Text = ternary(manual, "limp", "-");
                else, M.State(k).Text = sprintf('%+d deg', round(app.MotorDeg(k))); end
            end
            M.HomeAll.Enable = en; M.Leave.Enable = en; M.Save.Enable = en;
            if ~app.Connected, M.Status.Text = "not connected";
            elseif manual, M.Status.Text = "motor mode: robot locked";
            else, M.Status.Text = "robot " + app.RobotState + " (move or home a servo to start)"; end
        end
    end
    methods
        % ---------------------------------------------------------------- tuning (control constants, firmware Params.h)
        function openImuCal(app)
            % the IMU calibration window: gyro bias (g) and orientation (o level, o tipped forward) with pictures
            if ~isempty(app.Imu) && isvalid(app.Imu) && app.Imu.isOpen(), figure(app.Imu.Fig); return, end
            vis = 'on'; if ~isempty(app.Fig) && isvalid(app.Fig), vis = app.Fig.Visible; end
            app.Imu = biped.ImuCalWindow(app, vis);
        end
        function openTuning(app)
            % the Tuning window: read / change / save the robot's control constants over Bluetooth
            if isfield(app.Tune, 'Fig') && isvalid(app.Tune.Fig), figure(app.Tune.Fig); return, end
            app.buildTuning(); app.connShown = nan(1, 4);
            if app.Connected, app.send('plist'); end
            app.refreshTuning();
        end
        function editParam(app, name, value)
            % same as typing a value in the table (sent with sendChanges)
            name = char(name);
            app.editVals(name) = double(value);
            if ~any(app.Edited == string(name)), app.Edited(end + 1) = string(name); end
            app.refreshTuning();
        end
        function sendChanges(app)
            % one "pset" per edited value; the robot answers each with its new value ("pv") and "ok pset"
            for nm = app.Edited
                app.send(sprintf('pset %s %.7g', nm, app.editVals(char(nm))));
            end
        end
        function ok = applyWiring(app, conns)
            % put each joint on a connector: conns = [left hip, left knee, right hip, right knee], each 1-4, all different
            % (default: the Tuning window's drop-downs). Sends "map <joint> <connector>" for each joint that changes.
            if nargin < 2, conns = arrayfun(@(k) sscanf(app.Tune.Conn(k).Value, 'C%d'), 1:4); end
            ok = numel(unique(conns)) == 4 && all(ismember(conns, 1:4));
            if ~ok, app.setReply("wiring not applied: every joint needs its own connector (C1-C4)"); return, end
            cur = nan(1, 4);
            for k = 1:4, if isKey(app.Params, char(app.CONN_PARAMS(k))), cur(k) = app.Params(char(app.CONN_PARAMS(k))); end, end
            for k = 1:4
                % a swap earlier in this loop may already have put this joint where it should be
                if cur(k) ~= conns(k)
                    app.send(sprintf('map %s %d', app.JOINT_CODES(k), conns(k)));
                    old = cur(k); cur(cur == conns(k)) = old; cur(k) = conns(k);      % what the robot's swap does
                end
            end
            app.send('plist');            % read the robot's map back
        end

        function info = updateFirmware(app, binFile, progress)
            % Install a compiled sketch (.bin) on the robot over Bluetooth (firmware Ota.h) and check it runs.
            %   progress: optional @(fraction 0..1, text). The robot must be connected; it is locked here, its servos
            %   go limp while the program is rewritten, then it restarts. Saved control constants are kept.
            %   info: struct with fields ok, version (the robot's ver line after the restart), seconds, bytes, packed.
            %   Errors (with the robot's reason) if the robot refuses or the image does not check out; the robot then
            %   keeps running its old program.
            if nargin < 3 || isempty(progress), progress = @(f, s) []; end
            t0 = tic;
            fid = fopen(binFile, 'r'); if fid < 0, error('biped:ota', 'cannot read %s', binFile); end
            raw = fread(fid, inf, '*uint8')'; fclose(fid);
            if numel(raw) < 1024, error('biped:ota', '%s is not a compiled sketch (%d bytes)', binFile, numel(raw)); end
            if ~app.Connected, error('biped:ota', 'not connected to the robot'); end
            progress(0, sprintf('compressing %d bytes...', numel(raw)));
            packed = biped.lzssPack(raw); rc = biped.crc32(raw); cc = biped.crc32(packed); n = numel(packed);
            app.log('info', sprintf('firmware update: %s, %d bytes, packed %d, crc %08x', binFile, numel(raw), n, rc));
            app.send('l'); app.waitUntil(@() app.Locked, 3);
            r = app.otaCmd(sprintf('ota begin %x %x %08x %08x', n, numel(raw), cc, rc), 5);
            if r ~= "ok ota", error('biped:ota', 'the robot refused the update: %s', r); end
            tSend = tic;
            try
                for off = 0:app.OTA_CHUNK:n-1
                    app.Link.writeData([typecast(uint32(off), 'uint8') packed(off+1:min(n, off+app.OTA_CHUNK))]);
                    app.lastTx = toc(app.t0);          % (no keep-alive needed while this runs)
                    if mod(off/app.OTA_CHUNK, 8) == 0
                        progress(0.03 + 0.82*off/n, sprintf('sending %d / %d bytes (%.0f s)', off, n, toc(tSend)));
                    end
                end
            catch err
                try, app.send('ota abort'); catch, end
                rethrow(err);
            end
            progress(0.86, 'the robot is checking the image...');
            % The reply can be late: lines received while the data was being sent are worked through first (2026-11-26:
            % 17 s of old telemetry came before it and the 15 s wait gave up, with the image ready on the robot).
            r = app.otaCmd('ota end', 60);
            if r == "no reply"                              % ask for the state: "ota ready <n>/<n>" = checked and staged
                app.otaStatus = ""; r2 = app.otaCmd('ota', 30);
                if r2 == "ok ota" && startsWith(app.otaStatus, "ota ready"), r = "ok ota"; end
            end
            if r ~= "ok ota", error('biped:ota', 'the robot rejected the image: %s (its old program keeps running)', r); end
            progress(0.88, 'installing: the robot restarts (servos limp)...');
            app.otaCmd('ota apply', 3);                     % (the reply can be lost in the restart)
            app.FwVersion = "";
            app.waitUntil(@() ~app.Connected, 15);           % the link check notices the restart
            progress(0.9, 'waiting for the robot to come back...');
            if ~app.waitUntil(@() app.Connected, 90)
                error('biped:ota', 'the robot did not come back within 90 s after the update (reconnect, then send ver)');
            end
            progress(0.96, 'checking the version...');
            f = split(app.readVersion());
            ok = numel(f) >= 4 && str2double(f(3)) == numel(raw) && strcmpi(f(4), sprintf('%08x', rc));
            info = struct('ok', ok, 'version', app.FwVersion, 'seconds', toc(t0), 'bytes', numel(raw), 'packed', n, ...
                          'sendSeconds', toc(tSend));
            app.log('info', sprintf('firmware update finished: %s (%s)', string(ternary(ok, 'OK', 'VERSION MISMATCH')), app.FwVersion));
            progress(1, string(ternary(ok, 'done: ', 'the robot runs a different program: ')) + app.FwVersion);
        end

        function v = readVersion(app)
            % ask the robot which program it runs: "ver <name> <size> <crc32 hex> <build date time>" ("" if no answer)
            app.FwVersion = "";
            for k = 1:3
                app.send('ver');
                if app.waitUntil(@() app.FwVersion ~= "", 4), break, end
            end
            v = app.FwVersion;
        end
        function r = otaCmd(app, cmd, tmax)
            % send one firmware-update command ("ota ...") and wait up to tmax s for its "ok ota" / "err ota <why>"
            app.otaReply = ""; app.send(cmd);
            app.waitUntil(@() app.otaReply ~= "", tmax);
            r = app.otaReply; if r == "", r = "no reply"; end
        end

        function lines = exportConfig(app, file)
            % config.h lines for the values the robot reported (for the next USB upload, which resets the flash)
            lines = biped.configLines(app.Params);
            if nargin > 1 && strlength(string(file)) > 0
                fid = fopen(file, 'w'); fprintf(fid, '%s\n', lines); fclose(fid);
                app.addLog("config.h lines written to " + string(file));
            end
        end
    end

    methods (Access = private)
        % ---------------------------------------------------------------- incoming lines
        function onLine(app, line)
            line = string(line);
            if startsWith(line, "T")
                ok = false;
                if startsWith(line, "T,")             % long form: T,<ms>,<state>,<locked>,<pitch>,<roll>,<battery V>
                    f = split(line, ",");
                    if numel(f) >= 7
                        app.RobotState = f(3); app.Locked = f(4) == "1";
                        app.Pitch = str2double(f(5)); app.Roll = str2double(f(6)); app.Batt = str2double(f(7)); ok = true;
                    end
                elseif strlength(line) >= 3            % compact (one BLE packet): T<state letter><locked>,<pitch x10>,<roll x10>,<V x100>
                    f = split(extractAfter(line, 3), ",");
                    if numel(f) >= 4
                        names = struct('L', "LOCKED", 'S', "STANDING", 'A', "STARTING", 'W', "WALKING", 'P', "STOPPING", ...
                                       'H', "HOMING", 'F', "FALLEN", 'X', "LIMP", 'C', "CAL", 'O', "HOLD");
                        c = char(extractBetween(line, 2, 2));
                        if isfield(names, c), app.RobotState = names.(c); else, app.RobotState = string(c); end
                        app.Locked = extractBetween(line, 3, 3) == "1";
                        app.Pitch = str2double(f(2))/10; app.Roll = str2double(f(3))/10;
                        b = str2double(f(4)); if b < 0, app.Batt = NaN; else, app.Batt = b/100; end
                        ok = true;
                    end
                end
                if ok
                    if ~isempty(app.Imu) && isvalid(app.Imu), app.Imu.onTele(app.Pitch, app.Roll, app.RobotState); end
                    app.hist(end + 1, :) = [toc(app.t0) app.Pitch app.Roll];
                    app.hist(app.hist(:, 1) < toc(app.t0) - app.CHART_S, :) = [];
                end
                app.log('rx', line);
                app.refresh(false);
                return
            end
            app.log('rx', line);
            if ~isempty(app.Imu) && isvalid(app.Imu), app.Imu.onLine(line); end
            if startsWith(line, "pv ")                 % pv <name> <value>: one control constant
                f = split(line);
                if numel(f) >= 3
                    nm = char(f(2));
                    if ~isKey(app.Params, nm), app.ParamNames(end + 1) = string(nm); end
                    app.Params(nm) = str2double(f(3));
                    app.Edited(app.Edited == string(nm)) = [];       % the robot confirmed it
                end
                app.refreshTuning(); return
            elseif startsWith(line, "pend ")           % pend <count> <saved|unsaved>: end of plist
                f = split(line);
                if numel(f) >= 3, app.ParamsStatus = f(3); app.setReply(sprintf("%s control constants read (%s on the robot)", f(2), f(3))); end
                app.refreshTuning(); return
            end
            if startsWith(line, "ota "), app.otaStatus = line; end   % state line of the update ("ota ready 108457/108457")
            if startsWith(line, "ver ")
                app.FwVersion = line;                     % (shown in the log below)
            end
            if startsWith(line, "ok ") || startsWith(line, "err ")
                parts = split(line); cmd = parts(2);
                if cmd == "ota", app.otaReply = line; end
                if cmd == app.pending.cmd, app.pending.cmd = ""; end
                if cmd ~= "k", app.setReply(line); end
                if line == "ok psave", app.ParamsStatus = "saved"; app.refreshTuning(); end
                if any(line == ["ok pset" "ok pload" "ok pdef"]) && app.ParamsStatus ~= "", app.ParamsStatus = "unsaved"; end
                if any(line == ["ok pload" "ok pdef"]), app.send('plist'); end     % show what the robot has now
            elseif startsWith(line, "ev ")
                app.LastEvent = extractAfter(line, 3);
                app.setReply("robot: " + app.LastEvent);
            else
                app.addLog("robot: " + line);           % calibration / tuning printout
            end
            app.refresh();
        end

        function addLog(app, s)
            s = string(datetime('now', 'Format', 'HH:mm:ss')) + "  " + s;
            for box = {app.logBox, app.tuneLog()}
                b = box{1};
                if ~isempty(b) && isvalid(b), v = [s; string(b.Value)]; b.Value = v(1:min(end, 200)); end
            end
        end
        function b = tuneLog(app)
            b = []; if isfield(app.Tune, 'Log') && isvalid(app.Tune.Log), b = app.Tune.Log; end
        end

        function buildTuning(app)
            vis = 'on'; if ~isempty(app.Fig) && isvalid(app.Fig), vis = app.Fig.Visible; end
            T.Fig = uifigure('Name', 'Robot tuning - control constants', 'Position', [160 80 720 640], 'Visible', vis);
            g = uigridlayout(T.Fig, [6 1]); g.RowHeight = {24, '1x', 34, 34, 34, 130};
            T.Status = uilabel(g, 'Text', '-', 'FontWeight', 'bold');
            T.Table = uitable(g, 'ColumnName', {'Name', 'Value', 'Changed', 'What it is'}, ...
                              'ColumnEditable', [false true false false], 'ColumnFormat', {'char', 'numeric', 'char', 'char'}, ...
                              'ColumnWidth', {70, 100, 60, 'auto'}, 'RowName', {}, 'CellEditCallback', @(~, e) app.onTuneEdit(e));
            b = uigridlayout(g, [1 7]); b.Padding = [0 0 0 0];
            T.Read   = uibutton(b, 'Text', 'Read from robot', 'ButtonPushedFcn', @(~, ~) app.send('plist'));
            T.Send   = uibutton(b, 'Text', 'Send changes', 'FontWeight', 'bold', 'ButtonPushedFcn', @(~, ~) app.sendChanges());
            T.Save   = uibutton(b, 'Text', 'Save on robot', 'Tooltip', 'Stores the values in the robot''s flash (lock the robot first). They are used at every start-up.', ...
                                'ButtonPushedFcn', @(~, ~) app.send('psave'));
            T.Load   = uibutton(b, 'Text', 'Undo to saved', 'ButtonPushedFcn', @(~, ~) app.send('pload'));
            T.Def    = uibutton(b, 'Text', 'config.h values', 'Tooltip', 'The values compiled into the firmware (not saved until Save on robot)', ...
                                'ButtonPushedFcn', @(~, ~) app.send('pdef'));
            T.Export = uibutton(b, 'Text', 'Export config.h...', 'ButtonPushedFcn', @(~, ~) app.onExport());
            T.Fw     = uibutton(b, 'Text', 'Update firmware...', 'Tooltip', ...
                                'Install a new program over Bluetooth: pick a sketch (.ino, compiled here with arduino-cli) or a compiled .bin', ...
                                'ButtonPushedFcn', @(~, ~) app.onUpdateFw());
            % wiring: which connector each joint's servo is plugged into, and the servo centring pose (all servos; one
            % motor at a time is in the Motors window)
            wr = uigridlayout(g, [1 12]); wr.Padding = [0 0 0 0];
            wr.ColumnWidth = {62, 52, 62, 52, 60, 52, 66, 52, 70, 'fit', 110, 70};
            uilabel(wr, 'Text', 'Wiring:', 'FontWeight', 'bold');
            items = {'C1', 'C2', 'C3', 'C4'};
            for k = 1:4
                uilabel(wr, 'Text', app.JOINT_LABELS(k), 'HorizontalAlignment', 'right');
                T.Conn(k) = uidropdown(wr, 'Items', items, 'Value', items{k}, 'Tooltip', 'Servo connector: C1 = D2, C2 = D3, C3 = D4, C4 = D5');
            end
            T.MapBtn = uibutton(wr, 'Text', 'Apply wiring', 'ButtonPushedFcn', @(~, ~) app.applyWiring());
            T.Center = uibutton(wr, 'Text', 'Center all', 'FontWeight', 'bold', ...
                                'Tooltip', 'Every servo to the middle of its travel (1500 us), for fitting the legs fully extended. Locks the robot.', ...
                                'ButtonPushedFcn', @(~, ~) app.send('center'));
            T.Leave = uibutton(wr, 'Text', 'Leave', 'Tooltip', 'Leave centring / calibration: back to the standing pose (h)', ...
                               'ButtonPushedFcn', @(~, ~) app.send('h'));
            c = uigridlayout(g, [1 3]); c.Padding = [0 0 0 0]; c.ColumnWidth = {150, '1x', 80};
            uilabel(c, 'Text', 'Calibration command:');
            T.Cmd = uieditfield(c, 'Placeholder', 'cal | j <joint> <us> | q <joint> <deg> | p | o | g | h', 'ValueChangedFcn', @(~, ~) app.onTuneCmd());
            T.CmdBtn = uibutton(c, 'Text', 'Send', 'ButtonPushedFcn', @(~, ~) app.onTuneCmd());
            T.Log = uitextarea(g, 'Editable', 'off', 'Value', {''});
            app.Tune = T;
        end

        function refreshTuning(app)
            if ~isfield(app.Tune, 'Fig') || ~isvalid(app.Tune.Fig), return, end
            T = app.Tune; n = numel(app.ParamNames);
            d = cell(n, 4);
            for i = 1:n
                nm = char(app.ParamNames(i)); ed = any(app.Edited == string(nm));
                v = app.Params(nm); if ed, v = app.editVals(nm); end
                d(i, :) = {nm, v, ternary(ed, 'not sent', ''), biped.paramInfo(nm)};
            end
            T.Table.Data = d;
            st = "no values yet - press Read from robot";
            if n > 0, st = sprintf("%d values on the robot", n); end
            if app.ParamsStatus == "saved", st = st + " - same as saved in its flash";
            elseif app.ParamsStatus == "unsaved", st = st + " - CHANGED since the last save (Save on robot keeps them after a restart)"; end
            if ~isempty(app.Edited), st = st + sprintf(" - %d edit(s) not sent", numel(app.Edited)); end
            T.Status.Text = st;
            en = matlab.lang.OnOffSwitchState(app.Connected);
            for k = ["Read" "Save" "Load" "Def" "CmdBtn" "MapBtn" "Center" "Leave" "Fw"], T.(k).Enable = en; end
            % wiring drop-downs follow the robot's con_* values (unless the user is changing them)
            if all(arrayfun(@(k) isKey(app.Params, char(app.CONN_PARAMS(k))), 1:4))
                rc = arrayfun(@(k) round(app.Params(char(app.CONN_PARAMS(k)))), 1:4);
                if ~isequal(rc, app.connShown) && all(ismember(rc, 1:4))
                    for k = 1:4, T.Conn(k).Value = sprintf('C%d', rc(k)); end
                    app.connShown = rc;
                end
            end
            T.Send.Enable = matlab.lang.OnOffSwitchState(app.Connected && ~isempty(app.Edited));
            T.Export.Enable = matlab.lang.OnOffSwitchState(n > 0);
        end

        function onTuneEdit(app, e)
            nm = app.Tune.Table.Data{e.Indices(1), 1}; v = e.NewData;
            if ischar(v) || isstring(v), v = str2double(v); end
            if isnan(v), app.refreshTuning(); return, end
            app.editParam(nm, v);
        end
        function onTuneCmd(app)
            c = strtrim(string(app.Tune.Cmd.Value));
            if c == "", return, end
            app.addLog("> " + c); app.send(c); app.Tune.Cmd.Value = '';
        end
        function onUpdateFw(app)
            [f, p] = uigetfile({'*.ino;*.bin', 'Sketch or compiled program (*.ino, *.bin)'}, 'Firmware to install on the robot');
            if isequal(f, 0), return, end
            file = fullfile(p, f); fig = app.Tune.Fig;
            msg = sprintf(['Install %s on the robot over Bluetooth?\n\nThe robot is locked, its servos go LIMP while the ' ...
                           'program is rewritten, then it restarts. Lay it down or hold it.\nSaved control constants are kept.'], f);
            if uiconfirm(fig, msg, 'Update firmware', 'Options', {'Install', 'Cancel'}, 'DefaultOption', 2, 'CancelOption', 2) ~= "Install", return, end
            dlg = uiprogressdlg(fig, 'Title', 'Firmware update', 'Message', 'starting...');
            cleanup = onCleanup(@() delete(dlg));
            try
                if endsWith(lower(f), '.ino')
                    dlg.Message = 'compiling ' + string(f) + ' (arduino-cli)...'; drawnow;
                    file = biped.buildFirmware(p);
                end
                info = app.updateFirmware(file, @(x, s) set(dlg, 'Value', x, 'Message', s));
                delete(dlg);
                if info.ok
                    uialert(fig, sprintf('The robot runs the new program (%.0f s):\n%s', info.seconds, info.version), 'Firmware update', 'Icon', 'success');
                else
                    uialert(fig, sprintf('The robot restarted but reports a different program:\n%s', info.version), 'Firmware update', 'Icon', 'warning');
                end
            catch err
                delete(dlg);
                uialert(fig, err.message, 'Firmware update failed');
                app.addLog("firmware update failed: " + err.message);
            end
        end
        function tf = waitUntil(~, f, tmax)
            t = tic; tf = false;
            while toc(t) < tmax, if f(), tf = true; return, end, pause(0.05); end
        end

        function onExport(app)
            [f, p] = uiputfile('*.txt', 'config.h lines', 'config_from_robot.txt');
            if isequal(f, 0), return, end
            app.exportConfig(fullfile(p, f));
        end

        function onTimer(app)
            try
                app.tick = app.tick + 1; t = toc(app.t0);
                % link check: Windows reports "not connected" for a moment right after connecting, so ignore the first
                % 2 s and need two misses in a row (0.5 s) before declaring the link lost
                if app.Connected && t - app.lastReconnect > 2
                    if ~app.Link.isConnected(), app.misses = app.misses + 1; else, app.misses = 0; end
                    if app.misses >= 2, app.misses = 0; app.linkLost("link lost"); end
                end
                % keep-alive only when nothing else was sent in the last second (any command counts as one)
                app.flushMotors();
                if app.Connected && t - app.lastTx >= app.KEEPALIVE_S, app.send('k'); end
                tmo = app.REPLY_TIMEOUT_S; if app.pending.cmd == "r", tmo = 1.5; end   % reset re-attaches the servos (~0.7 s)
                if any(app.pending.cmd == app.SLOW), tmo = 3.0; end
                if app.pending.cmd ~= "" && t - app.pending.t > tmo
                    app.setReply("no reply to '" + app.pending.cmd + "'"); app.log('info', "no reply to " + app.pending.cmd);
                    app.pending.cmd = "";
                end
                if ~app.Connected && app.wantConnected && t - app.lastReconnect > 3, app.connect(); end   % auto reconnect
                if app.Connected && t - app.lastDraw > 0.2, app.refresh(true); end
            catch err
                fprintf(2, 'ControllerApp timer: %s\n', err.message);
            end
        end

        function linkLost(app, why)
            if ~app.Connected, return, end
            app.Connected = false; app.RobotState = "-"; app.pending.cmd = "";
            app.log('info', why); app.setStatus(why + " - reconnecting...");
            app.lastReconnect = toc(app.t0);
            app.refresh();
        end

        % ---------------------------------------------------------------- display
        function refresh(app, drawChart)
            if nargin < 2, drawChart = true; end
            if isempty(app.Fig) || ~isvalid(app.Fig), return, end
            c = app.Connected; st = app.RobotState; un = ~app.Locked;
            standing = st == "STANDING";
            en = @(tf) matlab.lang.OnOffSwitchState(tf);
            app.Btn.Connect.Text = ternary(c, "Disconnect", "Connect");
            app.Btn.Unlock.Enable = en(c && any(st == ["LOCKED" "HOLD"]) && (app.Locked || st == "HOLD"));
            app.Btn.Lock.Enable   = en(c && un);
            app.Btn.Walk.Enable   = en(c && un && standing);
            app.Btn.Stop.Enable   = en(c);
            app.Btn.Home.Enable   = en(c && un && standing);
            app.Btn.Reset.Enable  = en(c && any(st == ["FALLEN" "LIMP"]));
            app.Btn.Rest.Enable   = en(c && ~any(st == ["FALLEN" "LIMP" "-"]));
            app.Btn.Estop.Enable  = en(c);
            app.refreshTuning();
            app.refreshMotors();
            app.Lbl.Link.Text = ternary(c, "CONNECTED", "NOT CONNECTED");
            app.Lbl.Link.FontColor = ternary(c, [0 0.55 0], [0.75 0 0]);
            app.Lbl.State.Text = st;
            app.Lbl.State.FontColor = app.stateColour(st);
            app.Lbl.Lock.Text = ternary(app.Locked, "LOCKED", "UNLOCKED");
            app.Lbl.Lock.FontColor = ternary(app.Locked, [0.75 0.4 0], [0 0.55 0]);
            if isnan(app.Batt), app.Lbl.Batt.Text = "battery: -";
            else, app.Lbl.Batt.Text = sprintf('battery: %.2f V', app.Batt); end
            low = ~isnan(app.Batt) && app.Batt < app.BATT_WARN_V;
            app.Lbl.Batt.FontColor = ternary(low, [0.85 0 0], [0 0 0]);
            app.Lbl.Batt.FontWeight = ternary(low, "bold", "normal");
            app.Lbl.Tilt.Text = sprintf('pitch %+.1f deg   roll %+.1f deg', app.Pitch, app.Roll);
            if drawChart && ~isempty(app.hist)
                tt = app.hist(:, 1) - app.hist(end, 1);
                set(app.hPitch, 'XData', tt, 'YData', app.hist(:, 2)); set(app.hRoll, 'XData', tt, 'YData', app.hist(:, 3));
                app.lastDraw = toc(app.t0);
            end
        end

        function c = stateColour(~, st)
            switch st
                case {"FALLEN", "LIMP"}, c = [0.85 0 0];
                case "LOCKED", c = [0.75 0.4 0];
                case {"WALKING", "STARTING", "STOPPING", "HOMING"}, c = [0 0.35 0.8];
                case "STANDING", c = [0 0.55 0];
                otherwise, c = [0.3 0.3 0.3];
            end
        end

        function setStatus(app, s)
            if isfield(app.Lbl, 'Status') && isvalid(app.Lbl.Status), app.Lbl.Status.Text = s; end
        end
        function setReply(app, s)
            app.LastReply = string(s);
            if isfield(app.Lbl, 'Reply') && isvalid(app.Lbl.Reply), app.Lbl.Reply.Text = "last reply: " + s; end
            if ~isempty(app.logBox) && isvalid(app.logBox)
                v = [string(datetime('now', 'Format', 'HH:mm:ss')) + "  " + s; string(app.logBox.Value)];
                app.logBox.Value = v(1:min(end, 200));
            end
        end

        function log(app, dir, text)
            if app.fid > 0
                fprintf(app.fid, '%.3f,%s,"%s"\n', toc(app.t0), dir, strrep(char(text), '"', ''''));
            end
        end

        % ---------------------------------------------------------------- layout
        function buildUi(app, visible)
            app.Fig = uifigure('Name', 'Biped controller', 'Position', [100 60 900 640], 'Visible', visible, ...
                               'CloseRequestFcn', @(~, ~) delete(app), 'WindowKeyPressFcn', @(~, e) app.onKey(e));
            g = uigridlayout(app.Fig, [3 2]); g.RowHeight = {60, '1x', 130}; g.ColumnWidth = {340, '1x'};
            % top bar: connection
            top = uigridlayout(g, [1 7]); top.Layout.Row = 1; top.Layout.Column = [1 2];
            top.ColumnWidth = {120, 150, '1x', 160, 90, 90, 110};
            app.Btn.Connect = uibutton(top, 'Text', 'Connect', 'ButtonPushedFcn', @(~, ~) app.onConnect());
            app.Lbl.Link = uilabel(top, 'Text', 'NOT CONNECTED', 'FontWeight', 'bold', 'FontSize', 14);
            app.Lbl.Status = uilabel(top, 'Text', 'press Connect (robot name: ' + app.RobotName + ')');
            app.Lbl.Batt = uilabel(top, 'Text', 'battery: -', 'FontSize', 14);
            app.Btn.Tuning = uibutton(top, 'Text', 'Tuning...', 'Tooltip', 'Control constants and calibration over Bluetooth', ...
                                      'ButtonPushedFcn', @(~, ~) app.openTuning());
            app.Btn.Motors = uibutton(top, 'Text', 'Motors...', 'Tooltip', 'Move each servo with a slider; home them one at a time', ...
                                      'ButtonPushedFcn', @(~, ~) app.openMotors());
            app.Btn.Imu = uibutton(top, 'Text', 'IMU calibration...', 'Tooltip', ...
                                   'Gyro bias and IMU orientation (g, o) step by step, with pictures and a live tilt view', ...
                                   'ButtonPushedFcn', @(~, ~) app.openImuCal());
            % left: state + buttons
            % rows: state, lock/tilt, Unlock/Lock, Walk/Stop, Home/Reset, E-STOP, (Back up: hidden stretch goal)
            left = uigridlayout(g, [8 2]); left.Layout.Row = 2; left.Layout.Column = 1;
            left.RowHeight = {40, 24, 44, 44, 44, 44, 64, 0};
            app.Lbl.State = uilabel(left, 'Text', '-', 'FontSize', 26, 'FontWeight', 'bold'); app.Lbl.State.Layout.Column = [1 2];
            app.Lbl.Lock = uilabel(left, 'Text', 'LOCKED', 'FontWeight', 'bold'); app.Lbl.Lock.Layout.Column = 1;
            app.Lbl.Tilt = uilabel(left, 'Text', ''); app.Lbl.Tilt.Layout.Column = 2;
            app.Btn.Unlock = uibutton(left, 'Text', 'Unlock  (U)', 'ButtonPushedFcn', @(~, ~) app.send('u'));
            app.Btn.Lock   = uibutton(left, 'Text', 'Lock  (L)',   'ButtonPushedFcn', @(~, ~) app.send('l'));
            app.Btn.Walk   = uibutton(left, 'Text', 'Walk  (W / Up)', 'FontWeight', 'bold', 'ButtonPushedFcn', @(~, ~) app.send('w'));
            app.Btn.Stop   = uibutton(left, 'Text', 'Stop  (S / Space)', 'FontWeight', 'bold', 'ButtonPushedFcn', @(~, ~) app.send('s'));
            app.Btn.Home   = uibutton(left, 'Text', 'Home  (H)',  'ButtonPushedFcn', @(~, ~) app.send('home'));
            app.Btn.Reset  = uibutton(left, 'Text', 'Reset  (R)', 'ButtonPushedFcn', @(~, ~) app.send('r'));
            app.Btn.Rest   = uibutton(left, 'Text', 'Rest  (P)', 'Tooltip', ...
                'Stop, balance off, glide into the low-power rest pose (servos still holding) and lock. Unlock stands it back up.', ...
                'ButtonPushedFcn', @(~, ~) app.rest());
            app.Btn.Rest.Layout.Row = 6; app.Btn.Rest.Layout.Column = [1 2];
            app.Btn.Back   = uibutton(left, 'Text', 'Back up  (B)', 'Visible', 'off', ...   % stretch goal (SPEC 7.1)
                                      'ButtonPushedFcn', @(~, ~) app.send('back'));
            app.Btn.Back.Layout.Row = 8; app.Btn.Back.Layout.Column = 1;
            app.Btn.Estop  = uibutton(left, 'Text', 'E-STOP  (Esc)', 'FontSize', 20, 'FontWeight', 'bold', ...
                                      'BackgroundColor', [0.85 0.1 0.1], 'FontColor', [1 1 1], 'ButtonPushedFcn', @(~, ~) app.estop());
            app.Btn.Estop.Layout.Row = 7; app.Btn.Estop.Layout.Column = [1 2];
            % right: tilt chart
            app.ax = uiaxes(g); app.ax.Layout.Row = 2; app.ax.Layout.Column = 2;
            hold(app.ax, 'on'); grid(app.ax, 'on');
            app.hPitch = plot(app.ax, NaN, NaN, 'LineWidth', 1.4, 'DisplayName', 'pitch (+ forward)');
            app.hRoll = plot(app.ax, NaN, NaN, 'LineWidth', 1.2, 'DisplayName', 'roll');
            xlim(app.ax, [-app.CHART_S 0]); ylim(app.ax, [-45 45]); xlabel(app.ax, 'time [s]'); ylabel(app.ax, 'torso tilt [deg]');
            legend(app.ax, 'Location', 'northwest'); title(app.ax, 'Torso tilt (last 10 s)');
            % bottom: replies / events
            bot = uigridlayout(g, [2 1]); bot.Layout.Row = 3; bot.Layout.Column = [1 2]; bot.RowHeight = {22, '1x'};
            app.Lbl.Reply = uilabel(bot, 'Text', 'last reply: -', 'FontWeight', 'bold');
            app.logBox = uitextarea(bot, 'Editable', 'off', 'Value', {''});
        end

        function onConnect(app)
            if app.Connected, app.disconnect(); else, app.connect(); end
        end

        function onKey(app, e)
            k = string(e.Key);
            if k == "escape", app.estop(); return, end
            if k == "p", if app.Btn.Rest.Enable, app.rest(); end, return, end
            map = struct('u', 'u', 'l', 'l', 'w', 'w', 'uparrow', 'w', 's', 's', 'space', 's', 'h', 'home', 'r', 'r');
            if isfield(map, k)
                b = struct('u', 'Unlock', 'l', 'Lock', 'w', 'Walk', 'uparrow', 'Walk', 's', 'Stop', 'space', 'Stop', 'h', 'Home', 'r', 'Reset');
                if app.Btn.(b.(k)).Enable, app.send(map.(k)); end
            end
        end
    end
end

function v = ternary(c, a, b)
    if c, v = a; else, v = b; end
end

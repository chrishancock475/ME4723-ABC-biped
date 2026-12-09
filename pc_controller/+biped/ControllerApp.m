classdef ControllerApp < handle
    % CONTROLLERAPP  Window for driving the Team ABC biped over Bluetooth LE (pc_controller/SPEC.md v0.3).
    %   app = biped.ControllerApp(link, logDir)              link: biped.BleLink (robot) or biped.SimLink
    %   app = biped.ControllerApp(link, logDir, 'Visible', false)   (headless, for tests)
    %   The robot is the authority: the buttons follow the state it reports, and it refuses anything not allowed.
    properties (Constant)
        KEEPALIVE_S = 1.0          % 'k' to the robot while connected (SPEC 5: 1 s; robot locks after 3 s of silence)
        REPLY_TIMEOUT_S = 0.5      % no ok / err within this -> "no reply"
        UNLOCK_REPLY_S = 4.0       % u: the robot measures its gyro (2 s) before "ok u" (seen 2.1 s on the robot, 2026-12-04)
        BATT_WARN_V = 3.5          % battery warning level (single 18650 cell)
        BATT_CRIT_V = 3.4          % battery critical level: stop and charge (UI_DESIGN_SPEC.md UI-ST-6)
        % colour tokens of UI_DESIGN_SPEC.md 9.1 (each measured there against the window background); UI-VD-2: no colour
        % outside that table. Display only: nothing the robot is sent or what the app decides depends on them.
        C_TEXT = [26 26 26] / 255;       C_NEUTRAL = [89 89 89] / 255     % body text; waiting / unknown
        C_DANGER = [176 0 32] / 255;     C_CAUTION = [138 90 0] / 255     % FALLEN, LIMP, critical; LOCKED, HOLD, CAL, low, refusals
        C_NORMAL = [27 122 27] / 255;    C_ACTIVE = [11 92 173] / 255     % STANDING, connected; walking, starting, stopping, homing
        C_ESTOP = [198 40 40] / 255;     C_ESTOP_SURROUND = [255 210 0] / 255   % E-STOP only, on a yellow band (IEC 60204-1 10.7.1)
        C_PITCH = [0 114 178] / 255;     C_ROLL = [213 94 0] / 255        % chart lines (Okabe-Ito blue / vermilion)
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
        ZERO_PARAMS = ["zero0" "zero1" "zero2" "zero3"]      % servo pulse [us] at which each joint is straight down (q = 0)
        US_PER_DEG = 2000/180      % servo pulse per degree of joint angle (firmware SERVO_US_PER_DEG)
        ZERO_NUDGE_DEG = [-1 -0.2 0.2 1]   % Servo zeros tab: the four nudge buttons [deg, + = forward]
        SERVO_DIR_DEF = [-1 1 1 -1]        % firmware config.h SERVO_DIR; only used if config.h cannot be read
        ZERO_DEF = [1348 1665 1198 1467]   % firmware config.h SERVO_ZERO_US; likewise
        ZERO_FILE = "zeros_for_firmware.txt"   % Servo zeros tab: written to pc_controller/ for the next firmware upload
        TEST_OUT_LINES = 400       % Tests tab: lines of a test's output kept on screen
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
        StartSide = ""             % "R" / "L": the robot's default stand, which foot is ahead (firmware start_r; status line "start R now R", 2026-12-05)
        StandSide = ""             % "R" / "L": the foot ahead in the stand the gait clock is at now (same line; read on connect and with i)
        SideN = 0                  % how many of those lines have come (legStraight waits for a fresh one)
        Mot = struct()             % Motors window handles
        MotorDeg = nan(1, 4)       % Motors window: last angle sent to each motor [deg from mid travel] (NaN = not set / limp)
        Imu = []                   % IMU calibration window (biped.ImuCalWindow)
        Tabs = struct()            % main window tabs: Group, Drive, Tests, Zeros, View, Rec, Log
        Rec = []                   % Recorder tab (biped.RecorderTab): the robot's 100 Hz flight recorder, plotted
        Trials = []                % Trial log tab (biped.TrialLogTab): one row per robot trial, with the outcome picked by hand
        WalkBtnRun = ""            % run folder of the sequence the Drive tab's Walk started (see walk / stopWalk)
        Seq = []                   % Walk sequence tab (biped.WalkSeqTab): the walking trial as an editable list of commands, with run logs
        PsetSent                   % containers.Map name -> value: control constants changed from this app since it started
        View = []                  % Robot view tab (biped.RobotView): the robot drawn from the IMU and the joint angles
        JointQ = nan(1, 4)         % commanded joint angles [deg], lh lk rh rk, from the robot's Q lines (command tq)
        JointT = -inf              % when the last Q line came [s since the app started]
        Tests                      % the robot tests on the Tests tab (biped.testList)
        Tst = struct()             % Tests tab handles
        TestRunning = false        % a test (an external Python script) is running; the app is disconnected meanwhile
        TestName = ""
        TestExit = NaN             % exit code of the last test (NaN: none yet / stopped)
        TestOutput = ""            % what the last test printed
        Zer = struct()             % Servo zeros tab handles
        ServoDir                   % +1 / -1 per joint: the pulse change that swings the joint forward (config.h SERVO_DIR)
        ZeroCfg                    % the zeros in firmware/biped_walker/config.h [us]
        LogDir = ""
    end
    properties (Access = private)
        txQueue = strings(0)       % commands waiting to be sent, one per timer tick (Bluetooth drops faster writes)
        testProc = []              % System.Diagnostics.Process of the running test
        testLog = ""               % file the test's output goes to
        testT0 = 0
        testReconnect = false      % connect again when the test ends
        testEstop = false          % the running test is being stopped by hand
        estopOnConnect = false     % send E-STOP as soon as the link is back (after a test stopped by hand)
        zeroSent = nan(1, 4)       % Servo zeros tab: last zero sent per joint, until the robot confirms it
        zeroSentT = -inf(1, 4)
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
        tqT = -inf                 % when tq (joint angle stream on / off) was last sent
        viewT = -inf               % when the Robot view was last drawn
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
            app.PsetSent = containers.Map('KeyType', 'char', 'ValueType', 'double');
            link.LineFcn = @(line) app.onLine(line);
            app.Tests = biped.testList(); app.LogDir = string(logDir);
            [app.ZeroCfg, app.ServoDir] = app.readFirmwareConfig();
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
            if app.TestRunning, try, app.killTest(); catch, end, end
            try, app.Link.disconnect(); catch, end
            if isa(app.Link, 'biped.SimLink') && isvalid(app.Link), delete(app.Link); end   % stop the simulated robot too
            if app.fid > 0, fclose(app.fid); app.fid = -1; end
            if isfield(app.Tune, 'Fig') && isvalid(app.Tune.Fig), delete(app.Tune.Fig); end
            if isfield(app.Mot, 'Fig') && isvalid(app.Mot.Fig), delete(app.Mot.Fig); end
            if ~isempty(app.Imu) && isvalid(app.Imu), delete(app.Imu); end
            if ~isempty(app.View) && isvalid(app.View), delete(app.View); end      % stops its playback timer
            if ~isempty(app.Seq) && isvalid(app.Seq), delete(app.Seq); end        % stops its clock, closes its run log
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
                if app.estopOnConnect, app.estopOnConnect = false; app.estop(); end   % a test was stopped by hand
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
                if w == "pset"                    % remembered for the Trial log (which settings this session changed)
                    f = split(strtrim(cmd)); if numel(f) >= 3 && ~isnan(str2double(f(3))), app.PsetSent(char(f(2))) = str2double(f(3)); end
                elseif any(w == ["pdef" "pload"]), remove(app.PsetSent, keys(app.PsetSent));
                end
                if w == "wc", w = "w"; end        % the robot answers wc (the bare gait clock) with "ok w" / "err w"
                if w ~= "k" && ~any(w == app.NO_REPLY), app.pending = struct('cmd', w, 't', toc(app.t0)); end
            catch err
                app.linkLost("send failed: " + err.message);
            end
        end
        function walk(app)
            % The Drive tab's Walk (button, W, Up). 2026-12-05, user: "the main home screen command is not the one that
            % starts the walk sequence ... add the functionality to the main walk button". It runs
            % sequences/walk_button.txt through the Walk sequence runner: the working walk's settings, about 8 s for
            % the stand to settle, then plain w (the firmware steps until Stop, a fall or a lock). Without that file it
            % sends a bare w as before. Stop ends it: see stopWalk.
            f = fullfile(fileparts(fileparts(mfilename('fullpath'))), 'sequences', 'walk_button.txt');
            if isempty(app.Seq) || ~isvalid(app.Seq) || ~isfile(f), app.send('w'); return, end
            if app.Seq.Running, app.setReply("Walk: a sequence is already running (Stop ends the walk)"); return, end
            if app.Seq.start(string(fileread(f)), 1)
                app.WalkBtnRun = string(app.Seq.RunDir);
                app.setReply("Walk: sending the walk settings; the first step follows in about 10 s. Stop ends the walk.");
            else
                app.setReply("Walk not started: see the Walk sequence tab");
            end
        end

        function stopWalk(app)
            % The Drive tab's Stop (button, S, Space): s to the robot, as always. If Walk's sequence has not sent its
            % w yet, the sequence is ended too (no lock), so the robot does not start walking after a Stop.
            app.send('s');
            if ~isempty(app.Seq) && isvalid(app.Seq) && app.Seq.Running && app.WalkBtnRun ~= "" && ...
                    string(app.Seq.RunDir) == app.WalkBtnRun && ~app.Seq.walked()
                app.Seq.cancel("Stop pressed before the walk began");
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
        function sendSeq(app, cmds)
            % send several commands one after the other, one per timer tick (0.25 s): Bluetooth drops faster writes
            app.txQueue = [app.txQueue string(cmds(:)')];
        end

        % ---------------------------------------------------------------- servo zeros: which pulse is "straight down"
        % The zero of a joint is the servo pulse [us] at which that part of the leg hangs straight down (joint angle 0).
        % Workflow (Servo zeros tab): hang the robot up or hold it, put one leg straight (legStraight), nudge each zero
        % until the leg really is straight, then saveZerosForFirmware. The zeros are changed on the robot with pset, so
        % they act at once but are gone after a restart; the saved file is what goes into the firmware's config.h.
        function z = zeros4(app)
            % the four zeros the robot reported [us] (NaN where not read yet)
            z = nan(1, 4);
            for k = 1:4, n = char(app.ZERO_PARAMS(k)); if isKey(app.Params, n), z(k) = app.Params(n); end, end
        end
        function readZeros(app)
            % ask the robot for its zeros and servo directions (the whole list of constants: plist)
            app.send('plist');
            if app.FwVersion == "", app.sendSeq("ver"); end      % for the note in the saved file
        end
        function d = jointDir(app, k)
            % +1 / -1: the pulse change that swings joint k FORWARD (config.h SERVO_DIR, turned round by rev_<joint>)
            d = app.ServoDir(k); r = char(app.REV_PARAMS(k));
            if isKey(app.Params, r) && app.Params(r) >= 0.5, d = -d; end
        end
        function legStraight(app, side)
            % calibration pose with one leg straight down (q = 0 at its hip and knee): side "L" or "R". The other thigh
            % is 15 deg away, because the foot tabs collide when both hips are at 0. Hang the robot up or hold it.
            % The robot keeps the hips in the order of the stand it is in (cal starts from that rest pose; q refuses a move
            % that crosses the hips), so the other thigh goes BACK when the straight leg is the one ahead in that stand and
            % FORWARD otherwise. Which foot is ahead is asked first (i -> "start R|L now R|L", firmware 2026-12-05).
            side = upper(string(side));
            n0 = app.SideN; app.send('i');
            ahead = "";
            if app.waitUntil(@() app.SideN > n0, 3), ahead = app.StandSide;
            elseif app.StartSide ~= "", ahead = app.StartSide;      % older firmware: no status line; its start_r (plist) is the best guess
                app.log('info', "leg straight: the robot did not say which foot is ahead now; using its default stand (" + ahead + ")");
            else, ahead = "L";
                app.log('info', "leg straight: the robot did not say which foot is ahead; assuming the left (the robot refuses a move that crosses the hips)");
            end
            other = 15*ternary(side == ahead, -1, 1);            % the other thigh: back if this leg is the one ahead, else forward
            if side == "L", cmds = ["cal" sprintf("q 2 %g", other) "q 0 0" "q 1 0"];
            else, cmds = ["cal" sprintf("q 0 %g", other) "q 2 0" "q 3 0"]; end
            app.log('info', sprintf('leg straight %s (robot stands %s foot ahead): %s', side, ahead, strjoin(cmds, ", ")));
            app.sendSeq(cmds);
        end
        function setZero(app, k, us)
            % joint k's zero to us [600..2400]; the robot answers with the value it took ("pv zero<k-1> ...")
            us = round(max(600, min(2400, double(us))));
            app.send(sprintf('pset %s %d', app.ZERO_PARAMS(k), us));
            app.zeroSent(k) = us; app.zeroSentT(k) = toc(app.t0);
            app.refreshZeros();
        end
        function nudgeZero(app, k, deg)
            % turn joint k's straight-down position by deg (+ = that part of the leg swings FORWARD)
            z = app.zeros4();
            if toc(app.t0) - app.zeroSentT(k) < 1.5, z(k) = app.zeroSent(k); end      % a click before the robot's answer
            if isnan(z(k)), app.setReply("the zeros are not read yet - press Read from robot"); return, end
            app.setZero(k, z(k) + app.jointDir(k) * deg * app.US_PER_DEG);
        end
        function zerosToConfig(app)
            % every zero back to the value in firmware/biped_walker/config.h
            app.sendSeq(arrayfun(@(k) string(sprintf('pset %s %d', app.ZERO_PARAMS(k), round(app.ZeroCfg(k)))), 1:4));
        end
        function [txt, file] = saveZerosForFirmware(app, file)
            % Write the robot's zeros as the config.h line to pc_controller/zeros_for_firmware.txt (or file) and put a
            % one-line request on the clipboard. txt = the file's text ("" and a message if the zeros are not read yet).
            if nargin < 2 || strlength(string(file)) == 0, file = fullfile(app.rootDir(), app.ZERO_FILE); end
            z = app.zeros4(); txt = "";
            if any(isnan(z)), app.setReply("the zeros are not read yet - press Read from robot"); return, end
            line = sprintf('const float SERVO_ZERO_US[4] = {%d, %d, %d, %d};', round(z));
            chg = strings(1, 4);
            for k = 1:4
                du = round(z(k) - app.ZeroCfg(k));
                if du == 0, chg(k) = lower(app.JOINT_LABELS(k)) + " unchanged";
                else
                    dq = du / (app.jointDir(k) * app.US_PER_DEG);
                    chg(k) = sprintf('%s %+d us (%.1f deg %s)', lower(app.JOINT_LABELS(k)), du, abs(dq), ternary(dq > 0, "forward", "back"));
                end
            end
            txt = join([ ...
                "# Servo zeros set in the PC app (Servo zeros tab), " + string(datetime('now', 'Format', 'yyyy-MM-dd HH:mm'))
                "# For firmware/biped_walker/config.h: the pulse [us] at which each joint is straight down."
                "# Order: left hip, left knee, right hip, right knee."
                "# Robot firmware when set: " + ternary(app.FwVersion == "", "not read", app.FwVersion)
                sprintf('# In config.h before:       {%d, %d, %d, %d}', round(app.ZeroCfg))
                "# Change: " + strjoin(chg, "; ")
                string(line)], newline);
            fid = fopen(file, 'w');
            if fid < 0, app.setReply("could not write " + string(file)); txt = ""; return, end
            fprintf(fid, '%s\n', txt); fclose(fid);
            msg = "Upload the firmware with these servo zeros as the default (pc_controller/" + app.ZERO_FILE + "): " + line;
            clip = "";
            if strcmp(app.Fig.Visible, 'on'), try, clipboard('copy', char(msg)); clip = " and the request copied to the clipboard"; catch, end, end
            app.addLog("servo zeros written to " + string(file) + clip);
            app.setReply("zeros saved for the firmware: " + line);
            if isfield(app.Zer, 'Out') && isvalid(app.Zer.Out), app.Zer.Out.Value = [split(txt, newline); ""; "On the clipboard, to paste to Claude:"; msg]; end
        end

        % ---------------------------------------------------------------- tests (external Python scripts, tests/*.py)
        function ok = runTest(app, k, args)
            % run test k of app.Tests with the options args (default: its own). The app disconnects first, because the
            % script uses the robot's one Bluetooth connection, and connects again when it ends.
            ok = false;
            if nargin < 3, args = app.Tests(k).args; end
            if isa(app.Link, 'biped.SimLink')
                app.setReply("the tests need the real robot (this is the simulated one)"); app.testStatus("needs the real robot"); return
            end
            script = fullfile(app.rootDir(), 'tests', app.Tests(k).script);
            if ~isfile(script), app.setReply("test script not found: " + string(script)); return, end
            ok = app.runExternal(app.Tests(k).name, sprintf('%s -u "%s" %s', app.python(), script, string(args)));
        end
        function ok = runExternal(app, label, cmdline)
            % start a command line as the running test: its output goes to the Tests tab and to logs/test_<time>.txt
            ok = false;
            if app.TestRunning, app.setReply("a test is already running: " + app.TestName); return, end
            app.testReconnect = app.Connected || app.wantConnected;
            if app.Connected, app.disconnect(); pause(1.5); end       % Windows needs a moment to let go of the radio
            app.testLog = string(fullfile(app.LogDir, "test_" + string(datetime('now', 'Format', 'yyyyMMdd_HHmmss')) + ".txt"));
            try
                p = System.Diagnostics.Process();
                p.StartInfo.FileName = 'cmd.exe';
                p.StartInfo.Arguments = sprintf('/c "set PYTHONIOENCODING=utf-8&& %s > "%s" 2>&1"', cmdline, app.testLog);
                p.StartInfo.WorkingDirectory = fullfile(app.rootDir(), 'tests');
                p.StartInfo.UseShellExecute = false; p.StartInfo.CreateNoWindow = true;
                p.Start();
            catch err
                app.setReply("could not start the test: " + err.message); app.testStatus("could not start: " + err.message);
                if app.testReconnect, app.wantConnected = true; end
                return
            end
            app.testProc = p; app.TestRunning = true; app.TestName = string(label); app.TestExit = NaN; app.TestOutput = "";
            app.testT0 = toc(app.t0); app.testEstop = false;
            app.log('info', "test started: " + label + " | " + cmdline);
            app.addLog("test started: " + label + " (the app is disconnected while it runs)");
            ok = true; app.refresh();
        end
        function stopTest(app)
            % stop the running test at once, connect again and send E-STOP (the script may have left the robot moving)
            if ~app.TestRunning, return, end
            app.testEstop = true; app.testReconnect = true;      % before the kill: the timer can see the process end during it
            app.killTest();
            app.addLog("test stopped by hand: reconnecting to send E-STOP");
            app.pollTest();
        end
        function quick(app, cmd)
            % a one-line check over the app's own connection; the robot's printout appears in the log
            app.addLog("> " + string(cmd)); app.send(cmd);
        end
    end
    methods (Access = private)
        function d = rootDir(~)
            d = fileparts(fileparts(mfilename('fullpath')));           % pc_controller
        end
        function s = python(~)
            % the Python launcher: "py -3" (python.org installer) or plain "python"
            persistent cmd
            if isempty(cmd)
                [st, ~] = system('where py'); cmd = "python"; if st == 0, cmd = "py -3"; end
            end
            s = cmd;
        end
        function [z, d] = readFirmwareConfig(app)
            % SERVO_ZERO_US and SERVO_DIR from firmware/biped_walker/config.h (the defaults above if it is not there)
            z = app.ZERO_DEF; d = app.SERVO_DIR_DEF;
            f = fullfile(fileparts(app.rootDir()), 'firmware', 'biped_walker', 'config.h');
            if ~isfile(f), return, end
            txt = fileread(f);
            t = regexp(txt, 'SERVO_ZERO_US\[4\]\s*=\s*\{([^}]*)\}', 'tokens', 'once');
            if ~isempty(t), v = str2double(split(string(t{1}), ",")); if numel(v) == 4 && ~any(isnan(v)), z = v(:)'; end, end
            t = regexp(txt, 'SERVO_DIR\[4\]\s*=\s*\{([^}]*)\}', 'tokens', 'once');
            if ~isempty(t), v = str2double(split(string(t{1}), ",")); if numel(v) == 4 && all(abs(v) == 1), d = v(:)'; end, end
        end
        function killTest(app)
            try
                if ~isempty(app.testProc) && ~app.testProc.HasExited
                    [~, ~] = system(sprintf('taskkill /PID %d /T /F', app.testProc.Id));      % this test's process tree only
                end
            catch
            end
        end
        function testStatus(app, s)
            if isfield(app.Tst, 'Status') && isvalid(app.Tst.Status), app.Tst.Status.Text = s; end
        end
        function pollTest(app)
            % called from the timer while a test runs: show its output; when it has ended, connect again
            if ~app.TestRunning, return, end
            try
                if isfile(app.testLog), app.TestOutput = string(fileread(app.testLog)); end
            catch
            end
            if isfield(app.Tst, 'Out') && isvalid(app.Tst.Out)
                L = splitlines(app.TestOutput); L = L(max(1, end - app.TEST_OUT_LINES + 1):end);
                if ~isequal(string(app.Tst.Out.Value), L), app.Tst.Out.Value = L; scroll(app.Tst.Out, 'bottom'); end
            end
            done = true; try, done = app.testProc.HasExited; catch, end
            if ~done
                app.testStatus(sprintf("running: %s (%.0f s). The app is disconnected until it ends.", app.TestName, toc(app.t0) - app.testT0));
                return
            end
            try, app.TestExit = double(app.testProc.ExitCode); catch, end
            stopped = app.testEstop; app.testEstop = false;
            if stopped, app.TestExit = NaN; app.estopOnConnect = true; end      % E-STOP as soon as the link is back
            app.TestRunning = false; app.testProc = [];
            st = sprintf("%s: finished after %.0f s", app.TestName, toc(app.t0) - app.testT0);
            if stopped, st = sprintf("%s: STOPPED by hand", app.TestName);
            elseif app.TestExit ~= 0, st = st + sprintf(" (exit code %g: see the output)", app.TestExit); end
            app.testStatus(st + ". Output saved in " + app.testLog); app.addLog(st); app.log('info', st);
            if app.testReconnect, pause(1.0); app.connect(); end      % (if this fails the timer keeps trying)
            app.refresh();
        end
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
                if ~isempty(app.Seq) && isvalid(app.Seq), app.Seq.onLine(line); end     % Walk sequence: telemetry of the run
                app.refresh(false);
                return
            end
            if startsWith(line, "Q") && ~isempty(regexp(line, '^Q\d+(,-?\d+){4}', 'once'))   % Q<ms>,<qLh x10>,<qLk x10>,<qRh x10>,<qRk x10>,<gait>
                f = split(extractAfter(line, 1), ",");
                app.JointQ = str2double(f(2:5))'/10; app.JointT = toc(app.t0);
                app.log('rx', line);
                app.refreshView();
                return
            end
            app.log('rx', line);
            if ~isempty(app.Seq) && isvalid(app.Seq), app.Seq.onLine(line); end         % Walk sequence: replies and events of the run
            if ~isempty(app.Rec) && isvalid(app.Rec) && app.Rec.onLine(line), return, end   % flight recorder samples and status
            if ~isempty(app.Imu) && isvalid(app.Imu), app.Imu.onLine(line); end
            if startsWith(line, "pv ")                 % pv <name> <value>: one control constant
                f = split(line);
                if numel(f) >= 3
                    nm = char(f(2));
                    if ~isKey(app.Params, nm), app.ParamNames(end + 1) = string(nm); end
                    app.Params(nm) = str2double(f(3));
                    if string(nm) == "start_r" && ~isnan(app.Params(nm)), app.StartSide = string(ternary(app.Params(nm) > 0, "R", "L")); end
                    app.Edited(app.Edited == string(nm)) = [];       % the robot confirmed it
                    kz = find(app.ZERO_PARAMS == string(nm), 1);
                    if ~isempty(kz), app.zeroSentT(kz) = -inf; end
                end
                app.refreshTuning(); app.refreshZeros(); return
            elseif startsWith(line, "pend ")           % pend <count> <saved|unsaved>: end of plist
                f = split(line);
                if numel(f) >= 3, app.ParamsStatus = f(3); app.setReply(sprintf("%s control constants read (%s on the robot)", f(2), f(3))); end
                app.refreshTuning(); return
            end
            if startsWith(line, "ota "), app.otaStatus = line; end   % state line of the update ("ota ready 108457/108457")
            if startsWith(line, "ver ")
                app.FwVersion = line;                     % (shown in the log below)
            end
            tk = regexp(line, '^start ([RL]) now ([RL])', 'tokens', 'once');   % firmware 2026-12-05: answer to i / status
            if ~isempty(tk), app.StartSide = string(tk{1}); app.StandSide = string(tk{2}); app.SideN = app.SideN + 1; end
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

        function s = sideText(app)
            % which foot the robot stands with ahead by default (and now, if different); "" before the robot has said
            s = "";
            if app.StartSide == "", return, end
            w = struct('R', "right", 'L', "left");
            s = "     stands " + w.(char(app.StartSide)) + " foot ahead";
            if app.StandSide ~= "" && app.StandSide ~= app.StartSide, s = s + " (now " + w.(char(app.StandSide)) + ")"; end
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
                if ~isempty(app.txQueue)                      % queued commands (sendSeq): one per tick
                    if app.Connected, c1 = app.txQueue(1); app.txQueue(1) = []; app.send(c1);
                    else, app.txQueue = strings(0); end
                end
                if app.TestRunning, app.pollTest(); return, end      % a test has the radio: nothing else to do
                if app.Connected && t - app.lastTx >= app.KEEPALIVE_S, app.send('k'); end
                tmo = app.REPLY_TIMEOUT_S; if app.pending.cmd == "r", tmo = 1.5; end   % reset re-attaches the servos (~0.7 s)
                if app.pending.cmd == "u", tmo = app.UNLOCK_REPLY_S; end   % unlock measures the gyro first (robot 2026-12-04: ok u after 2.1 s)
                if any(app.pending.cmd == app.SLOW), tmo = 3.0; end
                if app.pending.cmd ~= "" && t - app.pending.t > tmo
                    app.setReply("no reply to '" + app.pending.cmd + "'"); app.log('info', "no reply to " + app.pending.cmd);
                    app.pending.cmd = "";
                end
                if ~app.Connected && app.wantConnected && t - app.lastReconnect > 3, app.connect(); end   % auto reconnect
                % Robot view: the joint angles come only while asked for (tq toggles the stream). Ask while the tab is open,
                % stop it when the tab is left; at most one tq every 2 s.
                if app.Connected && t - app.tqT > 2 && t - app.lastReconnect > 2
                    want = app.viewOpen(); have = t - app.JointT < 1;
                    if want ~= have && ~any(app.RobotState == ["-" "CAL"]), app.tqT = t; app.send('tq'); end
                end
                if ~isempty(app.Rec) && isvalid(app.Rec), app.Rec.onTick(); end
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
            app.refreshZeros();
            app.refreshTests();
            app.Btn.EstopTop.Enable = en(c);
            app.Btn.Connect.Enable = en(~app.TestRunning);
            % (display only from here to the tilt line; UI_DESIGN_SPEC.md sections 7 and 9)
            simRobot = isa(app.Link, 'biped.SimLink');                 % UI-SH-3: the simulation is never mistaken for the robot
            app.Lbl.Link.Text = ternary(c, "CONNECTED", "NOT CONNECTED") + ternary(c && simRobot, " (simulated robot)", "");
            app.Lbl.Link.FontColor = ternary(c, app.C_NORMAL, app.C_DANGER);
            name = "Biped controller" + ternary(simRobot, " (simulated robot)", "");
            if ~strcmp(app.Fig.Name, name), app.Fig.Name = name; end
            waiting = st == "-";                                        % UI-ST-3: no telemetry yet
            app.Lbl.State.Text = ternary(waiting, "waiting for the robot", st);
            app.Lbl.State.FontSize = ternary(waiting, 20, 26);
            app.Lbl.State.FontColor = app.stateColour(st);
            app.Lbl.Lock.Text = ternary(app.Locked, "LOCKED", "UNLOCKED");
            app.Lbl.Lock.FontColor = ternary(app.Locked, app.C_CAUTION, app.C_NORMAL);
            % UI-ST-6: normal at 3.50 V and above, low below 3.50 V, critical below 3.40 V; colour is never the only cue
            low = ~isnan(app.Batt) && app.Batt < app.BATT_WARN_V; crit = ~isnan(app.Batt) && app.Batt < app.BATT_CRIT_V;
            if isnan(app.Batt), app.Lbl.Batt.Text = "battery: -";
            elseif crit, app.Lbl.Batt.Text = sprintf('battery critical: %.2f V, stop and charge', app.Batt);
            elseif low, app.Lbl.Batt.Text = sprintf('battery low: %.2f V', app.Batt);
            else, app.Lbl.Batt.Text = sprintf('battery: %.2f V', app.Batt); end
            app.Lbl.Batt.Text = app.Lbl.Batt.Text + app.sideText();   % top bar: which foot the robot stands with ahead
            app.Lbl.Batt.FontColor = ternary(crit, app.C_DANGER, ternary(low, app.C_CAUTION, app.C_TEXT));
            app.Lbl.Batt.FontWeight = ternary(low, "bold", "normal");
            if isnan(app.Pitch) || isnan(app.Roll), app.Lbl.Tilt.Text = "";      % no reading yet: nothing, not "NaN"
            else, app.Lbl.Tilt.Text = sprintf('pitch %+.1f deg   roll %+.1f deg', app.Pitch, app.Roll); end
            if drawChart, app.refreshView(); end
            if drawChart && ~isempty(app.hist)
                tt = app.hist(:, 1) - app.hist(end, 1);
                set(app.hPitch, 'XData', tt, 'YData', app.hist(:, 2)); set(app.hRoll, 'XData', tt, 'YData', app.hist(:, 3));
                app.lastDraw = toc(app.t0);
            end
        end

        function tf = viewOpen(app)
            tf = ~isempty(app.View) && isvalid(app.Fig) && app.Tabs.Group.SelectedTab == app.Tabs.View && app.View.isLive();
        end

        function [q, src] = viewPose(app)
            % joint angles for the Robot view: the robot's own (Q lines) when they are fresh, else what the state implies
            if toc(app.t0) - app.JointT < 1
                q = app.JointQ; src = "Joint angles: live from the robot (commanded angles). Tilt: the robot's IMU."; return
            end
            q = [7.5 0 -7.5 0];                                   % rest pose (config.h REST_POSE_Q_DEG)
            nm = ["rp_lh" "rp_lk" "rp_rh" "rp_rk"];
            for k = 1:4, if isKey(app.Params, char(nm(k))), q(k) = app.Params(char(nm(k))); end, end
            if app.StandSide == "R", q = q([3 4 1 2]); end        % right foot ahead: the rest pose with the legs swapped (firmware holdBlend)
            if any(app.RobotState == ["LOCKED" "HOLD"])
                src = "Joint angles: the rest pose (the robot is holding it); waiting for the robot's own angles. Tilt: the robot's IMU.";
            else
                src = "Joint angles NOT known yet (drawn in the rest pose): waiting for the robot's own angles. Tilt: the robot's IMU.";
            end
        end

        function refreshView(app)
            if ~app.viewOpen() || ~app.Connected, return, end
            t = toc(app.t0); if t - app.viewT < 0.09, return, end      % at most about 10 pictures a second
            app.viewT = t;
            [q, src] = app.viewPose();
            app.View.update(app.Pitch, app.Roll, q, src);
        end

        function c = stateColour(app, st)     % UI_DESIGN_SPEC.md 7.2 (IEC 60073 meanings)
            switch st
                case {"FALLEN", "LIMP"}, c = app.C_DANGER;
                case {"LOCKED", "HOLD", "CAL"}, c = app.C_CAUTION;
                case {"WALKING", "STARTING", "STOPPING", "HOMING"}, c = app.C_ACTIVE;
                case "STANDING", c = app.C_NORMAL;
                otherwise, c = app.C_NEUTRAL;
            end
        end
        function [txt, refused] = replyWords(~, s)
            % UI-SAF-12: a refusal is shown with its reason in words where one is known. Display only: LastReply keeps the
            % robot's own line.
            s = string(s); txt = s; refused = startsWith(s, "err ") || startsWith(s, "no reply");
            if ~startsWith(s, "err "), return, end
            why = ["locked", "the robot is locked"; "lock_first", "lock the robot first"; "out_of_range", "the value is out of range"; ...
                   "not_available", "not available on this robot"; "tabs", "the hips would be closer than 15 deg"; ...
                   "usage", "wrong form of the command"; "unknown", "the robot does not know this command"; ...
                   "use_map_command", "connectors are changed with map"; "moving", "the robot was moving"; ...
                   "ori", "calibrate the IMU orientation first"; "fallen", "the robot has fallen: reset it first"];
            w = split(s); k = find(why(:, 1) == w(end), 1);
            if ~isempty(k), txt = s + "  (refused: " + why(k, 2) + ")"; else, txt = s + "  (refused)"; end
        end

        function setStatus(app, s)
            if isfield(app.Lbl, 'Status') && isvalid(app.Lbl.Status), app.Lbl.Status.Text = s; end
        end
        function setReply(app, s)
            app.LastReply = string(s);
            if isfield(app.Lbl, 'Reply') && isvalid(app.Lbl.Reply)
                [txt, refused] = app.replyWords(s);
                app.Lbl.Reply.Text = "last reply: " + txt; app.Lbl.Reply.FontColor = ternary(refused, app.C_CAUTION, app.C_TEXT);
            end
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
            app.Fig = uifigure('Name', 'Biped controller', 'Position', [100 40 980 700], 'Visible', visible, ...
                               'CloseRequestFcn', @(~, ~) delete(app), 'WindowKeyPressFcn', @(~, e) app.onKey(e));
            g = uigridlayout(app.Fig, [3 2]); g.RowHeight = {84, '1x', 130}; g.ColumnWidth = {340, '1x'};
            % top bar: connection
            % two rows (UI_DESIGN_SPEC.md 5.2): link, status and the windows above; battery and stand side below, with the whole
            % width to themselves so that a long battery warning never pushes anything off the bar. E-STOP spans both rows at
            % the right edge, always on screen (UI-SH-1); each item has its own label and gap (UI-SH-2).
            top = uigridlayout(g, [2 7]); top.Layout.Row = 1; top.Layout.Column = [1 2];
            top.ColumnWidth = {110, 'fit', '1x', 80, 80, 110, 104}; top.RowHeight = {'1x', 20}; top.RowSpacing = 4;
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
            eb = app.estopBand(top);       % UI-SAF-2: red, white bold text, on a yellow band 4 px wide
            w = {app.Btn.Connect, app.Lbl.Link, app.Lbl.Status, app.Btn.Tuning, app.Btn.Motors, app.Btn.Imu};
            for k = 1:6, w{k}.Layout.Row = 1; w{k}.Layout.Column = k; end
            app.Lbl.Batt.Layout.Row = 2; app.Lbl.Batt.Layout.Column = [1 6];
            eb.Layout.Row = [1 2]; eb.Layout.Column = 7;
            app.Btn.EstopTop = uibutton(eb, 'Text', 'E-STOP', 'FontWeight', 'bold', 'BackgroundColor', app.C_ESTOP, ...
                                        'FontColor', [1 1 1], 'Tooltip', 'Servos limp at once (Esc), on every tab', ...
                                        'ButtonPushedFcn', @(~, ~) app.estop());
            % middle: tabs. Drive = the buttons and the tilt chart; Tests; Servo zeros
            tg = uitabgroup(g); tg.Layout.Row = 2; tg.Layout.Column = [1 2];
            app.Tabs.Group = tg;
            app.Tabs.Drive = uitab(tg, 'Title', 'Drive');
            app.Tabs.Tests = uitab(tg, 'Title', 'Tests');
            app.Tabs.Zeros = uitab(tg, 'Title', 'Servo zeros');
            app.Tabs.View = uitab(tg, 'Title', 'Robot view');
            app.View = biped.RobotView(app.Tabs.View);
            app.Tabs.Rec = uitab(tg, 'Title', 'Recorder');
            app.Rec = biped.RecorderTab(app.Tabs.Rec, app);
            app.Tabs.Log = uitab(tg, 'Title', 'Trial log');
            app.Trials = biped.TrialLogTab(app.Tabs.Log, app);
            app.Tabs.Seq = uitab(tg, 'Title', 'Walk sequence');
            app.Seq = biped.WalkSeqTab(app.Tabs.Seq, app);
            dg = uigridlayout(app.Tabs.Drive, [1 2]); dg.ColumnWidth = {340, '1x'}; dg.Padding = [4 4 4 4];
            app.buildTests(app.Tabs.Tests);
            app.buildZeros(app.Tabs.Zeros);
            % left: state + buttons
            % rows: state, lock/tilt, Unlock/Lock, Walk/Stop, Home/Reset, E-STOP, (Back up: hidden stretch goal)
            left = uigridlayout(dg, [8 2]); left.Layout.Row = 1; left.Layout.Column = 1;
            left.RowHeight = {40, 24, 44, 44, 44, 44, 64, 0};
            app.Lbl.State = uilabel(left, 'Text', 'waiting for the robot', 'FontSize', 20, 'FontWeight', 'bold', 'FontColor', app.C_NEUTRAL); app.Lbl.State.Layout.Column = [1 2];
            app.Lbl.Lock = uilabel(left, 'Text', 'LOCKED', 'FontWeight', 'bold'); app.Lbl.Lock.Layout.Column = 1;
            app.Lbl.Tilt = uilabel(left, 'Text', ''); app.Lbl.Tilt.Layout.Column = 2;
            app.Btn.Unlock = uibutton(left, 'Text', 'Unlock  (U)', 'ButtonPushedFcn', @(~, ~) app.send('u'));
            app.Btn.Lock   = uibutton(left, 'Text', 'Lock  (L)',   'ButtonPushedFcn', @(~, ~) app.send('l'));
            app.Btn.Walk   = uibutton(left, 'Text', 'Walk  (W / Up)', 'FontWeight', 'bold', 'ButtonPushedFcn', @(~, ~) app.walk());
            app.Btn.Stop   = uibutton(left, 'Text', 'Stop  (S / Space)', 'FontWeight', 'bold', 'ButtonPushedFcn', @(~, ~) app.stopWalk());
            app.Btn.Home   = uibutton(left, 'Text', 'Home  (H)',  'ButtonPushedFcn', @(~, ~) app.send('home'));
            app.Btn.Reset  = uibutton(left, 'Text', 'Reset  (R)', 'ButtonPushedFcn', @(~, ~) app.send('r'));
            app.Btn.Rest   = uibutton(left, 'Text', 'Rest  (P)', 'Tooltip', ...
                'Stop, balance off, glide into the low-power rest pose (servos still holding) and lock. Unlock stands it back up.', ...
                'ButtonPushedFcn', @(~, ~) app.rest());
            app.Btn.Rest.Layout.Row = 6; app.Btn.Rest.Layout.Column = [1 2];
            app.Btn.Back   = uibutton(left, 'Text', 'Back up  (B)', 'Visible', 'off', ...   % stretch goal (SPEC 7.1)
                                      'ButtonPushedFcn', @(~, ~) app.send('back'));
            app.Btn.Back.Layout.Row = 8; app.Btn.Back.Layout.Column = 1;
            eb = app.estopBand(left); eb.Layout.Row = 7; eb.Layout.Column = [1 2];
            app.Btn.Estop  = uibutton(eb, 'Text', 'E-STOP  (Esc)', 'FontSize', 20, 'FontWeight', 'bold', ...
                                      'BackgroundColor', app.C_ESTOP, 'FontColor', [1 1 1], 'ButtonPushedFcn', @(~, ~) app.estop());
            % right: tilt chart
            app.ax = uiaxes(dg); app.ax.Layout.Row = 1; app.ax.Layout.Column = 2;
            hold(app.ax, 'on'); grid(app.ax, 'on');
            app.hPitch = plot(app.ax, NaN, NaN, 'LineWidth', 1.4, 'Color', app.C_PITCH, 'DisplayName', 'pitch (+ forward), blue');   % UI-VD-3: named in words too
            app.hRoll = plot(app.ax, NaN, NaN, 'LineWidth', 1.4, 'Color', app.C_ROLL, 'DisplayName', 'roll, orange');
            xlim(app.ax, [-app.CHART_S 0]); ylim(app.ax, [-45 45]); xlabel(app.ax, 'time [s]'); ylabel(app.ax, 'torso tilt [deg]');
            legend(app.ax, 'Location', 'northwest'); title(app.ax, 'Torso tilt (last 10 s)');
            % bottom: replies / events
            bot = uigridlayout(g, [2 1]); bot.Layout.Row = 3; bot.Layout.Column = [1 2]; bot.RowHeight = {22, '1x'};
            app.Lbl.Reply = uilabel(bot, 'Text', 'last reply: -', 'FontWeight', 'bold');
            app.logBox = uitextarea(bot, 'Editable', 'off', 'Value', {''});
        end

        function b = estopBand(app, parent)
            % a yellow band for an E-STOP button to sit on (UI_DESIGN_SPEC.md UI-SAF-2); the button fills it less 4 px a side
            b = uigridlayout(parent, [1 1]); b.Padding = [4 4 4 4]; b.BackgroundColor = app.C_ESTOP_SURROUND;
        end

        function onConnect(app)
            if app.Connected, app.disconnect(); else, app.connect(); end
        end

        % ---------------------------------------------------------------- Tests tab
        function buildTests(app, tab)
            g = uigridlayout(tab, [5 2]); g.RowHeight = {120, 32, 22, '1x', 34}; g.ColumnWidth = {250, '1x'}; g.Padding = [6 6 6 6];
            T.List = uilistbox(g, 'Items', cellstr([app.Tests.name]), 'ItemsData', 1:numel(app.Tests), 'Value', 1, ...
                               'ValueChangedFcn', @(~, ~) app.onTestPick());
            T.List.Layout.Row = [1 4]; T.List.Layout.Column = 1;
            T.About = uitextarea(g, 'Editable', 'off', 'Value', {''}); T.About.Layout.Row = 1; T.About.Layout.Column = 2;
            c = uigridlayout(g, [1 4]); c.Padding = [0 0 0 0]; c.ColumnWidth = {60, '1x', 90, 130};
            c.Layout.Row = 2; c.Layout.Column = 2;
            uilabel(c, 'Text', 'Options:');
            T.Args = uieditfield(c, 'Tooltip', 'The script''s options. Change the numbers; the words stay as they are.');
            T.Run = uibutton(c, 'Text', 'Run test', 'FontWeight', 'bold', 'ButtonPushedFcn', @(~, ~) app.onTestRun());
            T.Stop = uibutton(c, 'Text', 'Stop + E-STOP', 'FontWeight', 'bold', 'BackgroundColor', app.C_ESTOP, 'FontColor', [1 1 1], ...
                'Tooltip', 'Stops the test, connects again and sends E-STOP (servos limp). This takes a few seconds: be ready to catch the robot.', ...
                'ButtonPushedFcn', @(~, ~) app.stopTest());
            T.Status = uilabel(g, 'Text', 'pick a test', 'FontWeight', 'bold'); T.Status.Layout.Row = 3; T.Status.Layout.Column = 2;
            T.Out = uitextarea(g, 'Editable', 'off', 'Value', {''}, 'FontName', 'Consolas'); T.Out.Layout.Row = 4; T.Out.Layout.Column = 2;
            % one-line checks over the app's own connection (firmware of 2026-11-29 or later); answers appear in the log below
            q = uigridlayout(g, [1 9]); q.Padding = [0 0 0 0]; q.Layout.Row = 5; q.Layout.Column = [1 2];
            q.ColumnWidth = {95, '1x', '1x', '1x', '1x', '1x', '1x', '1x', '1x'};
            uilabel(q, 'Text', 'Quick checks:', 'FontWeight', 'bold');
            qc = {'Shake meter', 'wig ?', 'Prints the shake meter (quiet 0.1, shaking about 10 deg/s), the automatic settle level and the gyro state'
                  'Settle (lying)', 'wig', 'Each joint 10 deg away and back, one after the other. ROBOT LYING DOWN OR HELD: a standing robot can tip'
                  'Settle (standing)', 'wig s', 'The spread move: both legs spread and come back together. Safe on a robot standing in the rest pose'
                  'Auto settle on', 'wig auto 5', 'The robot settles by itself when the shake meter stays above 5 deg/s in the rest pose (the default)'
                  'Auto settle off', 'wig auto 0', 'Switch the automatic settle off until the next restart'
                  'Gyro calibration', 'g', 'Measure the gyro offset: the robot must be STILL for 2 s. Refused (the old value is kept) if it moves'
                  'Version', 'ver', 'Which program the robot runs'
                  'Loop timing', 'lt', 'Worst-case times of the control loop since the last call'};
            for i = 1:size(qc, 1)
                T.Quick(i) = uibutton(q, 'Text', qc{i, 1}, 'Tooltip', qc{i, 3}, 'ButtonPushedFcn', @(~, ~) app.quick(qc{i, 2}));
            end
            app.Tst = T;
            app.onTestPick();
        end
        function onTestPick(app)
            t = app.Tests(app.Tst.List.Value);
            app.Tst.About.Value = [("SET-UP: " + t.needs); ""; splitlines(t.about); ""; ("Script: tests/" + t.script)];
            app.Tst.Args.Value = char(t.args);
        end
        function onTestRun(app)
            k = app.Tst.List.Value; t = app.Tests(k);
            msg = sprintf('%s\n\nSET-UP: %s\n\nThe app disconnects while the test runs and reconnects when it ends.', t.name, t.needs);
            if strcmp(app.Fig.Visible, 'on') && ...
               uiconfirm(app.Fig, msg, 'Run test', 'Options', {'Run', 'Cancel'}, 'DefaultOption', 2, 'CancelOption', 2) ~= "Run", return, end
            app.Tst.Out.Value = {''};
            app.runTest(k, app.Tst.Args.Value);
        end
        function refreshTests(app)
            if ~isfield(app.Tst, 'Run') || ~isvalid(app.Tst.Run), return, end
            en = @(tf) matlab.lang.OnOffSwitchState(tf);
            app.Tst.Run.Enable = en(~app.TestRunning); app.Tst.Stop.Enable = en(app.TestRunning);
            app.Tst.List.Enable = en(~app.TestRunning); app.Tst.Args.Enable = en(~app.TestRunning);
            for b = app.Tst.Quick, b.Enable = en(app.Connected); end
        end

        % ---------------------------------------------------------------- Servo zeros tab
        function buildZeros(app, tab)
            g = uigridlayout(tab, [9 9]); g.Padding = [6 6 6 6];
            g.RowHeight = {48, 30, 18, 30, 30, 30, 30, 30, '1x'}; g.ColumnWidth = {90, 80, 70, 70, 70, 70, 90, 130, '1x'}; g.RowSpacing = 6;
            h = uilabel(g, 'WordWrap', 'on', 'Text', ['The zero of a joint is the servo pulse at which that part of the leg hangs STRAIGHT DOWN. ' ...
                'Hang the robot up or hold it in the air, put one leg straight, and nudge its hip and knee until the leg really is straight ' ...
                '(thigh and shin in one line, pointing straight down). Then the other leg. The changes act at once but are lost when the robot ' ...
                'restarts: "Save for firmware" writes them to a file for the next firmware upload.']);
            h.Layout.Row = 1; h.Layout.Column = [1 9];
            Z.Left  = uibutton(g, 'Text', 'Left leg straight', 'FontWeight', 'bold', 'Tooltip', ...
                ['Calibration pose: left hip and knee at 0, the right thigh 15 deg away (the foot tabs collide if both hips are at 0): ' ...
                 'back when the robot stands left foot ahead, forward when it stands right foot ahead'], ...
                'ButtonPushedFcn', @(~, ~) app.legStraight("L"));
            Z.Left.Layout.Row = 2; Z.Left.Layout.Column = [1 2];
            Z.Right = uibutton(g, 'Text', 'Right leg straight', 'FontWeight', 'bold', 'Tooltip', ...
                ['Calibration pose: right hip and knee at 0, the left thigh 15 deg away: forward when the robot stands left foot ahead, ' ...
                 'back when it stands right foot ahead'], 'ButtonPushedFcn', @(~, ~) app.legStraight("R"));
            Z.Right.Layout.Row = 2; Z.Right.Layout.Column = [3 4];
            Z.Leave = uibutton(g, 'Text', 'Rest pose', 'Tooltip', 'Leave the calibration pose: every servo into the rest pose (h)', ...
                'ButtonPushedFcn', @(~, ~) app.send('h'));
            Z.Leave.Layout.Row = 2; Z.Leave.Layout.Column = [5 6];
            Z.Status = uilabel(g, 'Text', ''); Z.Status.Layout.Row = 2; Z.Status.Layout.Column = [7 9];
            hd = {'Joint', 'Zero now', 'back 1', 'back 0.2', 'fwd 0.2', 'fwd 1', 'Set [us]', 'From config.h'};
            for c = 1:8, l = uilabel(g, 'Text', hd{c}, 'FontWeight', 'bold'); l.Layout.Row = 3; l.Layout.Column = c; end
            lab = {'<< 1 deg', '< 0.2 deg', '0.2 deg >', '1 deg >>'};
            for k = 1:4
                l = uilabel(g, 'Text', app.JOINT_LABELS(k), 'FontWeight', 'bold'); l.Layout.Row = 3 + k; l.Layout.Column = 1;
                Z.Now(k) = uilabel(g, 'Text', '-'); Z.Now(k).Layout.Row = 3 + k; Z.Now(k).Layout.Column = 2;
                for i = 1:4
                    Z.Nudge(k, i) = uibutton(g, 'Text', lab{i}, 'Tooltip', ...
                        sprintf('Turn the straight-down position of the %s by %g deg (+ = forward)', lower(app.JOINT_LABELS(k)), app.ZERO_NUDGE_DEG(i)), ...
                        'ButtonPushedFcn', @(~, ~) app.nudgeZero(k, app.ZERO_NUDGE_DEG(i)));
                    Z.Nudge(k, i).Layout.Row = 3 + k; Z.Nudge(k, i).Layout.Column = 2 + i;
                end
                Z.Edit(k) = uieditfield(g, 'numeric', 'Limits', [600 2400], 'Value', app.ZeroCfg(k), 'ValueDisplayFormat', '%.0f', ...
                    'Tooltip', 'Type a pulse width in microseconds (11.1 us = 1 deg)', 'ValueChangedFcn', @(s, ~) app.setZero(k, s.Value));
                Z.Edit(k).Layout.Row = 3 + k; Z.Edit(k).Layout.Column = 7;
                Z.Delta(k) = uilabel(g, 'Text', ''); Z.Delta(k).Layout.Row = 3 + k; Z.Delta(k).Layout.Column = [8 9];
            end
            Z.Read = uibutton(g, 'Text', 'Read from robot', 'ButtonPushedFcn', @(~, ~) app.readZeros());
            Z.Read.Layout.Row = 8; Z.Read.Layout.Column = [1 2];
            Z.Undo = uibutton(g, 'Text', 'Back to config.h', 'Tooltip', 'Every zero back to the value in firmware/biped_walker/config.h', ...
                'ButtonPushedFcn', @(~, ~) app.zerosToConfig());
            Z.Undo.Layout.Row = 8; Z.Undo.Layout.Column = [3 4];
            Z.Save = uibutton(g, 'Text', 'Save for firmware', 'FontWeight', 'bold', 'Tooltip', ...
                ['Writes the zeros to pc_controller/' char(app.ZERO_FILE) ' as the config.h line and copies a request to the clipboard. ' ...
                 'Then ask Claude to upload the firmware with the zeros from the app.'], 'ButtonPushedFcn', @(~, ~) app.saveZerosForFirmware());
            Z.Save.Layout.Row = 8; Z.Save.Layout.Column = [5 7];
            Z.Out = uitextarea(g, 'Editable', 'off', 'Value', {''}, 'FontName', 'Consolas'); Z.Out.Layout.Row = 9; Z.Out.Layout.Column = [1 9];
            app.Zer = Z;
        end
        function refreshZeros(app)
            if ~isfield(app.Zer, 'Save') || ~isvalid(app.Zer.Save), return, end
            Z = app.Zer; en = @(tf) matlab.lang.OnOffSwitchState(tf); c = app.Connected; z = app.zeros4();
            for k = 1:4
                have = ~isnan(z(k));
                if have
                    Z.Now(k).Text = sprintf('%.0f us', z(k));
                    if toc(app.t0) - app.zeroSentT(k) > 1.5, Z.Edit(k).Value = max(600, min(2400, z(k))); end
                    du = round(z(k) - app.ZeroCfg(k));
                    if du == 0, Z.Delta(k).Text = sprintf('same (%.0f us)', app.ZeroCfg(k));
                    else
                        dq = du / (app.jointDir(k) * app.US_PER_DEG);
                        Z.Delta(k).Text = sprintf('%+d us = %.1f deg %s (config.h %.0f)', du, abs(dq), ternary(dq > 0, "forward", "back"), app.ZeroCfg(k));
                    end
                else
                    Z.Now(k).Text = '-'; Z.Delta(k).Text = '';
                end
                Z.Edit(k).Enable = en(c && have);
                for i = 1:4, Z.Nudge(k, i).Enable = en(c && have); end
            end
            for b = ["Left" "Right" "Leave" "Read" "Undo"], Z.(b).Enable = en(c); end
            Z.Save.Enable = en(~any(isnan(z)));
            if ~c, Z.Status.Text = "not connected";
            elseif any(isnan(z)), Z.Status.Text = "press Read from robot";
            elseif app.RobotState == "CAL", Z.Status.Text = "calibration pose: robot locked. Nudge until the leg is straight.";
            else, Z.Status.Text = "robot " + app.RobotState + ": pick a leg to straighten"; end
        end

        function onKey(app, e)
            k = string(e.Key);
            if k == "escape", app.estop(); return, end
            if app.Tabs.Group.SelectedTab ~= app.Tabs.Drive, return, end   % the other tabs have text boxes: no drive keys there
            if k == "p", if app.Btn.Rest.Enable, app.rest(); end, return, end
            map = struct('u', 'u', 'l', 'l', 'w', 'w', 'uparrow', 'w', 's', 's', 'space', 's', 'h', 'home', 'r', 'r');
            if isfield(map, k)
                b = struct('u', 'Unlock', 'l', 'Lock', 'w', 'Walk', 'uparrow', 'Walk', 's', 'Stop', 'space', 'Stop', 'h', 'Home', 'r', 'Reset');
                if app.Btn.(b.(k)).Enable
                    if map.(k) == "w", app.walk(); elseif map.(k) == "s", app.stopWalk(); else, app.send(map.(k)); end
                end
            end
        end
    end
end

function v = ternary(c, a, b)
    if c, v = a; else, v = b; end
end

classdef SimLink < handle
    % SIMLINK  Simulated robot with the same interface as BleLink and the same protocol and rules as the walker
    %   firmware (lock / unlock, keep-alive timeout, home, ok / err replies, events, 10 Hz telemetry).
    %   Used to try the app without hardware: biped_controller('sim'), and by tests/test_controller.m.
    %   Timing is simplified (start ramp 1 s, a stop takes 0.8-2.4 s, going home about 2.5 s).
    properties
        LineFcn = []
        Name = "ABC-Biped (simulated)"
        Rssi = -55
        Batt = 3.95          % battery voltage [V]; set below 3.5 to see the warning
        Mute = false         % true: the robot ignores commands (tests the "no reply" display)
        KeepAliveTimeout = 3.0
        RebootS = 3.0        % firmware update: time the robot is away (rewriting its program + start-up)
        Tilt = [0 0]         % torso [pitch roll] while standing still [deg] (tests tip it, e.g. for the IMU calibration)
        OriSign = 1          % -1: the simulated o gets the forward axis backwards (pitch reads the wrong way after o)
        GyroTrue = [1.02 0.98 1.00]   % gt: the gyro scale the sensor really needs (the robot's gs_* are relative to it)
        TurnPlan = [1 1 2 2 3 3]      % gt: sensor axis of each simulated turn (0 = a mixed turn, rejected), used in order
        SeqFailSettle = 0    % w N: the step sequence ends with "ev seq fail settle" before step SeqFailSettle (0 = never)
        GyroMoved = 0       % g: this many of the next gyro calibrations are refused ("err g moving": the robot moved)
        BbDrop = []          % flight recorder: sample numbers lost on the way in the first download (tests the asking again)
    end
    properties (SetAccess = private)
        % the "running program" (firmware Ota.h: ver reports its size and CRC)
        FwName = "biped_walker_pid"
        FwSize = 116996
        FwCrc = 305419896    % 0x12345678
        FwBuild = "Nov 16 2026 21:00:00"
        Updates = 0          % firmware updates applied
    end
    properties (SetAccess = private)
        State = "HOLD"       % HOLD / RUN / FALLEN / LIMP (as the firmware's RobotState)
        Mode = "STAND"       % STAND / START / WALK / STOP (gait clock)
        Locked = true
        AtHome = true
        Homing = false
        Powered = true(1, 4) % servos powered [lh lk rh rk] (center <joint> / sa power them one at a time, the rest limp)
        MotorDeg = zeros(1, 4) % manual motor mode: each servo's angle from mid travel [deg] (center = 0, sa <joint> <deg>)
        CalQ = [7.5 0 -7.5 0] % calibration pose (cal / q <joint> <deg>): joint angles [deg], lh lk rh rk
        Settles = 0          % settle moves done (wig, wig s, wig <joint>)
        ShakeAuto = 5        % automatic settle level [deg/s] (wig auto <dps>; 0 = off)
    end
    properties (Access = private)
        conn = false
        joints = false       % tq: also send the commanded joint angles (Q lines)
        bbLines = strings(0) % flight recorder: the made-up recording, one line per sample (filled when the robot balances)
        bbOut = strings(0)   % bb get: lines still to send (a few per tick, as the firmware paces them)
        bbFirst = true       % the first bb get of a recording (BbDrop applies to it)
        tmr = []
        t0
        modeT = 0
        stopDur = 1
        lastRx = 0
        armed = false
        lastTele = 0
        walkReq = false
        centering = false
        queue = strings(0)
        oriUp = []           % o: level reading taken, waiting for the tipped one
        oriSet = false       % o done: telemetry uses OriSign
        gyroDoneAt = inf     % g: say "done" at this time
        turnAt = inf         % gt: answer at this time
        turnN = 0            % gt: turns done
        % control constants, as the PID firmware's Params.h table (subset of ranges)
        pNames = ["kp_h" "kp_k" "ki_h" "ki_k" "kd_h" "kd_k" "i_max" "out_max" "legs" "fade" "fall_p" "fall_r" "fall_t" ...
                  "acc_tau" "zero0" "zero1" "zero2" "zero3" "ori" "batt_k" "ka_ms" "con_lh" "con_lk" "con_rh" "con_rk" ...
                  "rev_lh" "rev_lk" "rev_rh" "rev_rk" "rest" "rp_lh" "rp_lk" "rp_rh" "rp_rk" "rp_t" "gs_x" "gs_y" "gs_z"]
        pDef = [-0.100845 0.000486 -0.0036 -0.0034 -0.1035 0.1883 10 25 0 0.5 45 35 0.06 1 1361 2000 1639 1000 0 236 3000 1 2 3 4 ...
                0 0 0 0 1 7.5 0 -7.5 0 1 1.0168 0.9864 1.0027]   % rev_* (servo direction), rest pose (config.h REST_*)
        pLo  = [-5 -5 -5 -5 -5 -5 0 0 0 0.05 5 5 0.005 0.05 600 600 600 600 0 50 1000 1 1 1 1 0 0 0 0 0 -30 -60 -30 -60 0.3 0.8 0.8 0.8]
        pHi  = [5 5 5 5 5 5 45 45 1 5 90 90 1 20 2400 2400 2400 2400 1 1000 30000 4 4 4 4 1 1 1 1 1 30 10 30 10 5 1.2 1.2 1.2]
        pLive = [true(1, 14) false(1, 5) true true false(1, 4) false(1, 4) true false(1, 4) true true(1, 3)]
        pVal
        pSaved = []          % [] = nothing saved in "flash"
        pDirty = false
        % firmware update (as Ota.h)
        ota = struct('st', "idle", 'cs', 0, 'rs', 0, 'cc', 0, 'rc', 0, 'buf', zeros(1, 0, 'uint8'), 'fail', "", 'last', 0)
        awayUntil = -inf     % restarting after an update: not reachable until then
        applyAt = inf        % 'ota apply' accepted: restart at this time
        % walking constants of the walker firmware that the Walk sequence tab sets (pget / pset only, not in plist)
        xNames = ["p_trim" "k_trim" "s_trim" "k_scale" "k_knee" "phi_scale" "phi_ref" "phi_out" "phi_fin" "stop_ph" "notch_q" "notch_f" ...
                  "notch2_f" "notch2_q" "fin_s" "ch_on" "ch_k" "ch_r" "ch_ff" "ch_mem" "ch_tl" "ch_tr" "ch_qs" "ch_tol" "ch_s" ...
                  "sq_ws" "sq_land" "sq_to" "sq_lean" "sq_lift" "sq_lout" "sq_hold" "sq_rate" "sq_phl" "sq_phr" "start_r" "pred_c" "pred_ms"]
        xVal = [0 0 0 1 1 1 1 1.5 0 0.353517 2.5 28 ...
                0 2 3 0 0.2 0.2 0 0 -20.5 -20.5 6.16 1 -20.5 ...
                1 4 20 1 3 0 0.5 5 -1 -1 1 0.2 10]
        seq = []             % w N (walker firmware's step sequencer): n, done, stage, t, side
    end

    methods
        function obj = SimLink()
            obj.t0 = tic; obj.pVal = obj.pDef;
            obj.tmr = timer('ExecutionMode', 'fixedSpacing', 'Period', 0.05, 'BusyMode', 'drop', ...
                            'TimerFcn', @(~, ~) obj.step(), 'Name', 'biped-sim');
            start(obj.tmr);          % the robot runs whether or not the PC is connected
        end
        function connect(obj, ~)
            if obj.now() < obj.awayUntil, error('biped:notFound', 'Robot "%s" not found (restarting).', obj.Name); end
            obj.conn = true; obj.lastRx = obj.now();
        end
        function writeData(obj, bytes)
            % data characteristic (firmware update): 4-byte offset + data, as Remote.h / Ota.h
            if ~obj.conn, error('biped:notConnected', 'not connected'); end
            o = obj.ota; bytes = uint8(bytes(:)');
            if o.st ~= "receiving" || o.fail ~= "" || numel(bytes) < 5, return, end
            o.last = obj.now();
            off = double(typecast(bytes(1:4), 'uint32')); d = bytes(5:end); got = numel(o.buf);
            if off + numel(d) <= got, obj.ota = o; return, end
            if off ~= got, o.fail = "gap"; obj.ota = o; return, end
            if got + numel(d) > o.cs, o.fail = "too_long"; obj.ota = o; return, end
            o.buf = [o.buf d]; obj.ota = o;
        end
        function disconnect(obj)
            obj.conn = false;
            if obj.armed, obj.lockRobot("link lost"); end
        end
        function tf = isConnected(obj), tf = obj.conn; end
        function send(obj, line)
            if ~obj.conn, error('biped:notConnected', 'not connected'); end
            obj.lastRx = obj.now();
            if obj.Mute, return; end
            obj.queue(end + 1) = string(strtrim(line));      % handled on the next tick, like a radio delay
        end
        function delete(obj)
            if ~isempty(obj.tmr) && isvalid(obj.tmr), stop(obj.tmr); delete(obj.tmr); end
        end

        % ---- test hooks
        function dropLink(obj)          % the radio link breaks
            obj.conn = false;
            if obj.armed, obj.lockRobot("link lost"); end
        end
        function fall(obj)              % the robot tips over
            obj.State = "FALLEN"; obj.Mode = "STAND"; obj.walkReq = false; obj.Homing = false;
            obj.lockRobot("fall"); obj.emit("ev fallen");
        end
        function setAtHome(obj, tf), obj.AtHome = tf; end
        function restart(obj)            % power cycle: control constants from "flash" if saved, else config.h
            if isempty(obj.pSaved), obj.pVal = obj.pDef; else, obj.pVal = obj.pSaved; end
            obj.pDirty = false; obj.State = "HOLD"; obj.Mode = "STAND"; obj.Locked = true; obj.armed = false;
        end
        function v = param(obj, name), v = obj.pVal(obj.pNames == name); end
    end

    methods (Access = private)
        function t = now(obj), t = toc(obj.t0); end

        function emit(obj, line)
            if obj.conn && ~isempty(obj.LineFcn), obj.LineFcn(char(line)); end
        end
        function reply(obj, ok, cmd, why)
            if ok, obj.emit("ok " + cmd); else, obj.emit("err " + cmd + " " + why); end
        end
        function lockRobot(obj, why)
            was = obj.Locked; obj.walkReq = false; obj.Locked = true; obj.armed = false;
            if ~was, obj.emit("ev locked " + why); end
        end
        function w = stateWord(obj)
            switch obj.State
                case "FALLEN", w = "fallen"; case "LIMP", w = "limp"; case "HOLD", w = "holding"; otherwise, w = "running";
            end
        end
        function s = teleState(obj)
            switch obj.State
                case "FALLEN", s = "FALLEN"; return
                case "LIMP", s = "LIMP"; return
                case "HOLD", if obj.Locked, s = "LOCKED"; else, s = "HOLD"; end, return
                case "CAL", s = "CAL"; return
            end
            if obj.Homing && obj.Mode ~= "STAND", s = "HOMING"; return, end
            switch obj.Mode
                case "STAND", if obj.Locked, s = "LOCKED"; else, s = "STANDING"; end
                case "START", s = "STARTING";
                case "WALK",  s = "WALKING";
                otherwise,    s = "STOPPING";
            end
        end

        function handle(obj, c)
            t = obj.now(); lc = lower(c);
            if obj.paramCmd(lc), return, end
            if obj.otaCmd(lc), return, end
            if obj.calCmd(lc), return, end
            % the step sequencer, as the firmware of 2026-12-05: w N = N steps, plain w = steps until s (wc = the bare gait clock)
            if lc == "w" || (startsWith(lc, "w ") && ~isnan(str2double(extractAfter(lc, 2))))
                n = Inf; if lc ~= "w", n = round(str2double(extractAfter(lc, 2))); end
                if n <= 0, n = Inf; end
                if obj.Locked, obj.reply(false, "w", "locked");
                elseif obj.State ~= "RUN", obj.reply(false, "w", obj.stateWord());
                elseif ~isempty(obj.seq), obj.reply(false, "w", "already_stepping");
                elseif obj.Mode ~= "STAND", obj.reply(false, "w", "not_standing");
                else
                    side = "L"; if obj.xVal(obj.xNames == "start_r") > 0, side = "R"; end
                    if isfinite(n), n = min(n, 50); end
                    obj.seq = struct('n', n, 'done', 0, 'stage', "settle", 't', t + 0.8, 'side', side);
                    if isfinite(n), obj.emit(sprintf("step sequence: %d steps", n)); else, obj.emit("step sequence: until s"); end
                    obj.reply(true, "w", "");
                end
                return
            end
            switch lc
                case "wc"
                    if obj.Locked, obj.reply(false, "w", "locked");
                    elseif obj.State ~= "RUN", obj.reply(false, "w", obj.stateWord());
                    else
                        obj.Homing = false; obj.walkReq = true;
                        if obj.Mode == "STAND", obj.Mode = "START"; obj.modeT = t; end
                        obj.reply(true, "w", "");
                    end
                case "s"
                    % with the sequencer running: between steps it ends at once, inside a step that step is completed first
                    if isempty(obj.seq), obj.walkReq = false;
                    elseif obj.seq.stage == "settle", obj.emit(sprintf("ev seq done %d", obj.seq.done)); obj.seq = []; obj.walkReq = false;
                    else, obj.seq.n = obj.seq.done + 1;
                    end
                    obj.reply(true, "s", "");
                case "b"
                    if obj.Locked, obj.reply(false, "b", "locked");
                    else, if obj.State == "HOLD", obj.State = "RUN"; end, obj.reply(true, "b", ""); end
                case "u"
                    if any(obj.State == ["FALLEN" "LIMP"]), obj.reply(false, "u", "reset_first");
                    elseif obj.ota.st ~= "idle", obj.reply(false, "u", "updating");
                    else
                        if obj.State == "HOLD", obj.State = "RUN"; obj.walkReq = false; obj.bbRecord(); end
                        obj.Locked = false; obj.armed = true; obj.lastRx = t; obj.reply(true, "u", "");
                    end
                case "l"
                    obj.lockRobot("lock command"); obj.reply(true, "l", "");
                case "k"
                    obj.reply(true, "k", "");
                case "tq"
                    obj.joints = ~obj.joints; obj.reply(true, "tq", "");
                case "home"
                    if obj.Locked, obj.reply(false, "home", "locked");
                    elseif obj.State ~= "RUN", obj.reply(false, "home", obj.stateWord());
                    elseif obj.Mode ~= "STAND", obj.reply(false, "home", "moving");
                    elseif obj.AtHome, obj.reply(true, "home", ""); obj.emit("ev home_done");
                    else
                        obj.Homing = true; obj.walkReq = false; obj.Mode = "START"; obj.modeT = t; obj.reply(true, "home", "");
                    end
                case "back"
                    obj.reply(false, "back", "not_available");
                case {"h", "hold", "rest"}
                    if any(obj.State == ["RUN" "CAL"]), obj.walkReq = false; obj.State = "HOLD"; obj.Mode = "STAND"; obj.Powered = true(1, 4); end
                    obj.reply(true, "h", "");
                case {"x", "estop", "limp"}
                    obj.State = "LIMP"; obj.Mode = "STAND"; obj.walkReq = false; obj.Homing = false; obj.Powered = false(1, 4);
                    obj.lockRobot("emergency stop"); obj.reply(true, "x", "");
                case "r"
                    if any(obj.State == ["FALLEN" "LIMP"])
                        obj.State = "HOLD"; obj.Locked = true; obj.armed = false; obj.AtHome = true; obj.Powered = true(1, 4); obj.reply(true, "r", "");
                    else, obj.reply(false, "r", "not_fallen"); end
                case "i"                 % firmware 2026-12-05: the status printout includes "start R|L now R|L"
                    side = "L"; if obj.xVal(obj.xNames == "start_r") > 0, side = "R"; end
                    obj.emit(sprintf("start %s now %s (default stand: %s foot ahead)", side, side, ternary(side == "R", "right", "left")));
                    obj.reply(true, "i", "");
                case "f"                 % walker firmware: from a stop inside a step, on to the next standing pose
                    if obj.Locked, obj.reply(false, "f", "locked"); else, obj.reply(true, "f", ""); end
                case "reboot"            % walker firmware: restart (here: back to HOLD, locked, the link stays)
                    obj.reply(true, "reboot", ""); obj.restart(); obj.emit("ev up 0 software");
                case "g"
                    if obj.State == "RUN" && obj.Mode ~= "STAND", obj.emit("stop first (s)");
                    else, obj.emit("gyro bias: keep the robot still..."); obj.gyroDoneAt = t + 2; end
                case "gt"
                    if obj.State == "RUN", obj.emit("hold first (h)"); else, obj.turnAt = t + 1.0; end
                case {"o", "o f"}        % o f: the second reading is lying flat on its front (the exact pose)
                    if obj.State == "RUN", obj.emit("hold first (h)");
                    elseif isempty(obj.oriUp)
                        obj.oriUp = obj.Tilt;
                        obj.emit("level recorded. Now tip the torso FORWARD 20-40 deg and send o, or lay it flat on its front and send o f (front = exact)");
                    else
                        d = obj.Tilt - obj.oriUp; obj.oriUp = [];
                        if sind(hypot(d(1), d(2))) < 0.2 || (lc == "o f" && hypot(d(1), d(2)) < 60)
                            obj.emit("tilt too small - start again with o (torso level)");
                        else
                            obj.oriSet = true; obj.pVal(obj.pNames == "ori") = 1; obj.pDirty = true;
                            obj.emit("IMU orientation set. psave keeps it (or paste into config.h):");
                            obj.emit("#define IMU_ORIENTATION_SET 1");
                        end
                    end
                otherwise
                    if obj.bbCmd(lc), return, end
                    obj.reply(false, string(strtok(lc)), "unknown");
            end
        end

        function tf = calCmd(obj, lc)
            % cal | q <joint 0-3> <deg> | j <joint 0-3> <us> | p | wig ... , with the walker firmware's rules
            parts = split(strtrim(lc)); w = parts(1); tf = true;
            zi = find(obj.pNames == "zero0") + (0:3);
            zline = @() sprintf('const float SERVO_ZERO_US[4] = {%.0f, %.0f, %.0f, %.0f};', obj.pVal(zi));
            num = @(i) str2double(parts(i));
            switch w
                case "cal"
                    if obj.State == "RUN" && obj.Mode ~= "STAND", obj.emit("stop first (s)"); return, end
                    obj.CalQ = obj.pVal(find(obj.pNames == "rp_lh") + (0:3)); obj.centering = false; obj.Powered = true(1, 4);
                    if obj.xVal(obj.xNames == "start_r") > 0, obj.CalQ = obj.CalQ([3 4 1 2]); end   % right foot ahead: legs swapped (the sim stands in its default stand)
                    obj.State = "CAL"; obj.walkReq = false; obj.lockRobot("calibration");
                    obj.emit("CALIBRATION: rest pose (knees straight, hips split). Hang the robot up. q <joint> <deg> moves one joint; hips stay 15 deg apart.");
                case "q"
                    if obj.State == "HOLD", obj.calCmd("cal"); end      % q from HOLD enters calibration first
                    if obj.State ~= "CAL", obj.reply(false, "q", "unknown"); return, end
                    if numel(parts) ~= 3 || ~ismember(num(2), 0:3) || isnan(num(3)), return, end
                    j = num(2) + 1; q = obj.CalQ; q(j) = num(3);
                    sgn = 1; if obj.xVal(obj.xNames == "start_r") > 0, sgn = -1; end   % the order of the stand it is in
                    if sgn*(q(1) - q(3)) < 15 - 1e-4      % the hips keep the rest pose's order, 15 deg apart (the foot tabs)
                        obj.emit("refused: the hips must stay >= 15 deg apart, in the rest pose's order (the foot tabs collide)."); obj.reply(false, "q", "tabs"); return
                    end
                    obj.CalQ = q; obj.centering = false; obj.reply(true, "q", "");
                case "j"
                    if obj.State ~= "CAL", obj.reply(false, "j", "unknown"); return, end
                    if numel(parts) == 3 && ismember(num(2), 0:3) && ~isnan(num(3))
                        obj.pVal(zi(num(2) + 1)) = obj.pVal(zi(num(2) + 1)) + num(3); obj.pDirty = true; obj.emit(zline());
                    end
                case "p"
                    obj.emit(zline());
                case "wig"
                    a = strtrim(extractAfter(lc + " ", 3));
                    if startsWith(a, "auto"), v = str2double(extractAfter(a, 4)); if ~isnan(v), obj.ShakeAuto = max(0, min(100, v)); end
                    elseif a ~= "?"
                        if ~(obj.State == "HOLD"), obj.reply(false, "wig", obj.stateWord()); return, end
                        obj.Settles = obj.Settles + 1;
                    end
                    obj.emit(sprintf('wig 10.00 deg in 0.40 s, shake 0.1 dps, auto %.2f tries 0 gyro ok', obj.ShakeAuto)); obj.reply(true, "wig", "");
                otherwise
                    tf = false;
            end
        end

        function bbRecord(obj)
            % the flight recorder's content: 2.56 s of standing with a slow rock (0.7 Hz) and a 5.45 Hz shake on the
            % knees, as the real robot once had. Made-up numbers in the firmware's format (Blackbox.h).
            n = 256; t = (0:n - 1)'*0.01; ms0 = round(1000*obj.now()); L = strings(n, 1);
            w1 = 2*pi*0.7; w2 = 2*pi*5.45; gain = min(1, t/0.5);
            pitch = 1.2*sin(w1*t) + 0.25*sin(w2*t) + 0.03*randn(n, 1);
            rate = 1.2*w1*cos(w1*t) + 0.25*w2*cos(w2*t) + 0.3*randn(n, 1);
            roll = 0.4*sin(2*pi*0.4*t) + 0.03*randn(n, 1);
            for i = 1:n
                du = gain(i)*[-0.6*pitch(i), 1.8*sin(w2*t(i) - 1.0), -0.6*pitch(i), 1.8*sin(w2*t(i) - 1.0)];
                q = [1.3 -2 -9.5 -2] + du;
                L(i) = biped.RecorderTab.encodeSample(i - 1, 1, 0, 0, ms0 + 10*(i - 1), pitch(i), rate(i), roll(i), q, du, gain(i), 0);
            end
            obj.bbLines = L; obj.bbFirst = true;
        end

        function tf = bbCmd(obj, lc)
            % flight recorder, as the firmware: bb | bb arm | bb stop | bb get [from [n [gap]]] (get: locked only)
            f = split(string(lc)); tf = f(1) == "bb";
            if ~tf, return, end
            a = ""; if numel(f) > 1, a = f(2); end
            if a == "get" && ~obj.Locked, obj.reply(false, "bb", "lock_first"); return, end
            if a == "arm", obj.bbRecord(); end
            n = numel(obj.bbLines); ms = round(1000*obj.now());
            obj.emit(sprintf('bb %d %d %d %d', n, 0, ms, ms - 500));
            obj.reply(true, "bb", "");
            if a == "get"
                v = [0 n 70]; for k = 3:min(5, numel(f)), v(k - 2) = str2double(f(k)); end
                from = min(max(v(1), 0), n); to = from + min(max(v(2), 0), n - from);
                idx = from:to - 1;
                if obj.bbFirst, idx = setdiff(idx, obj.BbDrop); obj.bbFirst = false; end
                obj.bbOut = [obj.bbLines(idx + 1); "bbend " + to];
            end
        end

        function emitTurn(obj)
            % gt answer for a 90 deg turn about sensor axis k, as the walker prints it: gyro angle measured with the
            % robot's gs_* (true angle x gs / GyroTrue), gravity before and after
            obj.turnN = obj.turnN + 1;
            if obj.turnN > numel(obj.TurnPlan), obj.emit("gt none"); return, end
            k = obj.TurnPlan(obj.turnN);
            if k == 0, obj.emit("gt 60.00 55.00 3.00 0.000 0.000 1.000 0.000 0.707 0.707"); return, end
            gs = obj.pVal(ismember(obj.pNames, ["gs_x" "gs_y" "gs_z"]));
            ang = zeros(1, 3); ang(k) = 90 * gs(k) / obj.GyroTrue(k) * (-1)^obj.turnN;
            ax = [0 0 1; 0 0 1; 1 0 0]; bx = [0 1 0; 1 0 0; 0 1 0];
            obj.emit(sprintf('gt %.2f %.2f %.2f %.3f %.3f %.3f %.3f %.3f %.3f', ang, ax(k, :), bx(k, :)));
        end

        function tf = paramCmd(obj, lc)
            % plist / pget / pset / psave / pload / pdef, with the firmware's rules
            parts = split(strtrim(lc)); w = parts(1); tf = true;
            line = @(i) sprintf('pv %s %.6g', obj.pNames(i), obj.pVal(i));
            idx = @(nm) find(obj.pNames == nm, 1);
            switch w
                case "plist"
                    obj.reply(true, "plist", "");
                    for i = 1:numel(obj.pNames), obj.emit(line(i)); end
                    obj.emit(sprintf('pend %d %s', numel(obj.pNames), string(ternary(obj.pDirty, 'unsaved', 'saved'))));
                case "pget"
                    i = []; if numel(parts) >= 2, i = idx(parts(2)); end
                    if isempty(i) && numel(parts) >= 2 && any(obj.xNames == parts(2))
                        obj.emit(sprintf('pv %s %.6g', parts(2), obj.xVal(obj.xNames == parts(2)))); obj.reply(true, "pget", ""); return
                    end
                    if isempty(i), obj.reply(false, "pget", "unknown_name"); else, obj.emit(line(i)); obj.reply(true, "pget", ""); end
                case "pset"
                    i = []; if numel(parts) >= 3, i = idx(parts(2)); end
                    if isempty(i) && numel(parts) >= 3 && any(obj.xNames == parts(2)) && ~isnan(str2double(parts(3)))
                        obj.xVal(obj.xNames == parts(2)) = str2double(parts(3));
                        obj.emit(sprintf('pv %s %.6g', parts(2), str2double(parts(3)))); obj.reply(true, "pset", ""); return
                    end
                    if isempty(i), obj.reply(false, "pset", "unknown_name"); return, end
                    if ~obj.pLive(i) && obj.State == "RUN", obj.reply(false, "pset", "balancing_hold_first"); return, end
                    if startsWith(obj.pNames(i), "con_"), obj.reply(false, "pset", "use_map_command"); return, end
                    v = str2double(parts(3));
                    if isnan(v) || v < obj.pLo(i) || v > obj.pHi(i), obj.reply(false, "pset", "out_of_range"); return, end
                    obj.pVal(i) = v; obj.pDirty = true; obj.emit(line(i)); obj.reply(true, "pset", "");
                case "psave"
                    if ~obj.Locked || obj.Mode ~= "STAND", obj.reply(false, "psave", "lock_first"); return, end
                    obj.pSaved = obj.pVal; obj.pDirty = false;
                    obj.emit(sprintf('saved %d values in flash: they replace config.h at every start-up', numel(obj.pVal))); obj.reply(true, "psave", "");
                case "pload"
                    if obj.State == "RUN", obj.reply(false, "pload", "balancing_hold_first"); return, end
                    if isempty(obj.pSaved), obj.reply(false, "pload", "nothing_saved"); return, end
                    obj.pVal = obj.pSaved; obj.pDirty = false; obj.reply(true, "pload", "");
                case "pdef"
                    if obj.State == "RUN", obj.reply(false, "pdef", "balancing_hold_first"); return, end
                    obj.pVal = obj.pDef; obj.pDirty = true; obj.reply(true, "pdef", "");
                case "map"
                    codes = ["lh" "lk" "rh" "rk"]; ci = find(obj.pNames == "con_lh") + (0:3);
                    if numel(parts) == 1
                        obj.emit(sprintf('map: left hip C%d, left knee C%d, right hip C%d, right knee C%d', obj.pVal(ci))); obj.reply(true, "map", ""); return
                    end
                    j = []; if numel(parts) == 3, j = find(codes == parts(2), 1); end
                    k = str2double(parts(end));
                    if isempty(j) || ~ismember(k, 1:4), obj.reply(false, "map", "usage"); return, end
                    if obj.State == "RUN", obj.reply(false, "map", "balancing_hold_first"); return, end
                    old = obj.pVal(ci(j)); other = ci(obj.pVal(ci) == k); obj.pVal(other) = old; obj.pVal(ci(j)) = k; obj.pDirty = true;
                    obj.emit(sprintf('map: left hip C%d, left knee C%d, right hip C%d, right knee C%d', obj.pVal(ci))); obj.reply(true, "map", "");
                case "sa"
                    codes = ["lh" "lk" "rh" "rk"];
                    j = []; if numel(parts) == 3, j = find(codes == parts(2), 1); end
                    d = NaN; if numel(parts) == 3, d = str2double(parts(3)); end
                    if isempty(j) || isnan(d), obj.reply(false, "sa", "usage"); return, end
                    if obj.State == "RUN" && obj.Mode ~= "STAND", obj.reply(false, "sa", "moving"); return, end
                    if ~(obj.State == "CAL" && obj.centering), obj.Powered = false(1, 4); obj.MotorDeg = zeros(1, 4); obj.lockRobot("manual motor control"); end
                    obj.Powered(j) = true; obj.MotorDeg(j) = max(-85.5, min(85.5, d));
                    obj.State = "CAL"; obj.centering = true; obj.walkReq = false;
                    obj.reply(true, "sa", "");
                case {"center", "centre"}
                    if obj.State == "RUN" && obj.Mode ~= "STAND", obj.reply(false, "center", "moving"); return, end
                    codes = ["lh" "lk" "rh" "rk"]; names = ["left hip" "left knee" "right hip" "right knee"];
                    j = []; if numel(parts) >= 2, j = find(codes == strjoin(parts(2:end), ""), 1); if isempty(j), j = find(strrep(names, " ", "") == strjoin(parts(2:end), ""), 1); end, end
                    if numel(parts) >= 2 && isempty(j) && parts(2) ~= "all", obj.reply(false, "center", "usage"); return, end
                    if isempty(j), obj.Powered = true(1, 4); obj.MotorDeg = zeros(1, 4);
                    elseif obj.State == "CAL" && obj.centering, obj.Powered(j) = true; obj.MotorDeg(j) = 0;
                    else, obj.Powered = false(1, 4); obj.Powered(j) = true; obj.MotorDeg = zeros(1, 4); end
                    obj.State = "CAL"; obj.centering = true; obj.walkReq = false; obj.lockRobot("centering");
                    if isempty(j)
                        obj.emit("CENTER: every servo at the middle of its travel (1500 us). Fit each leg fully extended (straight down) now.");
                    else
                        obj.emit("CENTER " + names(j) + sprintf(" on C%d", obj.pVal(find(obj.pNames == "con_" + codes(j), 1))) + ...
                                 ": 1500 us. Centred: " + strjoin(names(obj.Powered), ", ") + "; the others are limp. h leaves.");
                    end
                    obj.reply(true, "center", "");
                otherwise
                    tf = false;
            end
        end
        function tf = otaCmd(obj, lc)
            % ver | ota | ota begin <csize> <rawsize> <ccrc> <rawcrc> (hex) | ota end | ota apply | ota abort (Ota.h rules)
            parts = split(strtrim(lc)); w = parts(1); tf = true;
            if w == "ver"
                obj.emit(sprintf('ver %s %d %08x %s', obj.FwName, obj.FwSize, obj.FwCrc, obj.FwBuild)); obj.reply(true, "ver", ""); return
            end
            if w ~= "ota", tf = false; return, end
            sub = "status"; if numel(parts) >= 2, sub = parts(2); end
            o = obj.ota; safe = obj.Locked && obj.Mode == "STAND";
            switch sub
                case "status"
                    obj.emit(sprintf('ota %s %d/%d', o.st, numel(o.buf), o.cs)); obj.reply(true, "ota", "");
                case "begin"
                    if ~safe, obj.reply(false, "ota", "lock_first"); return, end
                    if numel(parts) < 6, obj.reply(false, "ota", "usage"); return, end
                    v = hex2dec(parts(3:6))'; cs = v(1); rs = v(2);
                    if cs < 16 || rs < 1024, obj.reply(false, "ota", "usage"); return, end
                    base = floor((hex2dec('3FE00') - cs)/256)*256;
                    imgEnd = hex2dec('2000') + obj.FwSize;
                    if cs >= hex2dec('3FE00') || base < ceil(imgEnd/256)*256 || hex2dec('2000') + rs > base
                        obj.reply(false, "ota", "too_big"); return
                    end
                    obj.ota = struct('st', "receiving", 'cs', cs, 'rs', rs, 'cc', v(3), 'rc', v(4), 'buf', zeros(1, 0, 'uint8'), 'fail', "", 'last', obj.now());
                    obj.emit(sprintf('ota receiving %d bytes at 0x%x', cs, base)); obj.reply(true, "ota", "");
                case "end"
                    if o.st == "ready", obj.reply(true, "ota", ""); return, end
                    if o.st ~= "receiving", obj.reply(false, "ota", "not_started"); return, end
                    if o.fail ~= "", obj.ota.st = "idle"; obj.reply(false, "ota", o.fail); return, end
                    if numel(o.buf) ~= o.cs, obj.reply(false, "ota", sprintf('short_%d', numel(o.buf))); return, end
                    if biped.crc32(o.buf) ~= o.cc, obj.ota.st = "idle"; obj.reply(false, "ota", "bad_crc"); return, end
                    try, raw = biped.lzssUnpack(o.buf, o.rs); catch, raw = []; end
                    if numel(raw) ~= o.rs || biped.crc32(raw) ~= o.rc, obj.ota.st = "idle"; obj.reply(false, "ota", "bad_image"); return, end
                    vt = double(typecast(raw(1:8), 'uint32'));
                    if vt(1) < hex2dec('20000000') || vt(1) > hex2dec('20008000') || mod(vt(2), 2) ~= 1 || vt(2) < hex2dec('2000') || vt(2) >= hex2dec('2000') + o.rs
                        obj.ota.st = "idle"; obj.reply(false, "ota", "not_a_program"); return
                    end
                    obj.ota.st = "ready"; obj.emit("ota ready"); obj.reply(true, "ota", "");
                case "apply"
                    if o.st ~= "ready", obj.reply(false, "ota", "not_ready"); return, end
                    if ~safe, obj.reply(false, "ota", "lock_first"); return, end
                    obj.emit("ota applying: restarting with the new firmware"); obj.reply(true, "ota", "");
                    obj.applyAt = obj.now() + 0.5;
                case "abort"
                    obj.ota.st = "idle"; obj.reply(true, "ota", "");
                otherwise
                    obj.reply(false, "ota", "usage");
            end
        end
        function applyUpdate(obj)
            % the program is rewritten and the robot restarts: link drops, control constants are KEPT (saved ones load)
            o = obj.ota; obj.applyAt = inf;
            obj.FwSize = o.rs; obj.FwCrc = o.rc; obj.FwBuild = string(datetime('now', 'Format', 'MMM dd yyyy HH:mm:ss'));
            obj.Updates = obj.Updates + 1;
            obj.ota.st = "idle"; obj.ota.buf = zeros(1, 0, 'uint8');
            obj.conn = false; obj.awayUntil = obj.now() + obj.RebootS;
            obj.restart();
        end

        function step(obj)
            try
                t = obj.now();
                if t >= obj.applyAt, obj.applyUpdate(); end
                if t >= obj.gyroDoneAt
                    obj.gyroDoneAt = inf;
                    if obj.GyroMoved > 0, obj.GyroMoved = obj.GyroMoved - 1; obj.emit("NOT done: the robot moved. The gyro bias is unchanged; keep it still and send g again"); obj.reply(false, "g", "moving");
                    else, obj.emit("done"); obj.reply(true, "g", ""); end
                end   % (the walker firmware ends g with "ok g")
                if t >= obj.turnAt, obj.turnAt = inf; obj.emitTurn(); end
                if ~isempty(obj.bbOut)                 % bb get: about 20 lines a tick (the robot takes 60 ms a line)
                    k = min(20, numel(obj.bbOut)); out = obj.bbOut(1:k); obj.bbOut(1:k) = [];
                    for j = 1:k, obj.emit(out(j)); end
                end
                if obj.ota.st == "receiving" && t - obj.ota.last > 30, obj.ota.st = "idle"; end
                while ~isempty(obj.queue)
                    c = obj.queue(1); obj.queue(1) = []; obj.handle(c);
                end
                if ~obj.Locked && obj.armed && t - obj.lastRx > obj.KeepAliveTimeout, obj.lockRobot("no keep-alive"); end
                if ~isempty(obj.seq)                    % w N: settle, step (1 s of walking), land, next
                    q = obj.seq;
                    if obj.Locked || obj.State ~= "RUN"
                        obj.emit(sprintf("ev seq fail stopped %d", q.done)); q = [];
                    elseif q.stage == "settle" && t >= q.t
                        if obj.SeqFailSettle > 0 && q.done + 1 >= obj.SeqFailSettle
                            obj.emit(sprintf("ev seq fail settle %d", q.done)); q = [];
                        else
                            obj.emit(sprintf("ev seq step %d %s", q.done + 1, q.side));
                            obj.walkReq = true; obj.Mode = "START"; obj.modeT = t; q.stage = "walk"; q.t = t + 1.0;
                        end
                    elseif q.stage == "walk" && t >= q.t
                        obj.walkReq = false; q.stage = "land";
                    elseif q.stage == "land" && obj.Mode == "STAND"
                        q.done = q.done + 1; obj.emit(sprintf("ev seq landed %d", q.done));
                        if q.side == "L", q.side = "R"; else, q.side = "L"; end
                        if q.done >= q.n, obj.emit(sprintf("ev seq done %d", q.done)); q = [];
                        else, q.stage = "settle"; q.t = t + 0.8; end
                    end
                    obj.seq = q;
                end
                switch obj.Mode
                    case "START"
                        if t - obj.modeT > 1.0, obj.Mode = "WALK"; obj.modeT = t; end
                    case "WALK"
                        if ~obj.walkReq
                            obj.Mode = "STOP"; obj.modeT = t;
                            if obj.Homing, obj.stopDur = 1.5; else, obj.stopDur = 0.8 + 1.6*rand; end
                        end
                    case "STOP"
                        if t - obj.modeT > obj.stopDur
                            obj.Mode = "STAND";
                            if obj.Homing, obj.AtHome = true; obj.Homing = false; obj.emit("ev home_done");
                            else, obj.AtHome = rand < 0.5; end
                        end
                end
                if obj.conn && t - obj.lastTele >= 0.1
                    obj.lastTele = t;
                    moving = any(obj.Mode == ["START" "WALK" "STOP"]);
                    amp = 1 + 9*moving;
                    if moving
                        pitch = amp*sin(2*pi*t/1.6) + 0.3*randn; roll = 0.6*amp*sin(2*pi*t/3.2) + 0.3*randn;
                    else                                 % standing still: the torso tilt the test set, a little noise
                        sgn = 1; if obj.oriSet, sgn = obj.OriSign; end
                        pitch = sgn*obj.Tilt(1) + 0.08*randn; roll = obj.Tilt(2) + 0.08*randn;
                    end
                    if obj.State == "FALLEN", pitch = -78; roll = 20; end
                    % compact one-packet form, as the firmware sends it
                    st = obj.teleState(); codes = struct('STARTING', 'A', 'STOPPING', 'P', 'LIMP', 'X', 'HOLD', 'O');
                    if isfield(codes, st), c = codes.(st); else, c = extractBefore(st, 2); end
                    obj.emit(sprintf('T%s%d,%d,%d,%d', c, obj.Locked, round(10*pitch), round(10*roll), round(100*obj.Batt)));
                    if obj.joints            % Q<ms>,<qLh x10>,<qLk x10>,<qRh x10>,<qRk x10>,<gait>, as the firmware
                        if obj.State == "CAL", q = obj.CalQ;
                        elseif obj.State ~= "RUN", q = [7.5 0 -7.5 0];                 % rest pose
                        elseif ~moving, q = [1.3 -2 -9.5 -2];                           % walking start pose (about)
                        else                                                            % a plain step: one knee folds, then the other
                            ph = mod(t/3.2, 1); sw = sin(pi*mod(2*ph, 1))^2; hs = 12*cos(2*pi*ph);
                            if ph < 0.5, q = [-hs, -3, hs + 6*sw, -70*sw]; else, q = [-hs + 6*sw, -70*sw, hs, -3]; end
                        end
                        gl = struct('STAND', 'S', 'START', 'A', 'WALK', 'W', 'STOP', 'P');
                        obj.emit(sprintf('Q%d,%d,%d,%d,%d,%s', round(1000*t), round(10*q(1)), round(10*q(2)), round(10*q(3)), round(10*q(4)), gl.(obj.Mode)));
                    end
                end
            catch err
                fprintf(2, 'SimLink: %s\n', err.message);
            end
        end
    end
end

function v = ternary(c, a, b)
    if c, v = a; else, v = b; end
end

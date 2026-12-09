classdef WalkSeqTab < handle
    % WALKSEQTAB  The walking trial as an editable list of commands, run from the app, with a log of every run.
    %   w = biped.WalkSeqTab(parent, app)       parent: a uitab; app: the biped.ControllerApp
    %   w.start()                               run what is in the editor (w.start(text, runs) for a given text)
    %   w.abort("why")                          stop the sequence and lock the robot
    %   [ops, errs] = biped.WalkSeqTab.parse(text)   check a sequence without running it
    %
    % Why it exists (2026-12-03, user: "start doing runs from the matlab app. I want the option to manually edit the
    % command sequence that the walk command does and record the logs of the run so that the user will be able to know
    % where the robot failed"; "also give the option to repeat the sequence or just run it once"): until now the trial
    % sequence lived in tests/first_walk.py and its command-line options. Here it is plain text, one command a line.
    %
    % THE SEQUENCE LANGUAGE (one command per line, # starts a comment):
    %   stage <text>                    names what follows; a failure is reported with the stage it happened in
    %   <robot command>                 any line that is not one of the words below goes to the robot as it is
    %                                   (u, l, w, s, f, g, h, r, pset <name> <value>, pget <name>, ...) and its "ok" is
    %                                   waited for; "err" or no answer (asked twice) fails the run
    %   wait <s>                        do nothing for s seconds
    %   wait_state <A|B|..> <timeout>   until the robot reports one of the states (STANDING, LOCKED, HOLD, ...)
    %   wait_event <text> <timeout>     until a robot line starting with text arrives (e.g. wait_event ev seq done 120)
    %                                   STEP SEQUENCER (firmware w N, 2026-12-04): "ev seq step <n> <L|R>" counts as a w for
    %                                   the failure report; "ev seq fail ..." fails the run
    %   wait_still <s> <tol> <timeout> [upright]   until pitch and roll stayed within tol deg for s seconds
    %                                   (and within upright deg of level, default 3)
    %   wait_lift <deg> <timeout>       until the roll has moved deg from its value at the last w (the foot is off)
    %   ramp <name> <value> <s> [parts] pset the constant to value in equal parts over s seconds (default 4 parts)
    %   autotrim <s> [rate]             pset s_trim rate (0.6), wait s, pset s_trim 0, read k_trim
    %   contact <mm> [qsum=6.16] [gain=0.6] [maxstep=0.6] [tol=0.5] [rounds=20] [settle=1.5] [maxpitch=9]
    %                                   the standing-contact loop: knee trim until the front foot's contact reads mm
    %                                   twice in a row; fails the run (rest pose, lock) if it does not settle
    %   lean_if_back <pitch> <max>      if the robot rests further back than pitch: lean forward (p_trim) by the
    %                                   difference, at most max deg
    %   after_walk <s> <cmd> [; <cmd>]  when the NEXT w is s seconds old, send the command(s) (does not wait)
    %   on_lift <deg> <cmd> [; <cmd>]   when the roll has moved deg after the NEXT w (or 2.5 s have passed)
    %   repeat <n> ... end              the lines between, n times
    %   reboot                          restart the robot (r first if it lies fallen, lock, reboot, wait for it)
    %   camera <s> [index]              film the run: tests/track_joints.py record, into the run folder (video.mp4)
    %   recorder                        fetch the flight recorder (the robot must be locked) into the run folder
    %   beep [n]                        n beeps on the PC (hands ready)
    %
    % EVERY RUN writes pc_controller/logs/walkseq_<date>_<time>/ :
    %   sequence.txt   the text as it ran          run_log.txt    every line started, sent and received, with the time
    %   telemetry.csv  time, state, tilt, battery, the line and the stage being run (10 lines a second)
    %   recorder.csv   the flight recorder, fetched after a fall (or by the recorder command)
    %   summary.txt    how it ended: completed, or WHERE it failed (line, stage, seconds since the last w, which way)
    %
    % A run ends as FAILED when the robot reports FALLEN or LIMP, the tilt passes 45 deg (E-STOP is sent), the robot
    % locks itself, a command is refused or not answered, a wait runs out, or the link is lost.
    %
    % RUNS ASKED FOR FROM OUTSIDE: a file <log folder>/walkseq_request.txt ("file=<sequence file>" and / or "runs=<n>",
    % one per line; empty = what is in the editor) starts a run, as the Run button does; <log folder>/walkseq_status.txt
    % says what the tab is doing and where the last run's folder is. The operator still decides when the robot is ready.
    properties (Constant)
        VERBS = ["stage" "wait" "wait_state" "wait_event" "wait_still" "wait_lift" "ramp" "autotrim" "contact" "lean_if_back" ...
                 "after_walk" "on_lift" "repeat" "end" "reboot" "camera" "recorder" "beep"]
        MAX_TILT = 45              % beyond this the run is failed and E-STOP sent
        REPLY_S = 3                % wait for ok / err
        REQUEST = "walkseq_request.txt"
        STATUS = "walkseq_status.txt"
        LAST = "last.txt"          % the editor's text is kept here between sessions (sequences folder)
        DEFAULT = "two_step.txt"
    end
    properties (SetAccess = private)
        App
        U = struct()
        Running = false
        RunDir = ""                % folder of the run in progress / the last run
        Result = ""                % "completed" / "FAILED ..." of the last run
        Line = 0                   % source line being run
        Stage = ""
        Done = 0                   % runs finished in this batch
        Good = 0                   % of them completed
        Want = 1                   % runs asked for
        SeqDir = ""
    end
    properties (Access = private)
        tmr = []
        ops = struct('line', {}, 'text', {}, 'verb', {}, 'args', {})
        text = ""
        pc = 0
        t0                         % tic at the start of the run
        opT                        % tic at the start of the current op
        opStage = 0
        opNew = true               % the current op has not been announced in the log yet
        opData = struct()
        tx = struct('word', "", 'cmd', "", 't', [], 'tries', 0, 'res', 0, 'tmo', 3)   % command waiting for its ok
        pv                         % containers.Map: constants the robot reported during the run
        loops = zeros(0, 2)        % repeat stack: [op index of the repeat, rounds left]
        trig = struct('kind', {}, 'x', {}, 'cmds', {}, 'armed', {}, 'line', {})
        trigOut = strings(0)       % trigger commands still to send (one per tick)
        tWalk = []                 % tic at the last w
        rollWalk = 0
        tStage                     % tic at the last stage line
        unlocked = false           % the run has unlocked the robot: falls and self-locks count from here
        ownLock = false            % the sequence itself sent l / h / x: the "ev locked" that follows is expected
        linkOk = false             % the current op expects the link to drop (reboot)
        hist = zeros(0, 3)         % [t pitch roll] of the run (10 Hz)
        fLog = -1
        fTele = -1
        failing = ""               % why the run failed; the recorder is being fetched
        tFail = []
        camStop = ""
        tReq = []
        evs = struct('t', {}, 'line', {})   % robot event lines (ev ...) of the run, for wait_event
        upS = NaN                  % seconds the robot says it has been up (its last "ev up" line), NaN = not heard since the reboot
    end

    methods (Static)
        function [ops, errs] = parse(text)
            % the sequence text -> ops (line, text, verb, args); errs: one message per bad line (empty = fine)
            ops = struct('line', {}, 'text', {}, 'verb', {}, 'args', {}); errs = strings(0);
            L = splitlines(string(text)); depth = 0;
            for i = 1:numel(L)
                s = strtrim(regexprep(L(i), '#.*$', ''));
                if s == "", continue, end
                f = split(s)'; v = lower(f(1)); a = f(2:end);
                if ~any(v == biped.WalkSeqTab.VERBS), v = "send"; a = s; end
                num = @(k) numel(a) >= k && ~isnan(str2double(a(k)));
                bad = "";
                switch v
                    case "stage", if isempty(a), bad = "stage needs a name"; end, a = strjoin(a, " ");
                    case "wait", if ~num(1), bad = "wait <seconds>"; end
                    case "wait_state", if numel(a) < 2 || ~num(2), bad = "wait_state <STATE|STATE> <timeout s>"; end
                    case "wait_event", if numel(a) < 2 || isnan(str2double(a(end))), bad = "wait_event <text> <timeout s>"; end
                    case "wait_still", if ~(num(1) && num(2) && num(3)), bad = "wait_still <s> <tol deg> <timeout s> [upright deg]"; end
                    case "wait_lift", if ~(num(1) && num(2)), bad = "wait_lift <deg> <timeout s>"; end
                    case "ramp", if numel(a) < 3 || ~(num(2) && num(3)), bad = "ramp <name> <value> <seconds> [parts]"; end
                    case "autotrim", if ~num(1), bad = "autotrim <seconds> [rate]"; end
                    case "contact", if ~num(1), bad = "contact <mm> [name=value ...]"; end
                    case "lean_if_back", if ~(num(1) && num(2)), bad = "lean_if_back <pitch deg> <max lean deg>"; end
                    case {"after_walk", "on_lift"}
                        if ~num(1) || numel(a) < 2, bad = v + " <number> <robot command> [; <robot command>]"; end
                        if bad == "", a = [a(1), strtrim(split(strjoin(a(2:end), " "), ";"))']; end
                    case "repeat", if ~num(1) || str2double(a(1)) < 1, bad = "repeat <n>"; end, depth = depth + 1;
                    case "end", depth = depth - 1; if depth < 0, bad = "end without repeat"; depth = 0; end
                    case "camera", if ~num(1), bad = "camera <seconds> [camera index]"; end
                end
                if bad ~= "", errs(end + 1) = sprintf("line %d: %s   (%s)", i, bad, s); end %#ok<AGROW>
                ops(end + 1) = struct('line', i, 'text', s, 'verb', v, 'args', a); %#ok<AGROW>
            end
            if depth > 0, errs(end + 1) = "a repeat has no end"; end
        end

        function d = fallWay(hist)
            % which way it went, from the run's tilt history [t pitch roll]: the first of pitch / roll to pass 12 deg
            d = "unknown direction";
            if isempty(hist), return, end
            i = find(abs(hist(:, 2)) > 12 | abs(hist(:, 3)) > 12, 1);
            if isempty(i), return, end
            if abs(hist(i, 3)) > abs(hist(i, 2)), d = sprintf("sideways (roll %+.0f deg first)", hist(i, 3));
            elseif hist(i, 2) > 0, d = sprintf("forward (pitch %+.0f deg first)", hist(i, 2));
            else, d = sprintf("backward (pitch %+.0f deg first)", hist(i, 2)); end
            d = string(d);
        end
    end

    methods
        function w = WalkSeqTab(parent, app)
            w.App = app; w.pv = containers.Map('KeyType', 'char', 'ValueType', 'double');
            w.SeqDir = string(fullfile(fileparts(fileparts(mfilename('fullpath'))), 'sequences'));
            g = uigridlayout(parent, [3 2]); g.RowHeight = {30, 24, '1x'}; g.ColumnWidth = {'1.1x', '1x'}; g.Padding = [6 4 6 4]; g.RowSpacing = 4;
            c = uigridlayout(g, [1 9]); c.Layout.Row = 1; c.Layout.Column = [1 2]; c.Padding = [0 0 0 0];
            c.ColumnWidth = {70, 80, 60, 150, 50, 20, 110, 150, '1x'};
            U.Open = uibutton(c, 'Text', 'Open...', 'ButtonPushedFcn', @(~, ~) w.onOpen());
            U.Save = uibutton(c, 'Text', 'Save as...', 'ButtonPushedFcn', @(~, ~) w.onSave());
            U.Check = uibutton(c, 'Text', 'Check', 'Tooltip', 'Read the sequence for mistakes without running it', 'ButtonPushedFcn', @(~, ~) w.onCheck());
            U.Mode = uidropdown(c, 'Items', {'Run it once', 'Repeat it'}, 'Value', 'Run it once', 'ValueChangedFcn', @(~, ~) w.refresh(), ...
                'Tooltip', 'Repeat: the whole sequence again after each run that completed. A failed run ends the repeats.');
            U.Runs = uispinner(c, 'Limits', [2 50], 'Value', 5, 'Step', 1, 'Tooltip', 'How many runs');
            uilabel(c, 'Text', 'x');
            U.Run = uibutton(c, 'Text', 'Run sequence', 'FontWeight', 'bold', 'BackgroundColor', [0.8 0.93 0.8], 'ButtonPushedFcn', @(~, ~) w.start());
            U.Abort = uibutton(c, 'Text', 'Stop sequence (lock)', 'Enable', 'off', 'ButtonPushedFcn', @(~, ~) w.abort("stopped by the operator"), ...
                'Tooltip', 'Ends the sequence and locks the robot where it is (servos holding). E-STOP (Esc) works at any time.');
            U.Tally = uilabel(c, 'Text', '');
            U.Status = uilabel(g, 'Text', 'Edit the sequence on the left, then Run. The robot must stand on the floor, switched on and connected.', 'FontWeight', 'bold');
            U.Status.Layout.Row = 2; U.Status.Layout.Column = [1 2];
            U.Edit = uitextarea(g, 'FontName', 'Consolas', 'FontSize', 12, 'Value', {''}); U.Edit.Layout.Row = 3; U.Edit.Layout.Column = 1;
            U.Log = uitextarea(g, 'Editable', 'off', 'FontName', 'Consolas', 'FontSize', 11, 'Value', {''}); U.Log.Layout.Row = 3; U.Log.Layout.Column = 2;
            w.U = U;
            f = fullfile(w.SeqDir, w.LAST); if ~isfile(f), f = fullfile(w.SeqDir, w.DEFAULT); end
            if isfile(f), U.Edit.Value = cellstr(splitlines(string(fileread(f)))); end
            w.refresh();
            w.tmr = timer('ExecutionMode', 'fixedSpacing', 'Period', 0.05, 'BusyMode', 'drop', 'TimerFcn', @(~, ~) w.tick(), 'Name', 'biped-walkseq');
            start(w.tmr);
        end

        function delete(w)
            if ~isempty(w.tmr) && isvalid(w.tmr), stop(w.tmr); delete(w.tmr); end
            w.closeFiles();
        end

        function ok = start(w, text, runs)
            % run the sequence (default: the editor's text, and the number of runs picked in the tab)
            ok = false;
            if w.Running, return, end
            if nargin < 2 || strlength(strjoin(string(text), "")) == 0, text = strjoin(string(w.U.Edit.Value), newline); end
            if nargin < 3, runs = 1; if strcmp(w.U.Mode.Value, 'Repeat it'), runs = w.U.Runs.Value; end, end
            text = strjoin(string(text), newline);
            [o, errs] = biped.WalkSeqTab.parse(text);
            if ~isempty(errs), w.status("Not started: " + errs(1), true); w.show(["The sequence has mistakes:"; errs(:)]); return, end
            if isempty(o), w.status("Not started: the sequence is empty.", true); return, end
            if ~w.App.Connected, w.status("Not started: the robot is not connected.", true); return, end
            if w.App.TestRunning, w.status("Not started: a test from the Tests tab is running.", true); return, end
            w.ops = o; w.text = text; w.Want = max(1, round(runs)); w.Done = 0; w.Good = 0;
            try, if ~exist(w.SeqDir, 'dir'), mkdir(w.SeqDir); end, w.writeText(fullfile(w.SeqDir, w.LAST), text); catch, end
            w.beginRun(); ok = true;
        end

        function abort(w, why)
            % stop the sequence and lock the robot where it stands
            if ~w.Running, return, end
            w.ownLock = true;
            try, w.App.send('l'); catch, end
            w.Want = w.Done + 1;                       % no further repeats
            w.endRun("FAILED: " + string(why) + w.where());
        end

        function cancel(w, why)
            % end the sequence WITHOUT locking the robot (the Drive tab's Stop, pressed before its Walk has sent w)
            if ~w.Running, return, end
            w.Want = w.Done + 1;
            w.endRun("stopped: " + string(why) + w.where());
        end

        function tf = walked(w)
            % true once the running sequence has sent a walk command (w, w N or wc)
            tf = ~isempty(w.tWalk);
        end

        function onLine(w, line)
            % every line from the robot (called by the app's own line handler)
            if ~w.Running, return, end
            line = string(line); t = toc(w.t0);
            if startsWith(line, "#"), return, end                          % flight recorder samples
            if startsWith(line, "T")
                a = w.App;      % (the app has already read this line: its tilt and state are this line's)
                if ~isnan(a.Pitch), w.hist(end + 1, :) = [t a.Pitch a.Roll]; end
                if w.fTele > 0
                    fprintf(w.fTele, '%.2f,%s,%d,%.1f,%.1f,%.2f,%d,"%s"\n', t, a.RobotState, a.Locked, a.Pitch, a.Roll, a.Batt, w.Line, w.Stage);
                end
                return
            end
            if startsWith(line, "Q"), return, end
            w.note("< " + line);
            if startsWith(line, "pv ")
                f = split(line); if numel(f) >= 3, w.pv(char(f(2))) = str2double(f(3)); end
            elseif startsWith(line, "ok ") || startsWith(line, "err ")
                f = split(line);
                if w.tx.word ~= "" && w.tx.res == 0 && f(2) == w.tx.word
                    if f(1) == "ok", w.tx.res = 1; else, w.tx.res = -1; w.tx.cmd = "the robot refused: " + line; end
                end
            elseif startsWith(line, "ev up ")                   % ev up <seconds since the robot started> <cause>
                f = split(line); if numel(f) >= 3, w.upS = str2double(f(3)); end
            end
            if startsWith(line, "ev ")
                w.evs(end + 1) = struct('t', t, 'line', line);
                if startsWith(line, "ev seq step ")                % the firmware's step sequencer started a step: as a w
                    w.tWalk = tic; w.rollWalk = w.App.Roll;
                    for i = 1:numel(w.trig), w.trig(i).armed = w.trig(i).kind ~= "done"; end
                elseif startsWith(line, "ev seq fail") && w.failing == ""
                    why = "stopped, locked or fallen";
                    if contains(line, "settle"), why = "the robot did not settle before the next step"; end
                    f = split(line); w.fail("the step sequence ended after " + f(end) + " step(s): " + why);
                elseif startsWith(line, "ev locked") && w.unlocked && ~w.ownLock && w.failing == ""
                    if ~contains(line, "fall"), w.fail("the robot locked itself (" + extractAfter(line, 3) + ")"); end
                end
            end
        end
    end

    methods (Access = private)
        % ---------------------------------------------------------------- one run
        function beginRun(w)
            a = w.App; stamp = string(datetime('now', 'Format', 'yyyyMMdd_HHmmss'));
            w.RunDir = string(fullfile(char(a.LogDir), "walkseq_" + stamp)); mkdir(w.RunDir);
            w.writeText(fullfile(w.RunDir, "sequence.txt"), w.text);
            w.fLog = fopen(fullfile(w.RunDir, "run_log.txt"), 'w'); w.fTele = fopen(fullfile(w.RunDir, "telemetry.csv"), 'w');
            fprintf(w.fTele, 't_s,state,locked,pitch_deg,roll_deg,battery_V,line,stage\n');
            w.Running = true; w.Result = ""; w.pc = 1; w.t0 = tic; w.opT = tic; w.opStage = 0; w.opNew = true; w.opData = struct(); w.tStage = tic;
            w.tx.word = ""; w.tx.res = 0; remove(w.pv, keys(w.pv)); w.loops = zeros(0, 2); w.trig(:) = []; w.trigOut = strings(0);
            w.tWalk = []; w.unlocked = false; w.ownLock = false; w.linkOk = false; w.hist = zeros(0, 3); w.failing = ""; w.camStop = ""; w.evs = struct('t', {}, 'line', {});
            w.Line = 0; w.Stage = "start";
            w.U.Log.Value = {''};
            w.note(sprintf("run %d of %d started: %s   (program on the robot: %s; battery %.2f V)", w.Done + 1, w.Want, w.RunDir, a.FwVersion, a.Batt));
            w.writeStatus("running " + w.RunDir);
            w.refresh();
        end

        function endRun(w, result)
            if ~w.Running, return, end
            w.Running = false; w.Result = string(result); w.Done = w.Done + 1; good = startsWith(w.Result, "completed");
            w.Good = w.Good + good;
            if w.camStop ~= "", try, w.writeText(w.camStop, "stop"); catch, end, end
            a = w.App; h = w.hist;
            S = [w.Result
                 sprintf("run folder: %s", w.RunDir)
                 sprintf("ended %.1f s after the start; tilt at the end: pitch %+.1f, roll %+.1f deg; battery %.2f V", toc(w.t0), a.Pitch, a.Roll, a.Batt)];
            if ~isempty(h), S(end + 1) = sprintf("tilt over the run: pitch %+.1f to %+.1f, roll %+.1f to %+.1f deg", min(h(:, 2)), max(h(:, 2)), min(h(:, 3)), max(h(:, 3))); end
            if ~good && size(h, 1) > 3
                k = h(:, 1) >= h(end, 1) - 3; S(end + 1) = "the last 3 s (time: pitch / roll):";
                S(end + 1) = strjoin(compose("%.1f: %+.1f / %+.1f", h(k, 1), h(k, 2), h(k, 3)), "   ");
            end
            S(end + 1) = "NOT known to the app: whether a hand touched the robot. Add the run to the Trial log tab with what you saw.";
            for s = S(:)', w.note(s); end
            try, w.writeText(fullfile(w.RunDir, "summary.txt"), strjoin(S, newline)); catch, end
            w.closeFiles();
            w.writeStatus(sprintf("done run %d of %d: %s | %s", w.Done, w.Want, w.Result, w.RunDir));
            w.status(sprintf("Run %d of %d: %s", w.Done, w.Want, w.Result), ~good);
            w.refresh();
            if good && w.Done < w.Want, w.beginRun(); end       % repeat: the next run (it starts with its own waits)
        end

        function fail(w, why)
            % the run failed here: say where, then fetch the flight recorder if the robot is down, then end the run
            if w.failing ~= "" || ~w.Running, return, end
            w.failing = "FAILED: " + string(why) + w.where(); w.tFail = tic; w.trig(:) = []; w.trigOut = strings(0); w.tx.word = "";
            w.note(w.failing); w.status(w.failing + "  (fetching the flight recorder...)", true);
        end

        function s = where(w)
            % " at line 31 `w` (stage: step 2), 2.1 s into the stage, 1.8 s after the last w"
            s = "";
            if w.pc >= 1 && w.pc <= numel(w.ops), s = sprintf(" at line %d `%s`", w.ops(w.pc).line, w.ops(w.pc).text); end
            s = s + sprintf(" (stage: %s), %.1f s into the stage", w.Stage, toc(w.tStage));
            if ~isempty(w.tWalk), s = s + sprintf(", %.1f s after the last w", toc(w.tWalk)); end
        end

        % ---------------------------------------------------------------- the clock
        function tick(w)
            try
                if ~w.Running
                    if isempty(w.tReq) || toc(w.tReq) > 1, w.tReq = tic; w.pollRequest(); end
                    return
                end
                a = w.App;
                if w.failing ~= "", w.tickFailing(); return, end
                % ---- what ends a run from outside the sequence
                if ~a.Connected && ~w.linkOk
                    if ~isfield(w.opData, 'lost'), w.opData.lost = tic; end
                    if toc(w.opData.lost) > 4, w.fail("the Bluetooth link was lost"); return, end
                elseif isfield(w.opData, 'lost'), w.opData = rmfield(w.opData, 'lost');
                end
                if w.unlocked
                    if any(a.RobotState == ["FALLEN" "LIMP"])
                        w.fail("the robot fell " + biped.WalkSeqTab.fallWay(w.hist)); return
                    elseif abs(a.Pitch) > w.MAX_TILT || abs(a.Roll) > w.MAX_TILT
                        w.ownLock = true; a.estop();
                        w.fail(sprintf("tilt past %d deg, E-STOP sent: the robot fell ", w.MAX_TILT) + biped.WalkSeqTab.fallWay(w.hist)); return
                    end
                end
                w.tickTriggers();
                n = 0;
                while w.Running && w.failing == "" && n < 10 && w.stepOp(), n = n + 1; end
                if mod(round(toc(w.t0)/0.05), 5) == 0, w.refreshStatus(); end
            catch err
                fprintf(2, 'WalkSeqTab: %s (%s line %d)\n', err.message, err.stack(1).name, err.stack(1).line);
                if w.Running, try, w.abort("error in the app: " + err.message); catch, w.Running = false; end, end
            end
        end

        function tickFailing(w)
            % after a failure: when the robot is locked, fetch the recorder (once), save it, end the run
            a = w.App; r = a.Rec; d = w.opData;
            if ~isfield(d, 'recAsked')
                if a.Connected && a.Locked && toc(w.tFail) > 1.5 && ~isempty(r) && isvalid(r) && r.fetch()
                    w.opData.recAsked = tic; w.note("fetching the flight recorder (the last 2.56 s before the robot stopped balancing)");
                elseif toc(w.tFail) > 6
                    w.note("flight recorder not fetched (the robot is not locked or not connected)"); w.endRun(w.failing);
                end
                return
            end
            if ~r.Busy || toc(d.recAsked) > 90
                w.saveRecorder(); w.endRun(w.failing);
            end
        end

        function saveRecorder(w)
            r = w.App.Rec;
            try
                if ~isempty(r.Data)
                    r.saveFile(fullfile(w.RunDir, "recorder.csv"));
                    for s = biped.RecorderTab.summary(r.Data), w.note("recorder: " + s); end
                    w.note("recorder saved: recorder.csv (plotted on the Recorder tab)");
                else, w.note("the recorder gave nothing");
                end
            catch err
                w.note("recorder not saved: " + err.message);
            end
        end

        function tickTriggers(w)
            if ~isempty(w.trigOut)
                c = w.trigOut(1); w.trigOut(1) = []; w.sendNow(c); return
            end
            if isempty(w.tWalk), return, end
            for i = 1:numel(w.trig)
                g = w.trig(i); if ~g.armed, continue, end
                fire = (g.kind == "after_walk" && toc(w.tWalk) >= g.x) || ...
                       (g.kind == "on_lift" && (abs(w.App.Roll - w.rollWalk) >= g.x || toc(w.tWalk) > 2.5));
                if fire
                    w.trig(i).armed = false; w.trig(i).kind = "done"; w.trigOut = [w.trigOut g.cmds];
                    w.note(sprintf("   [line %d] %s %g fired %.2f s after w (pitch %+.1f, roll %+.1f)", g.line, g.kind, g.x, toc(w.tWalk), w.App.Pitch, w.App.Roll));
                end
            end
        end

        % ---------------------------------------------------------------- the commands
        function done = stepOp(w)
            % work on the current op; true = it finished (the next one may start in the same tick)
            done = false;
            if w.pc > numel(w.ops), w.endRun("completed: every line of the sequence ran"); return, end
            o = w.ops(w.pc); a = w.App; s = w.opStage; el = toc(w.opT); d = w.opData;
            if w.opNew, w.opNew = false; w.Line = o.line; w.linkOk = false; w.note(sprintf("[line %d] %s", o.line, o.text)); end
            num = @(k, def) w.argNum(o.args, k, def);
            switch o.verb
                case "stage"
                    w.Stage = o.args; w.tStage = tic; done = true;
                case "send"
                    cmd = o.args; word = lower(strtok(cmd));
                    if s == 0
                        if any(word == ["l" "h" "x" "rest" "hold"]), w.ownLock = true; end
                        if word == "u", w.ownLock = false; end
                        tmo = w.REPLY_S; if word == "g", tmo = 8; end
                        w.ask(cmd, tmo); w.opStage = 1;
                    elseif mod(s, 2) == 0                 % g was refused: waiting to ask again
                        if el >= w.opData.t, w.ask(cmd, 8); w.opStage = s + 1; end
                    else
                        r = w.asked();
                        if r == 1
                            if any(word == ["w" "wc"])
                                w.tWalk = tic; w.rollWalk = a.Roll;
                                for i = 1:numel(w.trig), w.trig(i).armed = w.trig(i).kind ~= "done"; end
                            elseif word == "u", w.unlocked = true;
                            end
                            done = true;
                        elseif r < 0 && word == "g" && contains(w.tx.cmd, "moving") && s < 7
                            % the robot moved while it measured the gyro (a hand, a rocking robot): wait 3 s, ask again (3 more times)
                            w.note(sprintf("   the gyro calibration was refused (the robot moved; pitch %+.1f, roll %+.1f): again in 3 s (try %d of 4)", a.Pitch, a.Roll, (s + 3)/2));
                            w.opData.t = el + 3; w.opStage = s + 1;
                        elseif r < 0, w.fail(w.tx.cmd);
                        end
                    end
                case "wait"
                    done = el >= num(1, 0);
                case "wait_event"
                    if s == 0, w.opData.t0 = toc(w.t0); w.opStage = 1; d = w.opData; end
                    want = strjoin(o.args(1:end-1), " "); tmo = num(numel(o.args), 30);
                    hit = arrayfun(@(e) e.t >= d.t0 && startsWith(e.line, want), w.evs);
                    if any(hit), w.note("   seen: " + w.evs(find(hit, 1)).line); done = true;
                    elseif el > tmo, w.fail(sprintf("no '%s' from the robot within %g s", want, tmo)); end
                case "wait_state"
                    w.linkOk = true;
                    if a.Connected && any(a.RobotState == upper(split(o.args(1), "|"))), done = true;
                    elseif el > num(2, 10), w.fail(sprintf("the robot did not reach %s within %g s (it reports %s)", o.args(1), num(2, 10), a.RobotState)); end
                case "wait_still"
                    hold = num(1, 3); tol = num(2, 0.6); up = num(4, 3); h = w.hist; t = toc(w.t0);
                    k = h(:, 1) >= t - hold;
                    if el >= hold && sum(k) >= 5*hold && max(h(k, 2)) - min(h(k, 2)) < tol && max(h(k, 3)) - min(h(k, 3)) < tol && abs(a.Pitch) < up && abs(a.Roll) < up + 1.5
                        w.note(sprintf("   upright and still: pitch %+.1f, roll %+.1f", a.Pitch, a.Roll)); done = true;
                    elseif el > num(3, 60), w.fail(sprintf("the robot did not stand upright and still within %g s (pitch %+.1f, roll %+.1f)", num(3, 60), a.Pitch, a.Roll)); end
                case "wait_lift"
                    if isempty(w.tWalk), w.fail("wait_lift before any w");
                    elseif abs(a.Roll - w.rollWalk) >= num(1, 3)
                        w.note(sprintf("   lift seen %.2f s after w (roll %+.1f, pitch %+.1f)", toc(w.tWalk), a.Roll, a.Pitch)); done = true;
                    elseif el > num(2, 2.5), w.note("   lift NOT seen in the roll within the time: going on"); done = true; end
                case "ramp"
                    nm = char(o.args(1)); to = num(2, 0); T = num(3, 1); n = max(1, round(num(4, 4)));
                    if s == 0
                        from = 0; if isKey(w.pv, nm), from = w.pv(nm); elseif isKey(a.Params, nm), from = a.Params(nm); end
                        w.opData = struct('from', from, 'k', 0); d = w.opData;
                    end
                    if d.k < n && el >= d.k*T/n
                        w.opData.k = d.k + 1; w.sendNow(sprintf('pset %s %.4g', nm, d.from + (to - d.from)*(d.k + 1)/n));
                    end
                    w.opStage = 1; done = w.opData.k >= n && el >= T;
                case "autotrim"
                    switch s
                        case 0, w.ask(sprintf('pset s_trim %g', num(2, 0.6)), w.REPLY_S); w.opStage = 1;
                        case 1, if el >= num(1, 6), w.ask('pset s_trim 0', w.REPLY_S); w.opStage = 2; end
                        case 2, if w.asked() ~= 0, w.ask('pget k_trim', w.REPLY_S); w.opStage = 3; end
                        case 3
                            if w.asked() ~= 0
                                kt = NaN; if isKey(w.pv, 'k_trim'), kt = w.pv('k_trim'); end
                                w.note(sprintf("   auto-trim: knee trim %+.2f deg, pitch now %+.1f", kt, a.Pitch)); done = true;
                            end
                    end
                case "contact"
                    done = w.opContact(o, s);
                case "lean_if_back"
                    tgt = num(1, -1); mx = num(2, 2.5);
                    if s == 0
                        if a.Pitch >= tgt - 0.3, w.note(sprintf("   rests at %+.1f: no lean needed", a.Pitch)); done = true;
                        else
                            w.opData = struct('ln', min(mx, tgt - a.Pitch), 'k', 0);
                            w.note(sprintf("   rests at %+.1f: leaning forward by %.1f deg", a.Pitch, w.opData.ln)); w.opStage = 1;
                        end
                    else
                        if d.k < 3 && el >= 0.3*d.k, w.opData.k = d.k + 1; w.sendNow(sprintf('pset p_trim %.3g', d.ln*(d.k + 1)/3)); end
                        done = el >= 0.9 + 1.5;
                    end
                case {"after_walk", "on_lift"}
                    w.trig(end + 1) = struct('kind', o.verb, 'x', str2double(o.args(1)), 'cmds', o.args(2:end), 'armed', false, 'line', o.line);
                    done = true;
                case "repeat"
                    w.loops(end + 1, :) = [w.pc, round(num(1, 1))]; done = true;
                case "end"
                    if ~isempty(w.loops)
                        w.loops(end, 2) = w.loops(end, 2) - 1;
                        if w.loops(end, 2) > 0, w.pc = w.loops(end, 1); else, w.loops(end, :) = []; end
                    end
                    done = true;
                case "reboot"
                    w.linkOk = true; w.ownLock = true;
                    switch s
                        case 0
                            if any(a.RobotState == ["FALLEN" "LIMP"]), w.sendNow('r'); w.opData.t = 2; else, w.opData.t = 0; end
                            w.opStage = 1;
                        case 1, if el >= d.t, w.sendNow('l'); w.opStage = 2; w.opData.t = el + 0.5; end
                        case 2, if el >= d.t, w.sendNow('reboot'); w.opStage = 3; w.opData.t = el + 9; w.opData.ti = el + 9; w.unlocked = false; w.upS = NaN; end
                        case 3
                            % Back = the robot itself says how long it has been up ("ev up <s>", its answer to i) and that is
                            % less than the time since the reboot was sent. (2026-12-04 09:04, first run from the app: Windows
                            % kept reporting the old link and the old LOCKED for 10 s after the restart, the op took that for
                            % "back" and the next command went into the dead link.)
                            if el >= d.t && a.Connected && ~isnan(w.upS) && w.upS < el - (d.t - 9) + 3 && any(a.RobotState == ["LOCKED" "HOLD"])
                                w.note(sprintf("   the robot is back (up for %g s)", w.upS)); done = true;
                            elseif el >= d.ti && a.Connected, w.opData.ti = el + 3; w.sendNow('i');     % ask again every 3 s
                            elseif el > d.t + 60, w.fail("the robot did not come back after the restart"); end
                    end
                case "camera"
                    done = true;
                    try
                        base = fullfile(char(w.RunDir), 'video'); w.camStop = string(base) + ".stop_rec";
                        tests = fullfile(fileparts(fileparts(mfilename('fullpath'))), 'tests');
                        [st, ~] = system('where py'); py = 'python'; if st == 0, py = 'py -3'; end
                        p = System.Diagnostics.Process(); p.StartInfo.FileName = 'cmd.exe';
                        p.StartInfo.Arguments = sprintf('/c "%s track_joints.py record --out "%s" --camera %d --seconds %d > "%s_log.txt" 2>&1"', ...
                            py, base, round(num(2, 1)), round(num(1, 120)), base);
                        p.StartInfo.WorkingDirectory = tests; p.StartInfo.UseShellExecute = false; p.StartInfo.CreateNoWindow = true; p.Start();
                        w.note("   camera started: video.mp4 and video_frames.csv in the run folder");
                    catch err
                        w.note("   camera NOT started: " + err.message);
                    end
                case "recorder"
                    r = a.Rec;
                    if s == 0
                        if ~a.Locked, w.note("   recorder skipped: the robot is not locked"); done = true;
                        elseif r.fetch(), w.opStage = 1;
                        elseif el > 3, w.note("   recorder: could not start the download"); done = true; end
                    elseif ~r.Busy || el > 90
                        w.saveRecorder(); done = true;
                    end
                case "beep"
                    n = max(1, round(num(1, 3)));
                    if ~isfield(d, 'k'), w.opData.k = 0; d = w.opData; end
                    if d.k < n && el >= 0.6*d.k, w.opData.k = d.k + 1; try, beep; catch, end, end
                    w.opStage = 1; done = w.opData.k >= n;
            end
            if done && w.Running && w.failing == ""
                w.pc = w.pc + 1; w.opStage = 0; w.opNew = true; w.opT = tic; w.opData = struct(); w.tx.word = "";
            end
        end

        function done = opContact(w, o, s)
            % the standing-contact loop of first_walk.py: s = -3.49 x (qsum + k_trim - pitch) mm; too far forward -> trim up
            done = false; a = w.App; d = w.opData; el = toc(w.opT);
            if s == 0
                P = struct('qsum', 6.16, 'gain', 0.6, 'maxstep', 0.6, 'tol', 0.5, 'rounds', 20, 'settle', 1.5, 'maxpitch', 9);
                for kv = o.args(2:end)
                    f = split(kv, "="); if numel(f) == 2 && isfield(P, f(1)) && ~isnan(str2double(f(2))), P.(f(1)) = str2double(f(2)); end
                end
                w.opData = struct('P', P, 'tgt', str2double(o.args(1)), 'it', 0, 'ok', 0, 't', 0); w.opStage = 1;
                w.ask('pget k_trim', w.REPLY_S); return
            end
            P = d.P;
            switch s
                case 1                                    % the trim is read: judge, then change it
                    r = w.asked(); if r == 0, return, end
                    kt = 0; if isKey(w.pv, 'k_trim'), kt = w.pv('k_trim'); end
                    c = -3.49*(P.qsum + kt - a.Pitch); d.it = d.it + 1;
                    w.note(sprintf("   contact while standing %+.1f mm (target %+.1f): knee trim %+.2f, pitch %+.1f", c, d.tgt, kt, a.Pitch));
                    if abs(c - d.tgt) < P.tol, d.ok = d.ok + 1; else, d.ok = 0; end
                    if abs(a.Pitch) > P.maxpitch, d.ok = 0; d.it = inf; end
                    w.opData = d;
                    if d.ok >= 2, done = true; return, end
                    if d.it >= P.rounds
                        w.ownLock = true; w.sendNow('h'); w.trigOut = [w.trigOut "l"];
                        w.fail("the standing contact did not settle (rest pose, lock): set the robot down again"); return
                    end
                    kt = max(-4, min(4, kt + max(-P.maxstep, min(P.maxstep, P.gain*(c - d.tgt)/3.49))));
                    w.ask(sprintf('pset k_trim %.3f', kt), w.REPLY_S); w.opData.t = el; w.opStage = 2;
                case 2                                    % let it settle, then read again
                    if el - d.t >= P.settle, w.ask('pget k_trim', w.REPLY_S); w.opStage = 1; end
            end
        end

        % ---------------------------------------------------------------- sending
        function sendNow(w, cmd)
            w.note("> " + string(cmd)); w.App.send(cmd);
        end
        function ask(w, cmd, tmo)
            % send and wait for "ok <word>" / "err <word>" (asked() tells); asked a second time if nothing comes
            word = string(lower(strtok(cmd))); if word == "wc", word = "w"; end      % the robot answers wc with "ok w" / "err w"
            w.tx = struct('word', word, 'cmd', string(cmd), 't', tic, 'tries', 1, 'res', 0, 'tmo', tmo);
            w.sendNow(cmd);
        end
        function r = asked(w)
            % 0 = still waiting, 1 = ok, -1 = refused or no answer (w.tx.cmd then says which)
            r = w.tx.res;
            if r ~= 0 || w.tx.word == "", if w.tx.word == "", r = 1; end, return, end
            if toc(w.tx.t) > w.tx.tmo
                if w.tx.tries < 2 && ~any(w.tx.word == ["w" "wc" "f" "s"])        % a motion command is never sent twice
                    w.tx.tries = 2; w.tx.t = tic; w.sendNow(w.tx.cmd);
                else
                    w.tx.cmd = "the robot did not answer '" + w.tx.cmd + "'"; w.tx.res = -1; r = -1;
                end
            end
        end
        function v = argNum(~, args, k, def)
            v = def; if numel(args) >= k && ~isnan(str2double(args(k))), v = str2double(args(k)); end
        end

        % ---------------------------------------------------------------- text and files
        function note(w, s)
            s = string(sprintf('%7.2f  ', w.elapsed())) + string(s);
            if w.fLog > 0, fprintf(w.fLog, '%s\n', s); end
            U = w.U; if isfield(U, 'Log') && isvalid(U.Log), v = [string(U.Log.Value); s]; U.Log.Value = cellstr(v(max(1, end - 400):end)); try, scroll(U.Log, 'bottom'); catch, end, end
        end
        function t = elapsed(w)
            t = 0; if ~isempty(w.t0), t = toc(w.t0); end
        end
        function show(w, lines)
            w.U.Log.Value = cellstr(string(lines));
        end
        function status(w, s, bad)
            L = w.U.Status; if ~isvalid(L), return, end
            L.Text = s; L.FontColor = [0 0 0]; if bad, L.FontColor = [0.8 0 0]; end
        end
        function refreshStatus(w)
            if ~w.Running || w.failing ~= "" || w.pc > numel(w.ops), return, end
            o = w.ops(w.pc);
            w.status(sprintf("Run %d of %d   stage: %s   line %d: %s   (%.0f s)", w.Done + 1, w.Want, w.Stage, o.line, o.text, toc(w.t0)), false);
        end
        function refresh(w)
            U = w.U; if ~isfield(U, 'Run') || ~isvalid(U.Run), return, end
            on = @(tf) matlab.lang.OnOffSwitchState(tf);
            U.Run.Enable = on(~w.Running); U.Abort.Enable = on(w.Running); U.Edit.Editable = on(~w.Running);
            U.Runs.Enable = on(~w.Running && strcmp(U.Mode.Value, 'Repeat it')); U.Mode.Enable = on(~w.Running);
            if w.Done > 0, U.Tally.Text = sprintf('%d of %d runs completed', w.Good, w.Done); end
        end
        function writeText(~, file, text)
            fid = fopen(file, 'w'); assert(fid > 0, 'cannot write %s', file);
            fprintf(fid, '%s', strjoin(string(text), newline)); fclose(fid);
        end
        function writeStatus(w, s)
            try, w.writeText(fullfile(char(w.App.LogDir), w.STATUS), string(datetime('now', 'Format', 'yyyy-MM-dd HH:mm:ss')) + " " + s); catch, end
        end
        function closeFiles(w)
            if w.fLog > 0, fclose(w.fLog); w.fLog = -1; end
            if w.fTele > 0, fclose(w.fTele); w.fTele = -1; end
        end
        function pollRequest(w)
            % a run asked for from outside the app (see the class help)
            f = fullfile(char(w.App.LogDir), w.REQUEST);
            if ~isfile(f), return, end
            txt = string(fileread(f)); delete(f);
            file = regexp(txt, 'file=([^\r\n]+)', 'tokens', 'once'); n = regexp(txt, 'runs=(\d+)', 'tokens', 'once');
            runs = 1; if ~isempty(n), runs = str2double(n{1}); end
            seq = "";
            if ~isempty(file)
                p = strtrim(string(file{1})); if ~isfile(p), p = fullfile(w.SeqDir, p); end
                if ~isfile(p), w.writeStatus("request refused: no such sequence file " + p); return, end
                seq = string(fileread(p)); w.U.Edit.Value = cellstr(splitlines(seq));
            end
            w.note("run asked for through " + w.REQUEST);
            if ~w.start(seq, runs), w.writeStatus("request refused: " + w.U.Status.Text); end
        end

        function onOpen(w)
            [f, p] = uigetfile({'*.txt', 'Sequence (text)'}, 'Open a sequence', char(w.SeqDir));
            if isequal(f, 0), return, end
            w.U.Edit.Value = cellstr(splitlines(string(fileread(fullfile(p, f))))); w.status("Opened " + f, false);
        end
        function onSave(w)
            if ~exist(w.SeqDir, 'dir'), mkdir(w.SeqDir); end
            [f, p] = uiputfile({'*.txt', 'Sequence (text)'}, 'Save the sequence', char(fullfile(w.SeqDir, 'my_sequence.txt')));
            if isequal(f, 0), return, end
            try, w.writeText(fullfile(p, f), strjoin(string(w.U.Edit.Value), newline)); w.status("Saved " + f, false);
            catch err, w.status("Could not save: " + err.message, true); end
        end
        function onCheck(w)
            [o, errs] = biped.WalkSeqTab.parse(strjoin(string(w.U.Edit.Value), newline));
            if isempty(errs)
                w.status(sprintf("The sequence reads fine: %d commands.", numel(o)), false);
                w.show(compose("line %3d   %-12s %s", [o.line]', string({o.verb})', arrayfun(@(x) strjoin(string(x.args), " "), o)'));
            else
                w.status(sprintf("%d mistake(s) in the sequence.", numel(errs)), true); w.show(errs(:));
            end
        end
    end
end

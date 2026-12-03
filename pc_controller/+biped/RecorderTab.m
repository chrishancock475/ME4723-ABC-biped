classdef RecorderTab < handle
    % RECORDERTAB  The robot's flight recorder in the app: fetch it over Bluetooth, plot it, find the frequencies in it.
    %   r = biped.RecorderTab(parent, app)     parent: a uitab; app: the biped.ControllerApp (for send and the robot's state)
    %   r.fetch()                              download the recording from the connected robot (it must be LOCKED)
    %   r.openFile(file) / r.saveFile(file)    a recording as CSV, the same columns as tests/bb_fetch.py writes
    %   T = biped.RecorderTab.decode(lines)    sample lines -> table;  [f, a] = biped.RecorderTab.spectrum(t, x)
    %
    % The recorder (firmware Blackbox.h) keeps the last 2.56 s of the control loop at 100 samples a second: tilt, tilt
    % rate, the four commanded joint angles and the balance correction inside each. It starts when the robot starts to
    % balance and stops half a second after it stops (a fall, E-STOP or Rest). The next Unlock clears it, so fetch first.
    % Protocol as bb_fetch.py: "bb" -> "bb <samples> <mode> <ms now> <ms newest>"; "bb get <from> <n> <gap ms>" -> one
    % line per sample ('#' + 38 base64 characters = 28 bytes) and "bbend <n>". Lost samples are asked for again (3 times).
    properties (Constant)
        COLS = ["t_s" "pitch_deg" "roll_deg" "qLh" "qLk" "qRh" "qRk" "duLh" "duLk" "duRh" "duRk" "rate_dps" "state" "gait" "locked" "gain" "phase" "robot_ms"]
        STATES = ["HOLD" "RUN" "FALLEN" "LIMP" "CAL" "?" "?" "?"]
        GAITS = ["standing" "starting" "walking" "stopping"]
        SIGNALS = ["pitch_deg" "rate_dps" "roll_deg" "duLh" "duLk" "duRh" "duRk" "qLh" "qLk" "qRh" "qRk"]
        SIGNAL_NAMES = ["tilt (pitch)" "tilt rate" "roll" "correction, left hip" "correction, left knee" "correction, right hip" ...
                        "correction, right knee" "angle, left hip" "angle, left knee" "angle, right hip" "angle, right knee"]
        IDLE_S = 4                 % no line for this long during a download: take what came and ask again for the rest
    end
    properties (SetAccess = private)
        App
        Data = table()             % the recording shown (columns COLS)
        Source = ""                % where it came from (text)
        Busy = false               % a download is running
        Missing = []               % sample numbers that never arrived
        PeakHz = NaN               % strongest frequency above 1 Hz in the chosen signal
        U = struct()               % controls and axes
    end
    properties (Access = private)
        got                        % containers.Map sample number -> uint8 bytes
        count = 0
        lastMs = NaN
        round = 0
        tLine = []                 % tic at the last line of the download
        stage = ""                 % "status" (waiting for the bb line) / "get"
    end

    methods (Static)
        function T = decode(samples, lastMs)
            % SAMPLES: cell array of 28-byte uint8 rows (any order) or '#...' lines -> table in time order.
            % lastMs: the robot's millis() at the newest sample (the bb status line), NaN if not known.
            if nargin < 2, lastMs = NaN; end
            n = numel(samples); raw = zeros(n, 15); keep = true(n, 1);
            for i = 1:n
                b = samples{i};
                if ~isa(b, 'uint8'), b = biped.RecorderTab.lineBytes(b); end
                if numel(b) ~= 28, keep(i) = false; continue, end
                u = double(typecast(b(1:4), 'uint16')); s = double(typecast(b(5:26), 'int16'));
                raw(i, :) = [u, s, double(b(27:28))];
            end
            raw = raw(keep, :); fl = raw(:, 1);
            [idx, o] = sort(bitand(fl, 1023)); raw = raw(o, :); fl = fl(o);
            ext = [0; cumsum(mod(diff(raw(:, 2)), 65536))];                    % 10 ms steps; the 16-bit clock unwrapped
            off = raw(1, 2); if ~isnan(lastMs), off = lastMs - ext(end); end
            T = table();
            T.t_s = ext/1000; T.pitch_deg = raw(:, 3)/100; T.roll_deg = raw(:, 5)/100;
            T.qLh = raw(:, 6)/100; T.qLk = raw(:, 7)/100; T.qRh = raw(:, 8)/100; T.qRk = raw(:, 9)/100;
            T.duLh = raw(:, 10)/100; T.duLk = raw(:, 11)/100; T.duRh = raw(:, 12)/100; T.duRk = raw(:, 13)/100;
            T.rate_dps = raw(:, 4)/10;
            T.state = biped.RecorderTab.STATES(bitand(bitshift(fl, -10), 7) + 1)'; T.gait = biped.RecorderTab.GAITS(bitand(bitshift(fl, -13), 3) + 1)';
            T.locked = bitshift(fl, -15); T.gain = raw(:, 14)/200; T.phase = raw(:, 15)/256; T.robot_ms = ext + off;
            T.Properties.UserData = idx;
        end

        function b = lineBytes(line)
            % '#' + 38 base64 characters -> 28 bytes (empty if the line is not a sample)
            b = zeros(1, 0, 'uint8'); line = char(strtrim(string(line)));
            if numel(line) ~= 39 || line(1) ~= '#' || ~all(isstrprop(line(2:end), 'alphanum') | line(2:end) == '+' | line(2:end) == '/'), return, end
            try, b = matlab.net.base64decode([line(2:end) '==']); catch, b = zeros(1, 0, 'uint8'); end
            b = uint8(b(:)');
        end

        function line = encodeSample(i, state, gait, locked, ms, pitch, rate, roll, q, du, gain, phase)
            % the firmware's layout (Blackbox.h), for the simulated robot and the tests: state 0-4, gait 0-3
            c = @(x, k) int16(max(-32767, min(32767, round(x*k))));
            fl = uint16(bitand(i, 1023) + 1024*state + 8192*gait + 32768*(locked ~= 0));
            b = [typecast([fl uint16(mod(ms, 65536))], 'uint8'), typecast([c(pitch, 100) c(rate, 10) c(roll, 100) c(q(:)', 100) c(du(:)', 100)], 'uint8'), ...
                 uint8(round(gain*200)) uint8(mod(round(phase*256), 256))];
            line = ['#' strrep(matlab.net.base64encode(b), '=', '')];
        end

        function [f, a] = spectrum(t, x)
            % amplitude spectrum of x(t): mean and straight-line trend taken off, Hann window, amplitude in x's units
            t = t(:); x = x(:); n = numel(x); f = zeros(0, 1); a = zeros(0, 1);
            if n < 16, return, end
            dt = median(diff(t)); if ~(dt > 0), return, end
            p = polyfit((1:n)', x, 1); x = x - polyval(p, (1:n)');
            w = 0.5 - 0.5*cos(2*pi*(0:n - 1)'/(n - 1)); N = 4*2^nextpow2(n);
            X = fft(x.*w, N); k = (0:N/2)';
            f = k/(N*dt); a = 2*abs(X(k + 1))/sum(w);
        end

        function L = summary(T)
            % a few plain lines about a recording (what happened, when), as bb_fetch.py prints
            if isempty(T), L = "no samples"; return, end
            L = string(sprintf('%d samples, %.2f s', height(T), T.t_s(end) - T.t_s(1)));
            st = round(1000*diff(T.t_s));
            if ~isempty(st) && (min(st) < 8 || max(st) > 12), L(end + 1) = sprintf('sample spacing %d to %d ms (10 expected): late control ticks or missing samples', min(st), max(st)); end
            L(end + 1) = sprintf('tilt (pitch) %+.1f to %+.1f deg, roll %+.1f to %+.1f deg', min(T.pitch_deg), max(T.pitch_deg), min(T.roll_deg), max(T.roll_deg));
            g0 = find(T.gain > 0, 1);
            if isempty(g0), L(end + 1) = "balance off for the whole recording";
            else, L(end + 1) = sprintf('balance starts to come on at t = %.2f s (tilt %+.1f deg)', T.t_s(g0), T.pitch_deg(g0)); end
            du = [T.duLh T.duLk T.duRh T.duRk]; L(end + 1) = sprintf('largest balance correction %.1f deg', max(abs(du(:))));
            e = find(T.state ~= "RUN", 1);
            if ~isempty(e) && any(T.state == "RUN") && e > 1
                L(end + 1) = sprintf('balancing ends at t = %.2f s (%s): tilt %+.1f, roll %+.1f deg', T.t_s(e), T.state(e), T.pitch_deg(e), T.roll_deg(e));
            end
        end
    end

    methods
        function r = RecorderTab(parent, app)
            r.App = app; r.got = containers.Map('KeyType', 'double', 'ValueType', 'any');
            g = uigridlayout(parent, [3 3]); g.RowHeight = {28, '1x', '1x'}; g.ColumnWidth = {'1x', '1x', '1x'}; g.Padding = [6 4 6 4]; g.RowSpacing = 4;
            c = uigridlayout(g, [1 6]); c.Layout.Row = 1; c.Layout.Column = [1 3]; c.Padding = [0 0 0 0]; c.ColumnWidth = {130, 95, 95, 'fit', 170, '1x'};
            U.Fetch = uibutton(c, 'Text', 'Get from robot', 'FontWeight', 'bold', 'ButtonPushedFcn', @(~, ~) r.fetch(), ...
                'Tooltip', 'Download the last 2.56 s the robot recorded (about 20 s over Bluetooth). The robot must be LOCKED: press Rest or Lock first. Fetch before the next Unlock, which clears it.');
            U.Open = uibutton(c, 'Text', 'Open file...', 'ButtonPushedFcn', @(~, ~) r.onOpen(), 'Tooltip', 'A recording saved earlier (CSV), for example tests/logs_cam/*_bb.csv');
            U.Save = uibutton(c, 'Text', 'Save as...', 'ButtonPushedFcn', @(~, ~) r.onSave(), 'Enable', 'off');
            uilabel(c, 'Text', 'Frequencies of:');
            U.Signal = uidropdown(c, 'Items', cellstr(r.SIGNAL_NAMES), 'ItemsData', cellstr(r.SIGNALS), 'Value', 'rate_dps', 'ValueChangedFcn', @(~, ~) r.draw());
            U.Status = uilabel(c, 'Text', 'No recording yet. Connect, let the robot balance, press Rest, then "Get from robot". Or open a file.', 'FontWeight', 'bold');
            ti = {'Tilt [deg]  (+ pitch = top forward)', 'Tilt rate [deg/s]', 'Frequencies in the chosen signal', 'Commanded joint angles [deg]', 'Balance corrections [deg]'};
            pos = [2 1; 2 2; 2 3; 3 1; 3 2];
            for k = 1:5
                ax = uiaxes(g); ax.Layout.Row = pos(k, 1); ax.Layout.Column = pos(k, 2); hold(ax, 'on'); grid(ax, 'on'); title(ax, ti{k});
                ax.Toolbar.Visible = 'off'; ax.FontSize = 10;
                if k == 3, xlabel(ax, 'frequency [Hz]'); else, xlabel(ax, 'time [s]'); end
                U.Ax(k) = ax;
            end
            U.Text = uitextarea(g, 'Editable', 'off', 'Value', {''}); U.Text.Layout.Row = 3; U.Text.Layout.Column = 3;
            r.U = U;
        end

        % ---------------------------------------------------------------- download
        function ok = fetch(r)
            % start the download; the lines arrive through onLine, the time-outs through onTick. ok = false: not started
            ok = false; a = r.App;
            if r.Busy, return, end
            if ~a.Connected, r.status("Not connected: nothing to fetch.", true); return, end
            if ~a.Locked, r.status("The robot must be LOCKED to send its recording: press Rest (or Lock) first.", true); return, end
            remove(r.got, keys(r.got)); r.count = 0; r.round = 0; r.Missing = []; r.lastMs = NaN;
            r.Busy = true; r.stage = "status"; r.tLine = tic; r.U.Fetch.Enable = 'off';
            r.status("asking the robot what it recorded...", false);
            a.send('bb'); ok = true;
        end

        function tf = onLine(r, line)
            % every line from the robot passes here; true = it was a recorder line (the app does nothing more with it)
            line = string(line); tf = false;
            if startsWith(line, "#")
                tf = true; if ~r.Busy, return, end
                b = biped.RecorderTab.lineBytes(line);
                if numel(b) == 28
                    i = double(bitand(typecast(b(1:2), 'uint16'), 1023)); r.got(i) = b; r.tLine = tic;
                    if mod(r.got.Count, 16) == 0, r.status(sprintf('receiving: %d of %d samples...', r.got.Count, r.count), false); end
                end
            elseif startsWith(line, "bbend")
                tf = true; if r.Busy && r.stage == "get", r.endRound(); end
            elseif ~isempty(regexp(line, '^bb \d+ \d+ \d+', 'once'))
                tf = true; if ~(r.Busy && r.stage == "status"), return, end
                f = str2double(split(line)); r.count = f(2);
                if numel(f) >= 5, r.lastMs = f(5); end
                if r.count == 0
                    r.finish("The robot has no recording: it records while it balances (Unlock), and the next Unlock clears it."); return
                end
                r.stage = "get"; r.round = 1; r.tLine = tic;
                r.App.send(sprintf('bb get 0 %d 30', r.count));
            elseif startsWith(line, "err bb")
                if r.Busy, r.finish("The robot refused (" + line + "): it must be locked."); end
            end
        end

        function onTick(r)
            % from the app's timer: a download that went quiet
            if ~r.Busy, return, end
            if ~r.App.Connected, r.finish("The link dropped during the download."); return, end
            if toc(r.tLine) > r.IDLE_S
                if r.stage == "status", r.finish("No answer to bb: does this firmware have the flight recorder?");
                else, r.endRound(); end
            end
        end

        % ---------------------------------------------------------------- files
        function openFile(r, file)
            T = readtable(file, 'TextType', 'string');
            need = ["t_s" "pitch_deg" "roll_deg" "qLh" "qLk" "qRh" "qRk" "rate_dps"];
            miss = setdiff(need, string(T.Properties.VariableNames));
            assert(isempty(miss), 'not a flight recording: column %s is missing', strjoin(miss, ', '));
            for n = ["duLh" "duLk" "duRh" "duRk" "gain"], if ~ismember(n, T.Properties.VariableNames), T.(n) = zeros(height(T), 1); end, end
            if ~ismember("state", T.Properties.VariableNames), T.state = repmat("RUN", height(T), 1); end
            [~, nm, ex] = fileparts(file);
            r.setData(T, "file " + nm + ex);
        end
        function saveFile(r, file)
            T = r.Data; keep = intersect(r.COLS, string(T.Properties.VariableNames), 'stable');
            writetable(T(:, keep), file);
        end

        function setData(r, T, src)
            r.Data = T; r.Source = string(src); r.U.Save.Enable = matlab.lang.OnOffSwitchState(~isempty(T));
            r.draw();
        end

        function draw(r)
            T = r.Data; U = r.U;
            for ax = U.Ax, delete(findobj(ax, 'Type', 'line')); delete(findobj(ax, 'Type', 'constantline')); legend(ax, 'off'); end
            if isempty(T), return, end
            t = T.t_s; cl = lines(4); nm = ["left hip" "left knee" "right hip" "right knee"];
            plot(U.Ax(1), t, T.pitch_deg, 'LineWidth', 1.4, 'DisplayName', 'pitch'); plot(U.Ax(1), t, T.roll_deg, 'LineWidth', 1.1, 'DisplayName', 'roll');
            legend(U.Ax(1), 'Location', 'best');
            plot(U.Ax(2), t, T.rate_dps, 'LineWidth', 1.2, 'Color', [0.2 0.2 0.2]);
            q = ["qLh" "qLk" "qRh" "qRk"]; d = ["duLh" "duLk" "duRh" "duRk"];
            for k = 1:4
                plot(U.Ax(4), t, T.(q(k)), 'LineWidth', 1.2, 'Color', cl(k, :), 'DisplayName', nm(k));
                plot(U.Ax(5), t, T.(d(k)), 'LineWidth', 1.2, 'Color', cl(k, :), 'DisplayName', nm(k));
            end
            legend(U.Ax(4), 'Location', 'best'); legend(U.Ax(5), 'Location', 'best');
            for k = [1 2 4 5], xlim(U.Ax(k), [t(1) max(t(end), t(1) + 0.1)]); end
            sig = string(U.Signal.Value); [f, a] = biped.RecorderTab.spectrum(t, T.(sig)); r.PeakHz = NaN; pk = "";
            unit = "deg"; if sig == "rate_dps", unit = "deg/s"; end
            if ~isempty(f)
                plot(U.Ax(3), f, a, 'LineWidth', 1.3, 'Color', [0.6 0.1 0.1]); xlim(U.Ax(3), [0 min(25, f(end))]);
                ylabel(U.Ax(3), "amplitude [" + unit + "]");
                m = f >= 1 & f <= 25;
                if any(m)
                    fm = f(m); am = a(m); [ap, i] = max(am); r.PeakHz = fm(i);
                    xline(U.Ax(3), r.PeakHz, '--', sprintf('%.2f Hz', r.PeakHz), 'LabelOrientation', 'horizontal');
                    pk = sprintf('Strongest frequency above 1 Hz in "%s": %.2f Hz, amplitude %.2f %s. A recording of %.2f s cannot tell frequencies closer than about %.1f Hz apart.', ...
                        r.SIGNAL_NAMES(r.SIGNALS == sig), r.PeakHz, ap, unit, t(end) - t(1), 2/(t(end) - t(1)));
                end
            end
            L = [r.Source; biped.RecorderTab.summary(T)'];
            if ~isempty(r.Missing), L(end + 1) = sprintf('%d samples never arrived (the plots skip them)', numel(r.Missing)); end
            if pk ~= "", L(end + 1) = ""; L(end + 1) = pk; end
            U.Text.Value = cellstr(L);
            r.status(sprintf('%s: %d samples, %.2f s', r.Source, height(T), t(end) - t(1)), false);
        end
    end

    methods (Access = private)
        function endRound(r)
            % a "bb get" ended (bbend, or it went quiet): ask again for the first gap, or finish
            miss = setdiff(0:r.count - 1, cell2mat(keys(r.got)));
            if ~isempty(miss) && r.round < 4 && r.App.Connected && r.App.Locked
                a = miss(1); b = a; while b + 1 < r.count && ~isKey(r.got, b + 1), b = b + 1; end
                r.round = r.round + 1; r.tLine = tic;
                r.status(sprintf('%d samples missing: asking again for %d to %d...', numel(miss), a, b), false);
                r.App.send(sprintf('bb get %d %d 70', a, b - a + 1)); return
            end
            r.Missing = miss;
            if r.got.Count < 16, r.finish("Too few samples arrived to plot."); return, end
            T = biped.RecorderTab.decode(values(r.got), r.lastMs);
            r.Busy = false; r.stage = ""; r.U.Fetch.Enable = 'on';
            r.setData(T, "robot, fetched " + string(datetime('now', 'Format', 'yyyy-MM-dd HH:mm:ss')));
            r.autoSave();
        end
        function finish(r, msg)
            r.Busy = false; r.stage = ""; r.U.Fetch.Enable = 'on'; r.status(msg, true);
        end
        function autoSave(r)
            % every fetched recording is kept next to the session log
            try
                d = char(r.App.LogDir); if ~exist(d, 'dir'), mkdir(d); end
                f = fullfile(d, "bb_" + string(datetime('now', 'Format', 'yyyyMMdd_HHmmss')) + ".csv");
                r.saveFile(f); r.U.Text.Value = [r.U.Text.Value; {''}; {char("saved: " + f)}];
            catch err
                r.U.Text.Value = [r.U.Text.Value; {''}; {['not saved: ' err.message]}];
            end
        end
        function status(r, s, bad)
            r.U.Status.Text = s; r.U.Status.FontColor = [0 0 0]; if bad, r.U.Status.FontColor = [0.8 0 0]; end
        end
        function onOpen(r)
            d = fullfile(fileparts(fileparts(mfilename('fullpath'))), 'tests', 'logs_cam');
            [f, p] = uigetfile({'*.csv', 'Flight recording (CSV)'}, 'Open a flight recording', d);
            if isequal(f, 0), return, end
            try, r.openFile(fullfile(p, f)); catch err, r.status("Could not open it: " + err.message, true); end
        end
        function onSave(r)
            [f, p] = uiputfile({'*.csv', 'CSV'}, 'Save the recording', 'recording.csv');
            if isequal(f, 0), return, end
            try, r.saveFile(fullfile(p, f)); catch err, r.status("Could not save: " + err.message, true); end
        end
    end
end

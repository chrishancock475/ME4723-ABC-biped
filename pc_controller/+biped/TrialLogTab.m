classdef TrialLogTab < handle
    % TRIALLOGTAB  One row per robot trial, written by the person who watched it.
    %   L = biped.TrialLogTab(parent, app)     parent: a uitab; app: the biped.ControllerApp
    %   L.add(test, prediction, outcome, touched, video, notes)   append a trial (what the Add button does)
    %
    % Why it exists: the robot's own numbers cannot tell a balance from a balance with a hand on the chassis (twice the
    % data looked like a success while someone was holding the robot). So the outcome is PICKED by the operator, the
    % "a hand touched it" box is part of every row, and the count is always "n of m", never "it works".
    % Each row also takes what the app knows at that moment: the time, the program on the robot, the battery, the tilt,
    % and the control constants changed from this app since it started (not those a test script changed).
    % File: <log folder>/trial_log.csv (pc_controller/logs), appended to, never rewritten.
    properties (Constant)
        OUTCOMES = ["Stood / held for the planned time" "Completed the step and stayed up" "Fell forward" "Fell backward" ...
                    "Fell sideways" "Caught by hand before it fell" "Stopped by the operator (no result)"]
        GOOD = [true true false false false false false]          % outcomes counted as a success in the tally
        NO_RESULT = "Stopped by the operator (no result)"
        COLS = ["time" "test" "prediction" "outcome" "touched" "video" "firmware" "battery_V" "pitch_deg" "roll_deg" "settings" "notes"]
        FILE = "trial_log.csv"
    end
    properties (SetAccess = private)
        App
        File = ""
        Rows = strings(0, 12)      % every trial in the file, oldest first (columns COLS)
        U = struct()
    end

    methods (Static)
        function s = quote(x)
            % one CSV field: always in quotes, quotes doubled, line breaks to spaces
            s = '"' + replace(replace(string(x), '"', '""'), [newline, char(13)], " ") + '"';
        end
        function R = readFile(file)
            % the log file -> n x 12 string array (empty if there is none); fields as quote() writes them
            R = strings(0, 12);
            if ~isfile(file), return, end
            L = splitlines(string(fileread(file))); L = L(strlength(strtrim(L)) > 0);
            for i = 2:numel(L)
                tok = regexp(char(L(i)), '"((?:[^"]|"")*)"', 'tokens');
                if numel(tok) == 12, R(end + 1, :) = replace(string(cellfun(@(c) c{1}, tok, 'UniformOutput', false)), '""', '"'); end %#ok<AGROW>
            end
        end
        function [txt, n, good, touched] = tally(R, test)
            % the count for one test (rows whose "test" text is the same): "3 of 5 ..." and the numbers
            txt = "no trials of this test yet"; n = 0; good = 0; touched = 0;
            if isempty(R), return, end
            m = strtrim(lower(R(:, 2))) == strtrim(lower(string(test))); r = R(m, :);
            none = r(:, 4) == biped.TrialLogTab.NO_RESULT; r = r(~none, :); n = size(r, 1);
            if n == 0, if any(none), txt = "only stopped runs of this test so far (no result)"; end, return, end
            isGood = ismember(r(:, 4), biped.TrialLogTab.OUTCOMES(biped.TrialLogTab.GOOD)); hand = r(:, 5) == "yes";
            good = sum(isGood & ~hand); touched = sum(hand);
            parts = strings(0);
            for o = biped.TrialLogTab.OUTCOMES(1:end - 1), k = sum(r(:, 4) == o); if k, parts(end + 1) = string(sprintf('%s: %d', lower(o), k)); end, end %#ok<AGROW>
            txt = string(sprintf('This test: %d of %d trials succeeded hands-off.  %s.', good, n, strjoin(parts, '; ')));
            if touched, txt = txt + string(sprintf('  %d with a hand on the robot: those do not count as a success.', touched)); end
            if n < 5, txt = txt + "  Fewer than 5 trials: too few to claim anything."; end
        end
    end

    methods
        function t = TrialLogTab(parent, app)
            t.App = app; t.File = string(fullfile(char(app.LogDir), t.FILE));
            g = uigridlayout(parent, [7 4]); g.RowHeight = {24, 24, 24, 24, 30, 22, '1x'}; g.ColumnWidth = {150, '1x', 150, '1x'}; g.Padding = [6 6 6 4]; g.RowSpacing = 4;
            lab(g, 'What is being tested:', 1, 1);
            U.Test = uieditfield(g, 'Placeholder', 'one sentence, the same words for every trial of this test', 'ValueChangedFcn', @(~, ~) t.refresh());
            U.Test.Layout.Row = 1; U.Test.Layout.Column = [2 4];
            lab(g, 'Prediction (before the run):', 2, 1);
            U.Pred = uieditfield(g, 'Placeholder', 'what you expect, with a number: "tilt stays within 2 deg for 10 s"'); U.Pred.Layout.Row = 2; U.Pred.Layout.Column = [2 4];
            lab(g, 'Outcome (you saw it):', 3, 1);
            U.Outcome = uidropdown(g, 'Items', cellstr(["(pick one)" t.OUTCOMES]), 'Value', '(pick one)'); U.Outcome.Layout.Row = 3; U.Outcome.Layout.Column = 2;
            U.Touched = uicheckbox(g, 'Text', 'A hand touched the robot during the trial', 'Tooltip', 'Tick it even for a light steadying touch: such a run is not a hands-off success');
            U.Touched.Layout.Row = 3; U.Touched.Layout.Column = [3 4];
            lab(g, 'Video file:', 4, 1);
            U.Video = uieditfield(g, 'Placeholder', 'file name of the film of this trial'); U.Video.Layout.Row = 4; U.Video.Layout.Column = 2;
            lab(g, 'Notes:', 4, 3);
            U.Notes = uieditfield(g, 'Placeholder', 'anything odd'); U.Notes.Layout.Row = 4; U.Notes.Layout.Column = 4;
            U.Add = uibutton(g, 'Text', 'Add this trial to the log', 'FontWeight', 'bold', 'ButtonPushedFcn', @(~, ~) t.onAdd());
            U.Add.Layout.Row = 5; U.Add.Layout.Column = 1;
            U.Auto = uilabel(g, 'Text', '', 'FontColor', [0.3 0.3 0.3]); U.Auto.Layout.Row = 5; U.Auto.Layout.Column = [2 4];
            U.Tally = uilabel(g, 'Text', '', 'FontWeight', 'bold'); U.Tally.Layout.Row = 6; U.Tally.Layout.Column = [1 4];
            U.Table = uitable(g, 'ColumnName', cellstr(t.COLS), 'ColumnEditable', false, 'RowName', {});
            U.Table.Layout.Row = 7; U.Table.Layout.Column = [1 4];
            U.Table.ColumnWidth = {125, 170, 150, 190, 55, 110, 150, 65, 60, 60, 160, 'auto'};
            t.U = U;
            try, t.Rows = biped.TrialLogTab.readFile(t.File); catch, t.Rows = strings(0, 12); end
            t.refresh();
        end

        function s = settings(t)
            % the control constants changed from this app since it started, as "name=value; ..."
            k = keys(t.App.PsetSent); s = strings(1, numel(k));
            for i = 1:numel(k), s(i) = sprintf('%s=%g', k{i}, t.App.PsetSent(k{i})); end
            s = strjoin(s, "; ");
        end

        function row = add(t, test, pred, outcome, touched, video, notes)
            % append one trial; the outcome must be one of OUTCOMES. Returns the row written.
            assert(any(string(outcome) == t.OUTCOMES), 'pick the outcome from the list');
            assert(strlength(strtrim(string(test))) > 0, 'say what is being tested');
            a = t.App; fw = "not read"; f = split(a.FwVersion);
            if numel(f) >= 4, fw = strjoin(f(2:4), " "); end
            num = @(x, fmt) string(sprintf(fmt, x));
            row = [string(datetime('now', 'Format', 'yyyy-MM-dd HH:mm:ss')), strtrim(string(test)), strtrim(string(pred)), string(outcome), ...
                   string(ternary(touched, "yes", "no")), strtrim(string(video)), fw, num(a.Batt, '%.2f'), num(a.Pitch, '%.1f'), num(a.Roll, '%.1f'), ...
                   t.settings(), strtrim(string(notes))];
            d = fileparts(char(t.File)); if ~exist(d, 'dir'), mkdir(d); end
            new = ~isfile(t.File); fid = fopen(t.File, 'a');
            assert(fid > 0, 'cannot write %s', t.File);
            if new, fprintf(fid, '%s\n', strjoin(t.COLS, ",")); end
            fprintf(fid, '%s\n', strjoin(biped.TrialLogTab.quote(row), ","));
            fclose(fid);
            t.Rows(end + 1, :) = row; t.refresh();
        end

        function refresh(t)
            U = t.U; if ~isfield(U, 'Table') || ~isvalid(U.Table), return, end
            U.Table.Data = cellstr(flipud(t.Rows));                         % newest first
            U.Tally.Text = biped.TrialLogTab.tally(t.Rows, U.Test.Value);
            s = t.settings(); if s == "", s = "none"; end
            U.Auto.Text = "Added by the app: time, program on the robot, battery, tilt, and the constants changed here this session (" + s + ")";
        end
    end

    methods (Access = private)
        function onAdd(t)
            U = t.U;
            try
                assert(~strcmp(U.Outcome.Value, '(pick one)'), 'Pick the outcome first: what you saw, not what the numbers say.');
                t.add(U.Test.Value, U.Pred.Value, U.Outcome.Value, U.Touched.Value, U.Video.Value, U.Notes.Value);
                U.Outcome.Value = '(pick one)'; U.Touched.Value = false; U.Video.Value = ''; U.Notes.Value = '';
            catch err
                U.Tally.Text = err.message;
            end
        end
    end
end

function lab(g, txt, r, c)
    h = uilabel(g, 'Text', txt, 'HorizontalAlignment', 'right'); h.Layout.Row = r; h.Layout.Column = c;
end

function v = ternary(c, a, b)
    if c, v = a; else, v = b; end
end

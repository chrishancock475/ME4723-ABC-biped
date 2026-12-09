function ok = test_walkseq()
% TEST_WALKSEQ  The Walk sequence tab against the simulated robot, headless: reading a sequence, running it, the run's
%   files, where a failure is reported, the repeat option and a run asked for through the request file.
%   ok = test_walkseq()        (run from pc_controller/tests; prints PASS / FAIL per check)
here = fileparts(mfilename('fullpath')); addpath(fileparts(here));
logDir = fullfile(here, 'logs_test', 'walkseq'); if exist(logDir, 'dir'), rmdir(logDir, 's'); end
nFail = 0;
    function check(cond, what)
        if cond, fprintf('PASS  %s\n', what); else, fprintf('FAIL  %s\n', what); nFail = nFail + 1; end
    end
    function tf = waitFor(f, tmax)
        t = tic; tf = false;
        while toc(t) < tmax, if f(), tf = true; return, end, pause(0.05); end
    end
% ---- reading a sequence
[o, e] = biped.WalkSeqTab.parse(fileread(fullfile(fileparts(here), 'sequences', 'two_step.txt')));
check(isempty(e) && numel(o) > 50, sprintf("W1 the shipped two-step sequence reads without mistakes (%d commands)", numel(o)));
[~, e] = biped.WalkSeqTab.parse(sprintf("wait\nrepeat 2\nw\nwait_state STANDING\n"));
check(numel(e) == 3, sprintf("W2 mistakes are found with their line numbers (%d: %s)", numel(e), strjoin(e, " | ")));
[o, e] = biped.WalkSeqTab.parse(sprintf("on_lift 3 pset p_trim 0.5 ; pset p_trim 0  # comment\npset k_scale 0.75"));
check(isempty(e) && numel(o(1).args) == 3 && o(1).args(3) == "pset p_trim 0" && o(2).verb == "send", "W3 trigger commands and plain robot commands are told apart");
check(startsWith(biped.WalkSeqTab.fallWay([0 1 0; 1 5 14; 2 40 20]), "sideways") && startsWith(biped.WalkSeqTab.fallWay([0 1 0; 1 -13 2]), "backward"), "W4 the fall direction is the first of pitch / roll past 12 deg");

% ---- a run that completes
sim = biped.SimLink(); app = biped.ControllerApp(sim, logDir, 'Visible', false); cleanup = onCleanup(@() delete(app));
app.RobotName = sim.Name; app.connect(); w = app.Seq;
waitFor(@() app.RobotState ~= "-", 3);
seq = strjoin(["stage start", "reboot", "pset k_scale 0.75", "wait_still 1 0.8 20 4", "g", "stage stand", "u", "ramp p_trim 1 0.4 4", "autotrim 0.5", ...
               "contact -20.5 qsum=6.16 settle=0.3", "stage step", "after_walk 0.3 pset p_trim -2", "on_lift 3 pset p_trim 0 ; pset k_knee 1", "wc", "wait 1.5", "s", ...
               "wait_state STANDING 8", "f", "wait 0.5", "stage end", "l", "wait 0.5", "recorder"], newline);
check(w.start(seq, 1), "W5 a sequence starts on the connected robot");
okRun = waitFor(@() ~w.Running, 90);
check(okRun && startsWith(w.Result, "completed"), "W6 the run completes: " + w.Result);
d = w.RunDir; L = ""; if isfile(fullfile(d, "run_log.txt")), L = string(fileread(fullfile(d, "run_log.txt"))); end
check(all(arrayfun(@(f) isfile(fullfile(d, f)), ["sequence.txt" "run_log.txt" "telemetry.csv" "summary.txt"])), "W7 the run folder holds the sequence, the log, the telemetry and the summary");
check(contains(L, "after_walk 0.3 fired") && contains(L, "on_lift 3 fired") && contains(L, "> pset p_trim -2") && contains(L, "> pset k_knee 1"), "W8 both triggers fired after the w and sent their commands");
check(abs(sim.param("fade") - 0.5) < 1e-9 && contains(L, "contact while standing") && contains(L, "auto-trim: knee trim"), "W9 the contact loop and the auto-trim ran and logged their readings");
T = readtable(fullfile(d, "telemetry.csv"), 'TextType', 'string');
check(height(T) > 50 && any(T.stage == "step") && any(T.state == "WALKING"), sprintf("W10 the telemetry has the stage and the state on every line (%d lines)", height(T)));
check(isfile(fullfile(d, "recorder.csv")), "W11 the recorder command saved the flight recording into the run folder");

% ---- a fall is reported with the place
seq2 = strjoin(["stage stand", "u", "wait 0.5", "stage step 2: lift and carry", "wc", "wait 6", "s"], newline);
w.start(seq2, 3); waitFor(@() contains(w.U.Status.Text, "line 6"), 15); pause(0.5); sim.fall();
okF = waitFor(@() ~w.Running, 60);
check(okF && startsWith(w.Result, "FAILED") && contains(w.Result, "line 6") && contains(w.Result, "step 2: lift and carry") && contains(w.Result, "after the last w"), "W12 a fall ends the run and names the line, the stage and the time since w: " + w.Result);
check(w.Done == 1 && w.Good == 0, "W13 a failed run ends the repeats (1 run done of 3 asked)");
S = string(fileread(fullfile(w.RunDir, "summary.txt")));
check(contains(S, "FAILED") && contains(S, "the last 3 s") && isfile(fullfile(w.RunDir, "recorder.csv")), "W14 the summary has the tilt of the last 3 s and the flight recorder was fetched after the fall");

% ---- a refused command, and the repeat option
app.send('r'); waitFor(@() app.RobotState == "LOCKED", 5);
w.start("w", 1); waitFor(@() ~w.Running, 30);
check(startsWith(w.Result, "FAILED") && contains(w.Result, "refused") && contains(w.Result, "line 1"), "W15 a command the robot refuses fails the run at that line: " + w.Result);
w.start(strjoin(["u", "wait 0.3", "repeat 2", "pset k_knee 1", "end", "l", "wait 0.6"], newline), 2); okR = waitFor(@() ~w.Running && w.Done == 2, 40);
check(okR && w.Good == 2, sprintf("W16 Repeat runs the whole sequence again after a completed run (%d of %d completed)", w.Good, w.Done));

% ---- a gyro calibration refused because the robot moved is asked again
app.send('r'); waitFor(@() app.RobotState == "LOCKED", 5);
sim.GyroMoved = 2; w.start(strjoin(["g", "wait 0.2"], newline), 1); okG = waitFor(@() ~w.Running, 40);
Lg = string(fileread(fullfile(w.RunDir, "run_log.txt")));
check(okG && startsWith(w.Result, "completed") && count(Lg, "> g") == 3 && contains(Lg, "try 3 of 4"), "W18 a gyro calibration refused twice (robot moved) is asked again and the run goes on: " + w.Result);
sim.GyroMoved = 4; w.start("g", 1); waitFor(@() ~w.Running, 60); sim.GyroMoved = 0;
check(startsWith(w.Result, "FAILED") && contains(w.Result, "err g moving"), "W19 after four refusals the run fails at the g: " + w.Result);

% ---- the firmware step sequencer (w N) and wait_event (2026-12-04)
fs = ["phase0_hold_right_held.txt" "phase0_hold_left_held.txt" "phase2_stop_and_go.txt"]; bad = strings(0);
for f = fs, [~, e] = biped.WalkSeqTab.parse(fileread(fullfile(fileparts(here), 'sequences', f))); if ~isempty(e), bad(end + 1) = f + ": " + e(1); end, end %#ok<AGROW>
check(isempty(bad), "W20 the plan's sequences read without mistakes" + strjoin(" | " + bad, ""));
w.start(strjoin(["u", "wait 0.3", "w 3", "wait_event ev seq done 40", "l", "wait 0.5"], newline), 1); okS = waitFor(@() ~w.Running, 60);
Ls = string(fileread(fullfile(w.RunDir, "run_log.txt")));
check(okS && startsWith(w.Result, "completed") && count(Ls, "ev seq step") == 3 && contains(Ls, "seen: ev seq done 3"), "W21 w 3 runs three steps and wait_event sees the sequence end: " + w.Result);
app.send('r'); waitFor(@() any(app.RobotState == ["LOCKED" "HOLD"]), 5);
sim.SeqFailSettle = 2; w.start(strjoin(["u", "wait 0.3", "w 4", "wait_event ev seq done 40", "l"], newline), 1); waitFor(@() ~w.Running, 60); sim.SeqFailSettle = 0;
check(startsWith(w.Result, "FAILED") && contains(w.Result, "did not settle") && contains(w.Result, "after 1 step(s)") && contains(w.Result, "after the last w"), "W22 a sequence that does not settle fails the run, with the steps done and the time since its last step: " + w.Result);
app.send('l'); pause(0.3);
w.start(strjoin(["u", "wait 0.3", "wait_event ev never 1"], newline), 1); waitFor(@() ~w.Running, 20);
check(startsWith(w.Result, "FAILED") && contains(w.Result, "no 'ev never'"), "W23 wait_event fails the run when the line does not come: " + w.Result);
app.send('l'); pause(0.3);

% ---- the robot's default stand side, read with i (firmware 2026-12-05: "start R|L now R|L")
app.send('i'); waitFor(@() app.StartSide == "R", 5); pause(0.3);
check(app.StartSide == "R" && app.StandSide == "R" && contains(app.Lbl.Batt.Text, "right foot ahead"), "W24 the app reads the default stand side from the status line and shows it: " + app.Lbl.Batt.Text);
app.send("pset start_r 0"); pause(0.3); app.send('i'); waitFor(@() app.StartSide == "L", 5); pause(0.3);
check(app.StartSide == "L" && contains(app.Lbl.Batt.Text, "left foot ahead"), "W25 after start_r 0 the app shows left foot ahead: " + app.Lbl.Batt.Text);
% ---- Left / Right leg straight follow the stand the robot is in (2026-12-05): the other thigh 15 deg back when the straight
%      leg is the one ahead, forward otherwise; the robot (and the sim) refuse a move that crosses the hips
app.send('l'); pause(0.3);
app.legStraight("L"); okL = waitFor(@() isequal(sim.CalQ, [0 0 -15 0]), 6);
app.legStraight("R"); okR = waitFor(@() isequal(sim.CalQ, [15 0 0 0]), 6);
check(okL && okR, sprintf("W26 left foot ahead: left leg straight with the right thigh back, right leg straight with the left thigh forward (%s)", mat2str(sim.CalQ)));
app.send("pset start_r 1"); pause(0.3);
app.legStraight("L"); okL = waitFor(@() isequal(sim.CalQ, [0 0 15 0]), 6);
app.legStraight("R"); okR = waitFor(@() isequal(sim.CalQ, [-15 0 0 0]), 6);
check(okL && okR && app.StandSide == "R", sprintf("W27 right foot ahead: left leg straight with the right thigh forward, right leg straight with the left thigh back (%s)", mat2str(sim.CalQ)));
app.send('h'); pause(0.5);

% ---- the Drive tab's Walk and Stop (2026-12-05): Walk runs sequences/walk_button.txt (settings, settle, plain w = steps
%      until s); Stop ends the walk after the step under way and leaves the robot standing, unlocked
app.send('h'); pause(0.6); app.send('l'); pause(0.4); app.send('u'); waitFor(@() app.RobotState == "STANDING", 6);
app.walk(); okW = w.Running;
okS2 = waitFor(@() isfile(fullfile(w.RunDir, "run_log.txt")) && contains(string(fileread(fullfile(w.RunDir, "run_log.txt"))), "ev seq step 2"), 60);
app.stopWalk(); okE = waitFor(@() ~w.Running, 40); Lw = string(fileread(fullfile(w.RunDir, "run_log.txt")));
check(okW && okS2 && okE && startsWith(w.Result, "completed") && count(Lw, "ev seq done") >= 1 && ~app.Locked && contains(Lw, "> pset phi_fin 0.5"), ...
      "W28 Walk on the Drive tab sends the walk settings and steps until Stop; Stop ends it after the step, standing and unlocked: " + w.Result);
app.walk(); pause(1.5); app.stopWalk(); pause(0.5);
check(~w.Running && startsWith(w.Result, "stopped") && ~app.Locked && isempty(regexp(string(fileread(fullfile(w.RunDir, "run_log.txt"))), '> w\s', 'once')), ...
      "W29 Stop before the walk has begun ends Walk's sequence without a w and without locking: " + w.Result);
app.walk(); pause(0.3); r1 = string(w.RunDir); app.walk(); pause(0.3);
check(w.Running && string(w.RunDir) == r1, "W30 a second Walk while its sequence runs does not start another run");
app.stopWalk(); pause(0.5); app.send('l'); pause(0.4);

% ---- a run asked for from outside
fid = fopen(fullfile(logDir, "walkseq_request.txt"), 'w'); fprintf(fid, 'runs=1\n'); fclose(fid);
w.U.Edit.Value = {'u', 'wait 0.3', 'l', 'wait 0.6'};
okQ = waitFor(@() w.Running, 5) && waitFor(@() ~w.Running, 30);
check(okQ && startsWith(w.Result, "completed") && ~isfile(fullfile(logDir, "walkseq_request.txt")) && contains(string(fileread(fullfile(logDir, "walkseq_status.txt"))), "completed"), "W17 a request file starts a run and the status file reports it");

f = fullfile(fileparts(here), 'sequences', 'last.txt'); if isfile(f), delete(f); end   % the tab's "last text" must not be a test's
ok = nFail == 0;
fprintf('\n%s: %d check(s) failed\n', string(ternary(ok, "ALL PASS", "FAILED")), nFail);
end
function v = ternary(c, a, b)
    if c, v = a; else, v = b; end
end

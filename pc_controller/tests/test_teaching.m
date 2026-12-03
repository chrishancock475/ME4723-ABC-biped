function ok = test_teaching()
% TEST_TEACHING  Checks of the app's teaching tabs against the simulated robot, headless: Robot view (foot tabs and
% margins, gait plan playback, sandbox), Recorder (the flight recorder fetched, decoded and its frequencies found) and
% Trial log. Results -> tests/test_teaching_results.txt.   Run:  matlab -batch "test_teaching"  in pc_controller/tests
here = fileparts(mfilename('fullpath')); root = fileparts(here); addpath(root); repo = fileparts(root);
logDir = fullfile(tempdir, 'biped_teach_test'); if exist(logDir, 'dir'), rmdir(logDir, 's'); end
res = strings(0); nFail = 0; SLACK = 6;
    function check(cond, what)
        if cond, res(end+1) = "PASS  " + what; else, res(end+1) = "FAIL  " + what; nFail = nFail + 1; end
        fprintf('%s\n', res(end));
    end
    function tf = waitFor(f, tmax)
        t = tic; tf = false;
        while toc(t) < tmax + SLACK, if f(), tf = true; return, end, pause(0.05); end
    end

% ---- kinematics and margins against the planner's own summary (analysis/results_bal_Bd48/gait_summary.txt)
P = biped.RobotView.loadPlan(fullfile(repo, 'analysis', 'results_bal_Bd48', 'viewer_data.json'));
check(numel(P.t) == 640 && abs(P.Tc - 6.96) < 0.01 && abs(P.step - 48) < 1e-6, sprintf("V1 gait plan Bd48 read: %d rows, cycle %.2f s, step %.0f mm", numel(P.t), P.Tc, P.step));
iL = find(P.supp(1:end-1) == 0 & P.supp(2:end) == 1, 1);            % the last row with both feet down before the left foot stands alone
cL = arrayfun(@(i) getfield(biped.RobotView.solve(P.pitch(i), 0, P.q(i, :)), 'contact', {1}), (1:numel(P.t))');   % left foot's contact, every row
st = find(P.supp == 1); lo = min(cL(st));
check(abs(lo - (-20.4)) < 0.3, sprintf("V2 plan, on the left foot: the contact goes back to %+.1f mm (the planner's summary: -20.4)", lo));
check(abs((lo + 22.9) - 2.4) < 0.3, sprintf("V3 smallest margin to the rear end of the tab %.1f mm (summary: 2.4)", lo + 22.9));
iT = find(P.supp(1:end-1) == 1 & P.supp(2:end) == 0, 1);            % touch-down
s = biped.RobotView.solve(P.pitch(iT), 0, P.q(iT, :));
check(abs(s.contact(1) - 25.5) < 1.0, sprintf("V4 plan touch-down: the standing foot's contact is %+.1f mm (summary: +25.5)", s.contact(1)));
[qh, qk, okk] = biped.RobotView.ik(0, -100*sqrt(3));
check(okk && abs(qh - 30) < 1e-6 && abs(qk + 60) < 1e-6, sprintf("V5 inverse kinematics (0, -173.2) -> hip %+.1f, knee %+.1f deg", qh, qk));
s = biped.RobotView.solve(0, 0, [qh qk qh qk]);
check(norm(s.foot(1, :) - [0 -100*sqrt(3)]) < 1e-6, "V6 forward kinematics gives the same point back");
[~, ~, okk] = biped.RobotView.ik(0, -205); check(~okk, "V7 a point 205 mm away is reported out of reach");
s = biped.RobotView.solve(2, 0, [7.5 0 -7.5 0]);
check(abs(s.contact(1) - (-200*(7.5 - 2)*pi/180 - 1.68)) < 0.01, sprintf("V8 contact = -200 mm x (hip + knee - pitch) - 1.68 mm: %.2f mm", s.contact(1)));

% ---- the app with the simulated robot
sim = biped.SimLink(); app = biped.ControllerApp(sim, logDir, 'Visible', false); cleanup = onCleanup(@() delete(app));
app.connect(); waitFor(@() app.RobotState == "LOCKED", 3);
v = app.View; app.Tabs.Group.SelectedTab = app.Tabs.View;
check(waitFor(@() ~any(isnan(app.JointQ)) && ~isempty(v.Last), 5), "V9 live: the robot's joint angles arrive and the picture is drawn");
check(isfield(v.Last, 'margin') && contains(v.Lbl.Text, 'tab'), "V10 live: the text gives the contact's margin to the foot tab");
v.setMode("plan");
check(~isempty(v.Plan) && v.Plan.name == "results_bal_Bd48" && contains(v.Lbl.Text, 'GAIT PLAN'), "V11 Gait plan: the default plan (Bd48) loads by itself");
n0 = sum(app.Link.isConnected()); tq0 = app.JointT; %#ok<NASGU>
v.setPlanTime(P.t(iL + 40)); m1 = v.Last;
check(sum(m1.on) == 1 && m1.on(1) && m1.margin(1) > 0, sprintf("V12 Gait plan in the lift: on the left foot only, %.1f mm inside its tab", m1.margin(1)));
v.setTab([-26.9 14.7]);
check(abs((v.Last.rear(1) - m1.rear(1)) - 4) < 1e-9, sprintf("V13 shins with the tab 4 mm to the heel: rear margin %.1f -> %.1f mm", m1.rear(1), v.Last.rear(1)));
v.setTab([-22.9 18.7]);
t1 = v.PlanT; v.play(); pause(1.2); tq = v.PlanT; v.pause(); pause(0.3); t3 = v.PlanT;
check(tq ~= t1 && t3 == v.PlanT && ~v.Playing, sprintf("V14 Play moves the plan on (%.2f -> %.2f s) and Pause holds it", t1, tq));
txt = v.Lbl.Text; pause(1.0);
check(strcmp(txt, v.Lbl.Text), "V15 while a plan is shown the live robot does not overwrite the picture");
tx0 = fileread(app.LogFile);
v.setMode("sandbox"); v.setSandbox(0, 0, [30 -80 -5 0]);
check(v.Last.on(2) && ~v.Last.on(1) && v.Last.clear(1) > 5, sprintf("V16 Sandbox: left leg folded -> left foot %.0f mm up, right foot on the ground", v.Last.clear(1)));
v.C.IkX.Value = 30; v.C.IkY.Value = -170; okk = v.sandboxIk(1);
check(okk && norm(v.Last.foot(1, :) - [30 -170]) < 0.2, sprintf("V17 Sandbox inverse kinematics: left foot put at (%.1f, %.1f) mm", v.Last.foot(1, :)));
v.C.IkX.Value = 150; v.C.IkY.Value = -150; check(~v.sandboxIk(1), "V18 Sandbox: a point out of reach is refused");
pause(0.6); tx1 = fileread(app.LogFile);
moved = regexp(extractAfter(string(tx1), strlength(tx0)), ',tx,"(?!k"|tq")[^"]*"', 'match');
check(isempty(moved), "V19 plan and sandbox sent no command to the robot (only keep-alives)");
v.setMode("live"); check(waitFor(@() contains(v.Lbl.Text, 'live from the robot') || contains(v.Lbl.Text, 'rest pose'), 4), "V20 back to Live: the robot's own pose is drawn again");
pe = getpixelposition(app.Btn.EstopTop, true);
check(strcmp(app.Btn.EstopTop.Visible, 'on') && pe(3) > 50, "V21 E-STOP stays in the top bar over every tab");

% ---- Recorder
r = app.Rec; app.Tabs.Group.SelectedTab = app.Tabs.Rec;
ln = biped.RecorderTab.encodeSample(37, 1, 2, 1, 70000, -3.21, 45.6, 1.5, [1 -2 3 -4], [0.1 -0.2 0.3 -0.4], 0.5, 0.25);
T = biped.RecorderTab.decode({ln, biped.RecorderTab.encodeSample(38, 1, 2, 1, 70010, 0, 0, 0, [0 0 0 0], [0 0 0 0], 1, 0)});
check(strlength(ln) == 39 && T.pitch_deg(1) == -3.21 && T.rate_dps(1) == 45.6 && T.qRk(1) == -4 && T.duRh(1) == 0.3 && T.state(1) == "RUN" && ...
      T.gait(1) == "walking" && T.locked(1) == 1 && T.gain(1) == 0.5 && T.phase(1) == 0.25 && abs(T.t_s(2) - 0.01) < 1e-12, "R1 a sample line decodes to the values that were encoded");
[st, out] = system(sprintf('py -3 -c "import sys; sys.path.insert(0, r''%s''); import bb_fetch; s = bb_fetch.decode_line(''%s''); print(s[''i''], s[''pitch_deg''], s[''rate_dps''], s[''q''][3], s[''du''][2], s[''state''], s[''gait''], s[''gain''])"', here, ln));
check(st == 0 && strtrim(string(out)) == "37 -3.21 45.6 -4.0 0.3 RUN walking 0.5", "R2 tests/bb_fetch.py reads the same line the same way: " + strtrim(string(out)));
tt = (0:255)'*0.01; [f, a] = biped.RecorderTab.spectrum(tt, 3*sin(2*pi*5.45*tt) + 0.5*tt + 2); [ap, i] = max(a);
check(abs(f(i) - 5.45) < 0.1 && abs(ap - 3) < 0.2, sprintf("R3 spectrum of a 3 deg, 5.45 Hz sine: peak %.2f Hz, %.2f deg", f(i), ap));
app.send('u'); waitFor(@() app.RobotState == "STANDING" && ~app.Locked, 2);
check(~r.fetch() && contains(r.U.Status.Text, 'LOCKED'), "R4 unlocked robot: the app does not ask for the recording");
app.rest(); waitFor(@() app.Locked, 3);
sim.BbDrop = [40:59 200];
check(r.fetch() && waitFor(@() ~r.Busy, 25), "R5 locked: the download runs and ends");
check(height(r.Data) == 256 && isempty(r.Missing), sprintf("R6 all 256 samples arrived although 21 were lost in the first pass (%d rows, %d missing)", height(r.Data), numel(r.Missing)));
check(abs(r.PeakHz - 5.45) < 0.25, sprintf("R7 the tilt rate's strongest frequency is found: %.2f Hz (the simulated shake is 5.45 Hz)", r.PeakHz));
bbf = dir(fullfile(logDir, 'bb_*.csv'));
check(numel(bbf) == 1, "R8 the fetched recording is saved next to the session log");
if ~isempty(bbf)
    A = readtable(fullfile(logDir, bbf(1).name), 'TextType', 'string');
    check(isequal(string(A.Properties.VariableNames), biped.RecorderTab.COLS) && height(A) == 256, "R9 the file has the columns of tests/bb_fetch.py");
    r.openFile(fullfile(logDir, bbf(1).name)); check(height(r.Data) == 256 && abs(r.PeakHz - 5.45) < 0.25, "R10 the saved file opens again with the same result");
end
real = fullfile(here, 'logs_cam', 'first_walk_20261202_135105_bb.csv');
if isfile(real)
    r.openFile(real); check(height(r.Data) > 100 && ~isnan(r.PeakHz), sprintf("R11 a recording from the real robot opens (%d samples; strongest frequency %.2f Hz)", height(r.Data), r.PeakHz));
end
check(waitFor(@() app.RobotState ~= "-" && ~isnan(app.Pitch), 2) && app.Connected, "R12 the link and the telemetry carry on after the download");

% ---- Trial log
L = app.Trials; app.Tabs.Group.SelectedTab = app.Tabs.Log;
app.send('pset fade 0.15'); waitFor(@() app.LastReply == "ok pset", 3);
check(L.settings() == "fade=0.15", "L1 a constant changed in the app is noted for the log: " + L.settings());
L.U.Test.Value = 'stand 10 s';
L.add('stand 10 s', 'tilt within 2 deg', L.OUTCOMES(1), false, 'a.mp4', '');
L.add('stand 10 s', 'tilt within 2 deg', L.OUTCOMES(1), true, 'b.mp4', 'steadied, "lightly"');
L.add('stand 10 s', 'tilt within 2 deg', L.OUTCOMES(3), false, 'c.mp4', '');
L.add('stand 10 s', '', L.NO_RESULT, false, '', '');
L.add('other test', '', L.OUTCOMES(2), false, '', '');
[txt, n, good, touched] = biped.TrialLogTab.tally(L.Rows, 'Stand 10 s');
check(n == 3 && good == 1 && touched == 1, "L2 tally: " + txt);
R = biped.TrialLogTab.readFile(L.File);
check(isequal(R, L.Rows) && R(2, 12) == "steadied, ""lightly""" && R(1, 11) == "fade=0.15" && R(1, 8) == "3.95", "L3 the file reads back as written (5 rows, quotes kept, battery and settings filled in)");
okk = false; try, L.add('x', '', "It worked", false, '', ''); catch, okk = true; end
check(okk && size(L.Rows, 1) == 5, "L4 an outcome that is not on the list is refused");
check(size(L.U.Table.Data, 1) == 5 && contains(L.U.Tally.Text, '1 of 3'), "L5 the tab shows the rows and the count: " + L.U.Tally.Text);
app2 = biped.ControllerApp(biped.SimLink(), logDir, 'Visible', false); c2 = onCleanup(@() delete(app2));
check(size(app2.Trials.Rows, 1) == 5, "L6 the log is still there when the app is opened again");
delete(app2.Link); clear c2

clear cleanup
ok = nFail == 0;
res(end+1) = sprintf("%d checks, %d failed", numel(res), nFail); fprintf('%s\n', res(end));
fid = fopen(fullfile(here, 'test_teaching_results.txt'), 'w'); fprintf(fid, '%s\n', res); fclose(fid);
end

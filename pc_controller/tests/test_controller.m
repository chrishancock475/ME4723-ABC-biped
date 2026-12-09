function ok = test_controller()
% TEST_CONTROLLER  Acceptance checks of the PC controller (SPEC.md section 9) against the simulated robot
% (biped.SimLink, same protocol and rules as the walker firmware), headless. Also checks that the real
% Bluetooth link fails cleanly when the robot / radio is not there. Results -> tests/test_results.txt
here = fileparts(mfilename('fullpath')); root = fileparts(here); addpath(root);
logDir = fullfile(here, 'logs_test');
res = strings(0); nFail = 0;
    function check(cond, what)
        if cond, res(end+1) = "PASS  " + what; else, res(end+1) = "FAIL  " + what; nFail = nFail + 1; end
        fprintf('%s\n', res(end));
    end
    function tf = waitFor(f, tmax)
        % tmax is the nominal time; SLACK is added because MATLAB's timers (the simulated robot and the
        % app's paced writes) sometimes stall for 1-2 s under -batch, which made these checks fail at
        % random. Waits return as soon as the condition holds, so passing runs are no slower. Checks that
        % are about speed (E-STOP) measure the time themselves.
        t = tic; tf = false;
        while toc(t) < tmax + SLACK, if f(), tf = true; return, end, pause(0.05); end
    end
SLACK = 4;

sim = biped.SimLink();
app = biped.ControllerApp(sim, logDir, 'Visible', false);
% ---- how it looks (pc_controller/UI_DESIGN_SPEC.md): state before telemetry, E-STOP on its yellow band
check(app.Lbl.State.Text == "waiting for the robot" && isequal(app.Lbl.State.FontColor, app.C_NEUTRAL), "U1 before the first telemetry the state reads 'waiting for the robot' in the neutral colour (UI-ST-3)");
check(isequal(app.Btn.Estop.BackgroundColor, app.C_ESTOP) && isequal(app.Btn.Estop.Parent.BackgroundColor, app.C_ESTOP_SURROUND) && ...
      isequal(app.Btn.EstopTop.BackgroundColor, app.C_ESTOP) && isequal(app.Btn.EstopTop.Parent.BackgroundColor, app.C_ESTOP_SURROUND) && ...
      all(app.Btn.Estop.Parent.Padding == 4), "U2 both E-STOP buttons are red with white text on a 4 px yellow band (UI-SAF-2)");
cleanup = onCleanup(@() delete(app));
app.connect();
check(waitFor(@() app.Connected && app.RobotState == "LOCKED", 3), "1  connects and shows the robot LOCKED after power-up");

check(~app.Btn.Walk.Enable && ~app.Btn.Home.Enable && app.Btn.Unlock.Enable, "2a locked: Walk and Home greyed out, Unlock available");
app.send('wc');
check(waitFor(@() app.LastReply == "err w locked", 1), "2b Walk while locked is refused by the robot: 'err w locked'");
pause(0.3);
check(isequal(app.Lbl.Reply.FontColor, app.C_CAUTION) && contains(app.Lbl.Reply.Text, "err w locked") && contains(app.Lbl.Reply.Text, "refused: the robot is locked"), "U3 the refusal is shown in the caution colour with its reason in words (UI-SAF-12): " + app.Lbl.Reply.Text);
check(contains(app.Fig.Name, "simulated robot") && contains(app.Lbl.Link.Text, "simulated robot") && isequal(app.Lbl.Link.FontColor, app.C_NORMAL), "U4 the simulated robot is named in the window title and the link label (UI-SH-3)");
check(app.Lbl.State.Text == "LOCKED" && isequal(app.Lbl.State.FontColor, app.C_CAUTION) && app.Lbl.State.FontSize == 26, "U5 LOCKED is shown in the caution colour, large");

app.send('u');
check(waitFor(@() app.RobotState == "STANDING" && ~app.Locked, 1.5), "3a Unlock -> STANDING, unlocked");
check(app.Btn.Walk.Enable && app.Btn.Home.Enable && ~app.Btn.Unlock.Enable, "3b unlocked: Walk / Home available, Unlock greyed");
app.send('wc');
check(waitFor(@() app.RobotState == "WALKING", 2.5), "3c Walk -> STARTING then WALKING");
check(waitFor(@() app.LastReply == "ok w", 0.5), "3d Walk confirmed with 'ok w' (last reply: " + app.LastReply + ")");
pause(0.2); check(isequal(app.Lbl.Reply.FontColor, app.C_TEXT), "U6 an accepted command is shown in the normal text colour");
app.send('s');
check(waitFor(@() app.RobotState == "STANDING", 4), "3e Stop -> finishes the step and STANDING");

sim.setAtHome(false);
app.send('home');
sawHoming = waitFor(@() app.RobotState == "HOMING", 2);
check(sawHoming && waitFor(@() app.RobotState == "STANDING" && app.LastEvent == "home_done", 6), "3f Home -> HOMING, then STANDING with 'ev home_done'");
app.send('home');
check(waitFor(@() app.LastEvent == "home_done" && app.RobotState == "STANDING", 1), "3g Home when already home: confirmed at once");

app.send('back');
check(waitFor(@() app.LastReply == "err back not_available", 1) && ~app.Btn.Back.Visible, "3h Back up is hidden and refused (stretch goal)");

tE = tic; app.estop();
check(waitFor(@() app.RobotState == "LIMP" && app.Locked, 1) && toc(tE) < 0.5, sprintf("4a E-STOP -> LIMP and LOCKED (shown after %.2f s; the robot acts on receipt)", toc(tE)));
check(app.Btn.Reset.Enable && ~app.Btn.Walk.Enable, "4b after E-STOP only Reset / Stop / E-STOP are available");
app.send('r');
check(waitFor(@() app.RobotState == "LOCKED", 1), "4c Reset -> LOCKED in the home pose");

app.send('u'); waitFor(@() app.RobotState == "STANDING", 1.5);
app.send('wc'); waitFor(@() app.RobotState == "WALKING", 2.5);
sim.dropLink();
check(waitFor(@() ~app.Connected, 1) && sim.Locked, "5a link lost while walking: app shows NOT CONNECTED, robot stops and locks");
check(waitFor(@() app.Connected && app.RobotState == "LOCKED", 6), "5b app reconnects by itself and shows the robot LOCKED");

% keep-alive rule on the robot side (no app sending): unlocked, then silence -> locks after 3 s
sim2 = biped.SimLink(); c2 = onCleanup(@() delete(sim2)); sim2.connect(); sim2.send('u');
check(waitFor(@() ~sim2.Locked, 0.3), "5c (robot rule) unlocked by the PC");
pause(2.0); un2 = ~sim2.Locked; pause(1.5);
check(un2 && sim2.Locked, "5d (robot rule) no keep-alive for 3 s -> locks itself (still unlocked at 2.3 s, locked at 3.8 s)");
% and the app's keep-alive keeps an idle unlocked robot unlocked
app.send('u'); waitFor(@() ~app.Locked, 1.5); pause(4.0);
check(~app.Locked && ~sim.Locked, "5e the app's 1 s keep-alive keeps an idle unlocked robot unlocked for 4 s");

sim.Batt = 3.40; waitFor(@() app.Batt < 3.5, 1); pause(0.4);
check(isequal(app.Lbl.Batt.FontColor, app.C_CAUTION) && app.Lbl.Batt.FontWeight == "bold" && startsWith(app.Lbl.Batt.Text, "battery low: 3.40 V"), "8a battery 3.40 V shown as low: caution colour, bold, in words (" + app.Lbl.Batt.Text + ")");
sim.Batt = 3.30; waitFor(@() app.Batt < 3.35, 1); pause(0.4);
check(isequal(app.Lbl.Batt.FontColor, app.C_DANGER) && contains(app.Lbl.Batt.Text, "battery critical: 3.30 V, stop and charge"), "8c battery 3.30 V shown as critical: danger colour, in words (UI-ST-6)");
sim.Batt = 3.90; waitFor(@() app.Batt > 3.5, 1); pause(0.4);
check(isequal(app.Lbl.Batt.FontColor, app.C_TEXT) && startsWith(app.Lbl.Batt.Text, "battery: 3.90 V"), "8b battery 3.90 V shown normally");

sim.Mute = true; app.send('wc');
check(waitFor(@() startsWith(app.LastReply, "no reply"), 1.5), "no reply within 0.5 s is shown as 'no reply'");
sim.Mute = false;

app.send('wc'); waitFor(@() app.RobotState == "WALKING", 2.5);
sim.fall();
check(waitFor(@() app.RobotState == "FALLEN" && app.Locked && app.Btn.Reset.Enable, 1), "6  a fall shows FALLEN, LOCKED, Reset available");
app.send('r');
check(waitFor(@() app.RobotState == "LOCKED", 1), "6b Reset after the fall -> LOCKED");

% ---- tuning over Bluetooth (control constants, firmware Params.h)
app.openTuning();
okT1 = waitFor(@() numel(app.ParamNames) == 38 && any(app.ParamsStatus == ["saved" "unsaved"]) && size(app.Tune.Table.Data, 1) == 38, 3);
check(okT1 && size(app.Tune.Table.Data, 1) == 38, sprintf("T1 Tuning window reads every control constant from the robot (%d values, %d table rows, status '%s')", ...
      numel(app.ParamNames), size(app.Tune.Table.Data, 1), app.ParamsStatus));
check(abs(app.Params('kp_h') - (-0.100845)) < 1e-6, "T2 values arrive exactly (kp_h -0.100845)");
app.send('l'); waitFor(@() app.Locked, 1);
app.editParam('kp_h', -0.125); app.editParam('fall_p', 50);
check(app.Tune.Send.Enable && contains(app.Tune.Status.Text, "2 edit(s) not sent"), "T3 edits are marked 'not sent' until the robot confirms them");
app.sendChanges();
check(waitFor(@() isempty(app.Edited) && app.Params('kp_h') == -0.125 && app.Params('fall_p') == 50, 3) && sim.param("kp_h") == -0.125, ...
      sprintf("T4 Send changes -> the robot takes both values and confirms them (edited left: %d, kp_h %g, fall_p %g, robot kp_h %g)", numel(app.Edited), app.Params('kp_h'), app.Params('fall_p'), sim.param("kp_h")));
check(app.ParamsStatus == "unsaved" && contains(app.Tune.Status.Text, "CHANGED"), "T5 shown as changed-but-not-saved");
app.editParam('fall_p', 500); app.sendChanges();
check(waitFor(@() app.LastReply == "err pset out_of_range", 3) && sim.param("fall_p") == 50, "T6 out-of-range value refused by the robot, old value kept");
app.send('u'); waitFor(@() ~app.Locked, 1.5);
app.send('psave');
check(waitFor(@() app.LastReply == "err psave lock_first", 3), "T7 Save refused while unlocked ('lock first')");
app.send('l'); waitFor(@() app.Locked, 1);
app.send('psave');
check(waitFor(@() app.LastReply == "ok psave", 3) && app.ParamsStatus == "saved", "T8 Save on robot while locked -> 'ok psave', shown as saved");
sim.restart(); app.send('plist'); pause(0.5);
check(waitFor(@() app.Params('kp_h') == -0.125 && app.ParamsStatus == "saved", 3), "T9 after a power cycle the robot starts with the saved values");
app.send('pdef');
check(waitFor(@() app.Params('kp_h') == -0.100845 && app.ParamsStatus == "unsaved", 3), "T10 config.h values -> the robot's defaults, not saved");
app.send('pload');
check(waitFor(@() app.Params('kp_h') == -0.125 && app.ParamsStatus == "saved", 3), "T11 Undo to saved -> back to the saved values");
xf = fullfile(tempdir, 'biped_config_test.txt'); L = app.exportConfig(xf); txt = string(fileread(xf));
check(contains(txt, "const float PID_KP[2] = {-0.125f, 0.000486f};") && contains(txt, "const float FALL_PITCH_DEG = 50f;") && ...
      contains(txt, "const float SERVO_ZERO_US[4] = {1361, 2000, 1639, 1000};"), sprintf("T12 Export writes the config.h lines (%d lines)", numel(L)));
app.Tune.Cmd.Value = 'cal'; feval(app.Tune.CmdBtn.ButtonPushedFcn, app.Tune.CmdBtn, []);
check(waitFor(@() ~startsWith(app.LastReply, "no reply"), 1) && any(contains(string(app.Tune.Log.Value), "> cal")), "T13 calibration command box sends the command, no false 'no reply'");
% ---- wiring (which connector each joint is on) and servo centring
app.send('h'); pause(0.3); app.send('plist'); pause(0.5);
check(waitFor(@() isequal(string({app.Tune.Conn.Value}), ["C1" "C2" "C3" "C4"]), 3), "W1 wiring drop-downs show the robot's map (C1-C4)");
app.applyWiring([3 2 1 4]);
check(waitFor(@() sim.param("con_lh") == 3 && sim.param("con_rh") == 1 && isequal(string({app.Tune.Conn.Value}), ["C3" "C2" "C1" "C4"]), 3), ...
      "W2 Apply wiring: left hip -> C3, right hip -> C1 on the robot, read back into the drop-downs");
check(waitFor(@() any(contains(string(app.Tune.Log.Value), "map: left hip C3")), 2), "W3 the robot's new map is printed in the log");
check(~app.applyWiring([1 1 2 3]) && sim.param("con_lk") == 2, "W4 two joints on one connector: refused in the app, nothing sent");
app.send('pset con_lh 2');
check(waitFor(@() app.LastReply == "err pset use_map_command", 3), "W5 pset of a connector is refused (map keeps the wiring valid)");
app.send('u'); waitFor(@() ~app.Locked, 1.5);
feval(app.Tune.Center.ButtonPushedFcn, app.Tune.Center, []);
check(waitFor(@() app.RobotState == "CAL" && app.Locked && app.LastReply == "ok center", 3), "W6 Center servos -> CAL (servos at mid travel), robot locked");
feval(app.Tune.Leave.ButtonPushedFcn, app.Tune.Leave, []);
check(waitFor(@() app.RobotState == "LOCKED", 2), "W7 Leave -> back to the standing pose, LOCKED");
% ---- Motors window: one servo at a time (firmware center <joint> / sa <joint> <deg>)
app.openMotors();
check(isfield(app.Mot, 'Fig') && isvalid(app.Mot.Fig) && ~isfield(app.Tune, 'CenterJ') && waitFor(@() app.Mot.Conn(3).Text == "C1", 3), ...
      "M1 Motors window opens with one row per joint showing its connector (right hip on C1); no Center buttons left in Tuning");
feval(app.Mot.Home(3).ButtonPushedFcn, app.Mot.Home(3), []);
check(waitFor(@() app.RobotState == "CAL" && app.LastReply == "ok center" && isequal(sim.Powered, [false false true false]), 3) && ...
      waitFor(@() any(contains(string(app.Tune.Log.Value), "CENTER right hip on C1")), 2), ...
      "M2 Home Right hip -> only that servo powered at mid travel (on its mapped connector C1), the others limp");
feval(app.Mot.Home(2).ButtonPushedFcn, app.Mot.Home(2), []);
check(waitFor(@() isequal(sim.Powered, [false true true false]), 3), "M3 Home Left knee next -> right hip stays, left knee joins it");
app.setMotor(1, 30);
check(waitFor(@() sim.Powered(1) && sim.MotorDeg(1) == 30 && app.LastReply == "ok sa", 3) && app.Mot.Slider(1).Value == 30 && ...
      app.Mot.State(1).Text == "+30 deg", "M4 slider Left hip to +30 deg -> robot servo at +30, powered, shown in the row");
for d = -10:-5:-60, app.setMotor(3, d); pause(0.03); end      % a fast drag: only the newest value matters
check(waitFor(@() sim.MotorDeg(3) == -60, 2) && sim.MotorDeg(1) == 30, "M5 a fast slider drag ends at its last value (-60); other motors unchanged");
app.setMotor(4, 200);
check(waitFor(@() sim.MotorDeg(4) == 85, 2) && app.Mot.Edit(4).Value == 85, "M6 values past the travel are clamped to 85 deg");
app.send('center elbow');
check(waitFor(@() app.LastReply == "err center usage", 3), "M7 center with an unknown joint is refused");
feval(app.Mot.HomeAll.ButtonPushedFcn, app.Mot.HomeAll, []);
check(waitFor(@() all(sim.Powered) && all(sim.MotorDeg == 0), 3) && all([app.Mot.Slider.Value] == 0), "M8 Home all -> every servo at mid travel, sliders at 0");
feval(app.Mot.Leave.ButtonPushedFcn, app.Mot.Leave, []);
check(waitFor(@() app.RobotState == "LOCKED" && all(sim.Powered), 2), "M9 Leave -> every servo powered in the standing pose, LOCKED");
L = string(app.exportConfig());
check(any(L == "const uint8_t JOINT_CONNECTOR[4] = {3, 2, 1, 4};"), "W8 Export includes the wiring (JOINT_CONNECTOR)");

% ---- servo direction (Motors window: Reversed, firmware rev_* params) and the rest pose (Rest button: h + l)
check(waitFor(@() strcmp(app.Mot.Rev(4).Enable, 'on') && ~app.Mot.Rev(4).Value, 3), "D1 Reversed boxes follow the robot's rev_* values (all off)");
app.Mot.Rev(4).Value = true; feval(app.Mot.Rev(4).ValueChangedFcn, app.Mot.Rev(4), []);
check(waitFor(@() sim.param("rev_rk") == 1 && app.Params('rev_rk') == 1 && app.Mot.Rev(4).Value, 3), "D2 tick Reversed (right knee) -> robot rev_rk = 1, box stays ticked");
app.Mot.Rev(4).Value = false; feval(app.Mot.Rev(4).ValueChangedFcn, app.Mot.Rev(4), []);
check(waitFor(@() sim.param("rev_rk") == 0 && ~app.Mot.Rev(4).Value, 3), "D3 untick -> rev_rk = 0");
feval(app.Mot.Save.ButtonPushedFcn, app.Mot.Save, []);
check(waitFor(@() app.LastReply == "ok psave", 3), "D4 Motors window Save on robot -> 'ok psave'");
check(any(app.ParamNames == "rest") && any(app.ParamNames == "rp_t") && ~isempty(biped.paramInfo('rp_lh')), "D5 rest-pose values listed and described in Tuning");
app.send('u'); waitFor(@() app.RobotState == "STANDING", 2);
check(strcmp(app.Btn.Rest.Enable, 'on'), "R1 Rest is available while standing");
feval(app.Btn.Rest.ButtonPushedFcn, app.Btn.Rest, []);
check(waitFor(@() app.RobotState == "LOCKED" && app.Locked && sim.State == "HOLD", 3), "R2 Rest -> balance off, rest pose, LOCKED");
feval(app.Btn.Unlock.ButtonPushedFcn, app.Btn.Unlock, []);
check(waitFor(@() app.RobotState == "STANDING" && ~app.Locked, 3), "R3 Unlock after Rest -> standing (balancing) again");
app.send('l'); waitFor(@() app.Locked, 2);

% ---- Servo zeros tab: which pulse is "straight down", and the file for the next firmware upload
check(isvalid(app.Tabs.Drive) && isvalid(app.Tabs.Tests) && isvalid(app.Tabs.Zeros) && strcmp(app.Btn.EstopTop.Enable, 'on'), "Z1 main window has the tabs Drive, Tests, Servo zeros and an E-STOP on every tab");
app.readZeros();
check(waitFor(@() isequal(app.zeros4(), [1361 2000 1639 1000]) && app.Zer.Now(1).Text == "1361 us", 4), "Z2 Read from robot shows the robot's four zeros");
check(numel(app.ZeroCfg) == 4 && all(app.ZeroCfg > 600 & app.ZeroCfg < 2400) && isequal(abs(app.ServoDir), [1 1 1 1]), ...
      sprintf("Z3 zeros and servo directions read from the firmware's config.h ({%d, %d, %d, %d}, dir {%d, %d, %d, %d})", app.ZeroCfg, app.ServoDir));
app.send("pset start_r 0"); pause(0.3);   % Z4-Z6 are the left-foot-ahead stand (test_walkseq W26-W27 cover both stands)
app.legStraight("L");
check(waitFor(@() sim.State == "CAL" && isequal(sim.CalQ, [0 0 -15 0]) && app.RobotState == "CAL", 4), "Z4 Left leg straight -> calibration pose, left hip and knee at 0, right thigh 15 deg back");
app.legStraight("R");
check(waitFor(@() isequal(sim.CalQ, [15 0 0 0]), 4), "Z5 Right leg straight -> right hip and knee at 0, left thigh 15 deg forward");
pause(1.5); app.send('q 0 5');   % after the last queued q of Z5 (legStraight sends one command per 0.25 s)
check(waitFor(@() app.LastReply == "err q tabs", 2) && isequal(sim.CalQ, [15 0 0 0]), "Z6 (robot rule) hips closer than 15 deg are refused: 'err q tabs'");
z0 = 1361; d1 = app.jointDir(1);
app.nudgeZero(1, 1); app.nudgeZero(1, 1);          % two clicks before the robot's first answer
want = round(round(z0 + d1*app.US_PER_DEG) + d1*app.US_PER_DEG);
check(waitFor(@() sim.param("zero0") == want && app.Params('zero0') == want, 3), sprintf("Z7 two quick 'forward 1 deg' clicks add up (left hip zero %d -> %d us)", z0, want));
feval(app.Zer.Nudge(2, 2).ButtonPushedFcn, app.Zer.Nudge(2, 2), []);
check(waitFor(@() sim.param("zero1") == round(2000 - app.jointDir(2)*0.2*app.US_PER_DEG), 3), "Z8 the 'back 0.2 deg' button of the left knee changes its zero by 2 us the right way");
app.setZero(4, 5000);
check(waitFor(@() sim.param("zero3") == 2400, 3), "Z9 a typed zero is clamped to the servo's range (2400 us)");
app.setZero(4, 1000); waitFor(@() sim.param("zero3") == 1000, 3);
zf = fullfile(tempdir, 'biped_zeros_test.txt'); if isfile(zf), delete(zf); end
ztxt = app.saveZerosForFirmware(zf);
zline = sprintf('const float SERVO_ZERO_US[4] = {%d, %d, 1639, 1000};', want, sim.param("zero1"));
check(isfile(zf) && contains(fileread(zf), zline) && contains(ztxt, "left hip") && any(contains(string(app.Zer.Out.Value), zline)), "Z10 Save for firmware writes the config.h line (" + zline + ") with the change per joint");
app.zerosToConfig();
check(waitFor(@() isequal(arrayfun(@(k) sim.param("zero" + (k - 1)), 1:4), round(app.ZeroCfg)), 4), "Z11 Back to config.h -> the robot's zeros equal the firmware's");
feval(app.Zer.Leave.ButtonPushedFcn, app.Zer.Leave, []);
check(waitFor(@() app.RobotState == "LOCKED" && sim.State == "HOLD", 3), "Z12 Rest pose leaves the calibration pose, LOCKED");

% ---- Tests tab: the list, the quick checks, and running an external script with the app disconnected
T = app.Tests; tdir = fullfile(root, 'tests');
check(numel(T) >= 12 && all(arrayfun(@(t) isfile(fullfile(tdir, t.script)), T)) && numel(app.Tst.List.Items) == numel(T), ...
      sprintf("X1 the Tests tab lists %d tests and every script exists", numel(T)));
app.Tst.List.Value = 2; feval(app.Tst.List.ValueChangedFcn, app.Tst.List, []);
check(app.Tst.Args.Value == T(2).args && any(contains(string(app.Tst.About.Value), "SET-UP")), "X2 picking a test shows its set-up, what happens and its options");
check(~app.runTest(1) && ~app.TestRunning && contains(app.LastReply, "real robot"), "X3 with the simulated robot a test is refused ('needs the real robot')");
app.quick('wig s');
check(waitFor(@() sim.Settles == 1 && app.LastReply == "ok wig", 3), "X4 quick check 'Settle (standing)' sends wig s; the robot does the move");
app.quick('wig auto 0');
check(waitFor(@() sim.ShakeAuto == 0, 3), "X5 quick check 'Auto settle off' -> level 0 on the robot");
app.quick('wig auto 5'); waitFor(@() sim.ShakeAuto == 5, 3);
okX = app.runExternal("runner check", 'py -3 -u -c "import time; print(123456, flush=True); time.sleep(2.5); print(654321)"');
check(okX && app.TestRunning && ~app.Connected && strcmp(app.Tst.Run.Enable, 'off') && strcmp(app.Tst.Stop.Enable, 'on'), "X6 a running test: the app is disconnected, Run greyed out, Stop available");
check(waitFor(@() contains(app.TestOutput, "123456") && app.TestRunning, 3), "X7 the test's output appears while it runs");
check(waitFor(@() ~app.TestRunning && app.TestExit == 0 && contains(app.TestOutput, "654321") && app.Connected, 12) && any(contains(string(app.Tst.Out.Value), "654321")), ...
      "X8 when the test ends: exit code 0, full output shown, the app connected again");
app.runExternal("stop check", 'py -3 -u -c "import time; print(111, flush=True); time.sleep(60)"');
waitFor(@() contains(app.TestOutput, "111"), 4);
tS = tic; app.stopTest();
check(waitFor(@() ~app.TestRunning && app.Connected && sim.State == "LIMP", 10) && toc(tS) < 14 && contains(app.Tst.Status.Text, "STOPPED"), ...
      sprintf("X9 Stop + E-STOP: the script is stopped, the app reconnects and the robot goes LIMP (%.1f s)", toc(tS)));
app.send('r'); waitFor(@() app.RobotState == "LOCKED", 3);

% ---- firmware update over Bluetooth (firmware Ota.h, simulated robot)
binOk = fakeProgram(110000, fullfile(tempdir, 'biped_fw_ok.bin'), hex2dec('20008000'), hex2dec('2000') + hex2dec('1a5'));
app.send('ver');
check(waitFor(@() startsWith(app.FwVersion, "ver biped_walker_pid 116996 12345678"), 2), "F1 ver: the robot reports its program (name, size, CRC, build)");
app.send('u'); waitFor(@() ~app.Locked, 1.5);
check(app.otaCmd('ota begin 100 1000 0 0', 2) == "err ota lock_first", "F2 an update is refused while the robot is unlocked");
app.send('l'); waitFor(@() app.Locked, 1);
info = app.updateFirmware(binOk);
fw = split(app.FwVersion);
check(info.ok && sim.Updates == 1 && sim.FwSize == 110000 && numel(fw) >= 4 && fw(3) == "110000", ...
      sprintf("F3 update installs the program, the robot restarts and reports it (%s; %.0f s, %d -> %d bytes)", app.FwVersion, info.seconds, info.bytes, info.packed));
check(app.Connected && app.Locked && sim.param("kp_h") == -0.125, "F4 after the update: reconnected, LOCKED, saved control constants kept");
% refusals: the robot keeps its program
raw = readBytes(binOk); pk = biped.lzssPack(raw); cc = biped.crc32(pk); rc = biped.crc32(raw);
beginLine = @(p, r) sprintf('ota begin %x %x %08x %08x', numel(p), numel(r), biped.crc32(p), biped.crc32(r));
bad = pk; bad(500) = bitxor(bad(500), 1);
check(otaTry(app, sim, bad, sprintf('ota begin %x %x %08x %08x', numel(pk), numel(raw), cc, rc)) == "err ota bad_crc" && sim.Updates == 1, ...
      "F5 a corrupted transfer is rejected (bad_crc); the old program keeps running");
check(otaTry(app, sim, pk, sprintf('ota begin %x %x %08x %08x', numel(pk), 230000, cc, rc)) == "err ota too_big", "F6 a program too big for the update area is refused (too_big)");
r2 = readBytes(fakeProgram(20000, fullfile(tempdir, 'biped_fw_bad.bin'), 0, 0)); p2 = biped.lzssPack(r2);
check(otaTry(app, sim, p2, beginLine(p2, r2)) == "err ota not_a_program", "F7 a file that is not a program (bad vector table) is rejected (not_a_program)");
% piece 128..255 never arrives: the robot sees offset 256 when it expects 128
r3 = otaTry(app, sim, [], sprintf('ota begin %x %x %08x %08x', numel(pk), numel(raw), cc, rc), {pk(1:128), 0; pk(257:384), 256});
check(r3 == "err ota gap" && sim.Updates == 1, sprintf("F8 a missing piece is detected (%s); nothing is installed", r3));delete(app.Tune.Fig);

% the E-STOP button must be fully on screen (inside the window)
drawnow; pe = getpixelposition(app.Btn.Estop, true); pf = app.Fig.Position;
check(pe(2) >= 0 && pe(2) + pe(4) <= pf(4) && pe(1) + pe(3) <= pf(3) && pe(4) >= 40, ...
      sprintf("E-STOP button fully visible (%.0f x %.0f px at y %.0f in a %.0f px window)", pe(3), pe(4), pe(2), pf(4)));

% key bindings
app.send('u'); waitFor(@() app.RobotState == "STANDING", 1.5);
feval(app.Fig.WindowKeyPressFcn, app.Fig, struct('Key', 'escape'));
check(waitFor(@() app.RobotState == "LIMP", 1), "keys: Esc = E-STOP");

logf = app.LogFile; delete(app); clear cleanup
txt = fileread(logf); nl = numel(strfind(txt, newline));
check(nl > 100 && contains(txt, ',tx,') && contains(txt, ',rx,') && ~isempty(regexp(txt, ',rx,"T[A-Z][01],', 'once')), sprintf("7  session log written (%d lines: commands, replies, telemetry)", nl));

% real Bluetooth link without a robot / radio: must fail cleanly, not crash
app3 = biped.ControllerApp(biped.BleLink(), logDir, 'Visible', false); c3 = onCleanup(@() delete(app3));
app3.connect();
check(~app3.Connected, "real BLE link with no robot / radio: reports 'not connected' cleanly");

delete(sim2); clear c2 c3
ok = nFail == 0;
res(end+1) = sprintf("%d checks, %d failed", numel(res), nFail);
fprintf('%s\n', res(end));
fid = fopen(fullfile(here, 'test_results.txt'), 'w'); fprintf(fid, '%s\n', res); fclose(fid);
end

function f = fakeProgram(n, file, sp, rv)
% a "compiled sketch" for the update tests: vector table (stack pointer, reset handler) + varied content
b = uint8(mod(floor((0:n-1).^1.3), 251)); b(1:8) = typecast(uint32([sp rv]), 'uint8');
fid = fopen(file, 'w'); fwrite(fid, b); fclose(fid); f = file;
end
function b = readBytes(file)
fid = fopen(file, 'r'); b = fread(fid, inf, '*uint8')'; fclose(fid);
end
function r = otaTry(app, sim, bytes, beginLine, pieces)
% begin, send the data (or the given {data, offset} pieces) straight to the simulated robot, end; returns the reply
r = app.otaCmd(beginLine, 2);
if r ~= "ok ota", return, end
if nargin < 5, pieces = {}; for o = 0:128:numel(bytes)-1, pieces(end+1, :) = {bytes(o+1:min(end, o+128)), o}; end, end %#ok<AGROW>
for k = 1:size(pieces, 1), sim.writeData([typecast(uint32(pieces{k, 2}), 'uint8') pieces{k, 1}]); end
r = app.otaCmd('ota end', 3);
end
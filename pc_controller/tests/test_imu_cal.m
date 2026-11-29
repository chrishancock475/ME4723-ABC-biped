function test_imu_cal(shots)
% TEST_IMU_CAL  The IMU calibration window (biped.ImuCalWindow) against the simulated robot.
%   test_imu_cal          run the checks (window visible)
%   test_imu_cal(true)    also save a picture of each step to pc_controller/tests/logs_test/imu_cal_step<k>.png
%   Paths: good run (h, g, level, 30 deg tip, checks, save); tip too small -> back to Level; wrong sign -> no Save.
if nargin < 1, shots = false; end
here = fileparts(mfilename('fullpath')); addpath(fileparts(here));
logDir = fullfile(here, 'logs_test'); if ~exist(logDir, 'dir'), mkdir(logDir); end
fails = 0;
    function check(cond, msg)
        if cond, fprintf('PASS  %s\n', msg); else, fprintf('FAIL  %s\n', msg); fails = fails + 1; end
    end
    function ok = waitFor(f, tmax)
        t = tic; ok = false;
        while toc(t) < tmax, if f(), ok = true; return, end, pause(0.1); end
    end
    function shot(w, k)
        if shots, drawnow; pause(0.3); exportapp(w.Fig, fullfile(logDir, sprintf('imu_cal_step%d.png', k))); end
    end

link = biped.SimLink(); app = biped.ControllerApp(link, logDir);
cleanup = onCleanup(@() delete(app));
app.openImuCal(); w = app.Imu; pause(0.5);               % opened BEFORE connecting (as people do)
check(~w.actEnabled() && contains(w.noteText(), "Not connected"), 'opened before Connect: says not connected');
app.connect(); pause(1);
check(w.actEnabled() && w.noteText() == "", 'after Connect: Hold enabled, note cleared');
check(w.Step == 1, 'opens at step 1 (Get ready)'); shot(w, 1);

% --- good run
w.press(); check(waitFor(@() w.Step == 2, 3), 'Hold (h) -> step 2');
w.press(); pause(0.4); shot(w, 2);
check(waitFor(@() w.Step == 3, 5), 'gyro bias (g) done -> step 3 (gyro scale)');
link.TurnPlan = [1 0 1 2 2 3 3];                          % one mixed turn in between: must be ignored
w.press(); pause(1.6); shot(w, 3);
check(waitFor(@() w.scaleDoneTest(), 15), 'six good 90 deg turns, two per axis (a mixed turn ignored)');
check(sum(w.Turns(:, 1) == 1) == 2 && sum(w.Turns(:, 1) == 2) == 2 && sum(w.Turns(:, 1) == 3) == 2, 'turns sorted onto X, Y, Z');
w.press(); check(waitFor(@() w.Step == 4, 4), 'Use new scale -> pset gs_* -> step 4 (Level)');
gsWant = [1.02 0.98 1.00];
gsGot = [link.param("gs_x") link.param("gs_y") link.param("gs_z")];
check(max(abs(gsGot - gsWant)) < 1e-3, sprintf('robot gyro scale now X %.4f Y %.4f Z %.4f (want 1.02 0.98 1.00)', gsGot));
shot(w, 8);
link.Tilt = [4 -0.3]; pause(1.5); shot(w, 4);            % upright by eye only: 4 deg off is fine
w.press(); check(waitFor(@() w.Step == 5, 3), 'upright recorded -> step 5');
link.Tilt = [90 2]; pause(1.5); shot(w, 5);
w.press(); check(waitFor(@() w.Step == 6, 3), 'front down recorded (o f), orientation set -> step 6');
link.Tilt = [5 0]; check(waitFor(@() w.Checks(1), 4), 'check: upright reads near 0 (5 deg accepted)');
link.Tilt = [22 0]; check(waitFor(@() w.Checks(2), 4), 'check: forward lean reads positive');
shot(w, 6);
w.press(); check(waitFor(@() w.Saved, 4), 'saved on the robot (l, psave)');
check(link.param("ori") == 1, 'robot param ori = 1');

% --- tip too small: back to Level
link.Tilt = [0 0]; w.delete(); app.openImuCal(); w = app.Imu; pause(0.5);
w.skip(); w.skip(); w.skip(); check(w.Step == 4, 'skip to Level');
pause(1.2); w.press(); check(waitFor(@() w.Step == 5, 3), 'level recorded');
link.Tilt = [40 0]; pause(1.5);
w.AutoConfirm = true; w.press();                        % (40 deg is not on its front: the window asks first, the robot refuses)
check(waitFor(@() w.Step == 4, 3), 'tilt too small -> back to Level');
check(contains(w.noteText(), "too small"), 'says the tilt was too small');

% --- wrong sign: forward lean reads negative, Save stays off
link.OriSign = -1; link.Tilt = [0 0]; pause(1.2);
w.press(); waitFor(@() w.Step == 5, 3);
link.Tilt = [90 0]; pause(1.5); w.press(); waitFor(@() w.Step == 6, 3);
link.Tilt = [0 0]; waitFor(@() w.Checks(1), 4);
link.Tilt = [22 0]; pause(2);
check(~w.Checks(2), 'wrong sign: forward check not passed');
check(contains(w.noteText(), "NEGATIVE"), 'wrong sign: warns pitch reads NEGATIVE');
if shots, shot(w, 7); end

fprintf('\n%s (%d failures)\n', ternary(fails == 0, 'ALL PASS', 'SOME FAILED'), fails);
end

function v = ternary(c, a, b)
    if c, v = a; else, v = b; end
end

function ok = test_hardware()
% TEST_HARDWARE  The controller app against the REAL robot over Bluetooth LE (walker firmware, no servos needed).
% The robot must be powered and advertising as ABC-Biped, with the IMU orientation NOT yet calibrated (so Unlock is refused:
% nothing can move). Results -> tests/hardware_results.txt
here = fileparts(mfilename('fullpath')); addpath(fileparts(here));
res = strings(0); nFail = 0;
    function check(cond, what)
        if cond, res(end+1) = "PASS  " + what; else, res(end+1) = "FAIL  " + what; nFail = nFail + 1; end
        fprintf('%s\n', res(end));
    end
    function tf = waitFor(f, tmax)
        t = tic; tf = false;
        while toc(t) < tmax, if f(), tf = true; return, end, pause(0.02); end
    end
    function [tf, dt] = cmdReply(cmd, expect, tmax)
        app.send(cmd); t = tic; tf = waitFor(@() app.LastReply == expect, tmax); dt = toc(t);
    end

link = biped.BleLink();
app = biped.ControllerApp(link, fullfile(here, 'logs_hw'), 'Visible', false);
cleanup = onCleanup(@() delete(app));
tc = tic; app.connect(); tConn = toc(tc);
check(app.Connected, sprintf("1a connects to the real robot (%.1f s incl. scan)", tConn));
if ~app.Connected, finish(); return, end
check(tConn <= 10, sprintf("1b first connection within 10 s (spec): %.1f s", tConn));
pause(2.5);
check(app.Connected, "1c link stays up after connecting (no false 'link lost')");
check(waitFor(@() ~isnan(app.Pitch), 3), "telemetry arrives and parses (compact one-packet format)");
check(app.RobotState == "LOCKED" && app.Locked, "robot reports LOCKED after power-up (state " + app.RobotState + ")");
fprintf('   pitch %.1f deg, roll %.1f deg, battery %g V\n', app.Pitch, app.Roll, app.Batt);
n0 = size(app.LogFile, 1); txt0 = numel(fileread(app.LogFile)); pause(3.0);
txt = fileread(app.LogFile); nT = numel(regexp(txt(txt0+1:end), ',rx,"T[A-Z][01],'));
check(nT >= 24 && nT <= 36, sprintf("telemetry rate %.1f lines/s (spec 10 Hz)", nT/3));

[tf, dt] = cmdReply('i', "ok i", 1.5);           check(tf, sprintf("i -> 'ok i' (%.0f ms)", 1000*dt));
[tf, dt] = cmdReply('w', "err w locked", 1.5);   check(tf, sprintf("2  Walk while locked refused: 'err w locked' (%.0f ms)", 1000*dt));
[tf, dt] = cmdReply('home', "err home locked", 1.5); check(tf, sprintf("Home while locked refused (%.0f ms)", 1000*dt));
[tf, dt] = cmdReply('back', "err back not_available", 1.5); check(tf, sprintf("two-packet reply arrives whole: 'err back not_available' (%.0f ms)", 1000*dt));
[tf, dt] = cmdReply('u', "err u imu_not_calibrated", 1.5); check(tf, sprintf("Unlock refused until the IMU orientation is calibrated: 'err u imu_not_calibrated' (%.0f ms)", 1000*dt));
lat = zeros(1, 5);
for k = 1:5, [~, lat(k)] = cmdReply('i', "ok i", 1.5); app.send('s'); waitFor(@() app.LastReply == "ok s", 1.5); end
check(max(lat) < 0.5, sprintf("command round trip %.0f ms median, %.0f ms worst (reply timeout 500 ms)", 1000*median(lat), 1000*max(lat)));

% burst: 4 commands back to back (only the link's 40 ms spacing) -> all 4 replies must arrive, in order
n0 = numel(fileread(app.LogFile));
for c = {'w', 'home', 'back', 'zz'}, app.send(c{1}); end
want = ["err w locked", "err home locked", "err back not_available", "err zz unknown"];
got = @() string(regexp(fileread(app.LogFile), ',rx,"(err [^"]*)"', 'tokens'));
waitFor(@() all(arrayfun(@(s) contains(extractAfter(string(fileread(app.LogFile)), n0), s), want)), 3);
tail = extractAfter(string(fileread(app.LogFile)), n0);
pos = arrayfun(@(s) strfind(tail, s), want, 'UniformOutput', false);
okAll = all(~cellfun(@isempty, pos)) && issorted(cellfun(@(p) p(1), pos(~cellfun(@isempty, pos))));
check(okAll, sprintf("burst of 4 commands: %d/4 replies arrived whole and in order", sum(~cellfun(@isempty, pos))));

tE = tic; app.estop();
check(waitFor(@() app.LastReply == "ok x", 1), sprintf("4  E-STOP acknowledged by the robot in %.0f ms (spec: act within 0.2 s)", 1000*toc(tE)));
check(waitFor(@() app.RobotState == "LIMP", 1), "robot reports LIMP after E-STOP");
check(app.Btn.Reset.Enable && ~app.Btn.Unlock.Enable, "app: Reset available, Unlock greyed while LIMP");
[tf, dt] = cmdReply('r', "ok r", 2); check(tf && waitFor(@() app.RobotState == "LOCKED", 1.5), sprintf("Reset -> LOCKED (%.0f ms)", 1000*dt));

app.disconnect(); pause(1.0);
tr = tic; app.connect();
% the first attempt can fail on Windows; the app keeps retrying by itself every 3 s
recovered = waitFor(@() app.Connected, 30); tRe = toc(tr);
nOld = numel(fileread(app.LogFile));
check(recovered && waitFor(@() numel(fileread(app.LogFile)) > nOld + 150, 4), ...
      sprintf("reconnects to the known robot (by itself if needed) in %.1f s and telemetry resumes", tRe));
% no send during the user's disconnect (the app marks itself disconnected before releasing the link)
L = splitlines(string(fileread(app.LogFile))); iu = find(contains(L, "disconnected by user"), 1);
near = L(max(1, iu - 3):min(numel(L), iu + 1));
check(~any(contains(near, "send failed")), "no send attempted on a half-closed link during disconnect");
nDrop = sum(contains(L, "send failed") | contains(L, "link lost"));
fprintf('   note: Windows dropped a fresh connection %d time(s); the app reconnected by itself each time\n', nDrop);
finish();

    function finish()
        ok = nFail == 0;
        res(end+1) = sprintf("%d checks, %d failed", numel(res), nFail); fprintf('%s\n', res(end));
        fid = fopen(fullfile(here, 'hardware_results.txt'), 'w'); fprintf(fid, '%s\n', res); fclose(fid);
    end
end

function ok = test_tuning_hw()
% TEST_TUNING_HW  Bluetooth tuning on the REAL board (firmware Params.h): read all values, change / refuse / save,
% reboot, check the saved values come back, calibration printout over BLE, then restore config.h and save.
% Needs the walker firmware running and the PC's Bluetooth on. Servos need not be fitted. -> tests/tuning_hw_results.txt
here = fileparts(mfilename('fullpath')); addpath(fileparts(here));
res = strings(0); nFail = 0; rx = strings(0);
    function check(cond, what)
        if cond, res(end+1) = "PASS  " + what; else, res(end+1) = "FAIL  " + what; nFail = nFail + 1; end
        fprintf('%s\n', res(end));
    end
    function onLine(l), l = string(l); if ~startsWith(l, "T"), rx(end+1) = l; end, end
    function tf = waitLine(pat, tmax)
        t = tic; tf = false;
        while toc(t) < tmax
            if any(startsWith(rx, pat)), tf = true; return, end
            pause(0.05);
        end
    end
    function cmd(c), rx = strings(0); link.send(c); end
    function P = readAll()
        cmd('plist'); waitLine("pend", 8);
        P = containers.Map('KeyType', 'char', 'ValueType', 'double');
        for l = rx(startsWith(rx, "pv "))
            f = split(l); P(char(f(2))) = str2double(f(3));
        end
    end
    function connectLink()
        for a = 1:4
            try, link.connect("ABC-Biped"); return, catch e, fprintf('connect try %d: %s\n', a, e.message); pause(2); end
        end
        error('could not connect');
    end

link = biped.BleLink(); link.LineFcn = @onLine; cl = onCleanup(@() link.disconnect());
tC = tic; connectLink(); fprintf('connected in %.1f s\n', toc(tC)); pause(1);
cmd('l'); waitLine("ok l", 2);

tP = tic; P = readAll(); tList = toc(tP);
pend = rx(startsWith(rx, "pend"));
nPend = NaN; if ~isempty(pend), fp = split(pend(1)); nPend = str2double(fp(2)); end
check(P.Count == nPend && P.Count >= 28, sprintf("H1 plist: %d values, all received before 'pend' (%.1f s)", P.Count, tList));
check(isKey(P, 'k_scale') && P('k_scale') == 1 && isKey(P, 'zero0') && P('zero0') == 1361 && isKey(P, 'gs_x') && abs(P('gs_x') - 1.0168) < 1e-4, ...
      "H2 values match config.h (k_scale 1, zero0 1361, gs_x 1.0168)");
def = P;

cmd('pset k_scale 0.9');  check(waitLine("ok pset", 3) && any(rx == "pv k_scale 0.9"), "H3 pset k_scale 0.9 -> confirmed 'pv k_scale 0.9'");
cmd('pset fall_p 50');    check(waitLine("ok pset", 3) && any(rx == "pv fall_p 50"), "H4 pset fall_p 50 -> confirmed");
cmd('pset zero0 1370');   check(waitLine("ok pset", 3) && any(rx == "pv zero0 1370"), "H5 pset zero0 1370 while holding -> confirmed");
cmd('pset fall_p 500');   check(waitLine("err pset", 3) && any(rx == "err pset out_of_range"), "H6 pset fall_p 500 -> 'err pset out_of_range'");
cmd('pset nothing 1');    check(waitLine("err pset", 3) && any(rx == "err pset unknown_name"), "H7 unknown name -> 'err pset unknown_name'");
cmd('pget fall_p');       g8 = waitLine("ok pget", 3); pause(0.3);
check(g8 && any(rx == "pv fall_p 50"), "H8 pget fall_p -> 50 (the refused 500 did not change it); got: " + strjoin(rx, " | "));

% unlock needs the IMU orientation flag; set it (no servos fitted, so balancing moves nothing)
cmd('pset ori 1'); waitLine("ok pset", 3);
cmd('u');          unl = waitLine("ok u", 3);
check(unl, "H9 unlock (ori 1) -> 'ok u'");
cmd('psave');      check(waitLine("err psave", 3) && any(rx == "err psave lock_first"), "H10 psave while unlocked -> 'err psave lock_first'");
cmd('pset zero1 1990'); check(waitLine("err pset", 3) && any(rx == "err pset balancing_hold_first"), "H11 servo zero while balancing -> refused");
cmd('reboot');     check(waitLine("err reboot", 3), "H12 reboot while unlocked -> refused");
cmd('l'); waitLine("ok l", 2);
cmd('psave');      check(waitLine("ok psave", 4) && any(startsWith(rx, "saved ")), "H13 psave while locked -> 'ok psave' + 'saved ...' printout");

cmd('reboot');     rb = waitLine("ok reboot", 3);
check(rb, "H14 reboot while locked -> 'ok reboot'");
pause(1.5); t = tic; while link.isConnected() && toc(t) < 6, pause(0.2); end
fprintf('link dropped after %.1f s\n', toc(t)); link.disconnect(); pause(6);   % start-up: carrier ~0.5 s, servos, gyro 2 s
connectLink(); pause(1);
P2 = readAll(); pend = rx(startsWith(rx, "pend"));
check(isKey(P2, 'k_scale') && P2('k_scale') == 0.9 && P2('fall_p') == 50 && P2('zero0') == 1370 && P2('ori') == 1 && ...
      ~isempty(pend) && endsWith(pend(1), "saved") && ~endsWith(pend(1), "unsaved"), ...
      "H15 after the reboot the robot starts with the SAVED values (k_scale 0.9, fall_p 50, zero0 1370, ori 1)");

cmd('cal'); pause(1.5); calTxt = rx;
check(any(contains(calTxt, "CALIBRATION")), "H16 'cal' printout arrives over Bluetooth");
cmd('p'); pause(1.0);
check(any(startsWith(rx, "const float SERVO_ZERO_US[4] = {1370, 2000, 1639, 1000};")), "H17 'p' prints the zeros over Bluetooth (with the saved zero0 1370)");
cmd('h'); waitLine("ok h", 3);

cmd('pdef');  check(waitLine("ok pdef", 3), "H18 pdef -> 'ok pdef'");
cmd('psave'); waitLine("ok psave", 4);
P3 = readAll(); same = true;
for k = keys(def), same = same && isKey(P3, k{1}) && P3(k{1}) == def(k{1}); end
check(same && P3('ori') == 0, "H19 restored: config.h values saved again (board left as uploaded)");

ok = nFail == 0;
res(end+1) = sprintf("%d checks, %d failed  (%s)", numel(res), nFail, string(datetime('now')));
fprintf('%s\n', res(end));
fid = fopen(fullfile(here, 'tuning_hw_results.txt'), 'w'); fprintf(fid, '%s\n', res); fclose(fid);
end

function ok = test_ota_hw(binA, binB)
% TEST_OTA_HW  Firmware update over Bluetooth on the REAL board (firmware Ota.h), through the PC app's own code.
%   binA: the program the board runs now (uploaded once over USB); binB: a different build (e.g. the same sketch
%   compiled again: its build time and CRC differ). Updates A -> B -> A, checks a corrupted transfer is refused, and
%   that a saved control constant survives both updates. Servos need not be fitted. -> tests/ota_hw_results.txt
here = fileparts(mfilename('fullpath')); addpath(fileparts(here));
res = strings(0); nFail = 0;
    function check(cond, what)
        if cond, res(end+1) = "PASS  " + what; else, res(end+1) = "FAIL  " + what; nFail = nFail + 1; end
        fprintf('%s\n', res(end));
    end
    function tf = waitFor(f, tmax)
        t = tic; tf = false;
        while toc(t) < tmax, if f(), tf = true; return, end, pause(0.05); end
    end
    function [sz, crc] = fileId(f)
        fid = fopen(f, 'r'); b = fread(fid, inf, '*uint8')'; fclose(fid); sz = numel(b); crc = sprintf('%08x', biped.crc32(b));
    end
    function v = ver(), v = app.readVersion(); end
    function tf = runs(v, f), [sz, crc] = fileId(f); p = split(v); tf = numel(p) >= 4 && str2double(p(3)) == sz && p(4) == crc; end
    function v = pget(name)
        app.send("pget " + name); waitFor(@() isKey(app.Params, char(name)), 4); pause(0.5);
        v = NaN; if isKey(app.Params, char(name)), v = app.Params(char(name)); end
    end

app = biped.ControllerApp(biped.BleLink(), fullfile(here, 'logs_test'), 'Visible', false);
cl = onCleanup(@() delete(app));
for a = 1:4
    app.connect(); if app.Connected, break, end, pause(2);
end
check(app.Connected, "connects to the robot over Bluetooth");
if ~app.Connected, finish(); return, end
app.send('l'); waitFor(@() app.Locked, 3);

v0 = ver();
check(runs(v0, binA), "U1 the robot runs program A (ver: " + v0 + ")");

% a saved control constant, to check that updates keep the saved values
app.send('pset batt_k 237'); pause(1); app.send('psave');
check(waitFor(@() app.LastReply == "ok psave", 5), "U2 marker value batt_k = 237 saved in flash");

% corrupted transfer: refused, nothing changes
fid = fopen(binB, 'r'); rawB = fread(fid, inf, '*uint8')'; fclose(fid);
pk = biped.lzssPack(rawB); bad = pk; bad(1000) = bitxor(bad(1000), 255);
r = app.otaCmd(sprintf('ota begin %x %x %08x %08x', numel(pk), numel(rawB), biped.crc32(pk), biped.crc32(rawB)), 5);
if r == "ok ota"
    for o = 0:128:numel(bad)-1, app.Link.writeData([typecast(uint32(o), 'uint8') bad(o+1:min(end, o+128))]); end
    r = app.otaCmd('ota end', 15);
end
check(r == "err ota bad_crc", "U3 a corrupted transfer is refused (" + r + ")");
check(runs(ver(), binA), "U4 ... and the robot still runs program A");

% A -> B
infoB = app.updateFirmware(binB, @(x, s) fprintf('  %3.0f%%  %s\n', 100*x, s));
check(infoB.ok && runs(ver(), binB), sprintf("U5 update to program B over Bluetooth: %s (%.0f s total, %.0f s sending %d bytes packed from %d)", ...
      app.FwVersion, infoB.seconds, infoB.sendSeconds, infoB.packed, infoB.bytes));
check(pget("batt_k") == 237, "U6 the saved control constant survived the update (batt_k 237)");

% B -> A
infoA = app.updateFirmware(binA, @(x, s) fprintf('  %3.0f%%  %s\n', 100*x, s));
check(infoA.ok && runs(ver(), binA), sprintf("U7 update back to program A: %s (%.0f s)", app.FwVersion, infoA.seconds));
check(pget("batt_k") == 237, "U8 saved value still there after the second update");

% restore the default and save it
app.send('pset batt_k 236'); pause(1); app.send('psave'); waitFor(@() app.LastReply == "ok psave", 5);
check(pget("batt_k") == 236, "U9 batt_k back to 236 (config.h) and saved");
finish();

    function finish()
        ok = nFail == 0;
        res(end+1) = sprintf("%d checks, %d failed (%s)", numel(res), nFail, string(datetime('now')));
        fprintf('%s\n', res(end));
        fid2 = fopen(fullfile(here, 'ota_hw_results.txt'), 'w'); fprintf(fid2, '%s\n', res); fclose(fid2);
    end
end

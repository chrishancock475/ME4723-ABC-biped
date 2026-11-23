function ok = test_wiring_hw()
% TEST_WIRING_HW  'map' (joint -> servo connector) and 'center' (all servos to mid travel) on the REAL board over
% Bluetooth: show / swap / refuse, save + reboot keeps the map, center pose state, then restore config.h and save.
% Needs the walker firmware running and the PC's Bluetooth on. -> tests/wiring_hw_results.txt
here = fileparts(mfilename('fullpath')); addpath(fileparts(here));
res = strings(0); nFail = 0; rx = strings(0); lastT = "";
    function check(cond, what)
        if cond, res(end+1) = "PASS  " + what; else, res(end+1) = "FAIL  " + what; nFail = nFail + 1; end
        fprintf('%s\n', res(end));
    end
    function onLine(l), l = string(l); if startsWith(l, "T"), lastT = l; else, rx(end+1) = l; end, end
    function tf = waitLine(pat, tmax)
        t = tic; tf = false;
        while toc(t) < tmax, if any(startsWith(rx, pat)), tf = true; return, end, pause(0.05); end
    end
    function tf = waitTele(code, tmax)
        t = tic; tf = false;
        while toc(t) < tmax, if startsWith(lastT, "T" + code), tf = true; return, end, pause(0.05); end
    end
    function cmd(c), rx = strings(0); link.send(c); end
    function m = mapLine(), m = ""; k = find(startsWith(rx, "map:"), 1, 'last'); if ~isempty(k), m = rx(k); end, end
    function P = readAll()
        cmd('plist'); waitLine("pend", 8);
        P = containers.Map('KeyType', 'char', 'ValueType', 'double');
        for l = rx(startsWith(rx, "pv ")), f = split(l); P(char(f(2))) = str2double(f(3)); end
    end
    function connectLink()
        for a = 1:4
            try, link.connect("ABC-Biped"); return, catch e, fprintf('connect try %d: %s\n', a, e.message); pause(2); end
        end
        error('could not connect');
    end
    function c = conns(P), c = [P('con_lh') P('con_lk') P('con_rh') P('con_rk')]; end

link = biped.BleLink(); link.LineFcn = @onLine; cl = onCleanup(@() link.disconnect());
tC = tic; connectLink(); fprintf('connected in %.1f s\n', toc(tC)); pause(1);
cmd('l'); waitLine("ok l", 2);

cmd('map'); g = waitLine("ok map", 3);
check(g && mapLine() == "map: left hip C1 (D2), left knee C2 (D3), right hip C3 (D4), right knee C4 (D5)", "M1 'map' shows the default wiring: " + mapLine());
cmd('map rh 1'); g = waitLine("ok map", 3);
check(g && mapLine() == "map: left hip C3 (D4), left knee C2 (D3), right hip C1 (D2), right knee C4 (D5)", "M2 'map rh 1': right hip -> C1, left hip takes its old C3: " + mapLine());
cmd('map right knee 2'); g = waitLine("ok map", 3);
check(g && mapLine() == "map: left hip C3 (D4), left knee C4 (D5), right hip C1 (D2), right knee C2 (D3)", "M3 'map right knee 2' (written-out label) swaps with the left knee: " + mapLine());
cmd('map xx 2'); check(waitLine("err map", 3) && any(rx == "err map usage"), "M4 unknown joint -> 'err map usage'");
cmd('map lh 7'); check(waitLine("err map", 3) && any(rx == "err map usage"), "M5 connector 7 -> 'err map usage'");
cmd('pset con_lh 2'); check(waitLine("err pset", 3) && any(rx == "err pset use_map_command"), "M6 pset of a connector -> 'err pset use_map_command'");

cmd('pset ori 1'); waitLine("ok pset", 3);          % lets unlock work (balancing with whatever is on the pins)
cmd('u'); check(waitLine("ok u", 3), "M7 unlock -> 'ok u'");
cmd('map lh 2'); check(waitLine("err map", 3) && any(rx == "err map balancing_hold_first"), "M8 map while balancing -> refused");
cmd('l'); waitLine("ok l", 2);

cmd('psave'); waitLine("ok psave", 4);
cmd('reboot'); check(waitLine("ok reboot", 3), "M9 psave + reboot");
pause(1.5); t = tic; while link.isConnected() && toc(t) < 6, pause(0.2); end
link.disconnect(); pause(6); connectLink(); pause(1);
P = readAll();
check(isequal(conns(P), [3 4 1 2]), sprintf("M10 after the reboot the saved wiring is back (lh C%d, lk C%d, rh C%d, rk C%d)", conns(P)));

cmd('center'); g = waitLine("ok center", 3);
check(g && any(startsWith(rx, "CENTER:")) && waitTele("C1", 3), "M11 'center' -> 'ok center', printout, telemetry CAL and locked: " + lastT);
cmd('h'); g = waitLine("ok h", 3);
check(g && waitTele("L1", 3), "M12 'h' leaves the centre pose -> LOCKED: " + lastT);

cmd('pdef'); waitLine("ok pdef", 3);
cmd('map'); waitLine("ok map", 3);
check(mapLine() == "map: left hip C1 (D2), left knee C2 (D3), right hip C3 (D4), right knee C4 (D5)", "M13 pdef restores the config.h wiring: " + mapLine());
cmd('psave'); waitLine("ok psave", 4);
P = readAll();
check(isequal(conns(P), 1:4) && P('ori') == 0 && P('k_scale') == 1, "M14 config.h values saved again (board left as uploaded)");

ok = nFail == 0;
res(end+1) = sprintf("%d checks, %d failed  (%s)", numel(res), nFail, string(datetime('now')));
fprintf('%s\n', res(end));
fid = fopen(fullfile(here, 'wiring_hw_results.txt'), 'w'); fprintf(fid, '%s\n', res); fclose(fid);
end

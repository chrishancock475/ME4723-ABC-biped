function air_walk(step, nCycles)
% AIR_WALK  Run the walking gait with the robot hanging in the air, balance off, for a visual check of the cycle.
%   air_walk('status')   status, IMU orientation flag, k_scale and fall_p (no motion)
%   air_walk('o1')       IMU orientation, part 1: hold the chassis LEVEL, then run (sends h, o)
%   air_walk('o2')       part 2: hold the chassis tipped FORWARD 20-40 deg, then run (sends o, psave)
%   air_walk('keepalive') T10 of docs/SPEC_suspended_motion_validation.md: walk 2 cycles, stop sending, check the lock
%   air_walk('walk', n)  k_scale 0 + fall_p 60 (not saved), unlock, walk n gait cycles (default 6, 3.2 s each),
%                        stop, rest pose, pload (restores the saved k_scale / fall_p), lock
% The robot must hang with its feet clear: with k_scale 0 the joints play only the gait plan, so it can't stand.
% Close the PC app first: the robot takes one Bluetooth connection. Log: tests/air_walk_<step>_<time>.txt
if nargin < 1, step = 'status'; end
if nargin < 2, nCycles = 6; end
here = fileparts(mfilename('fullpath')); addpath(fileparts(here));
logf = fullfile(here, "air_walk_" + string(step) + "_" + string(datetime('now', 'Format', 'yyyyMMdd_HHmmss')) + ".txt");
fid = fopen(logf, 'w'); c1 = onCleanup(@() fclose(fid));
lines = strings(0);
L = biped.BleLink(); L.LineFcn = @(s) addLine(s);
    function addLine(s), lines(end + 1) = string(s); fprintf(fid, '%7.2f < %s\n', toc(t0), s); end
    function tx(s), L.send(s); fprintf(fid, '%7.2f > %s\n', toc(t0), s); end
    function wait(sec)   % pause, sending a keep-alive every second (the robot locks after 3 s of silence)
        te = tic; while toc(te) < sec, pause(min(1, sec - toc(te))); if toc(te) < sec, tx('k'); end, end
    end
t0 = tic; fprintf(fid, 't0_unix %.3f\n', posixtime(datetime('now', 'TimeZone', 'UTC')));   % PC clock, for compare_smv.py
L.connect("ABC-Biped"); fprintf(fid, 'connected in %.1f s (RSSI %g dBm)\n', toc(t0), L.Rssi); pause(1.0);
switch step
    case 'status'
        tx('i'); pause(1.0); tx('pget ori'); pause(0.8); tx('pget k_scale'); pause(0.8); tx('pget fall_p'); pause(0.8);
    case 'o1'
        tx('h'); pause(1.5); tx('o'); pause(2.0);
    case 'o2'
        tx('o'); pause(2.0); tx('pget ori'); pause(0.8);
        if any(contains(lines, "IMU orientation set")), tx('psave'); pause(2.0);
        else, fprintf(fid, 'orientation NOT set: not saved\n'); end
    case 'walk'
        tx('i'); pause(1.0);
        tx('pset k_scale 0'); pause(0.8); tx('pset fall_p 60'); pause(0.8);
        tx('pget k_scale'); pause(0.8);
        if ~any(startsWith(lines, "ok pset")), error('air_walk:pset', 'pset refused, not walking (see %s)', logf); end
        n0 = sum(startsWith(lines, "ok u")); tx('u'); wait(2.0);             % 1 s glide rest -> start pose
        if sum(startsWith(lines, "ok u")) == n0, tx('pload'); pause(1.0); error('air_walk:unlock', 'unlock refused (see %s)', logf); end
        tx('w'); wait(1.0 + 3.2 * nCycles);                                  % 1 s ramp + n cycles of 2 x 1.6 s steps
        tx('s'); wait(3.0);                                                  % stops on the next foot landing
        tx('i'); wait(1.0);
        tx('h'); wait(2.0);                                                  % glide back to the rest pose, balance off
        tx('pload'); pause(1.0); tx('l'); pause(0.8);
        tx('pget k_scale'); pause(0.8); tx('pget fall_p'); pause(0.8); tx('i'); pause(1.0);
    case 'keepalive'   % T10 (spec): walk 2 cycles, then go silent; the robot must lock <= 3.3 s after the last message
        tx('pset k_scale 0'); pause(0.8); tx('pset fall_p 60'); pause(0.8);
        if ~any(startsWith(lines, "ok pset")), error('air_walk:pset', 'pset refused (see %s)', logf); end
        n0 = sum(startsWith(lines, "ok u")); tx('u'); wait(2.0);
        if sum(startsWith(lines, "ok u")) == n0, tx('pload'); pause(1.0); error('air_walk:unlock', 'unlock refused (see %s)', logf); end
        tx('w'); wait(1.0 + 3.2 * 2);
        fprintf(fid, '%7.2f   (silent: no keep-alive from here)\n', toc(t0)); pause(6.0);
        if any(contains(lines, "locked no keep-alive")), fprintf(fid, 'keep-alive lock seen\n');
        else, fprintf(fid, 'KEEP-ALIVE LOCK NOT SEEN\n'); end
        tx('s'); pause(3.0); tx('h'); pause(2.0); tx('pload'); pause(1.0); tx('l'); pause(0.8);
    otherwise
        error('air_walk:step', 'unknown step %s', step);
end
tl = lines(startsWith(lines, "T"));                    % 10 Hz telemetry: console shows only the last one (all in the log)
fprintf('%s\n', lines(~startsWith(lines, "ok k") & ~startsWith(lines, "T")));
if ~isempty(tl), fprintf('last telemetry %s  (T<state><locked>,pitch x10,roll x10,battery V x100)\n', tl(end)); end
fprintf('log: %s\n', logf);
L.disconnect();
end

function motor_sweep(joints, amp, stepDeg, dwell)
% MOTOR_SWEEP  Sweep single servos over Bluetooth to check they move (firmware "center <joint>" / "sa <joint> <deg>").
%   motor_sweep({'lk','rk'})            left and right knee (connectors C2 / C4 with the default wiring)
%   motor_sweep(joints, amp, stepDeg, dwell)   defaults: +-30 deg, 5 deg steps, 0.15 s per step
% Each joint: home (mid travel), 0 -> +amp -> -amp -> 0, then it stays at mid travel. The other servos stay limp
% (the robot is locked in manual motor mode; send h or press Leave in the app afterwards). Close the app first: the robot
% takes one Bluetooth connection. Log: tests/motor_sweep_<time>.txt
if nargin < 1, joints = {'lk', 'rk'}; end
if nargin < 2, amp = 30; end
if nargin < 3, stepDeg = 5; end
if nargin < 4, dwell = 0.15; end
here = fileparts(mfilename('fullpath')); addpath(fileparts(here));
logf = fullfile(here, "motor_sweep_" + string(datetime('now', 'Format', 'yyyyMMdd_HHmmss')) + ".txt");
fid = fopen(logf, 'w'); c = onCleanup(@() fclose(fid));
lines = strings(0); say = @(s) fprintf(fid, '%s\n', s);
L = biped.BleLink(); L.LineFcn = @(s) addLine(s);
    function addLine(s), lines(end + 1) = string(s); fprintf(fid, '< %s\n', s); end
    function tx(s), L.send(s); fprintf(fid, '> %s\n', s); end
    function n = count(pat), n = sum(startsWith(lines, pat)); end
t0 = tic; L.connect("ABC-Biped"); say(sprintf('connected in %.1f s (RSSI %g dBm)', toc(t0), L.Rssi)); pause(1.0);
tx('map'); pause(1.0); tx('i'); pause(1.0);
res = strings(0);
for jj = 1:numel(joints)
    j = joints{jj};
    n0 = count("ok center"); tx(['center ' j]); pause(0.8);
    okHome = count("ok center") > n0;
    path = [0:stepDeg:amp, amp - stepDeg:-stepDeg:-amp, -amp + stepDeg:stepDeg:0];
    s0 = count("ok sa"); e0 = count("err sa");
    for d = path, tx(sprintf('sa %s %d', j, d)); pause(dwell); end
    pause(0.6);
    nOk = count("ok sa") - s0; nErr = count("err sa") - e0;
    res(end + 1) = sprintf('%s: home %s, %d of %d angle steps confirmed (ok sa), %d refused; ended at mid travel', ...
                           j, string(okHome), nOk, numel(path), nErr);
    say(res(end));
end
tx('i'); pause(1.0);
st = lines(startsWith(lines, "state ")); bt = lines(contains(lines, "battery"));
fprintf('%s\n', res);
mp = lines(startsWith(lines, "map:")); if ~isempty(mp), fprintf('%s\n', mp(1)); end
if ~isempty(st), fprintf('%s\n', st(end)); end
if ~isempty(bt), fprintf('%s\n', bt(end)); end
fprintf('log: %s\n', logf);
L.disconnect();
end

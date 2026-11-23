% ble_roundtrip.m - end-to-end check of the real Bluetooth link from this PC: scan for the board, connect with the app's
% BleLink, send commands, print what comes back. Works with test_bluetooth (ping / imu) and with the walker firmware (i / k).
addpath(fileparts(fileparts(mfilename('fullpath'))));
if ~exist('cmds', 'var'), cmds = {'ping', 'imu', 'rssi'}; end
try
    t = blelist('Timeout', 6);
    fprintf('scan: %d devices; ABC-Biped seen: %d\n', height(t), any(contains(string(t.Name), "ABC-Biped")));
catch e
    fprintf('scan failed: %s\n', e.message); return
end
link = biped.BleLink(); got = strings(0);
link.LineFcn = @(l) fprintf('  <- %s\n', l);
tc = tic;
try
    link.connect("ABC-Biped");
catch e
    fprintf('connect failed: %s\n', e.message); return
end
fprintf('connected in %.1f s (RSSI at scan %g dBm)\n', toc(tc), link.Rssi);
for k = 1:numel(cmds)
    fprintf('  -> %s\n', cmds{k}); tk = tic; link.send(cmds{k}); pause(1.0);
end
link.disconnect(); fprintf('disconnected\n');

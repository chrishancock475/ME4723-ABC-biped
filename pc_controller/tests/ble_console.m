function ble_console(cmdFile, outFile, maxMin)
% BLE_CONSOLE  Keep one Bluetooth connection to the robot open and send the command lines appended to cmdFile;
%   every robot line (except telemetry and keep-alive replies) is appended to outFile with a timestamp.
%   A line "quit" in cmdFile ends it (after h, l). Gives up after maxMin minutes (default 30).
%   For hand-guided calibration from another program (e.g. stepping a joint zero with j while someone watches).
here = fileparts(mfilename('fullpath')); addpath(fileparts(here));
if nargin < 1, cmdFile = fullfile(here, 'logs_hw', 'ble_cmd.txt'); end
if nargin < 2, outFile = fullfile(here, 'logs_hw', 'ble_out.txt'); end
if nargin < 3, maxMin = 30; end
fclose(fopen(cmdFile, 'w')); fo = fopen(outFile, 'w'); cleanupF = onCleanup(@() fclose(fo));
say = @(s) fprintf(fo, '%s  %s\n', string(datetime('now', 'Format', 'HH:mm:ss')), s);
app = biped.ControllerApp(biped.BleLink(), fullfile(fileparts(here), 'logs'), 'Visible', false);
cleanupA = onCleanup(@() delete(app));
for k = 1:5, app.connect(); if app.Connected, break, end, pause(2); end
if ~app.Connected, say('NOT CONNECTED'); return, end
say('connected');
% copy robot lines to the out file
link = app.Link; old = link.LineFcn;
link.LineFcn = @(l) relay(l);
    function relay(l)
        old(l); s = string(l);
        if ~startsWith(s, "T") && s ~= "ok k", say(s); end
    end
done = 0; t0 = tic;
while toc(t0) < maxMin*60
    L = readlines(cmdFile); L = L(strlength(strtrim(L)) > 0);
    while done < numel(L)
        done = done + 1; c = strtrim(L(done));
        if c == "quit", app.send('h'); pause(1.5); app.send('l'); pause(0.5); say('quit'); return, end
        say("> " + c); app.send(c); pause(0.25);
    end
    if ~app.Connected, say('link lost'); app.connect(); end
    pause(0.2);
end
say('timeout'); app.send('h'); pause(1.5); app.send('l');
end

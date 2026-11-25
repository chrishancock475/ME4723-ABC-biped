function joint_check(outDir)
% JOINT_CHECK  Move each joint a little from the rest pose over Bluetooth and save a C270 frame after each move,
%   to see which servo moves which part of which leg (wiring) and which way (direction). Robot hung, legs free.
%   Uses q in calibration (the foot-tab guard stays on). Ends with h (rest pose) and l (locked).
here = fileparts(mfilename('fullpath')); addpath(fileparts(here));
if nargin < 1, outDir = fullfile(here, 'logs_cam', 'joint_check_' + string(datetime('now', 'Format', 'yyyyMMdd_HHmmss'))); end
if ~exist(outDir, 'dir'), mkdir(outDir); end
app = biped.ControllerApp(biped.BleLink(), fullfile(fileparts(here), 'logs'), 'Visible', false);
cleanup = onCleanup(@() delete(app));
for k = 1:5, app.connect(); if app.Connected, break, end, pause(2); end
if ~app.Connected, error('robot not found over Bluetooth'); end
pause(1);
steps = {
    'rest',        {'h'};
    'lknee_m20',   {'q 1 -20'};
    'lknee_back',  {'q 1 0'};
    'rknee_m20',   {'q 3 -20'};
    'rknee_back',  {'q 3 0'};
    'lhip_p10',    {'q 0 17.5'};
    'lhip_back',   {'q 0 7.5'};
    'rhip_m10',    {'q 2 -17.5'};
    'rhip_back',   {'q 2 -7.5'}};
for s = 1:size(steps, 1)
    for c = steps{s, 2}, app.send(c{1}); pause(0.3); end
    pause(1.5);
    f = fullfile(outDir, sprintf('%02d_%s.jpg', s, steps{s, 1}));
    [st, out] = system(sprintf('py -3 "%s" "%s" 1', fullfile(here, 'grab_frame.py'), f));
    fprintf('%-12s %-10s reply: %-14s state: %s  %s\n', steps{s, 1}, strjoin(steps{s, 2}), app.LastReply, app.RobotState, strtrim(out));
end
app.send('h'); pause(1.5); app.send('l'); pause(0.5);
fprintf('done: %s\n', outDir);
end

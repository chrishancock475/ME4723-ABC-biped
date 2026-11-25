function ota_upload(binFile)
% OTA_UPLOAD  Install a compiled walker program (.bin) on the robot over Bluetooth, without the app window.
%   ota_upload('path\to\biped_walker.ino.bin')   (the PC app must be closed: one Bluetooth connection at a time)
%   Uses biped.ControllerApp.updateFirmware (firmware Ota.h): the robot is locked, its servos go limp while the
%   program is rewritten, then it restarts and reports its new version. Saved control constants are kept.
here = fileparts(mfilename('fullpath')); addpath(fileparts(here));
app = biped.ControllerApp(biped.BleLink(), fullfile(fileparts(here), 'logs'), 'Visible', false);
cleanup = onCleanup(@() delete(app));
for k = 1:6, app.connect(); if app.Connected, break, end, pause(2); end
if ~app.Connected, error('robot not found over Bluetooth'); end
pause(1);
info = app.updateFirmware(binFile, @(x, s) fprintf('  %3.0f%%  %s\n', 100*x, s));
fprintf('ok %d   version: %s   (%.0f s, %d bytes, %d packed)\n', info.ok, info.version, info.seconds, info.bytes, info.packed);
end

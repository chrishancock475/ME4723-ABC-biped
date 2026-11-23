function app = biped_controller(mode)
% BIPED_CONTROLLER  PC controller for the Team ABC biped over Bluetooth LE (see SPEC.md).
%   biped_controller          open the controller and connect to the robot "ABC-Biped"
%   biped_controller('sim')   use a simulated robot (no hardware) to try the app
%   app = biped_controller(...) returns the app object (app.send('w'), app.estop(), ...)
%
% Keys: U unlock, L lock, W / Up walk, S / Space stop, H home, R reset, Esc E-STOP.
% Every session is logged to pc_controller/logs/session_<date>_<time>.csv.
if nargin < 1, mode = 'ble'; end
here = fileparts(mfilename('fullpath'));
addpath(here);
if strcmpi(mode, 'sim')
    link = biped.SimLink();
else
    link = biped.BleLink();
end
app = biped.ControllerApp(link, fullfile(here, 'logs'));
if strcmpi(mode, 'sim'), app.RobotName = link.Name; app.connect(); end
end

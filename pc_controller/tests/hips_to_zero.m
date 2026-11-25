% hips_to_zero.m - open the controller, connect over Bluetooth and put BOTH hip servos at joint angle 0 deg
% (thigh straight down) for fitting the legs. The knees stay limp. Uses the raw servo command sa, so the foot-tab
% guard of q (hips at least 7 deg apart) does not apply: run this only with the legs OFF.
% Left hip zero0 = 1361 us, right hip zero2 = 1639 us: both are 12.5 deg behind mid travel (1500 us, 11.1 us/deg),
% so sa lh -12.5 / sa rh -12.5 is q = 0. Afterwards press Leave in the Motors window (h) to go back to the rest pose.
here = fileparts(mfilename('fullpath')); cd(fileparts(here));
app = biped_controller;
app.connect();
t = tic; while ~app.Connected && toc(t) < 30, pause(2); if ~app.Connected, app.connect(); end, end
if ~app.Connected, error('hips_to_zero: robot not found over Bluetooth (powered? PC Bluetooth on?)'); end
pause(1);
app.openMotors();
app.send('sa lh -12.5'); pause(0.4);
app.send('sa rh -12.5'); pause(0.4);
fprintf('hips_to_zero: sent sa lh -12.5 and sa rh -12.5 (last reply: %s)\n', app.LastReply);

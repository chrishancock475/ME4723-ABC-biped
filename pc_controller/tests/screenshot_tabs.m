% screenshot_tabs.m - pictures of the Tests tab and the Servo zeros tab with the simulated robot
% (pc_controller/tabs_tests.png, tabs_zeros.png). Run:  matlab -batch "run('screenshot_tabs.m')"  in pc_controller/tests
here = fileparts(mfilename('fullpath')); root = fileparts(here); addpath(root);
app = biped_controller('sim');
pause(1.5);
app.Tabs.Group.SelectedTab = app.Tabs.Tests; app.Tst.List.Value = 3; feval(app.Tst.List.ValueChangedFcn, app.Tst.List, []);
app.quick('wig ?'); pause(1.0); drawnow;
exportapp(app.Fig, fullfile(root, 'tabs_tests.png'));
app.Tabs.Group.SelectedTab = app.Tabs.Zeros;
app.readZeros(); pause(2.5);
app.legStraight("L"); pause(1.5);
app.nudgeZero(1, 1); pause(0.6); app.nudgeZero(2, -0.2); pause(0.8);
app.saveZerosForFirmware(fullfile(tempdir, 'zeros_for_firmware_example.txt')); pause(0.5); drawnow;
exportapp(app.Fig, fullfile(root, 'tabs_zeros.png'));
delete(app);

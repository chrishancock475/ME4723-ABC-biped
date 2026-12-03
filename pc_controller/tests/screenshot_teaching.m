% screenshot_teaching.m - pictures of the teaching tabs with the simulated robot, for the guide:
%   pc_controller/tabs_view_plan.png, tabs_view_sandbox.png, tabs_recorder.png, tabs_trials.png
% Run:  matlab -batch "run('screenshot_teaching.m')"  in pc_controller/tests
here = fileparts(mfilename('fullpath')); root = fileparts(here); addpath(root);
logDir = fullfile(tempdir, 'biped_teach_shots'); if exist(logDir, 'dir'), rmdir(logDir, 's'); end
sim = biped.SimLink(); app = biped.ControllerApp(sim, logDir); app.RobotName = sim.Name; app.connect(); pause(2);
app.Tabs.Group.SelectedTab = app.Tabs.View; v = app.View;
v.setMode("plan"); v.setPlanTime(0.80); drawnow; pause(1); exportapp(app.Fig, fullfile(root, 'tabs_view_plan.png'));
v.setMode("sandbox"); v.setSandbox(3, -4, [12 -20 25 -70]); drawnow; pause(1); exportapp(app.Fig, fullfile(root, 'tabs_view_sandbox.png'));
v.setMode("live");
app.Tabs.Group.SelectedTab = app.Tabs.Rec; app.send('u'); pause(2.5); app.rest(); pause(2);
app.Rec.fetch(); t = tic; while app.Rec.Busy && toc(t) < 30, pause(0.2); end
drawnow; pause(1); exportapp(app.Fig, fullfile(root, 'tabs_recorder.png'));
app.Tabs.Group.SelectedTab = app.Tabs.Log; L = app.Trials;
app.send('pset fade 0.15'); pause(1);
L.add('stand 10 s, hands off', 'tilt stays within 2 deg', L.OUTCOMES(1), false, 'stand_01.mp4', '');
L.add('stand 10 s, hands off', 'tilt stays within 2 deg', L.OUTCOMES(3), false, 'stand_02.mp4', 'rest tilt was 3.4 deg at the unlock');
L.add('stand 10 s, hands off', 'tilt stays within 2 deg', L.OUTCOMES(1), true, 'stand_03.mp4', 'steadied for the first second');
L.U.Test.Value = 'stand 10 s, hands off'; L.U.Pred.Value = 'tilt stays within 2 deg'; L.refresh();
drawnow; pause(1); exportapp(app.Fig, fullfile(root, 'tabs_trials.png'));
delete(app); disp('done');

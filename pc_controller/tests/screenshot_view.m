% screenshot_view.m - the Robot view tab with the simulated robot (pc_controller/tabs_view.png), and a check of its
% forward kinematics against analysis/foot_contact_fk.py on a robot recording.
% Run:  matlab -batch "run('screenshot_view.m')"  in pc_controller/tests
here = fileparts(mfilename('fullpath')); root = fileparts(here); addpath(root);
% --- 1. kinematics against the Python analysis (its --out file), on the held one-leg hold of 2026-12-02 13:51
bb = fullfile(here, 'logs_cam', 'first_walk_20261202_135105_bb.csv'); ref = fullfile(tempdir, 'fk_ref.csv');
if isfile(bb)
    [st, out] = system(sprintf('py -3 "%s" "%s" --out "%s"', fullfile(fileparts(root), 'analysis', 'foot_contact_fk.py'), bb, ref));
    assert(st == 0, out);
    A = readtable(bb); B = readtable(ref); e = zeros(height(A), 3);
    for i = 1:height(A)
        s = biped.RobotView.solve(A.pitch_deg(i), A.roll_deg(i), [A.qLh(i) A.qLk(i) A.qRh(i) A.qRk(i)]);
        e(i, :) = [s.clear(1) - B.clearL_mm(i), s.clear(2) - B.clearR_mm(i), s.hipH - B.hip_height_mm(i)];
    end
    fprintf('RobotView.solve against foot_contact_fk.py, %d samples: largest difference clearance L %.2f, R %.2f, hip height %.2f mm\n', height(A), max(abs(e)));
    % 1.0 mm: since 2026-12-03 the app's sole arc sits 1.68 mm toward the toe (RobotView.S0, the planner's zero point), which
    % moves a lifted foot's lowest corner by up to 0.8 mm against the Python script; the hip height and the standing foot agree
    assert(all(max(abs(e)) < 1.0), 'the app''s kinematics differ from foot_contact_fk.py');
end
% --- 2. the tab with the simulated robot
app = biped_controller('sim');
pause(1.5);
app.Tabs.Group.SelectedTab = app.Tabs.View; pause(3.5);          % the app asks for the joint angles (tq) by itself
assert(~any(isnan(app.JointQ)), 'no joint angles arrived from the simulated robot');
app.send('u'); pause(2.5); app.send('w'); pause(3.4); drawnow;
exportapp(app.Fig, fullfile(tempdir, 'tabs_view_sim.png'));
fprintf('state %s, joint angles %s\n', app.RobotState, mat2str(app.JointQ));
app.Tabs.Group.SelectedTab = app.Tabs.Drive; pause(3.5); t1 = app.JointT; pause(1.5);   % leaving the tab stops the stream
assert(app.JointT == t1, 'the joint stream did not stop after leaving the tab');
disp('joint stream stopped after leaving the tab');
% the picture for the guide: a real pose, the held one-leg hold of 2026-12-02 13:51 (right leg lifted)
if isfile(bb)
    i = 100; stop(timerfind('Name', 'biped-controller')); app.Link.LineFcn = [];      % freeze the live drawing
    app.Tabs.Group.SelectedTab = app.Tabs.View;
    app.View.update(A.pitch_deg(i), A.roll_deg(i), [A.qLh(i) A.qLk(i) A.qRh(i) A.qRk(i)], "Example: the robot's own recording of 2026-12-02 13:51, a one-leg hold with the right leg lifted.");
    drawnow; exportapp(app.Fig, fullfile(root, 'tabs_view.png'));
end
delete(app);

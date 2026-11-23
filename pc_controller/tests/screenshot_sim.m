% screenshot_sim.m - picture of the controller driving the simulated robot (for the README)
here = fileparts(mfilename('fullpath')); addpath(fileparts(here));
app = biped_controller('sim');
pause(1.5); app.send('u'); pause(1.0); app.send('w'); pause(7);
exportapp(app.Fig, fullfile(fileparts(here), 'controller_screenshot.png'));
delete(app);

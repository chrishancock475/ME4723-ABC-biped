% make_narrow_gaits.m - candidate gaits for the narrow-hip (rotated chassis) design study, 2026-11-17.
% Short legs (75 + 75 mm, rocker R150) like results_short_ss24 (T 12 mm, e 26 mm, 1.2 + 0.4 s).
% Each candidate changes the step split / timing; output folders results_ng_<name>.
C = {
  'g1_ds30',   struct('T', 0.010, 'e', 0.030)                              % 50 mm step, more of it in double support (tab margin 11 mm)
  'g2_lds',    struct('T', 0.012, 'e', 0.026, 'Tss', 1.0, 'Tds', 0.6)       % same step, longer double support (1.6 s)
  'g3_ds34',   struct('T', 0.008, 'e', 0.034)                              % 50 mm step, even more double-support roll
  'g4_slow',   struct('T', 0.012, 'e', 0.026, 'Tss', 1.4, 'Tds', 0.6)       % 2.0 s per step
  'g5_ds30lds', struct('T', 0.010, 'e', 0.030, 'Tss', 1.0, 'Tds', 0.6)      % g1 + longer double support
  % battery-clear swings: the swing foot's tab must pass under the hanging holder (box +-34 mm fore-aft,
  % bottom 30.1 mm above the floor with 75 mm legs and battDrop 110), 3 mm clear
  'b0_ss24',   struct('T', 0.012, 'e', 0.026, 'battBox', [0.034 0.0301])
  'b1_ds30',   struct('T', 0.010, 'e', 0.030, 'battBox', [0.034 0.0301])
  'b3_ds34',   struct('T', 0.008, 'e', 0.034, 'battBox', [0.034 0.0301])
};
% NOTE (Gait B, smooth): the double/single support time split follows the roll distances, so Tss/Tds only set
% the step time: g2 is the same as the current gait and g5 the same as g1.
% (40 mm steps need shorter tabs: the 42 mm tabs would meet in double support)
for i = 1:size(C, 1)
  if exist(fullfile(fileparts(mfilename('fullpath')), ['results_ng_' C{i, 1}], 'viewer_data.json'), 'file'), continue, end
  cfg = C{i, 2}; cfg.L1 = 0.075; cfg.L2 = 0.075; cfg.outName = ['results_ng_' C{i, 1}];
  cfg.legY = 0.02845; cfg.tabOver = 0.020;      % narrow hips (15 mm in per side), tab ends 20 mm past the midline
  save(fullfile(tempdir, 'ng_cfg.mat'), 'cfg', 'C', 'i');
  try
    run(fullfile(fileparts(mfilename('fullpath')), 'biped_rocker_analysis.m'));
  catch err
    load(fullfile(tempdir, 'ng_cfg.mat'), 'C', 'i');
    fprintf(2, '%s failed: %s\n', C{i, 1}, err.message);
  end
  load(fullfile(tempdir, 'ng_cfg.mat'), 'C', 'i');   % the analysis script clears the workspace
  close all
end

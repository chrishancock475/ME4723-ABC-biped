% make_batt_gaits.m - battery-clear gaits for each battery drop on the rev E chassis (2026-11-18).
% Short legs (75 + 75 mm, rocker R150), current hip spacing and 42 mm tabs. The swing foot's tab must pass
% under the hanging 18650 holder (box +-34 mm fore-aft, 20 mm tall, centred battDrop below the hip), 3 mm clear.
% Holder bottom above the floor = 150 - (battDrop + 9.9) mm.  Output folders results_bg_d<drop>_<name>.
D = [60 70 80 90];                                  % battery drop [mm]
V = {                                               % name, T, e, step time scale (Tss, Tds)
  't12', 0.012, 0.026, [1.2 0.4]                    % = current gait results_short_ss24
  't10', 0.010, 0.030, [1.2 0.4]
  't8',  0.008, 0.034, [1.2 0.4]
  't6',  0.006, 0.036, [1.2 0.4]                    % round 2: the more double-support roll the better so far
};
D = [60 70 80];
here = fileparts(mfilename('fullpath'));
save(fullfile(tempdir, 'bg_list.mat'), 'D', 'V', 'here');
for k = 1:numel(D)*size(V, 1)
  load(fullfile(tempdir, 'bg_list.mat'), 'D', 'V', 'here');
  [iv, id] = ind2sub([size(V, 1) numel(D)], k);
  name = sprintf('results_bg_d%d_%s', D(id), V{iv, 1});
  if exist(fullfile(here, name, 'viewer_data.json'), 'file'), continue, end
  cfg = struct('L1', 0.075, 'L2', 0.075, 'T', V{iv, 2}, 'e', V{iv, 3}, 'Tss', V{iv, 4}(1), 'Tds', V{iv, 4}(2), ...
               'battBox', [0.034 (150 - D(id) - 9.9)/1000], 'outName', name);
  save(fullfile(tempdir, 'bg_k.mat'), 'k', 'name');
  try
    run(fullfile(here, 'biped_rocker_analysis.m'));
    load(fullfile(tempdir, 'bg_k.mat'), 'k', 'name'); fprintf('BG %s: OK\n', name);
  catch err
    load(fullfile(tempdir, 'bg_k.mat'), 'k', 'name'); fprintf('BG %s: FAILED %s\n', name, err.message);
  end
  close all
end

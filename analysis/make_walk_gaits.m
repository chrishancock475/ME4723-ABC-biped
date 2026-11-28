function make_walk_gaits(V)
% MAKE_WALK_GAITS  gaits for the robot AS BUILT (100 + 100 mm legs, R200 soles, battery 70 mm below the hip), 2026-11-27.
%   make_walk_gaits(V)   V = cell rows {name, T, e, Tss, Tds, clearFloor [, penAllow [, swing [, more]]]}   (more = struct of extra cfg fields):
%     T          stance roll in single support [m of sole arc each way]   (the inward tab covers +-0.021)
%     e          extra roll in double support [m]                         (step length = 2*T + e)
%     Tss, Tds   single- and double-support time [s]                      (one step = Tss + Tds)
%     clearFloor mid-swing floor clearance asked of the swing foot [m]    (the real hips let the lifted side drop ~11 mm)
%   Writes analysis/results_wk_<name>/ (skipped if it exists), as make_batt_gaits.m does for the short legs.
%   The swing tab must pass under the battery holder: its bottom is 200 - (70 + 9.9) = 120.1 mm above the floor.
% biped_rocker_analysis.m is a script that clears the workspace except cfg, so the loop state travels in a file whose
% name is kept in cfg. The file name is unique per call: several MATLAB sessions may run this at the same time
% (a shared name made parallel sessions build each other's gaits, 2026-11-27).
here = fileparts(mfilename('fullpath'));
stateFile = [tempname '_wk.mat'];
for k = 1:size(V, 1)
  name = ['results_wk_' V{k, 1}];
  if exist(fullfile(here, name, 'viewer_data.json'), 'file'), fprintf('WK %s: exists\n', name); continue, end
  cfg = struct('T', V{k, 2}, 'e', V{k, 3}, 'Tss', V{k, 4}, 'Tds', V{k, 5}, 'clearFloor', V{k, 6}, ...
               'battBox', [0.034 0.1201], 'outName', name, 'wkState', stateFile);
  if size(V, 2) >= 7 && ~isempty(V{k, 7}), cfg.penAllow = V{k, 7}; end   % toe press allowed [m] (generator default 0.002)
  if size(V, 2) >= 8 && ~isempty(V{k, 8}), cfg.swing = V{k, 8}; end      % 'lift' = swing "roll off, carry, set down"
  if size(V, 2) >= 9 && ~isempty(V{k, 9}), X = V{k, 9}; for f = fieldnames(X)', cfg.(f{1}) = X.(f{1}); end, end   % more cfg fields (liftUSet, liftU2, liftKSet ...)
  save(stateFile, 'V', 'here', 'k', 'name', 'stateFile');
  try
    run(fullfile(here, 'biped_rocker_analysis.m'));
    S = load(cfg.wkState); fprintf('WK %s: OK\n', S.name);
  catch err
    S = load(cfg.wkState); fprintf('WK %s: FAILED %s\n', S.name, err.message);
  end
  V = S.V; here = S.here; k = S.k; stateFile = S.stateFile; %#ok<FXSET,NASGU>
  close all
end
if exist(stateFile, 'file'), delete(stateFile); end
end

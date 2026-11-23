% search_swing.m - choose swing waypoints (geometric check_swing, torso assumed to follow the balance model):
% least counterweight tilt with >= minFloorReq mid-swing floor clearance and >= 4 mm over the stance tab.
% Also reports the path with the most clearance if none meets the requirement.
if ~exist('minFloorReq', 'var'), minFloorReq = 6; end
best = []; bestTh = inf; most = []; mostC = -inf; n = 0;
for q1a = -34:4:-14, for q2a = -50:10:10, for q1b = 0:10:50, for q2b = -110:10:-40
  P = cn_walk_params('swingWay', [0.30 q1a q2a; 0.60 q1b q2b], 'thMax', deg2rad(60));
  r = check_swing(P, false); n = n + 1;
  c = min(r.minSwingFloor - minFloorReq, r.minOverTab - 4);
  if c > mostC, mostC = c; most = [q1a q2a q1b q2b r.minSwingFloor r.minOverTab r.maxThEq]; end
  if c >= 0 && r.maxThEq < bestTh, bestTh = r.maxThEq; best = [q1a q2a q1b q2b r.minSwingFloor r.minOverTab]; end
end, end, end, end
fprintf('%d paths checked.\n', n);
fprintf('Most clearance: (%.0f, %.0f) (%.0f, %.0f) floor %.1f mm, over tab %.1f mm, tilt %.1f deg\n', most);
if ~isempty(best)
  fprintf('Best feasible: (%.0f, %.0f) (%.0f, %.0f) | tilt %.1f deg | floor %.1f mm, over tab %.1f mm\n', best(1:4), bestTh, best(5:6));
else, fprintf('No path meets floor >= %.0f mm and tab >= 4 mm\n', minFloorReq); end
save('swing_best.mat', 'best', 'bestTh', 'most');


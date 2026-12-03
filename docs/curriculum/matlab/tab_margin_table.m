function tab_margin_table()
% TAB_MARGIN_TABLE  step length against the two things it trades: margin at the lift and the gap between the foot tabs.
%   Numbers from the team's gait planner (analysis/make_balanced_gait.m, gaits Lt3 and Bd44 .. Bd48, 2026-12-02).
% Lesson 7. No toolboxes needed.
step   = [51 48 46 44];                 % step length [mm]
lift   = [-23.0 -20.5 -18.2 -15.8];     % standing foot's contact when the other foot lifts [mm along the sole]
tab    = [-22.9 18.7];                  % the tab as built [mm along the sole]
margin = lift - tab(1);                 % how far inside the tab's rear end
gap    = step - diff(tab);              % fore-aft gap between the two tabs while standing
fprintf('step  margin at the lift  gap between the tabs   sum\n');
for k = 1:numel(step), fprintf('%3d mm      %+5.1f mm            %4.1f mm       %5.1f mm\n', step(k), margin(k), gap(k), margin(k) + gap(k)); end
fprintf('The sum barely changes: a shorter step only moves millimetres from one column to the other.\n');
fprintf('Moving the tab 4 mm toward the heel (shins 105-L / 111-B) adds 4 mm to every margin and leaves the gaps alone.\n');
end

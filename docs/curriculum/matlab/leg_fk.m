function [knee, ankle, contact_mm] = leg_fk(qh_deg, qk_deg, pitch_deg)
% LEG_FK  forward kinematics of one leg of the ABC biped, side view, hip at the origin [mm].
%   qh = thigh from the chassis' down axis, + = knee forward; qk = shin relative to the thigh, + = foot forward;
%   pitch = chassis tilt, + = top forward. Thigh 100 mm, shin 100 mm, sole = 200 mm arc centred 200 mm up the shin line.
%   knee, ankle: [x forward, y up]; contact_mm: where the sole touches a level floor, along the sole, + = toe.
%   The sole runs from -46.6 to +46.6 mm; the inward tab from -22.9 to +18.7 mm.
% Lessons 2 and 3. No toolboxes needed.
if nargin < 3, pitch_deg = 0; end
L1 = 100; L2 = 100; R = 200;
a = deg2rad(qh_deg - pitch_deg);                 % thigh from the vertical
b = deg2rad(qh_deg + qk_deg - pitch_deg);        % shin from the vertical
knee  = L1*[sin(a), -cos(a)];
ankle = knee + L2*[sin(b), -cos(b)];
contact_mm = -R*b;                               % the lowest point of a circle is under its centre
if nargout == 0
  fprintf('knee (%.1f, %.1f) mm, sole end of the shin (%.1f, %.1f) mm, contact %+.1f mm along the sole', knee, ankle, contact_mm);
  if contact_mm < -46.6 || contact_mm > 46.6, fprintf('  (past the END of the sole)\n');
  elseif contact_mm < -22.9 || contact_mm > 18.7, fprintf('  (on the sole, OFF the tab)\n');
  else, fprintf('  (on the tab)\n'); end
end
end

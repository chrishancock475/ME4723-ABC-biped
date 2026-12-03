function [qh_deg, qk_deg] = leg_ik(x_mm, y_mm)
% LEG_IK  inverse kinematics of the 2-link leg: joint angles that put the sole end of the shin at (x forward, y up)
%   from the hip, with the knee bent FORWARD (shin swung back, qk <= 0), as this robot's knee bends. Thigh = shin = 100 mm.
%   Example: [qh, qk] = leg_ik(0, -180)  ->  qh = +25.84, qk = -51.68 deg
% Lesson 3. No toolboxes needed.
L1 = 100; L2 = 100;
d2 = x_mm^2 + y_mm^2;
c = (d2 - L1^2 - L2^2)/(2*L1*L2);
if abs(c) > 1, error('leg_ik: the point is %.1f mm from the hip; the leg reaches 0 to 200 mm', sqrt(d2)); end
qk = -acos(c);                                           % knee angle, shin relative to thigh
qh = atan2(x_mm, -y_mm) - atan2(L2*sin(qk), L1 + L2*cos(qk));
qh_deg = rad2deg(qh); qk_deg = rad2deg(qk);
end

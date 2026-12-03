function [t, th] = rocker_swing(th0_deg, T_s, decay)
% ROCKER_SWING  the robot let go from a tilt on its curved soles, motors holding still: a lightly damped swing.
%   [t, th] = rocker_swing(th0_deg, T_s, decay)   start tilt, period [s], amplitude ratio per HALF swing
%   Measured on the robot in its rest pose (2026-11-26): period 1.34 to 1.44 s, 0.94 per half swing.
%   Example: rocker_swing(10, 1.4, 0.94)
% Lessons 2 and 6. No toolboxes needed.
if nargin < 2, T_s = 1.4; end
if nargin < 3, decay = 0.94; end
t = 0:0.005:8;
th = th0_deg*decay.^(2*t/T_s).*cos(2*pi*t/T_s);
if nargout == 0
  zeta = -log(decay)/pi;                          % damping ratio from the half-swing ratio
  fprintf('damping ratio about %.3f; after 5 s the swing is still %.1f deg\n', zeta, th0_deg*decay^(2*5/T_s));
  plot(t, th, t, 6 + 0*t, 'k--', t, -6 + 0*t, 'k--'), grid on, xlabel('time (s)'), ylabel('tilt (deg)')
  title('Rocking on the soles; dashed = about what the foot tab allows on one leg')
end
end

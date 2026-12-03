function [t, x] = lipm_fall(h_mm, x0_mm, v0_mms, T)
% LIPM_FALL  point mass on a massless leg (linear inverted pendulum), foot contact fixed at x = 0.
%   [t, x] = lipm_fall(h_mm, x0_mm, v0_mms, T)   CoM height, start offset, start speed, duration [mm, mm, mm/s, s]
%   With no outputs it plots x(t) and prints the time constant and the capture point.
% Lesson 1. No toolboxes needed.
if nargin < 4, T = 0.6; end
g = 9810;                        % mm/s^2
Tc = sqrt(h_mm/g);               % time constant [s]
t = 0:0.001:T;
x = x0_mm*cosh(t/Tc) + Tc*v0_mms*sinh(t/Tc);     % closed-form solution of  x'' = (g/h) x
if nargout == 0
  fprintf('time constant Tc = %.4f s; capture point = x0 + Tc*v0 = %.1f mm\n', Tc, x0_mm + Tc*v0_mms);
  k = find(abs(x) > 21, 1);      % 21 mm: half the length of the foot tab
  if isempty(k), fprintf('the CoM stays within 21 mm of the foot centre for %.2f s\n', T);
  else, fprintf('the CoM is 21 mm from the foot centre after %.3f s\n', t(k)); end
  plot(t, x), grid on, xlabel('time (s)'), ylabel('CoM position (mm)'), title(sprintf('LIPM, h = %g mm', h_mm))
end
end

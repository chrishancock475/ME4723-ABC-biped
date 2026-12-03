function err_deg = tilt_filter_demo(bias_dps, tau_s)
% TILT_FILTER_DEMO  the robot's tilt estimate: gyro integrated, pulled toward the accelerometer with time constant tau.
%   err = tilt_filter_demo(bias_dps, tau_s)   steady error of the estimate [deg] for a robot standing still at 0 deg
%   when the gyro reads bias_dps too high. Same update as firmware/biped_walker/Imu.h:
%       pitch = pitch + rate*dt;  pitch = pitch + (dt/tau)*(accPitch - pitch)
%   Example: tilt_filter_demo(0.5, 5)  ->  2.5 deg      tilt_filter_demo(0.5, 1)  ->  0.5 deg
% Lesson 4. No toolboxes needed.
dt = 1/200; n = round(40/dt); pitch = 0; accPitch = 0; p = zeros(1, n);
for i = 1:n
  pitch = pitch + bias_dps*dt;
  pitch = pitch + (dt/tau_s)*(accPitch - pitch);
  p(i) = pitch;
end
err_deg = p(end);
if nargout == 0
  fprintf('gyro bias %.2f deg/s, tau %.1f s: the estimate settles %.2f deg off (bias x tau = %.2f)\n', bias_dps, tau_s, err_deg, bias_dps*tau_s);
  plot((1:n)*dt, p), grid on, xlabel('time (s)'), ylabel('tilt estimate (deg)'), title('A still robot, a gyro with a bias')
end
end

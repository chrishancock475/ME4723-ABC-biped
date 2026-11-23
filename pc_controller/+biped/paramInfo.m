function s = paramInfo(name)
% PARAMINFO  One-line description of a robot control constant (firmware Params.h tables), for the Tuning window.
persistent M
if isempty(M)
    M = containers.Map();
    M('kp_h') = 'PID: hip gain on torso pitch [rad/rad]';
    M('kp_k') = 'PID: knee gain on torso pitch [rad/rad]';
    M('ki_h') = 'PID: hip gain on integrated pitch [rad/(rad s)]';
    M('ki_k') = 'PID: knee gain on integrated pitch [rad/(rad s)]';
    M('kd_h') = 'PID: hip gain on pitch rate [rad/(rad/s)]';
    M('kd_k') = 'PID: knee gain on pitch rate [rad/(rad/s)]';
    M('i_max') = 'PID: anti-windup, integral term limit [deg]';
    M('out_max') = 'balance correction limit per joint [deg]';
    M('legs') = 'PID: 0 = stance leg only (tested), 1 = every leg on the floor';
    M('k_scale') = 'LQR: multiplies the whole gain table (1 = as designed)';
    M('k_set') = 'LQR gain table: 0 = main (LQR 3.75), 1 = backup (LQR 4.0); change only while not balancing';
    M('srv_wn') = 'LQR: servo observer natural frequency [rad/s]';
    M('srv_z') = 'LQR: servo observer damping ratio';
    M('fade') = 'balance fade-in time after unlock [s]';
    M('fall_p') = 'fall detection: pitch limit [deg]';
    M('fall_r') = 'fall detection: roll limit [deg]';
    M('fall_t') = 'fall detection: time over the limit [s]';
    M('acc_tau') = 'IMU filter: accelerometer correction time constant [s]';
    M('gs_x') = 'gyro scale, sensor x (test_imu c)';
    M('gs_y') = 'gyro scale, sensor y';
    M('gs_z') = 'gyro scale, sensor z';
    for j = 0:3
        jn = ["left hip" "left knee" "right hip" "right knee"];
        M(sprintf('zero%d', j)) = char("servo zero pulse, " + jn(j + 1) + " [us] (cal / j)");
    end
    M('ori') = 'IMU orientation calibrated (1 after o); 0 = robot refuses to balance';
    ax = 'ful'; dirs = ["forward" "up" "left"];
    for i = 1:3
        for c = 'xyz'
            M(sprintf('ax_%c%c', ax(i), c)) = char("IMU axes: robot " + dirs(i) + " in sensor " + c + " (set by o)");
        end
    end
    M('batt_k') = 'battery reading per volt (check with a multimeter)';
    M('con_lh') = 'connector of the left hip servo (1-4 = D2-D5); change with Wiring';
    M('con_lk') = 'connector of the left knee servo';
    M('con_rh') = 'connector of the right hip servo';
    M('con_rk') = 'connector of the right knee servo';
    M('ka_ms') = 'keep-alive timeout: robot locks after this much PC silence [ms]';
end
if isKey(M, char(name)), s = M(char(name)); else, s = ''; end
end

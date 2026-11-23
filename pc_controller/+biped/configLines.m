function lines = configLines(P)
% CONFIGLINES  firmware config.h lines for the control constants read from the robot (P: containers.Map name -> value).
%   Uploading a sketch over USB erases the values saved on the robot, so paste these into config.h first.
%   Values with no config.h line (LQR k_scale / srv_wn / srv_z) are listed as comments.
has = @(varargin) all(cellfun(@(k) isKey(P, k), varargin));
g = @(k) P(k);
f = @(v) sprintf('%.6g', v);
ff = @(v) [f(v) 'f'];
lines = strings(0);
lines(end+1) = "// ---- control constants read from the robot over Bluetooth, " + string(datetime('now', 'Format', 'yyyy-MM-dd HH:mm'));
used = strings(0);
    function add(line, keys)
        lines(end+1) = string(line); used = [used string(keys)];
    end
if has('kp_h', 'kp_k'), add(sprintf('const float PID_KP[2] = {%s, %s};', ff(g('kp_h')), ff(g('kp_k'))), ["kp_h" "kp_k"]); end
if has('ki_h', 'ki_k'), add(sprintf('const float PID_KI[2] = {%s, %s};', ff(g('ki_h')), ff(g('ki_k'))), ["ki_h" "ki_k"]); end
if has('kd_h', 'kd_k'), add(sprintf('const float PID_KD[2] = {%s, %s};', ff(g('kd_h')), ff(g('kd_k'))), ["kd_h" "kd_k"]); end
if has('i_max'), add(sprintf('const float PID_I_MAX_DEG = %s;', ff(g('i_max'))), "i_max"); end
if has('legs'), add(sprintf('#define PID_LEGS_FLOOR %d', round(g('legs'))), "legs"); end
if has('out_max') && has('kp_h'), add(sprintf('const float PID_OUT_MAX_DEG = %s;', ff(g('out_max'))), "out_max"); end
if has('fade'), add(sprintf('const float BALANCE_FADE_S = %s;', ff(g('fade'))), "fade"); end
if has('fall_p'), add(sprintf('const float FALL_PITCH_DEG = %s;', ff(g('fall_p'))), "fall_p"); end
if has('fall_r'), add(sprintf('const float FALL_ROLL_DEG = %s;', ff(g('fall_r'))), "fall_r"); end
if has('fall_t'), add(sprintf('const float FALL_TIME_S = %s;', ff(g('fall_t'))), "fall_t"); end
if has('acc_tau'), add(sprintf('const float IMU_ACC_TAU = %s;', ff(g('acc_tau'))), "acc_tau"); end
if has('gs_x', 'gs_y', 'gs_z'), add(sprintf('const float GYRO_SCALE[3] = {%s, %s, %s};', ff(g('gs_x')), ff(g('gs_y')), ff(g('gs_z'))), ["gs_x" "gs_y" "gs_z"]); end
if has('zero0', 'zero1', 'zero2', 'zero3')
    add(sprintf('const float SERVO_ZERO_US[4] = {%s, %s, %s, %s};', f(g('zero0')), f(g('zero1')), f(g('zero2')), f(g('zero3'))), ["zero0" "zero1" "zero2" "zero3"]);
end
if has('ori'), add(sprintf('#define IMU_ORIENTATION_SET %d', round(g('ori'))), "ori"); end
ax = ["ax_fx" "ax_fy" "ax_fz"; "ax_ux" "ax_uy" "ax_uz"; "ax_lx" "ax_ly" "ax_lz"];
if all(arrayfun(@(k) isKey(P, char(k)), ax(:)))
    lines(end+1) = "const float IMU_AXES[3][3] = {";
    nm = ["forward" "up" "left"];
    for i = 1:3
        lines(end+1) = sprintf('  {%s, %s, %s},  // %s', f(g(char(ax(i,1)))), f(g(char(ax(i,2)))), f(g(char(ax(i,3)))), nm(i));
    end
    add("};", ax(:)');
end
if has('batt_k'), add(sprintf('const float BATT_RAW_PER_V = %s;', ff(g('batt_k'))), "batt_k"); end
if has('con_lh', 'con_lk', 'con_rh', 'con_rk')
    add(sprintf('const uint8_t JOINT_CONNECTOR[4] = {%d, %d, %d, %d};', round(g('con_lh')), round(g('con_lk')), round(g('con_rh')), round(g('con_rk'))), ["con_lh" "con_lk" "con_rh" "con_rk"]);
end
if has('ka_ms'), add(sprintf('const uint32_t KEEPALIVE_TIMEOUT_MS = %d;', round(g('ka_ms'))), "ka_ms"); end
rest = setdiff(string(keys(P)), used, 'stable');
for k = rest
    note = '';
    switch k
        case "k_scale", note = '  (LQR: multiply LQR_K in gait_tables.h, or set Balance::kScale in Gait.h)';
        case "out_max", note = '  (LQR: LQR_MAX in gait_tables.h, in rad)';
        case "srv_wn",  note = '  (LQR: SERVO_WN in gait_tables.h)';
        case "srv_z",   note = '  (LQR: SERVO_ZETA in gait_tables.h)';
    end
    lines(end+1) = sprintf('// %s = %s%s', k, f(g(char(k))), note);
end
lines = lines(:);
end

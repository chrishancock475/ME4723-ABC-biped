"""The robot's control constants: one-line descriptions (paramInfo.m) and the config.h export (configLines.m)."""
from __future__ import annotations

import datetime as _dt

_JN = ["left hip", "left knee", "right hip", "right knee"]
_JC = ["lh", "lk", "rh", "rk"]

INFO = {
    "kp_h": "PID: hip gain on torso pitch [rad/rad]",
    "kp_k": "PID: knee gain on torso pitch [rad/rad]",
    "ki_h": "PID: hip gain on integrated pitch [rad/(rad s)]",
    "ki_k": "PID: knee gain on integrated pitch [rad/(rad s)]",
    "kd_h": "PID: hip gain on pitch rate [rad/(rad/s)]",
    "kd_k": "PID: knee gain on pitch rate [rad/(rad/s)]",
    "i_max": "PID: anti-windup, integral term limit [deg]",
    "out_max": "balance correction limit per joint [deg]",
    "legs": "PID: 0 = stance leg only (tested), 1 = every leg on the floor",
    "k_scale": "LQR: multiplies the whole gain table (1 = as designed)",
    "k_set": "LQR gain table: 0 = main (LQR 3.75), 1 = backup (LQR 4.0); change only while not balancing",
    "srv_wn": "LQR: servo observer natural frequency [rad/s]",
    "srv_z": "LQR: servo observer damping ratio",
    "fade": "balance fade-in time after unlock [s]",
    "fall_p": "fall detection: pitch limit [deg]",
    "fall_r": "fall detection: roll limit [deg]",
    "fall_t": "fall detection: time over the limit [s]",
    "acc_tau": "IMU filter: accelerometer correction time constant [s]",
    "gs_x": "gyro scale, sensor x (test_imu c)",
    "gs_y": "gyro scale, sensor y",
    "gs_z": "gyro scale, sensor z",
    "ori": "IMU orientation calibrated (1 after o); 0 = robot refuses to balance",
    "batt_k": "battery reading per volt (check with a multimeter)",
    "con_lh": "connector of the left hip servo (1-4 = D2-D5); change with Wiring",
    "con_lk": "connector of the left knee servo",
    "con_rh": "connector of the right hip servo",
    "con_rk": "connector of the right knee servo",
    "ka_ms": "keep-alive timeout: robot locks after this much PC silence [ms]",
    "rest": "1 = hold the low-power rest pose whenever balance is off (locked, Rest); 0 = hold the walking start pose",
    "rp_t": "time to glide between the rest pose and the walking start pose [s]",
}
for _j in range(4):
    INFO["zero%d" % _j] = "servo zero pulse, %s [us] (cal / j)" % _JN[_j]
    INFO["rev_" + _JC[_j]] = "1 = %s servo turns the other way (+/- swapped; Motors window: Reversed)" % _JN[_j]
    INFO["rp_" + _JC[_j]] = "rest pose: %s angle [deg] (hip + = thigh forward, knee + = shin forward)" % _JN[_j]
for _a, _d in zip("ful", ["forward", "up", "left"]):
    for _c in "xyz":
        INFO["ax_%s%s" % (_a, _c)] = "IMU axes: robot %s in sensor %s (set by o)" % (_d, _c)


def param_info(name: str) -> str:
    return INFO.get(name, "")


def _f(v: float) -> str:
    return "%.6g" % v


def _ff(v: float) -> str:
    return _f(v) + "f"


def config_lines(P: dict, now: _dt.datetime | None = None) -> list[str]:
    """config.h lines for the control constants read from the robot (an upload over USB erases the saved ones)."""
    now = now or _dt.datetime.now()
    has = lambda *k: all(x in P for x in k)
    g = P.__getitem__
    lines = ["// ---- control constants read from the robot over Bluetooth, " + now.strftime("%Y-%m-%d %H:%M")]
    used: list[str] = []

    def add(line, keys):
        lines.append(line)
        used.extend([keys] if isinstance(keys, str) else keys)

    r = lambda v: int(round(v))
    if has("kp_h", "kp_k"): add("const float PID_KP[2] = {%s, %s};" % (_ff(g("kp_h")), _ff(g("kp_k"))), ["kp_h", "kp_k"])
    if has("ki_h", "ki_k"): add("const float PID_KI[2] = {%s, %s};" % (_ff(g("ki_h")), _ff(g("ki_k"))), ["ki_h", "ki_k"])
    if has("kd_h", "kd_k"): add("const float PID_KD[2] = {%s, %s};" % (_ff(g("kd_h")), _ff(g("kd_k"))), ["kd_h", "kd_k"])
    if has("i_max"): add("const float PID_I_MAX_DEG = %s;" % _ff(g("i_max")), "i_max")
    if has("legs"): add("#define PID_LEGS_FLOOR %d" % r(g("legs")), "legs")
    if has("out_max") and has("kp_h"): add("const float PID_OUT_MAX_DEG = %s;" % _ff(g("out_max")), "out_max")
    if has("fade"): add("const float BALANCE_FADE_S = %s;" % _ff(g("fade")), "fade")
    if has("fall_p"): add("const float FALL_PITCH_DEG = %s;" % _ff(g("fall_p")), "fall_p")
    if has("fall_r"): add("const float FALL_ROLL_DEG = %s;" % _ff(g("fall_r")), "fall_r")
    if has("fall_t"): add("const float FALL_TIME_S = %s;" % _ff(g("fall_t")), "fall_t")
    if has("acc_tau"): add("const float IMU_ACC_TAU = %s;" % _ff(g("acc_tau")), "acc_tau")
    if has("gs_x", "gs_y", "gs_z"):
        add("const float GYRO_SCALE[3] = {%s, %s, %s};" % (_ff(g("gs_x")), _ff(g("gs_y")), _ff(g("gs_z"))), ["gs_x", "gs_y", "gs_z"])
    if has("zero0", "zero1", "zero2", "zero3"):
        add("const float SERVO_ZERO_US[4] = {%s, %s, %s, %s};" % tuple(_f(g("zero%d" % k)) for k in range(4)),
            ["zero0", "zero1", "zero2", "zero3"])
    if has("ori"): add("#define IMU_ORIENTATION_SET %d" % r(g("ori")), "ori")
    ax = [["ax_fx", "ax_fy", "ax_fz"], ["ax_ux", "ax_uy", "ax_uz"], ["ax_lx", "ax_ly", "ax_lz"]]
    if all(k in P for row in ax for k in row):
        lines.append("const float IMU_AXES[3][3] = {")
        for i, nm in enumerate(["forward", "up", "left"]):
            lines.append("  {%s, %s, %s},  // %s" % (_f(g(ax[i][0])), _f(g(ax[i][1])), _f(g(ax[i][2])), nm))
        add("};", [k for col in range(3) for k in (ax[0][col], ax[1][col], ax[2][col])])
    if has("batt_k"): add("const float BATT_RAW_PER_V = %s;" % _ff(g("batt_k")), "batt_k")
    if has("con_lh", "con_lk", "con_rh", "con_rk"):
        add("const uint8_t JOINT_CONNECTOR[4] = {%d, %d, %d, %d};" % tuple(r(g(k)) for k in ["con_lh", "con_lk", "con_rh", "con_rk"]),
            ["con_lh", "con_lk", "con_rh", "con_rk"])
    if has("ka_ms"): add("const uint32_t KEEPALIVE_TIMEOUT_MS = %d;" % r(g("ka_ms")), "ka_ms")
    notes = {"k_scale": "  (LQR: multiply LQR_K in gait_tables.h, or set Balance::kScale in Gait.h)",
             "out_max": "  (LQR: LQR_MAX in gait_tables.h, in rad)",
             "srv_wn": "  (LQR: SERVO_WN in gait_tables.h)",
             "srv_z": "  (LQR: SERVO_ZETA in gait_tables.h)"}
    for k in sorted(P):                 # MATLAB containers.Map keys come sorted
        if k not in used:
            lines.append("// %s = %s%s" % (k, _f(g(k)), notes.get(k, "")))
    return lines

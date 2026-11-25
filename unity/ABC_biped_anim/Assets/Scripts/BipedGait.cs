// BipedGait.cs - gait data (gait.json, rig.json written by Tools/export_unity_data.py) and a line-by-line
// port of the firmware gait clock and plan lookup (firmware/biped_walker/Gait.h: GaitClock, planAt).
// Joint order: 0 left hip, 1 left knee, 2 right hip, 3 right knee.
// th = simulation joint coordinate [rad], rotation about +X from the CAD pose (legs straight down).
// Team convention q = TH_CAD - th (hip + = thigh forward, knee + = shin forward).
using System;
using UnityEngine;

namespace AbcBiped
{
    [Serializable]
    public class GaitData
    {
        public string source, header;
        public float GAIT_TC, GAIT_TS, GAIT_TDS, STAND_PHASE0, RAMP_T, DECEL_D, REST_MOVE_S;
        public int GAIT_N;
        public float[] TH_CAD, GAIT_TH, GAIT_THD, REST_POSE_Q_DEG;   // tables flattened [i*4 + j]

        public static GaitData Load() => JsonUtility.FromJson<GaitData>(Resources.Load<TextAsset>("gait").text);

        // Gait.h planAt: cubic Hermite through the table samples and slopes
        public void PlanAt(float tau, float[] th)
        {
            float h = GAIT_TC / GAIT_N;
            float x = tau / h; int i = Mathf.FloorToInt(x); float f = x - i;
            i %= GAIT_N; if (i < 0) i += GAIT_N;
            int i1 = (i + 1) % GAIT_N;
            float f2 = f * f, f3 = f2 * f;
            float h00 = 2 * f3 - 3 * f2 + 1, h10 = f3 - 2 * f2 + f, h01 = -2 * f3 + 3 * f2, h11 = f3 - f2;
            for (int j = 0; j < 4; j++)
            {
                float y0 = GAIT_TH[i * 4 + j], y1 = GAIT_TH[i1 * 4 + j], m0 = GAIT_THD[i * 4 + j], m1 = GAIT_THD[i1 * 4 + j];
                th[j] = h00 * y0 + h10 * h * m0 + h01 * y1 + h11 * h * m1;
            }
        }

        public void RestTh(float[] th)
        {
            for (int j = 0; j < 4; j++) th[j] = TH_CAD[j] - REST_POSE_Q_DEG[j] * Mathf.Deg2Rad;
        }
    }

    [Serializable]
    public class FootData { public float[] arcCentre; public float radius, phiMin, phiMax; }

    [Serializable]
    public class MeshEntry { public string body, material, file; public int parts; }

    [Serializable]
    public class RigData
    {
        public string source, note;
        public float[] hipL, hipR, kneeL, kneeR;
        public FootData footL, footR;
        public MeshEntry[] meshes;
        public static RigData Load() => JsonUtility.FromJson<RigData>(Resources.Load<TextAsset>("rig").text);
        public static Vector3 V(float[] a) => new Vector3(a[0], a[1], a[2]);
    }

    public enum ClockMode { Stand = 0, Start = 1, Walk = 2, Stop = 3 }

    // Gait.h GaitClock
    public class GaitClock
    {
        readonly GaitData g;
        public ClockMode mode = ClockMode.Stand;
        public float tau, s, u, tau0, Td = 1, target;
        public bool hasTarget;
        public float stopPeriod;

        public GaitClock(GaitData g) { this.g = g; Reset(); }
        public void Reset() { mode = ClockMode.Stand; tau = g.STAND_PHASE0; s = 0; hasTarget = false; stopPeriod = g.GAIT_TS; }

        static float Mjf(float x) => x * x * x * (10f + x * (-15f + 6f * x));
        static float Mji(float x) { float x4 = x * x * x * x; return x4 * (2.5f + x * (-3f + x)); }
        public static float MinJerk(float x) => Mjf(Mathf.Clamp01(x));

        public void Step(float dt, bool walk)
        {
            switch (mode)
            {
                case ClockMode.Stand:
                    s = 0;
                    if (walk) { mode = ClockMode.Start; u = 0; tau0 = tau; }
                    break;
                case ClockMode.Start:
                    u = Mathf.Min(1f, u + dt / g.RAMP_T);
                    s = Mjf(u); tau = tau0 + g.RAMP_T * Mji(u);
                    if (u >= 1) mode = ClockMode.Walk;
                    break;
                case ClockMode.Walk:
                    s = 1; tau += dt;
                    if (walk) hasTarget = false;
                    else
                    {
                        if (!hasTarget)
                        {
                            float x = tau + g.DECEL_D;
                            target = g.STAND_PHASE0 + Mathf.Ceil((x - g.STAND_PHASE0) / stopPeriod) * stopPeriod; hasTarget = true;
                        }
                        if (tau >= target - g.DECEL_D) { mode = ClockMode.Stop; u = 0; tau0 = tau; Td = 2 * (target - tau); }
                    }
                    break;
                case ClockMode.Stop:
                    u = Mathf.Min(1f, u + dt / Td);
                    s = 1 - Mjf(u); tau = tau0 + Td * (u - Mji(u));
                    if (u >= 1) { mode = ClockMode.Stand; tau = target; s = 0; hasTarget = false; }
                    break;
            }
            if (tau >= g.GAIT_TC) { tau -= g.GAIT_TC; tau0 -= g.GAIT_TC; target -= g.GAIT_TC; }
        }
    }
}

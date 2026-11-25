// BipedWalker.cs - plays the firmware gait on the rev J model, in a loop:
//   REST (q = REST_POSE_Q_DEG) -> glide to the walking start pose (min-jerk, REST_MOVE_S, as on Unlock)
//   -> STAND -> START (1 s speed ramp) -> WALK (walkCycles gait cycles) -> STOP (lands on the next step
//   boundary) -> STAND -> glide back to the rest pose -> repeat.
// The gait clock and the plan lookup are the firmware's (BipedGait.cs). The joints play the PLAN only:
// no LQR corrections, no servo lag.
//
// Body motion: "plant the stance foot". The torso is held level (pitch 0, the LQR's target) and the
// lower foot is the stance foot (both feet down: the one rolling on its arc, see Plant). Each rocker sole is a 200 mm arc; the stance sole rolls on the floor
// without slipping (the ground contact advances by the arc length rolled), or pivots on the sole's end
// when the contact runs off the arc. The torso height puts the lower foot on the floor (y = 0).
using UnityEngine;

namespace AbcBiped
{
    public enum ShowPhase { Rest, GlideToStand, Stand, Walking, Settle, GlideToRest }

    [ExecuteAlways]
    public class BipedWalker : MonoBehaviour
    {
        public Transform torso, thighL, shinL, thighR, shinR;
        [Header("Show sequence")]
        public float restHold = 1.5f;
        public float standHold = 1.0f;
        public int walkCycles = 4;          // gait cycles of 2 steps (GAIT_TC each) before the stop request
        public float settleHold = 1.2f;
        public float timeScale = 1f;
        public bool showHud = true;

        // state (read by the HUD and the frame renderer)
        public ShowPhase phase { get; private set; }
        public GaitClock clock { get; private set; }
        public readonly float[] th = new float[4];
        public float showTime { get; private set; }
        public int stanceFoot { get; private set; }   // 0 left, 1 right
        public GaitData gait { get; private set; }

        RigData rig;
        float phaseT, walkT;
        readonly float[] glideFrom = new float[4], glideTo = new float[4], tmp = new float[4];
        Vector3 pos; float groundZ; readonly float[] lastArc = new float[2]; bool planted;
        const float Dt = 1f / 200f;          // firmware control rate
        float acc;

        void OnEnable() { Init(); }

        public void Init()
        {
            gait = GaitData.Load(); rig = RigData.Load(); clock = new GaitClock(gait);
            phase = ShowPhase.Rest; phaseT = 0; walkT = 0; showTime = 0; acc = 0;
            gait.RestTh(th); pos = Vector3.zero; planted = false;
            Plant(); Apply();
        }

        void Update()
        {
            if (!Application.isPlaying) return;
            Advance(Time.deltaTime * timeScale);
        }

        // advance the show by dt seconds (200 Hz sub-steps)
        public void Advance(float dt)
        {
            if (clock == null) Init();
            acc += dt;
            while (acc >= Dt) { acc -= Dt; Tick(Dt); }
            Apply();
        }

        void Tick(float dt)
        {
            showTime += dt; phaseT += dt;
            switch (phase)
            {
                case ShowPhase.Rest:
                    gait.RestTh(th);
                    if (phaseT >= restHold) { gait.RestTh(glideFrom); gait.PlanAt(clock.tau, glideTo); Next(ShowPhase.GlideToStand); }
                    break;
                case ShowPhase.GlideToStand:
                case ShowPhase.GlideToRest:
                    float k = GaitClock.MinJerk(phaseT / gait.REST_MOVE_S);
                    for (int j = 0; j < 4; j++) th[j] = glideFrom[j] + k * (glideTo[j] - glideFrom[j]);
                    if (phaseT >= gait.REST_MOVE_S) Next(phase == ShowPhase.GlideToStand ? ShowPhase.Stand : ShowPhase.Rest);
                    break;
                case ShowPhase.Stand:
                    gait.PlanAt(clock.tau, th);
                    if (phaseT >= standHold) { walkT = 0; Next(ShowPhase.Walking); }
                    break;
                case ShowPhase.Walking:
                    walkT += dt;
                    clock.Step(dt, walkT < walkCycles * gait.GAIT_TC);
                    gait.PlanAt(clock.tau, th);
                    if (walkT > gait.RAMP_T && clock.mode == ClockMode.Stand) Next(ShowPhase.Settle);
                    break;
                case ShowPhase.Settle:
                    gait.PlanAt(clock.tau, th);
                    if (phaseT >= settleHold) { gait.PlanAt(clock.tau, glideFrom); gait.RestTh(glideTo); Next(ShowPhase.GlideToRest); }
                    break;
            }
            Plant();
        }

        void Next(ShowPhase p) { phase = p; phaseT = 0; }

        static Quaternion Rx(float a) => Quaternion.Euler(a * Mathf.Rad2Deg, 0, 0);

        // lowest point of a foot in the torso frame and its position along the sole arc [m] (+ = toe)
        Vector3 Contact(int leg, out float arc, out bool edge)
        {
            float a = th[2 * leg], b = th[2 * leg + 1];
            Vector3 hip = RigData.V(leg == 0 ? rig.hipL : rig.hipR), knee = RigData.V(leg == 0 ? rig.kneeL : rig.kneeR);
            FootData f = leg == 0 ? rig.footL : rig.footR;
            Quaternion Rs = Rx(a + b);
            Vector3 c = hip + Rx(a) * knee + Rs * RigData.V(f.arcCentre);
            Vector3 d = Quaternion.Inverse(Rs) * Vector3.down;
            float p = Mathf.Atan2(d.z, -d.y), phi = Mathf.Clamp(p, f.phiMin, f.phiMax);
            edge = phi != p;                    // contact on the heel / toe end of the sole, not on the arc
            arc = f.radius * phi;
            return c + Rs * (f.radius * new Vector3(0, -Mathf.Cos(phi), Mathf.Sin(phi)));
        }

        void Plant()
        {
            Vector3 c0 = Contact(0, out float a0, out bool e0), c1 = Contact(1, out float a1, out bool e1);
            float dy = c0.y - c1.y;
            if (!planted)
            {
                stanceFoot = c0.y <= c1.y ? 0 : 1; pos = Vector3.zero;
                groundZ = (stanceFoot == 0 ? c0 : c1).z; planted = true;
            }
            else
            {
                // a foot clearly lower (> 5 mm) is the stance foot. With both feet down, the foot still rolling on its
                // arc carries the body, not the one tipping on its heel or toe edge (landing / toe-off); else the lower one.
                int ns = dy < -0.005f ? 0 : dy > 0.005f ? 1 : e0 != e1 ? (e0 ? 1 : 0)
                       : dy < -0.0005f ? 0 : dy > 0.0005f ? 1 : stanceFoot;
                if (ns == stanceFoot) groundZ += (ns == 0 ? a0 : a1) - lastArc[ns];   // roll without slipping
                else { groundZ = pos.z + (ns == 0 ? c0 : c1).z; stanceFoot = ns; }  // new stance foot: stays put
            }
            Vector3 cs = stanceFoot == 0 ? c0 : c1;
            pos.z = groundZ - cs.z;
            pos.y = -Mathf.Min(c0.y, c1.y);
            lastArc[0] = a0; lastArc[1] = a1;
        }

        void Apply()
        {
            if (torso == null) return;
            torso.localPosition = pos;
            thighL.localRotation = Rx(th[0]); shinL.localRotation = Rx(th[1]);
            thighR.localRotation = Rx(th[2]); shinR.localRotation = Rx(th[3]);
        }

        // team joint angles q = TH_CAD - th [deg]
        public float Q(int j) => (gait.TH_CAD[j] - th[j]) * Mathf.Rad2Deg;

        public string Status()
        {
            string ph = phase == ShowPhase.Walking ? clock.mode.ToString().ToUpper() : phase.ToString();
            return string.Format("{0}   gait time {1:0.00} / {2:0.0} s   speed {3:0.00}\n" +
                                 "q [deg]  L hip {4,6:+0.0;-0.0}  L knee {5,6:+0.0;-0.0}   R hip {6,6:+0.0;-0.0}  R knee {7,6:+0.0;-0.0}\n" +
                                 "stance foot {8}   distance {9:0} mm",
                                 ph, clock.tau, gait.GAIT_TC, clock.s, Q(0), Q(1), Q(2), Q(3),
                                 stanceFoot == 0 ? "left" : "right", torso != null ? torso.localPosition.z * 1000 : 0);
        }

        GUIStyle style;
        void OnGUI()
        {
            if (!showHud || gait == null) return;
            if (style == null) style = new GUIStyle(GUI.skin.label) { fontSize = 15, normal = { textColor = Color.white } };
            GUI.color = new Color(0, 0, 0, 0.55f);
            GUI.DrawTexture(new Rect(8, 8, 560, 86), Texture2D.whiteTexture);
            GUI.color = Color.white;
            GUI.Label(new Rect(16, 12, 550, 84), "ABC biped rev J - firmware gait (gait_tables.h)\n" + Status(), style);
        }
    }
}

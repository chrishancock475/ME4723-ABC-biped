// FollowCamera.cs - keeps the robot in view: follows the torso along the walking direction (+Z) with a
// smooth lag, at a fixed offset. Keys 1-3 switch the view (three-quarter, side, front) in Play mode.
using UnityEngine;

namespace AbcBiped
{
    [ExecuteAlways]
    public class FollowCamera : MonoBehaviour
    {
        public Transform target;
        public Vector3 lookOffset = new Vector3(0, 0.11f, 0);
        public Vector3[] views = {
            new Vector3(-0.42f, 0.24f, -0.38f),   // three-quarter, from behind on the robot's left
            new Vector3(-0.55f, 0.14f, 0f),       // side (robot's left)
            new Vector3(-0.12f, 0.20f, 0.55f),    // front
        };
        public int view = 0;
        public float smoothTime = 0.6f;
        Vector3 focus, vel; bool init;

        void LateUpdate()
        {
            if (Application.isPlaying)
            {
                if (Input.GetKeyDown(KeyCode.Alpha1)) view = 0;
                if (Input.GetKeyDown(KeyCode.Alpha2)) view = 1;
                if (Input.GetKeyDown(KeyCode.Alpha3)) view = 2;
            }
            Follow(Application.isPlaying ? Time.deltaTime : 0);
        }

        public void Snap() { init = false; Follow(0); }

        public void Follow(float dt)
        {
            if (target == null) return;
            Vector3 t = new Vector3(0, 0, target.position.z) + lookOffset;   // height and side fixed: no bobbing
            if (!init || dt <= 0) { focus = t; vel = Vector3.zero; init = true; }
            else focus = Vector3.SmoothDamp(focus, t, ref vel, smoothTime, Mathf.Infinity, dt);
            transform.position = focus + views[Mathf.Clamp(view, 0, views.Length - 1)];
            transform.LookAt(focus);
        }
    }
}

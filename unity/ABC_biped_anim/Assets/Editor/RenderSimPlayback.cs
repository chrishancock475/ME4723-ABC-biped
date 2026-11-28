// RenderSimPlayback.cs - renders a run of the physics simulation (analysis/physics_tipover_sim.m) on the rev J model.
// Unlike BipedWalker (which plays the planned joint angles on a level torso), this plays what the simulation
// computed: the torso's position and tilt, the four joint angles and the sideways turn of each leg, from the
// motion.csv that 'startstop' writes into its result folder (100 Hz).
// Menu "ABC Biped/Render Sim Playback", or batch mode:
//   Unity -batchmode -projectPath . -executeMethod AbcBiped.EditorTools.RenderSimPlayback.Render -quit
//         -motion <motion.csv> [-frames <dir>] [-fps 30] [-width 1280] [-height 720] [-view 1]
//         [-pushT 5.0 -pushF 0.35]      a red arrow at the chassis for 0.4 s from pushT (pushF < 0: from the front)
// Tools/make_sim_video.py adds the text and the pitch plot and writes the GIF / MP4.
// Axes: the simulation is right-handed (X lateral with the left leg at +X, Y up, Z forward); Unity uses x = -X.
using System;
using System.Collections.Generic;
using System.Globalization;
using System.IO;
using UnityEditor;
using UnityEditor.SceneManagement;
using UnityEngine;

namespace AbcBiped.EditorTools
{
    public static class RenderSimPlayback
    {
        [Serializable] class FrameInfo { public float t; }
        [Serializable] class FrameLog { public float fps; public string motion; public List<FrameInfo> frames = new List<FrameInfo>(); }

        static string Arg(string name, string def)
        {
            var a = Environment.GetCommandLineArgs();
            for (int i = 0; i < a.Length - 1; i++) if (a[i] == "-" + name) return a[i + 1];
            return def;
        }

        static float F(string s) => float.Parse(s, CultureInfo.InvariantCulture);

        // one row of motion.csv per sample, columns by name
        class Motion
        {
            public float[] t; public Dictionary<string, float[]> col = new Dictionary<string, float[]>();
            public static Motion Load(string path)
            {
                var lines = File.ReadAllLines(path);
                var names = lines[0].Split(',');
                int n = lines.Length - 1;
                var m = new Motion();
                foreach (var nm in names) m.col[nm.Trim()] = new float[n];
                for (int i = 0; i < n; i++)
                {
                    var f = lines[i + 1].Split(',');
                    for (int k = 0; k < names.Length && k < f.Length; k++) m.col[names[k].Trim()][i] = F(f[k]);
                }
                m.t = m.col["t_s"];
                return m;
            }
            // linear interpolation at time x
            public float At(string name, float x)
            {
                var v = col[name];
                if (x <= t[0]) return v[0];
                if (x >= t[t.Length - 1]) return v[v.Length - 1];
                int lo = 0, hi = t.Length - 1;
                while (hi - lo > 1) { int mid = (lo + hi) / 2; if (t[mid] <= x) lo = mid; else hi = mid; }
                float a = (x - t[lo]) / Mathf.Max(1e-6f, t[hi] - t[lo]);
                return v[lo] + a * (v[hi] - v[lo]);
            }
            public bool Has(string name) => col.ContainsKey(name);
        }

        static Quaternion Rx(float a) => Quaternion.Euler(a * Mathf.Rad2Deg, 0, 0);

        [MenuItem("ABC Biped/Render Sim Playback")]
        public static void Render()
        {
            string motionPath = Arg("motion", "");
            if (motionPath == "" || !File.Exists(motionPath)) throw new Exception("RenderSimPlayback: give -motion <path to motion.csv>");
            string dir = Path.GetFullPath(Arg("frames", "Recordings/frames_sim"));
            int fps = int.Parse(Arg("fps", "30")), w = int.Parse(Arg("width", "1280")), h = int.Parse(Arg("height", "720"));
            int view = int.Parse(Arg("view", "1"));
            float pushT = F(Arg("pushT", "-1")), pushF = F(Arg("pushF", "0"));

            var mo = Motion.Load(motionPath);
            EditorSceneManager.OpenScene(BuildBipedScene.ScenePath);
            var walker = UnityEngine.Object.FindObjectOfType<BipedWalker>();
            var fc = UnityEngine.Object.FindObjectOfType<FollowCamera>();
            var cam = fc.GetComponent<Camera>();
            walker.enabled = false;                       // the transforms are driven from the simulation here
            Transform torso = walker.torso, thL = walker.thighL, shL = walker.shinL, thR = walker.thighR, shR = walker.shinR;
            Directory.CreateDirectory(dir);
            foreach (var f in Directory.GetFiles(dir, "f*.png")) File.Delete(f);

            // push arrow: a red bar with a head, shown at chassis height while the push acts and shortly after
            GameObject arrow = null;
            if (pushT >= 0 && pushF != 0)
            {
                arrow = new GameObject("push arrow");
                var mat = new Material(Shader.Find("Standard")) { color = new Color(0.9f, 0.1f, 0.1f) };
                var bar = GameObject.CreatePrimitive(PrimitiveType.Cube); bar.transform.SetParent(arrow.transform, false);
                bar.transform.localScale = new Vector3(0.008f, 0.008f, 0.07f); bar.transform.localPosition = new Vector3(0, 0, -0.045f);
                var head = GameObject.CreatePrimitive(PrimitiveType.Cube); head.transform.SetParent(arrow.transform, false);
                head.transform.localScale = new Vector3(0.022f, 0.022f, 0.022f); head.transform.localRotation = Quaternion.Euler(0, 45, 0);
                bar.GetComponent<Renderer>().sharedMaterial = mat; head.GetComponent<Renderer>().sharedMaterial = mat;
                arrow.SetActive(false);
            }

            float tEnd = mo.t[mo.t.Length - 1];
            int n = Mathf.FloorToInt(tEnd * fps) + 1;
            var rt = new RenderTexture(w, h, 24, RenderTextureFormat.ARGB32) { antiAliasing = 8 };
            var tex = new Texture2D(w, h, TextureFormat.RGB24, false);
            cam.targetTexture = rt;
            var log = new FrameLog { fps = fps, motion = motionPath };
            float dt = 1f / fps;
            bool roll = mo.Has("rhoL");
            try
            {
                for (int i = 0; i < n; i++)
                {
                    float t = i * dt;
                    Vector3 up = new Vector3(-mo.At("upX", t), mo.At("upY", t), mo.At("upZ", t));
                    Vector3 fwd = new Vector3(-mo.At("fwdX", t), mo.At("fwdY", t), mo.At("fwdZ", t));
                    torso.localPosition = new Vector3(-mo.At("hipX", t), mo.At("hipY", t), mo.At("hipZ", t));
                    torso.localRotation = Quaternion.LookRotation(fwd, up);
                    float rL = roll ? mo.At("rhoL", t) : 0, rR = roll ? mo.At("rhoR", t) : 0;
                    // sideways turn about the forward axis: +rho about sim +Z is -rho about Unity z (x is mirrored)
                    thL.localRotation = Quaternion.AngleAxis(-rL * Mathf.Rad2Deg, Vector3.forward) * Rx(mo.At("thLh", t));
                    thR.localRotation = Quaternion.AngleAxis(-rR * Mathf.Rad2Deg, Vector3.forward) * Rx(mo.At("thRh", t));
                    shL.localRotation = Rx(mo.At("thLk", t)); shR.localRotation = Rx(mo.At("thRk", t));
                    if (arrow != null)
                    {
                        bool on = t >= pushT - 0.02f && t <= pushT + 0.4f;
                        arrow.SetActive(on);
                        if (on)
                        {
                            float s = pushF > 0 ? 1 : -1;      // + = pushed forward: the arrow comes from behind
                            arrow.transform.position = torso.position + new Vector3(0, 0.03f, -s * 0.045f);
                            arrow.transform.rotation = Quaternion.LookRotation(new Vector3(0, 0, s), Vector3.up);
                        }
                    }
                    if (i == 0) { fc.view = view; fc.Snap(); } else fc.Follow(dt);
                    cam.Render();
                    RenderTexture.active = rt;
                    tex.ReadPixels(new Rect(0, 0, w, h), 0, 0); tex.Apply();
                    File.WriteAllBytes(Path.Combine(dir, string.Format("f{0:00000}.png", i)), tex.EncodeToPNG());
                    log.frames.Add(new FrameInfo { t = t });
                    if (i % 60 == 0) EditorUtility.DisplayProgressBar("Render sim playback", i + " / " + n, (float)i / n);
                }
            }
            finally
            {
                cam.targetTexture = null; RenderTexture.active = null; rt.Release();
                if (arrow != null) UnityEngine.Object.DestroyImmediate(arrow);
                EditorUtility.ClearProgressBar();
            }
            File.WriteAllText(Path.Combine(dir, "frames.json"), JsonUtility.ToJson(log, true));
            Debug.Log(string.Format("sim playback: rendered {0} frames ({1:0.0} s) of {2} to {3}", n, n * dt, motionPath, dir));
        }
    }
}

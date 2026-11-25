// RenderBipedFrames.cs - renders one full show loop of BipedWalk.unity to PNG frames (fixed time step, so the
// result does not depend on the PC's speed), plus frames.json with the HUD text of each frame.
// Menu "ABC Biped/Render Frames", or batch mode:
//   Unity -batchmode -projectPath . -executeMethod AbcBiped.EditorTools.RenderBipedFrames.Render -quit
//         [-frames <dir>] [-fps 30] [-width 1280] [-height 720] [-view 0]
// Tools/make_video.py turns the frames into a GIF (and an MP4 through MATLAB, if it is installed).
using System;
using System.Collections.Generic;
using System.IO;
using UnityEditor;
using UnityEditor.SceneManagement;
using UnityEngine;

namespace AbcBiped.EditorTools
{
    public static class RenderBipedFrames
    {
        [Serializable] class FrameInfo { public float t; public string status; }
        [Serializable] class FrameLog { public float fps; public string header; public List<FrameInfo> frames = new List<FrameInfo>(); }

        static string Arg(string name, string def)
        {
            var a = Environment.GetCommandLineArgs();
            for (int i = 0; i < a.Length - 1; i++) if (a[i] == "-" + name) return a[i + 1];
            return def;
        }

        [MenuItem("ABC Biped/Render Frames")]
        public static void Render()
        {
            string dir = Path.GetFullPath(Arg("frames", "Recordings/frames"));
            int fps = int.Parse(Arg("fps", "30")), w = int.Parse(Arg("width", "1280")), h = int.Parse(Arg("height", "720"));
            int view = int.Parse(Arg("view", "0"));
            EditorSceneManager.OpenScene(BuildBipedScene.ScenePath);
            var walker = UnityEngine.Object.FindObjectOfType<BipedWalker>();
            var fc = UnityEngine.Object.FindObjectOfType<FollowCamera>();
            var cam = fc.GetComponent<Camera>();
            Directory.CreateDirectory(dir);
            foreach (var f in Directory.GetFiles(dir, "f*.png")) File.Delete(f);

            walker.Init(); fc.view = view; fc.Snap();
            var g = walker.gait;
            // one loop: rest, glide, stand, walk (ramp + cycles + stop), settle, glide back, rest again
            float loop = walker.restHold + g.REST_MOVE_S + walker.standHold + g.RAMP_T + walker.walkCycles * g.GAIT_TC
                         + g.GAIT_TS + walker.settleHold + g.REST_MOVE_S + 0.5f;
            int n = Mathf.CeilToInt(loop * fps);
            var rt = new RenderTexture(w, h, 24, RenderTextureFormat.ARGB32) { antiAliasing = 8 };
            var tex = new Texture2D(w, h, TextureFormat.RGB24, false);
            cam.targetTexture = rt;
            var log = new FrameLog { fps = fps, header = "ABC biped rev J - firmware gait (gait_tables.h)" };
            float dt = 1f / fps;
            try
            {
                for (int i = 0; i < n; i++)
                {
                    if (i > 0) walker.Advance(dt);
                    fc.Follow(i == 0 ? 0 : dt);
                    cam.Render();
                    RenderTexture.active = rt;
                    tex.ReadPixels(new Rect(0, 0, w, h), 0, 0); tex.Apply();
                    File.WriteAllBytes(Path.Combine(dir, string.Format("f{0:00000}.png", i)), tex.EncodeToPNG());
                    log.frames.Add(new FrameInfo { t = walker.showTime, status = walker.Status() });
                    if (i % 60 == 0) EditorUtility.DisplayProgressBar("Render frames", i + " / " + n, (float)i / n);
                }
            }
            finally
            {
                cam.targetTexture = null; RenderTexture.active = null; rt.Release();
                EditorUtility.ClearProgressBar();
            }
            File.WriteAllText(Path.Combine(dir, "frames.json"), JsonUtility.ToJson(log, true));
            Debug.Log(string.Format("rendered {0} frames ({1:0.0} s) to {2}", n, n * dt, dir));
        }
    }
}

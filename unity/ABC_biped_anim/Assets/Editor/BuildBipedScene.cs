// BuildBipedScene.cs - menu "ABC Biped/Build Scene": builds Assets/Scenes/BipedWalk.unity from the generated data
// (BipedData/Resources/rig.json, BipedData/meshes/*.obj): the rev J robot as a joint hierarchy
//   ABC Biped (BipedWalker) / Torso / Hip L / Knee L, Hip R / Knee R
// plus a 50 mm checker floor, a light and the follow camera. Batch mode: -executeMethod AbcBiped.EditorTools.BuildBipedScene.Build
using System.IO;
using System.Linq;
using UnityEditor;
using UnityEditor.SceneManagement;
using UnityEngine;
using UnityEngine.Rendering;

namespace AbcBiped.EditorTools
{
    public static class BuildBipedScene
    {
        const string Data = "Assets/BipedData";
        public const string ScenePath = "Assets/Scenes/BipedWalk.unity";

        static Color MatColour(string m)   // analysis/cad/render_revJ.m palette
        {
            switch (m)
            {
                case "servo": return new Color(0.25f, 0.45f, 0.85f);
                case "horn": return new Color(0.97f, 0.97f, 0.97f);
                case "hardware": return new Color(0.2f, 0.2f, 0.22f);
                case "board": return new Color(0.1f, 0.55f, 0.45f);
                case "xt30": return new Color(0.85f, 0.75f, 0.1f);
                case "holder": return new Color(0.6f, 0.6f, 0.6f);
                default: return new Color(0.95f, 0.55f, 0.2f);   // printed ABS
            }
        }

        static Material Mat(string name, Color c, float gloss, float metal = 0)
        {
            Directory.CreateDirectory(Data + "/Materials");
            string p = Data + "/Materials/" + name + ".mat";
            var m = AssetDatabase.LoadAssetAtPath<Material>(p);
            if (m == null) { m = new Material(Shader.Find("Standard")); AssetDatabase.CreateAsset(m, p); }
            m.color = c; m.SetFloat("_Glossiness", gloss); m.SetFloat("_Metallic", metal);
            EditorUtility.SetDirty(m);
            return m;
        }

        [MenuItem("ABC Biped/Build Scene")]
        public static void Build()
        {
            AssetDatabase.Refresh();
            var rig = JsonUtility.FromJson<RigData>(File.ReadAllText(Data + "/Resources/rig.json"));
            var scene = EditorSceneManager.NewScene(NewSceneSetup.EmptyScene, NewSceneMode.Single);

            // robot hierarchy
            var root = new GameObject("ABC Biped");
            var torso = new GameObject("Torso").transform; torso.SetParent(root.transform, false);
            Transform hipL = Child(torso, "Hip L", RigData.V(rig.hipL)), hipR = Child(torso, "Hip R", RigData.V(rig.hipR));
            Transform kneeL = Child(hipL, "Knee L", RigData.V(rig.kneeL)), kneeR = Child(hipR, "Knee R", RigData.V(rig.kneeR));
            var bodies = new System.Collections.Generic.Dictionary<string, Transform> {
                { "torso", torso }, { "thighL", hipL }, { "thighR", hipR }, { "shinL", kneeL }, { "shinR", kneeR } };
            string log = "";
            foreach (var e in rig.meshes)
            {
                string p = Data + "/" + e.file;
                var mesh = AssetDatabase.LoadAllAssetsAtPath(p).OfType<Mesh>().FirstOrDefault();
                if (mesh == null) { Debug.LogError("no mesh in " + p); continue; }
                var go = new GameObject(e.body + " " + e.material);
                go.transform.SetParent(bodies[e.body], false);
                go.AddComponent<MeshFilter>().sharedMesh = mesh;
                var mr = go.AddComponent<MeshRenderer>();
                bool metal = e.material == "hardware";
                mr.sharedMaterial = Mat("biped_" + e.material, MatColour(e.material), metal ? 0.55f : e.material == "printed" ? 0.25f : 0.4f, metal ? 0.6f : 0);
                log += string.Format("{0}: {1} verts, bounds min {2} max {3}\n", e.file, mesh.vertexCount, mesh.bounds.min.ToString("F4"), mesh.bounds.max.ToString("F4"));
            }
            var walker = root.AddComponent<BipedWalker>();
            walker.torso = torso; walker.thighL = hipL; walker.shinL = kneeL; walker.thighR = hipR; walker.shinR = kneeR;

            // floor: 2 x 60 m, 50 mm checker squares
            var floor = GameObject.CreatePrimitive(PrimitiveType.Plane); floor.name = "Floor";
            floor.transform.localScale = new Vector3(0.2f, 1, 6f); floor.transform.position = new Vector3(0, 0, 28f);
            Object.DestroyImmediate(floor.GetComponent<Collider>());
            var fm = Mat("floor_checker", Color.white, 0.15f);
            fm.mainTexture = Checker(); fm.mainTextureScale = new Vector2(2f / 0.1f, 60f / 0.1f);
            floor.GetComponent<MeshRenderer>().sharedMaterial = fm;

            // light
            var sun = new GameObject("Sun").AddComponent<Light>();
            sun.type = LightType.Directional; sun.intensity = 1.1f; sun.color = new Color(1f, 0.97f, 0.92f);
            sun.shadows = LightShadows.Soft; sun.shadowStrength = 0.75f; sun.shadowBias = 0.01f; sun.shadowNormalBias = 0.1f;
            sun.transform.rotation = Quaternion.Euler(42, 40, 0);   // over the camera's shoulder (cameras sit at -x)
            RenderSettings.ambientMode = AmbientMode.Trilight;
            RenderSettings.ambientSkyColor = new Color(0.62f, 0.68f, 0.78f);
            RenderSettings.ambientEquatorColor = new Color(0.5f, 0.5f, 0.5f);
            RenderSettings.ambientGroundColor = new Color(0.3f, 0.28f, 0.26f);
            QualitySettings.shadowDistance = 4f; QualitySettings.shadowCascades = 2;
            QualitySettings.antiAliasing = 8;

            // camera
            var cam = new GameObject("Follow Camera").AddComponent<Camera>(); cam.tag = "MainCamera";
            cam.gameObject.AddComponent<AudioListener>();
            cam.clearFlags = CameraClearFlags.SolidColor; cam.backgroundColor = new Color(0.80f, 0.86f, 0.92f);
            cam.fieldOfView = 35; cam.nearClipPlane = 0.01f; cam.farClipPlane = 60f;
            var fc = cam.gameObject.AddComponent<FollowCamera>(); fc.target = torso;
            RenderSettings.fog = true; RenderSettings.fogMode = FogMode.Linear; RenderSettings.fogColor = cam.backgroundColor;
            RenderSettings.fogStartDistance = 3f; RenderSettings.fogEndDistance = 12f;

            walker.Init(); fc.Snap();
            Directory.CreateDirectory("Assets/Scenes");
            EditorSceneManager.SaveScene(scene, ScenePath);
            EditorBuildSettings.scenes = new[] { new EditorBuildSettingsScene(ScenePath, true) };
            AssetDatabase.SaveAssets();
            File.WriteAllText("Logs/build_scene_log.txt", log);
            Debug.Log("ABC biped scene built: " + ScenePath + "\n" + log);
        }

        static Transform Child(Transform parent, string name, Vector3 localPos)
        {
            var t = new GameObject(name).transform; t.SetParent(parent, false); t.localPosition = localPos; return t;
        }

        static Texture2D Checker()
        {
            string p = Data + "/Materials/floor_checker.asset";
            var t = AssetDatabase.LoadAssetAtPath<Texture2D>(p);
            if (t != null) return t;
            const int n = 64;
            t = new Texture2D(n, n, TextureFormat.RGBA32, true) { wrapMode = TextureWrapMode.Repeat, filterMode = FilterMode.Trilinear, anisoLevel = 8 };
            Color a = new Color(0.86f, 0.86f, 0.84f), b = new Color(0.70f, 0.71f, 0.72f);
            for (int y = 0; y < n; y++)
                for (int x = 0; x < n; x++)
                    t.SetPixel(x, y, ((x < n / 2) ^ (y < n / 2)) ? a : b);
            t.Apply(true);
            AssetDatabase.CreateAsset(t, p);
            return t;
        }
    }
}

// SwTess.cs - read-only: tessellate every solid body of every part component (assembly coordinates)
// and write one binary STL (mm) per component. Also reports bodies of a part (hidden/visible).
using System;
using System.IO;
using System.Text;
using System.Collections.Generic;
using SolidWorks.Interop.sldworks;
using SolidWorks.Interop.swconst;

public static class SwTess
{
    static void WriteStl(string path, List<float> tri)
    {
        int n = tri.Count / 9;
        using (var bw = new BinaryWriter(File.Create(path)))
        {
            bw.Write(new byte[80]); bw.Write((uint)n);
            for (int i = 0; i < n; i++)
            {
                bw.Write(0f); bw.Write(0f); bw.Write(0f);
                for (int k = 0; k < 9; k++) bw.Write(tri[9 * i + k]);
                bw.Write((ushort)0);
            }
        }
    }

    static int AddBody(Body2 b, List<float> tri) { return AddBody(b, tri, null); }

    // xf = component Transform2.ArrayData (row-vector convention: p_asm = p * R + t), or null
    static int AddBody(Body2 b, List<float> tri, double[] xf)
    {
        int n = 0;
        object[] faces = (object[])b.GetFaces();
        if (faces == null) return 0;
        foreach (object fo in faces)
        {
            float[] t = (float[])((Face2)fo).GetTessTriangles(true);
            if (t == null) continue;
            for (int i = 0; i < t.Length; i += 3)
            {
                double x = t[i], y = t[i + 1], z = t[i + 2];
                if (xf != null)
                {
                    double X = x * xf[0] + y * xf[3] + z * xf[6] + xf[9];
                    double Y = x * xf[1] + y * xf[4] + z * xf[7] + xf[10];
                    double Z = x * xf[2] + y * xf[5] + z * xf[8] + xf[11];
                    x = X; y = Y; z = Z;
                }
                tri.Add((float)(x * 1000)); tri.Add((float)(y * 1000)); tri.Add((float)(z * 1000));
            }
            n += t.Length / 9;
        }
        return n;
    }

    public static string Components(string asmPath, string outDir)
    {
        var sb = new StringBuilder();
        ModelDoc2 doc = SwTools.OpenReadOnly(asmPath);
        AssemblyDoc asm = (AssemblyDoc)doc;
        asm.ResolveAllLightWeightComponents(false);
        foreach (object o in (object[])asm.GetComponents(false))
        {
            Component2 c = (Component2)o;
            try
            {
                object bi;
                object[] bodies = (object[])c.GetBodies3((int)swBodyType_e.swSolidBody, out bi);
                if (bodies == null || bodies.Length == 0) { sb.AppendLine(c.Name2 + ": no solid bodies"); continue; }
                var tri = new List<float>();
                int nt = 0;
                double[] xf = (double[])c.Transform2.ArrayData;
                foreach (object bo in bodies) nt += AddBody((Body2)bo, tri, xf);
                string fn = c.Name2.Replace("/", "__").Replace(" ", "_") + ".stl";
                WriteStl(Path.Combine(outDir, fn), tri);
                sb.AppendLine(c.Name2 + ": " + bodies.Length + " bodies, " + nt + " triangles -> " + fn);
            }
            catch (Exception ex) { sb.AppendLine(c.Name2 + ": error " + ex.Message); }
        }
        App().CloseDoc(doc.GetTitle());
        return sb.ToString();
    }

    // Part file: list all bodies (solid, visible?) and write the solid ones to an STL in PART coordinates
    public static string PartBodies(string partPath, string outStl)
    {
        var sb = new StringBuilder();
        ModelDoc2 doc = SwTools.OpenReadOnly(partPath);
        PartDoc part = (PartDoc)doc;
        object[] all = (object[])part.GetBodies2((int)swBodyType_e.swAllBodies, false);
        var tri = new List<float>();
        if (all != null)
            foreach (object bo in all)
            {
                Body2 b = (Body2)bo;
                sb.AppendLine("  body " + b.Name + " type " + b.GetType() + " visible " + b.Visible);
                if (b.GetType() == (int)swBodyType_e.swSolidBody) AddBody(b, tri);
            }
        if (tri.Count > 0) WriteStl(outStl, tri);
        sb.AppendLine("  triangles " + tri.Count / 9);
        App().CloseDoc(doc.GetTitle());
        return sb.ToString();
    }

    static SldWorks App() { return SwTools.App; }
}

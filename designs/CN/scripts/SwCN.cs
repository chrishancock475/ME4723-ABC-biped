// SwCN.cs - extra read-only helpers for CN's design (all levels of the assembly tree).
using System;
using System.Text;
using System.Collections.Generic;
using SolidWorks.Interop.sldworks;
using SolidWorks.Interop.swconst;

public static class SwCN
{
    static string F(double v) { return v.ToString("F2", System.Globalization.CultureInfo.InvariantCulture); }

    // Every component at every level: name, file, suppressed, rotation + translation (mm), box (mm)
    public static string Tree(string asmPath)
    {
        ModelDoc2 doc = SwTools.OpenReadOnly(asmPath);
        AssemblyDoc asm = (AssemblyDoc)doc;
        asm.ResolveAllLightWeightComponents(false);
        var sb = new StringBuilder();
        foreach (object o in (object[])asm.GetComponents(false))
        {
            Component2 c = (Component2)o;
            string file = "";
            try { file = System.IO.Path.GetFileName(c.GetPathName()); } catch { }
            sb.Append(c.Name2 + " | " + file + (c.IsSuppressed() ? " | SUPPRESSED" : ""));
            try
            {
                double[] t = (double[])c.Transform2.ArrayData;
                sb.Append(" | rot [" + F(t[0]) + " " + F(t[1]) + " " + F(t[2]) + "; " + F(t[3]) + " " + F(t[4]) + " " + F(t[5]) + "; " + F(t[6]) + " " + F(t[7]) + " " + F(t[8]) + "]");
                sb.Append(" | pos (" + F(t[9] * 1000) + ", " + F(t[10] * 1000) + ", " + F(t[11] * 1000) + ")");
            }
            catch { }
            try
            {
                double[] b = (double[])c.GetBox(false, false);
                sb.Append(" | box (" + F(b[0] * 1000) + "," + F(b[1] * 1000) + "," + F(b[2] * 1000) + ")-(" + F(b[3] * 1000) + "," + F(b[4] * 1000) + "," + F(b[5] * 1000) + ")");
            }
            catch { }
            sb.AppendLine();
        }
        return sb.ToString();
    }

    // Cylindrical faces (r <= maxR mm) of every PART component at every level, in assembly coordinates
    public static string Cylinders(string asmPath, double maxRadiusMm)
    {
        var sb = new StringBuilder();
        ModelDoc2 doc = SwTools.OpenReadOnly(asmPath);
        AssemblyDoc asm = (AssemblyDoc)doc;
        asm.ResolveAllLightWeightComponents(false);
        MathUtility mu = (MathUtility)SwTools.App.GetMathUtility();
        foreach (object o in (object[])asm.GetComponents(false))
        {
            Component2 c = (Component2)o;
            try
            {
                object bi;
                object[] bodies = (object[])c.GetBodies3((int)swBodyType_e.swSolidBody, out bi);
                if (bodies == null) continue;
                sb.AppendLine("=== " + c.Name2);
                MathTransform xf = c.Transform2;
                var seen = new HashSet<string>();
                foreach (object bo in bodies)
                {
                    object[] faces = (object[])((Body2)bo).GetFaces();
                    if (faces == null) continue;
                    foreach (object fo in faces)
                    {
                        Face2 f = (Face2)fo;
                        Surface s = (Surface)f.GetSurface();
                        if (!s.IsCylinder()) continue;
                        double[] p = (double[])s.CylinderParams;
                        double r = p[6] * 1000;
                        if (r > maxRadiusMm) continue;
                        // GetBodies3 returns part-space geometry: move point and axis into assembly space
                        double[] t = (double[])xf.ArrayData;
                        double X = p[0] * t[0] + p[1] * t[3] + p[2] * t[6] + t[9];
                        double Y = p[0] * t[1] + p[1] * t[4] + p[2] * t[7] + t[10];
                        double Z = p[0] * t[2] + p[1] * t[5] + p[2] * t[8] + t[11];
                        double AX = p[3] * t[0] + p[4] * t[3] + p[5] * t[6];
                        double AY = p[3] * t[1] + p[4] * t[4] + p[5] * t[7];
                        double AZ = p[3] * t[2] + p[4] * t[5] + p[5] * t[8];
                        p[0] = X; p[1] = Y; p[2] = Z; p[3] = AX; p[4] = AY; p[5] = AZ;
                        double[] box = (double[])f.GetBox();   // part space
                        string key = string.Format("{0:F1}|{1:F0}|{2:F0}|{3:F0}", r, p[0] * 1000, p[1] * 1000, p[2] * 1000);
                        if (!seen.Add(key)) continue;
                        sb.AppendFormat("  r={0,5:F2} axis=({1,5:F2},{2,5:F2},{3,5:F2}) pt=({4,7:F1},{5,7:F1},{6,7:F1}) faceBox=({7:F1},{8:F1},{9:F1})-({10:F1},{11:F1},{12:F1})\n",
                            r, p[3], p[4], p[5], p[0] * 1000, p[1] * 1000, p[2] * 1000,
                            box[0] * 1000, box[1] * 1000, box[2] * 1000, box[3] * 1000, box[4] * 1000, box[5] * 1000);
                    }
                }
            }
            catch (Exception ex) { sb.AppendLine("  error on " + c.Name2 + ": " + ex.Message); }
        }
        return sb.ToString();
    }

    // Mates: name, type, suppressed, entities' components
    public static string Mates(string asmPath)
    {
        ModelDoc2 doc = SwTools.OpenReadOnly(asmPath);
        var sb = new StringBuilder();
        Feature f = (Feature)doc.FirstFeature();
        while (f != null)
        {
            if (f.GetTypeName2() == "MateGroup")
            {
                Feature m = (Feature)f.GetFirstSubFeature();
                while (m != null)
                {
                    string line = m.Name + " [" + m.GetTypeName2() + "]" + (m.IsSuppressed() ? " SUPPRESSED" : "");
                    try
                    {
                        Mate2 mt = m.GetSpecificFeature2() as Mate2;
                        if (mt != null)
                        {
                            line += " type " + mt.Type;
                            for (int i = 0; i < mt.GetMateEntityCount(); i++)
                            {
                                MateEntity2 me = mt.MateEntity(i);
                                Component2 rc = me.ReferenceComponent;
                                line += " | " + (rc == null ? "?" : rc.Name2) + " ent" + me.ReferenceType2;
                            }
                        }
                    }
                    catch { }
                    sb.AppendLine(line);
                    m = (Feature)m.GetNextSubFeature();
                }
            }
            f = (Feature)f.GetNextFeature();
        }
        return sb.ToString();
    }
}

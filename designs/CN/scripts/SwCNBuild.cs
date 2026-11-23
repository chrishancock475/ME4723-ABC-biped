// SwCNBuild.cs - helpers for editing the COPY of CN's assembly
using System;
using System.Text;
using SolidWorks.Interop.sldworks;
using SolidWorks.Interop.swconst;

public static class SwCNBuild
{
    // set a top-level component's placement: rotation rows r (row-vector convention p_asm = p R + t), t in metres
    public static string SetXf(ModelDoc2 asmDoc, string compName, double[] r, double[] t)
    {
        foreach (object o in (object[])((AssemblyDoc)asmDoc).GetComponents(true))
        {
            Component2 c = (Component2)o;
            if (c.Name2 != compName) continue;
            MathUtility mu = (MathUtility)SwTools.App.GetMathUtility();
            c.Transform2 = (MathTransform)mu.CreateTransform(new double[] { r[0], r[1], r[2], r[3], r[4], r[5], r[6], r[7], r[8], t[0], t[1], t[2], 1, 0, 0, 0 });
            asmDoc.ForceRebuild3(false);
            double[] b = (double[])c.GetBox(false, false);
            return string.Format("placed {0}: box x[{1:F1},{2:F1}] y[{3:F1},{4:F1}] z[{5:F1},{6:F1}] mm", compName,
                b[0] * 1000, b[3] * 1000, b[1] * 1000, b[4] * 1000, b[2] * 1000, b[5] * 1000);
        }
        return "SetXf: " + compName + " not found";
    }

    // hide sketches/planes/axes so pictures zoom to the robot (stray long sketch lines in CN's parts)
    public static void HideAllTypes(ModelDoc2 doc)
    {
        doc.Extension.SetUserPreferenceToggle((int)swUserPreferenceToggle_e.swViewDisplayHideAllTypes, 0, true);
        doc.GraphicsRedraw2();
    }

    // round hole along model X through everything, centred at (y, z) [m] (Right Plane sketch, as SwBuild.CylinderX)
    public static string CutCylinderX(ModelDoc2 doc, double y, double z, double radius, string name)
    {
        doc.ClearSelection2(true);
        if (!doc.Extension.SelectByID2("Right Plane", "PLANE", 0, 0, 0, false, 0, null, 0)) return "no Right Plane";
        doc.SketchManager.InsertSketch(true); doc.SketchManager.AddToDB = true;
        doc.SketchManager.CreateCircleByRadius(z, y, 0, radius);
        doc.SketchManager.AddToDB = false;
        Feature f = (Feature)doc.FeatureManager.FeatureCut4(true, false, false,
            (int)swEndConditions_e.swEndCondThroughAll, (int)swEndConditions_e.swEndCondThroughAll, 0, 0,
            false, false, false, false, 0, 0, false, false, false, false, false, true, true, false, false, false,
            (int)swStartConditions_e.swStartSketchPlane, 0, false, false);
        if (f == null) return name + ": cut FAILED"; f.Name = name; return name + ": ok";
    }

    // merge every solid body of a part into one (so it prints and meshes as one solid)
    public static string CombineAll(ModelDoc2 doc, string name)
    {
        object[] bodies = (object[])((PartDoc)doc).GetBodies2((int)swBodyType_e.swSolidBody, true);
        if (bodies == null || bodies.Length < 2) return name + ": nothing to combine";
        doc.ClearSelection2(true);
        SelectData sd = (SelectData)((SelectionMgr)doc.SelectionManager).CreateSelectData();
        foreach (object b in bodies) ((Body2)b).Select2(true, sd);
        Feature f = (Feature)doc.FeatureManager.InsertCombineFeature((int)swBodyOperationType_e.SWBODYADD, null, null);
        if (f == null) return name + ": combine FAILED (" + bodies.Length + " bodies)";
        f.Name = name; return name + ": combined " + bodies.Length + " bodies";
    }

    public static string PartReport(ModelDoc2 doc)
    {
        doc.ForceRebuild3(false);
        MassProperty mp = (MassProperty)doc.Extension.CreateMassProperty();
        double[] c = (double[])mp.CenterOfMass; double[] b = (double[])((PartDoc)doc).GetPartBox(true);
        object[] bodies = (object[])((PartDoc)doc).GetBodies2((int)swBodyType_e.swSolidBody, true);
        return string.Format("volume {0:F2} cm3 | COM ({1:F1}, {2:F1}, {3:F1}) mm | box x[{4:F1},{5:F1}] y[{6:F1},{7:F1}] z[{8:F1},{9:F1}] | bodies {10}",
            mp.Volume * 1e6, c[0] * 1000, c[1] * 1000, c[2] * 1000, b[0] * 1000, b[3] * 1000, b[1] * 1000, b[4] * 1000, b[2] * 1000, b[5] * 1000,
            bodies == null ? 0 : bodies.Length);
    }

    public static string AllComponentPaths(ModelDoc2 asmDoc)
    {
        var sb = new StringBuilder();
        foreach (object o in (object[])((AssemblyDoc)asmDoc).GetComponents(false))
        {
            Component2 c = (Component2)o;
            sb.AppendLine("  " + c.Name2 + (c.IsSuppressed() ? " (suppressed)" : "") + " -> " + c.GetPathName());
        }
        return sb.ToString();
    }
}

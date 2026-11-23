// SwFea.cs - linear static FEA through the SOLIDWORKS Simulation API (ABS from the library).
// Faces are picked by geometry: cylindrical faces by radius and by the axis point's local z (mm).
using System;
using System.Collections.Generic;
using System.Text;
using SolidWorks.Interop.sldworks;
using SolidWorks.Interop.swconst;
using SolidWorks.Interop.cosworks;

public static class SwFea
{
    static SldWorks App { get { return SwTools.App; } }
    const string Lib = @"C:\Program Files\SOLIDWORKS Corp\SOLIDWORKS\lang\english\sldmaterials\solidworks materials.sldmat";

    static CosmosWorks Cw()
    {
        // documented ProgID of the Simulation add-in object is "CosmosWorks.CosmosWorks"
        object a = App.GetAddInObject("CosmosWorks.CosmosWorks");
        int st = 0;
        if (a == null) { st = App.LoadAddIn(@"C:\Program Files\SOLIDWORKS Corp\SOLIDWORKS\Simulation\cosworks.dll"); a = App.GetAddInObject("CosmosWorks.CosmosWorks"); }
        if (a == null) throw new Exception("Simulation add-in not available (LoadAddIn status " + st + ")");
        return ((CwAddincallback)a).CosmosWorks;
    }

    // cylindrical faces with radius in [rMin, rMax] mm and axis point z in [zMin, zMax] mm
    public static object[] Cyl(ModelDoc2 doc, double rMin, double rMax, double zMin, double zMax)
    {
        var list = new List<object>();
        object[] bodies = (object[])((PartDoc)doc).GetBodies2((int)swBodyType_e.swSolidBody, true);
        foreach (object bo in bodies)
            foreach (object fo in (object[])((Body2)bo).GetFaces())
            {
                Surface s = (Surface)((Face2)fo).GetSurface();
                if (!s.IsCylinder()) continue;
                double[] p = (double[])s.CylinderParams;
                double r = p[6] * 1000, z = p[2] * 1000;
                if (r >= rMin && r <= rMax && z >= zMin && z <= zMax) list.Add(fo);
            }
        return list.ToArray();
    }

    // one load case: fixed faces, then either a normal force (N), a torque (N m) about a cylindrical face,
    // or a force along part -Y/+Y using the Top Plane as reference.
    public static string Run(string partPath, string name, string fixSpec, string loadKind, string loadSpec, double value, double elemMm)
    {
        var sb = new StringBuilder();
        int e = 0, w = 0;
        ModelDoc2 doc = App.OpenDoc6(partPath, (int)swDocumentTypes_e.swDocPART, (int)swOpenDocOptions_e.swOpenDocOptions_Silent, "", ref e, ref w);
        if (doc == null) return name + ": open failed " + e;
        App.ActivateDoc3(doc.GetTitle(), false, 0, ref e);
        try
        {
            CosmosWorks cw = Cw();
            CWModelDoc md = (CWModelDoc)cw.ActiveDoc;
            CWStudyManager sm = (CWStudyManager)md.StudyManager;
            CWStudy st = (CWStudy)sm.CreateNewStudy3(name, (int)swsAnalysisStudyType_e.swsAnalysisStudyTypeStatic, 0, out e);
            if (st == null) return name + ": study failed " + e;
            CWSolidManager solm = (CWSolidManager)st.SolidManager;
            CWSolidComponent sc = (CWSolidComponent)solm.GetComponentAt(0, out e);
            CWSolidBody body = (CWSolidBody)sc.GetSolidBodyAt(0, out e);
            bool matOk = body.SetLibraryMaterial2(Lib, "ABS");
            CWLoadsAndRestraintsManager lbc = (CWLoadsAndRestraintsManager)st.LoadsAndRestraintsManager;
            object[] fix = Pick(doc, fixSpec);
            lbc.AddRestraint((int)swsRestraintType_e.swsRestraintTypeFixed, fix, null, out e);
            sb.AppendFormat("{0}: material ABS {1}, fixed faces {2} (err {3})", name, matOk, fix.Length, e);
            object[] lf = Pick(doc, loadSpec);
            int le;
            if (loadKind == "normal")
                lbc.AddForce3((int)swsForceType_e.swsForceTypeNormal, 0, -1, 0, 0, 0, null, null, false, false, 0, 0, 0, value, null, false, false, lf, null, false, out le);
            else if (loadKind == "torque")
                lbc.AddForce3((int)swsForceType_e.swsForceTypeTorque, 0, -1, 0, 0, 0, null, null, false, false, 0, 0, 0, value, null, false, false, lf, lf[0], false, out le);
            else
            {   // force normal to Top Plane (part Y direction)
                doc.ClearSelection2(true);
                doc.Extension.SelectByID2("Top Plane", "PLANE", 0, 0, 0, false, 0, null, 0);
                object plane = ((SelectionMgr)doc.SelectionManager).GetSelectedObject6(1, -1);
                int[] comps = new int[] { 0, 0, 1, 0, 0, 0 };
                double[] vals = new double[] { 0, 0, value, 0, 0, 0 };
                lbc.AddForce3((int)swsForceType_e.swsForceTypeForceOrMoment, 0, 1, 0, 0, 0, null, vals, false, false, 0, 0, 0, 0, comps, false, false, lf, plane, false, out le);
            }
            sb.AppendFormat(" | load {0} {1} on {2} faces (err {3})", loadKind, value, lf.Length, le);
            CWMesh mesh = (CWMesh)st.Mesh;
            mesh.Quality = 1;
            int me = st.CreateMesh(0, elemMm, elemMm * 0.05);
            int re = st.RunAnalysis();
            sb.AppendFormat(" | mesh err {0}, run err {1}", me, re);
            CWResults res = (CWResults)st.Results;
            if (res != null)
            {
                object[] vm = (object[])ToObj(res.GetMinMaxStress((int)swsStressComponent_e.swsStressComponentVON, 0, 1, null, 3, out e));
                object[] ur = (object[])ToObj(res.GetMinMaxDisplacement((int)swsDisplacementComponent_e.swsDisplacementComponentURES, 1, null, 0, out e));
                sb.AppendFormat(" | max von Mises {0:F2} MPa | max displacement {1:F3} mm", Convert.ToDouble(vm[3]), Convert.ToDouble(ur[3]));
            }
            else sb.Append(" | no results");
        }
        catch (Exception ex) { sb.Append(" | ERROR " + ex.Message); }
        App.CloseDoc(doc.GetTitle());   // never saved
        return sb.ToString();
    }

    static object ToObj(object o)
    {
        if (o is object[]) return o;
        Array a = o as Array; if (a == null) return new object[] { 0, 0, 0, 0 };
        object[] r = new object[a.Length]; for (int i = 0; i < a.Length; i++) r[i] = a.GetValue(i); return r;
    }

    // spec "rMin,rMax,zMin,zMax[,xMin,xMax][;...]"  (x filter = the face's bounding-box centre X, mm)
    static object[] Pick(ModelDoc2 doc, string spec)
    {
        var all = new List<object>();
        var ci = System.Globalization.CultureInfo.InvariantCulture;
        foreach (string part in spec.Split(';'))
        {
            string[] v = part.Split(',');
            object[] faces = Cyl(doc, double.Parse(v[0], ci), double.Parse(v[1], ci), double.Parse(v[2], ci), double.Parse(v[3], ci));
            if (v.Length >= 6)
            {
                double x0 = double.Parse(v[4], ci), x1 = double.Parse(v[5], ci);
                foreach (object f in faces) { double[] b = (double[])((Face2)f).GetBox(); double xc = (b[0] + b[3]) / 2 * 1000; if (xc >= x0 && xc <= x1) all.Add(f); }
            }
            else all.AddRange(faces);
        }
        return all.ToArray();
    }
}

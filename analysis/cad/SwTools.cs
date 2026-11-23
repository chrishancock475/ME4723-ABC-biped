// SwTools.cs - small SolidWorks API helpers used from PowerShell (Add-Type).
// Opens documents READ-ONLY for inspection, and builds new parts from scratch.
using System;
using System.Text;
using System.Runtime.InteropServices;
using SolidWorks.Interop.sldworks;
using SolidWorks.Interop.swconst;

public static class SwTools
{
    public static SldWorks App;

    public static string Connect(bool visible)
    {
        try { App = (SldWorks)Marshal.GetActiveObject("SldWorks.Application"); }
        catch { App = (SldWorks)Activator.CreateInstance(Type.GetTypeFromProgID("SldWorks.Application")); }
        App.Visible = visible;
        App.UserControl = false;
        return "Connected: SOLIDWORKS " + App.RevisionNumber();
    }

    static int DocType(string path)
    {
        string p = path.ToLowerInvariant();
        if (p.EndsWith(".sldasm")) return (int)swDocumentTypes_e.swDocASSEMBLY;
        if (p.EndsWith(".slddrw")) return (int)swDocumentTypes_e.swDocDRAWING;
        return (int)swDocumentTypes_e.swDocPART;
    }

    public static ModelDoc2 OpenReadOnly(string path)
    {
        int err = 0, warn = 0;
        int opts = (int)swOpenDocOptions_e.swOpenDocOptions_ReadOnly | (int)swOpenDocOptions_e.swOpenDocOptions_Silent;
        ModelDoc2 doc = App.OpenDoc6(path, DocType(path), opts, "", ref err, ref warn);
        if (doc == null) throw new Exception("Could not open " + path + " (error " + err + ")");
        return doc;
    }

    static string Mass(ModelDoc2 doc)
    {
        MassProperty mp = (MassProperty)doc.Extension.CreateMassProperty();
        if (mp == null) return "mass: n/a";
        double[] c = (double[])mp.CenterOfMass;
        return string.Format("mass {0:F1} g | volume {1:F2} cm3 | density {2:F0} kg/m3 | COM ({3:F1}, {4:F1}, {5:F1}) mm",
            mp.Mass * 1000, mp.Volume * 1e6, mp.Density, c[0] * 1000, c[1] * 1000, c[2] * 1000);
    }

    static string Box(double[] b)
    {
        if (b == null) return "box: n/a";
        return string.Format("box {0:F1} x {1:F1} x {2:F1} mm  [min ({3:F1},{4:F1},{5:F1}) max ({6:F1},{7:F1},{8:F1})]",
            (b[3] - b[0]) * 1000, (b[4] - b[1]) * 1000, (b[5] - b[2]) * 1000,
            b[0] * 1000, b[1] * 1000, b[2] * 1000, b[3] * 1000, b[4] * 1000, b[5] * 1000);
    }

    public static string Inspect(string path, bool dims)
    {
        var sb = new StringBuilder();
        ModelDoc2 doc = OpenReadOnly(path);
        sb.AppendLine("=== " + System.IO.Path.GetFileName(path));
        sb.AppendLine("  " + Mass(doc));
        if (doc.GetType() == (int)swDocumentTypes_e.swDocPART)
        {
            PartDoc part = (PartDoc)doc;
            string db;
            string mat = part.GetMaterialPropertyName2("", out db);
            sb.AppendLine("  material: " + (string.IsNullOrEmpty(mat) ? "(none assigned - mass uses default density)" : mat));
            sb.AppendLine("  " + Box((double[])part.GetPartBox(true)));
            if (dims) sb.Append(Dims(doc));
        }
        else if (doc.GetType() == (int)swDocumentTypes_e.swDocASSEMBLY)
        {
            AssemblyDoc asm = (AssemblyDoc)doc;
            asm.ResolveAllLightWeightComponents(false);
            object[] comps = (object[])asm.GetComponents(true);
            sb.AppendLine("  top-level components: " + (comps == null ? 0 : comps.Length));
            if (comps != null)
                foreach (object o in comps)
                {
                    Component2 c = (Component2)o;
                    string line = "   - " + c.Name2 + (c.IsSuppressed() ? " (suppressed)" : "");
                    try
                    {
                        double[] t = (double[])c.Transform2.ArrayData;
                        line += string.Format(" | origin at ({0:F1}, {1:F1}, {2:F1}) mm", t[9] * 1000, t[10] * 1000, t[11] * 1000);
                    } catch { }
                    try { line += " | " + Box((double[])c.GetBox(false, false)); } catch { }
                    ModelDoc2 cd = (ModelDoc2)c.GetModelDoc2();
                    if (cd != null)
                    {
                        line += "\n       file: " + System.IO.Path.GetFileName(cd.GetPathName()) + " | " + Mass(cd);
                        if (cd.GetType() == (int)swDocumentTypes_e.swDocPART)
                        {
                            string db2; string m2 = ((PartDoc)cd).GetMaterialPropertyName2("", out db2);
                            line += " | material: " + (string.IsNullOrEmpty(m2) ? "none" : m2);
                        }
                    }
                    sb.AppendLine(line);
                }
        }
        return sb.ToString();
    }

    // Lists the driving dimensions of every feature/sketch (name = value in mm or deg)
    static string Dims(ModelDoc2 doc)
    {
        var sb = new StringBuilder();
        Feature f = (Feature)doc.FirstFeature();
        while (f != null)
        {
            DisplayDimension dd = (DisplayDimension)f.GetFirstDisplayDimension();
            var parts = new StringBuilder();
            while (dd != null)
            {
                Dimension d = (Dimension)dd.GetDimension2(0);
                double v = d.SystemValue;
                bool ang = dd.Type2 == (int)swDimensionType_e.swAngularDimension;
                parts.AppendFormat("{0}={1:F2}{2}  ", d.Name, ang ? v * 180 / Math.PI : v * 1000, ang ? "deg" : "");
                dd = (DisplayDimension)f.GetNextDisplayDimension(dd);
            }
            if (parts.Length > 0) sb.AppendLine("    [" + f.Name + "] " + parts);
            f = (Feature)f.GetNextFeature();
        }
        return sb.ToString();
    }

    // For each component of an assembly: every cylindrical face (holes, shafts, bosses)
    // with radius, axis direction and a point on the axis, in ASSEMBLY coordinates (mm).
    public static string Cylinders(string asmPath, double maxRadiusMm)
    {
        var sb = new StringBuilder();
        ModelDoc2 doc = OpenReadOnly(asmPath);
        AssemblyDoc asm = (AssemblyDoc)doc;
        asm.ResolveAllLightWeightComponents(false);
        MathUtility mu = (MathUtility)App.GetMathUtility();
        foreach (object o in (object[])asm.GetComponents(true))
        {
            Component2 c = (Component2)o;
            sb.AppendLine("=== " + c.Name2);
            MathTransform xf = c.Transform2;
            object bi;
            object[] bodies = (object[])c.GetBodies3((int)swBodyType_e.swSolidBody, out bi);
            if (bodies == null) continue;
            var seen = new System.Collections.Generic.HashSet<string>();
            foreach (object bo in bodies)
            {
                Body2 b = (Body2)bo;
                foreach (object fo in (object[])b.GetFaces())
                {
                    Face2 f = (Face2)fo;
                    Surface s = (Surface)f.GetSurface();
                    if (!s.IsCylinder()) continue;
                    double[] p = (double[])s.CylinderParams;   // origin xyz, axis xyz, radius (component space)
                    double r = p[6] * 1000;
                    if (r > maxRadiusMm) continue;
                    // transform the axis point and direction into assembly space
                    MathPoint mp = (MathPoint)mu.CreatePoint(new double[] { p[0], p[1], p[2] });
                    mp = (MathPoint)mp.MultiplyTransform(xf);
                    MathVector mv = (MathVector)mu.CreateVector(new double[] { p[3], p[4], p[5] });
                    mv = (MathVector)mv.MultiplyTransform(xf);
                    double[] ap = (double[])mp.ArrayData, av = (double[])mv.ArrayData;
                    p[0] = ap[0]; p[1] = ap[1]; p[2] = ap[2]; p[3] = av[0]; p[4] = av[1]; p[5] = av[2];
                    double[] box = (double[])f.GetBox();
                    string key = string.Format("{0:F1}|{1:F0}|{2:F0}|{3:F0}", r, p[0]*1000, p[1]*1000, p[2]*1000);
                    if (!seen.Add(key)) continue;
                    sb.AppendFormat("  r={0,5:F2}  axis=({1,5:F2},{2,5:F2},{3,5:F2})  pt=({4,7:F1},{5,7:F1},{6,7:F1})  faceBox=({7:F1},{8:F1},{9:F1})-({10:F1},{11:F1},{12:F1})\n",
                        r, p[3], p[4], p[5], p[0]*1000, p[1]*1000, p[2]*1000,
                        box[0]*1000, box[1]*1000, box[2]*1000, box[3]*1000, box[4]*1000, box[5]*1000);
                }
            }
        }
        return sb.ToString();
    }

    // Export pictures (iso / bottom / front / right) and a binary STL in the part's own
    // coordinates (mm). The source part is opened read-only and never saved.
    public static string ExportPart(string partPath, string outDir, string baseName, bool stl)
    {
        var sb = new StringBuilder();
        ModelDoc2 doc = OpenReadOnly(partPath);
        sb.Append(ExportViews(doc, outDir, baseName));
        if (stl) sb.Append(ExportStl(doc, System.IO.Path.Combine(outDir, baseName + ".stl")));
        App.CloseDoc(doc.GetTitle());
        return sb.ToString();
    }

    public static string ExportViews(ModelDoc2 doc, string outDir, string baseName)
    {
        var sb = new StringBuilder();
        string[] views = { "*Isometric", "*Bottom", "*Front", "*Right" };
        foreach (string v in views)
        {
            doc.ShowNamedView2(v, -1);
            doc.ViewZoomtofit2();
            string f = System.IO.Path.Combine(outDir, baseName + "_" + v.Trim('*').ToLower() + ".png");
            int e = 0, w = 0;
            bool ok = doc.Extension.SaveAs(f, (int)swSaveAsVersion_e.swSaveAsCurrentVersion,
                (int)swSaveAsOptions_e.swSaveAsOptions_Silent | (int)swSaveAsOptions_e.swSaveAsOptions_Copy, null, ref e, ref w);
            sb.AppendLine("  image " + System.IO.Path.GetFileName(f) + (ok ? " ok" : " FAILED err " + e));
        }
        return sb.ToString();
    }

    public static string ExportStl(ModelDoc2 doc, string f)
    {
        // keep part coordinates, binary, millimetres; restore the user's settings afterwards
        int tPos = (int)swUserPreferenceToggle_e.swSTLDontTranslateToPositive;
        int tBin = (int)swUserPreferenceToggle_e.swSTLBinaryFormat;
        int iUnit = (int)swUserPreferenceIntegerValue_e.swExportStlUnits;
        bool oldPos = App.GetUserPreferenceToggle(tPos), oldBin = App.GetUserPreferenceToggle(tBin);
        int oldUnit = App.GetUserPreferenceIntegerValue(iUnit);
        App.SetUserPreferenceToggle(tPos, true);
        App.SetUserPreferenceToggle(tBin, true);
        App.SetUserPreferenceIntegerValue(iUnit, (int)swLengthUnit_e.swMM);
        int e = 0, w = 0;
        bool ok = doc.Extension.SaveAs(f, (int)swSaveAsVersion_e.swSaveAsCurrentVersion,
            (int)swSaveAsOptions_e.swSaveAsOptions_Silent | (int)swSaveAsOptions_e.swSaveAsOptions_Copy, null, ref e, ref w);
        App.SetUserPreferenceToggle(tPos, oldPos);
        App.SetUserPreferenceToggle(tBin, oldBin);
        App.SetUserPreferenceIntegerValue(iUnit, oldUnit);
        return "  stl " + System.IO.Path.GetFileName(f) + (ok ? " ok" : " FAILED err " + e) + "\n";
    }

    // Adds a rocker tab to a COPY of the shin-and-foot part (the copy must already exist).
    // Profile in the part's X-Z plane (Top Plane): two concentric arcs (R and R - thk) centred
    // R above the sole, spanning x = +/- halfLen, joined by radial ends. Extruded along -Y.
    // zSign/dir let the caller fix the sketch-axis and extrude-direction conventions.
    public static string AddRockerTab(string copyPath, double R, double halfLen, double thk, double depth,
                                      double zSign, bool dir, bool save)
    {
        int err = 0, warn = 0;
        ModelDoc2 doc = App.OpenDoc6(copyPath, (int)swDocumentTypes_e.swDocPART,
            (int)swOpenDocOptions_e.swOpenDocOptions_Silent, "", ref err, ref warn);
        if (doc == null) return "open failed " + err;
        PartDoc part = (PartDoc)doc;
        double v0 = ((MassProperty)doc.Extension.CreateMassProperty()).Volume;
        bool sel = doc.Extension.SelectByID2("Top Plane", "PLANE", 0, 0, 0, false, 0, null, 0);
        if (!sel) return "could not select Top Plane";
        doc.SketchManager.InsertSketch(true);
        doc.SketchManager.AddToDB = true;
        double th = Math.Asin(halfLen / R), r2 = R - thk;
        Func<double, double> Z = z => zSign * z;      // model z -> sketch y
        double bx = R * Math.Sin(th), bz = R - R * Math.Cos(th);
        double tx = r2 * Math.Sin(th), tz = R - r2 * Math.Cos(th);
        doc.SketchManager.Create3PointArc(-bx, Z(bz), 0, bx, Z(bz), 0, 0, Z(0), 0);
        doc.SketchManager.Create3PointArc(-tx, Z(tz), 0, tx, Z(tz), 0, 0, Z(thk), 0);
        doc.SketchManager.CreateLine(-bx, Z(bz), 0, -tx, Z(tz), 0);
        doc.SketchManager.CreateLine(bx, Z(bz), 0, tx, Z(tz), 0);
        doc.SketchManager.AddToDB = false;
        Feature f = (Feature)doc.FeatureManager.FeatureExtrusion3(true, false, dir,
            (int)swEndConditions_e.swEndCondBlind, 0, depth, 0, false, false, false, false, 0, 0,
            false, false, false, false, true, true, true, (int)swStartConditions_e.swStartSketchPlane, 0, false);
        string res;
        if (f == null) res = "extrude failed";
        else
        {
            f.Name = "Rocker tab";
            double[] b = (double[])part.GetPartBox(true);
            double v1 = ((MassProperty)doc.Extension.CreateMassProperty()).Volume;
            res = string.Format("ok | added {0:F2} cm3 | {1}", (v1 - v0) * 1e6, Box(b));
        }
        if (save && f != null)
        {
            doc.ForceRebuild3(false);
            int e2 = 0, w2 = 0;
            doc.Save3((int)swSaveAsOptions_e.swSaveAsOptions_Silent, ref e2, ref w2);
            res += " | saved (err " + e2 + ")";
        }
        App.CloseDoc(doc.GetTitle());
        return res;
    }

    // JSON list of top-level components: name, part file, 4x4 transform (rotation rows + translation in mm)
    public static string ComponentTransformsJson(string asmPath)
    {
        ModelDoc2 doc = OpenReadOnly(asmPath);
        AssemblyDoc asm = (AssemblyDoc)doc;
        asm.ResolveAllLightWeightComponents(false);
        var sb = new StringBuilder("[");
        bool first = true;
        foreach (object o in (object[])asm.GetComponents(true))
        {
            Component2 c = (Component2)o;
            double[] t = (double[])c.Transform2.ArrayData;
            ModelDoc2 cd = (ModelDoc2)c.GetModelDoc2();
            string file = cd == null ? "" : System.IO.Path.GetFileName(cd.GetPathName());
            if (!first) sb.Append(","); first = false;
            sb.AppendFormat(System.Globalization.CultureInfo.InvariantCulture,
                "{{\"name\":\"{0}\",\"file\":\"{1}\",\"rot\":[{2},{3},{4},{5},{6},{7},{8},{9},{10}],\"pos\":[{11},{12},{13}]}}",
                c.Name2, file, t[0], t[1], t[2], t[3], t[4], t[5], t[6], t[7], t[8], t[9] * 1000, t[10] * 1000, t[11] * 1000);
        }
        sb.Append("]");
        App.CloseDoc(doc.GetTitle());
        return sb.ToString();
    }

    // Opens an assembly COPY, replaces every instance of one component with a new part, rebuilds,
    // reports mate errors and interferences, exports pictures, and saves only the assembly copy.
    public static string ReplaceInAssembly(string asmCopy, string oldCompName, string newPart, string imgDir, string imgBase)
    {
        var sb = new StringBuilder();
        int err = 0, warn = 0;
        ModelDoc2 doc = App.OpenDoc6(asmCopy, (int)swDocumentTypes_e.swDocASSEMBLY,
            (int)swOpenDocOptions_e.swOpenDocOptions_Silent, "", ref err, ref warn);
        if (doc == null) return "open failed " + err;
        AssemblyDoc asm = (AssemblyDoc)doc;
        asm.ResolveAllLightWeightComponents(false);
        string title = System.IO.Path.GetFileNameWithoutExtension(asmCopy);
        bool sel = doc.Extension.SelectByID2(oldCompName + "@" + title, "COMPONENT", 0, 0, 0, false, 0, null, 0);
        sb.AppendLine("select " + oldCompName + ": " + sel);
        if (!sel) { App.CloseDoc(doc.GetTitle()); return sb.ToString(); }
        bool ok = asm.ReplaceComponents2(newPart, "", true, 0, true);
        sb.AppendLine("replace (all instances, re-attach mates): " + ok);
        doc.ForceRebuild3(false);
        // components now in the assembly
        foreach (object o in (object[])asm.GetComponents(true))
        {
            Component2 c = (Component2)o;
            ModelDoc2 cd = (ModelDoc2)c.GetModelDoc2();
            double[] t = (double[])c.Transform2.ArrayData;
            sb.AppendLine(string.Format("  {0,-42} {1,-48} origin ({2:F1}, {3:F1}, {4:F1})", c.Name2,
                cd == null ? "?" : System.IO.Path.GetFileName(cd.GetPathName()), t[9] * 1000, t[10] * 1000, t[11] * 1000));
        }
        // mate errors
        int nErr = 0;
        Feature f = (Feature)doc.FirstFeature();
        while (f != null)
        {
            if (f.GetTypeName2() == "MateGroup")
            {
                Feature m = (Feature)f.GetFirstSubFeature();
                while (m != null)
                {
                    bool w;
                    int code = m.GetErrorCode2(out w);
                    if (code != 0 || w) { nErr++; sb.AppendLine("  mate issue: " + m.Name + " code " + code + (w ? " (warning)" : "")); }
                    m = (Feature)m.GetNextSubFeature();
                }
            }
            f = (Feature)f.GetNextFeature();
        }
        sb.AppendLine("mate errors/warnings: " + nErr);
        // interference detection
        InterferenceDetectionMgr idm = asm.InterferenceDetectionManager;
        idm.TreatCoincidenceAsInterference = false;
        idm.IncludeMultibodyPartInterferences = false;
        object[] ints = (object[])idm.GetInterferences();
        sb.AppendLine("interferences: " + (ints == null ? 0 : ints.Length));
        if (ints != null)
            foreach (object io in ints)
            {
                IInterference it = (IInterference)io;
                var names = new System.Collections.Generic.List<string>();
                foreach (object co in (object[])it.Components) names.Add(((Component2)co).Name2);
                sb.AppendLine(string.Format("  {0}  volume {1:F2} cm3", string.Join(" <-> ", names.ToArray()), it.Volume * 1e6));
            }
        idm.Done();
        sb.Append(ExportViews(doc, imgDir, imgBase));
        int e2 = 0, w2 = 0;
        // save ONLY the assembly document (referenced parts are untouched)
        bool saved = doc.Extension.SaveAs(asmCopy, (int)swSaveAsVersion_e.swSaveAsCurrentVersion,
            (int)swSaveAsOptions_e.swSaveAsOptions_Silent, null, ref e2, ref w2);
        sb.AppendLine("assembly copy saved: " + saved + " (err " + e2 + ", warn " + w2 + ")");
        App.CloseDoc(doc.GetTitle());
        return sb.ToString();
    }

    public static ModelDoc2 OpenEditable(string path)
    {
        int err = 0, warn = 0;
        return App.OpenDoc6(path, DocType(path), (int)swOpenDocOptions_e.swOpenDocOptions_Silent, "", ref err, ref warn);
    }

    // STL at FINE quality (smoother curves/holes for printing); restores the user's setting after
    public static string ExportStlFine(string partPath, string outStl)
    {
        ModelDoc2 doc = OpenReadOnly(partPath);
        int iQ = (int)swUserPreferenceIntegerValue_e.swSTLQuality;
        int oldQ = App.GetUserPreferenceIntegerValue(iQ);
        App.SetUserPreferenceIntegerValue(iQ, (int)swSTLQuality_e.swSTLQuality_Fine);
        string r = ExportStl(doc, outStl);
        App.SetUserPreferenceIntegerValue(iQ, oldQ);
        App.CloseDoc(doc.GetTitle());
        return r;
    }

    public static void CloseAll() { App.CloseAllDocuments(true); }
    public static void Quit() { try { App.ExitApp(); } catch { } }
}

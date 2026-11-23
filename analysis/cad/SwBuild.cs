// SwBuild.cs - geometry primitives for building/optimizing parts through the SolidWorks API.
// Coordinates are in METRES in part space. Top Plane sketches: sketch x = model x, sketch y = -model z
// (found by test). "down" extrudes go along -Y, otherwise +Y.
using System;
using System.Text;
using System.Collections.Generic;
using SolidWorks.Interop.sldworks;
using SolidWorks.Interop.swconst;

public static class SwBuild
{
    static SldWorks App { get { return SwTools.App; } }

    // creates an empty part file on disk (then reopen it with SwTools.OpenEditable)
    public static string NewPartFile(string path)
    {
        string tpl = App.GetUserPreferenceStringValue((int)swUserPreferenceStringValue_e.swDefaultTemplatePart);
        ModelDoc2 doc = (ModelDoc2)App.NewDocument(tpl, 0, 0, 0);
        if (doc == null) return "new part FAILED (template " + tpl + ")";
        string r = SaveAs(doc, path);
        App.CloseDoc(doc.GetTitle());
        return r;
    }

    static bool SketchOn(ModelDoc2 doc, string plane)
    {
        doc.ClearSelection2(true);
        if (!doc.Extension.SelectByID2(plane, "PLANE", 0, 0, 0, false, 0, null, 0)) return false;
        doc.SketchManager.InsertSketch(true);
        doc.SketchManager.AddToDB = true;
        return true;
    }

    static Feature Extrude(ModelDoc2 doc, double depth, bool down, bool merge)
    {
        doc.SketchManager.AddToDB = false;
        return (Feature)doc.FeatureManager.FeatureExtrusion3(true, false, down,
            (int)swEndConditions_e.swEndCondBlind, 0, depth, 0, false, false, false, false, 0, 0,
            false, false, false, false, merge, true, true, (int)swStartConditions_e.swStartSketchPlane, 0, false);
    }

    // rectangles on Top Plane (each row: x1, z1, x2, z2), extruded up or down
    public static string RectsTop(ModelDoc2 doc, double[] r, double depth, bool down, string name)
    {
        if (!SketchOn(doc, "Top Plane")) return "no Top Plane";
        for (int i = 0; i + 3 < r.Length; i += 4)
            doc.SketchManager.CreateCornerRectangle(r[i], -r[i + 1], 0, r[i + 2], -r[i + 3], 0);
        Feature f = Extrude(doc, depth, down, true);
        if (f == null) return name + ": extrude FAILED";
        f.Name = name; return name + ": ok";
    }

    // straight slots on Top Plane (each row: xa, za, xb, zb, width), cut through all in both directions
    public static string SlotCutsTop(ModelDoc2 doc, double[] s, string name)
    {
        if (!SketchOn(doc, "Top Plane")) return "no Top Plane";
        for (int i = 0; i + 4 < s.Length; i += 5)
            doc.SketchManager.CreateSketchSlot(0, (int)swSketchSlotLengthType_e.swSketchSlotLengthType_CenterCenter, s[i + 4],
                s[i], -s[i + 1], 0, s[i + 2], -s[i + 3], 0, 0, 0, 0, 1, false);
        doc.SketchManager.AddToDB = false;
        Feature f = (Feature)doc.FeatureManager.FeatureCut4(false, false, false,
            (int)swEndConditions_e.swEndCondThroughAll, (int)swEndConditions_e.swEndCondThroughAll, 0, 0,
            false, false, false, false, 0, 0, false, false, false, false, false, true, true, false, false, false,
            (int)swStartConditions_e.swStartSketchPlane, 0, false, false);
        if (f == null) return name + ": cut FAILED";
        f.Name = name; return name + ": ok";
    }

    // cylinder whose axis is along model X, centred at (y, z), mid-plane length
    public static string CylinderX(ModelDoc2 doc, double y, double z, double radius, double length, string name)
    {
        if (!SketchOn(doc, "Right Plane")) return "no Right Plane";
        doc.SketchManager.CreateCircleByRadius(z, y, 0, radius);
        doc.SketchManager.AddToDB = false;
        Feature f = (Feature)doc.FeatureManager.FeatureExtrusion3(true, false, false,
            (int)swEndConditions_e.swEndCondMidPlane, 0, length, 0, false, false, false, false, 0, 0,
            false, false, false, false, true, true, true, (int)swStartConditions_e.swStartSketchPlane, 0, false);
        if (f == null) return name + ": extrude FAILED";
        f.Name = name; return name + ": ok";
    }

    // ---------- board building: closed polygon (Top Plane sketch coords, metres) extruded between
    // part Y = y0 and Y = y1. Start-offset sign conventions are found once by trial and cached. ----------
    static readonly System.Collections.Generic.Dictionary<string, int> conv = new System.Collections.Generic.Dictionary<string, int>();

    public static string PolyExtrude(ModelDoc2 doc, double[] xy, double y0, double y1, string name)
    {
        return PolyExtrudeM(doc, xy, y0, y1, name, false);
    }

    // closed polygon (Top Plane sketch coords) cut blind along part Y between yLo and yHi (the Top Plane, Y = 0,
    // must lie between them). Tries both direction assignments and keeps the one whose cut faces reach yLo.
    public static string PolyCutY(ModelDoc2 doc, double[] xy, double yLo, double yHi, string name)
    {
        for (int c = 0; c < 2; c++)
        {
            if (!SketchOn(doc, "Top Plane")) return "no Top Plane";
            int n = xy.Length / 2;
            for (int i = 0; i < n; i++)
            {
                int j = (i + 1) % n;
                doc.SketchManager.CreateLine(xy[2 * i], xy[2 * i + 1], 0, xy[2 * j], xy[2 * j + 1], 0);
            }
            doc.SketchManager.AddToDB = false;
            double dA = c == 0 ? yHi : -yLo, dB = c == 0 ? -yLo : yHi;
            Feature f = (Feature)doc.FeatureManager.FeatureCut4(false, false, false,
                (int)swEndConditions_e.swEndCondBlind, (int)swEndConditions_e.swEndCondBlind, dA, dB,
                false, false, false, false, 0, 0, false, false, false, false, false, true, true, false, false, false,
                (int)swStartConditions_e.swStartSketchPlane, 0, false, false);
            if (f == null) { doc.ClearSelection2(true); continue; }
            object[] ff = (object[])f.GetFaces();
            double ymin = 1e9;
            if (ff != null) foreach (object o in ff) { double[] b = (double[])((Face2)o).GetBox(); ymin = Math.Min(ymin, Math.Min(b[1], b[4])); }
            if (Math.Abs(ymin - yLo) < 5e-5) { f.Name = name; return string.Format("{0}: ok (closed end at Y {1:F2} mm)", name, ymin * 1000); }
            f.Select2(false, 0); doc.EditDelete();
        }
        return name + ": FAILED";
    }

    // closed polygon on the Right Plane (pairs: model Z, model Y in metres; profile should be symmetric in Z because the
    // sketch's horizontal axis sign is not checked) cut blind from X 0 toward -X (side < 0) or +X (side > 0), 'depth'
    // long. Tries both directions; keeps the one whose cut faces lie on the requested side, and reports their box.
    public static string PolyCutRightBlind(ModelDoc2 doc, double[] zy, double depth, int side, string name)
    {
        string tried = "";
        for (int c = 0; c < 2; c++)
        {
            if (!SketchOn(doc, "Right Plane")) return "no Right Plane";
            int n = zy.Length / 2;
            for (int i = 0; i < n; i++) { int j = (i + 1) % n; doc.SketchManager.CreateLine(zy[2 * i], zy[2 * i + 1], 0, zy[2 * j], zy[2 * j + 1], 0); }
            doc.SketchManager.AddToDB = false;
            Feature f = (Feature)doc.FeatureManager.FeatureCut4(true, false, c == 1,
                (int)swEndConditions_e.swEndCondBlind, 0, depth, 0,
                false, false, false, false, 0, 0, false, false, false, false, false, true, true, false, false, false,
                (int)swStartConditions_e.swStartSketchPlane, 0, false, false);
            if (f == null) { DropOpenSketch(doc); doc.ClearSelection2(true); tried += " c" + c + ":null"; continue; }
            object[] ff = (object[])f.GetFaces();
            double[] bx = { 1e9, 1e9, 1e9, -1e9, -1e9, -1e9 };
            if (ff != null) foreach (object o in ff) { double[] b = (double[])((Face2)o).GetBox();
                for (int k = 0; k < 3; k++) { bx[k] = Math.Min(bx[k], Math.Min(b[k], b[k + 3])); bx[k + 3] = Math.Max(bx[k + 3], Math.Max(b[k], b[k + 3])); } }
            bool ok = ff != null && ff.Length > 0 && (side < 0 ? bx[3] < 0 : bx[0] > 0);
            string box = string.Format("faces X {0:F2}..{1:F2} Y {2:F2}..{3:F2} Z {4:F2}..{5:F2} mm", bx[0] * 1000, bx[3] * 1000, bx[1] * 1000, bx[4] * 1000, bx[2] * 1000, bx[5] * 1000);
            if (ok) { f.Name = name; return name + ": ok (" + box + ")"; }
            tried += " c" + c + ":" + box;
            f.Select2(false, 0); doc.EditDelete();
        }
        return name + ": FAILED (" + tried + ")";
    }

    // closed polygon (Top Plane sketch coords) cut between part Y = yLo and yHi when the Top Plane (Y 0) is NOT between
    // them: start offset from the sketch plane. Tries the 4 direction / offset-flip combinations and keeps the one whose
    // cut faces span exactly yLo..yHi.
    public static string PolyCutYOffset(ModelDoc2 doc, double[] xy, double yLo, double yHi, string name)
    {
        double s0 = Math.Abs(yHi) < Math.Abs(yLo) ? yHi : yLo;      // the end nearer the sketch plane
        string key = "cutoff|" + Math.Sign(s0);
        int[] order = conv.ContainsKey(key) ? new int[] { conv[key] } : new int[] { 0, 2 };   // flip (c & 1) cuts OUTSIDE the profile: never
        string tried = "";
        foreach (int c in order)
        {
            if (!SketchOn(doc, "Top Plane")) return "no Top Plane";
            int n = xy.Length / 2;
            for (int i = 0; i < n; i++) { int j = (i + 1) % n; doc.SketchManager.CreateLine(xy[2 * i], xy[2 * i + 1], 0, xy[2 * j], xy[2 * j + 1], 0); }
            doc.SketchManager.AddToDB = false;
            Feature f = (Feature)doc.FeatureManager.FeatureCut4(true, (c & 1) == 1, false,
                (int)swEndConditions_e.swEndCondBlind, 0, yHi - yLo, 0,
                false, false, false, false, 0, 0, false, false, false, false, false, true, true, false, false, false,
                (int)swStartConditions_e.swStartOffset, Math.Abs(s0), (c & 2) == 2, false);
            if (f == null) { DropOpenSketch(doc); doc.ClearSelection2(true); tried += " c" + c + ":null"; continue; }
            object[] ff = (object[])f.GetFaces();
            double ymin = 1e9, ymax = -1e9;
            if (ff != null) foreach (object o in ff) { double[] b = (double[])((Face2)o).GetBox(); ymin = Math.Min(ymin, Math.Min(b[1], b[4])); ymax = Math.Max(ymax, Math.Max(b[1], b[4])); }
            if (ff != null && ff.Length > 0 && Math.Abs(ymin - yLo) < 5e-5 && (ymax < yHi + 5e-5 || conv.ContainsKey(key))) { /* a cut next to an earlier one shares its faces */ conv[key] = c; f.Name = name; return string.Format("{0}: ok (cut faces Y {1:F2}..{2:F2} mm)", name, ymin * 1000, ymax * 1000); }
            tried += string.Format(" c{0}:faces {1} Y {2:F2}..{3:F2}", c, ff == null ? 0 : ff.Length, ymin * 1000, ymax * 1000);
            f.Select2(false, 0); doc.EditDelete();
        }
        return name + ": FAILED (" + tried + ")";
    }

    // deletes a feature by name (with its absorbed sketch); from PowerShell, SelectByID2's null callout fails
    public static string DeleteFeature(ModelDoc2 doc, string name)
    {
        doc.ClearSelection2(true);
        Feature f = (Feature)((PartDoc)doc).FeatureByName(name);
        if (f == null) return name + ": not found";
        if (!f.Select2(false, 0)) return name + ": select FAILED";
        bool ok = doc.Extension.DeleteSelection2((int)swDeleteSelectionOptions_e.swDelete_Absorbed);
        return name + ": deleted " + ok;
    }

    static double Vol(ModelDoc2 doc)
    {
        MassProperty mp = (MassProperty)doc.Extension.CreateMassProperty();
        return mp == null ? 0 : mp.Volume;
    }

    // the planar face of the part's solid bodies that contains model point p (within 0.01 mm); SelectByID2 by point
    // does not find faces when SolidWorks runs hidden
    static Face2 FaceAt(ModelDoc2 doc, double[] p)
    {
        object[] bodies = (object[])((PartDoc)doc).GetBodies2((int)swBodyType_e.swSolidBody, true);
        if (bodies == null) return null;
        foreach (object bo in bodies)
            foreach (object fo in (object[])((Body2)bo).GetFaces())
            {
                Face2 f = (Face2)fo;
                if (!((Surface)f.GetSurface()).IsPlane()) continue;
                double[] q = (double[])f.GetClosestPointOn(p[0], p[1], p[2]);
                if (q == null) continue;
                double d = Math.Sqrt((q[0] - p[0]) * (q[0] - p[0]) + (q[1] - p[1]) * (q[1] - p[1]) + (q[2] - p[2]) * (q[2] - p[2]));
                if (d < 1e-5) return f;
            }
        return null;
    }

    // Part-number label: engraves 'text' (Arial bold, height h) 'depth' deep into the planar face that contains the model
    // point face[0..2], centred on that point, reading along model direction dir[0..2] (seen from outside the face; must be +- the face sketch's x axis, and the reading sense is the sketch's own).
    // Tries both cut directions, keeps the one that removes material, then re-centres once from the cut's face box.
    public static double EscapeScale = 1.0;   // TextFormat.Escapement units per radian (found by test)
    public static string EngraveText(ModelDoc2 doc, double[] face, double[] dir, string text, double h, double depth, string name)
    {
        MathUtility mu = (MathUtility)App.GetMathUtility();
        double v0 = Vol(doc);
        double shiftU = 0, shiftV = 0; string tried = "";
        for (int pass = 0; pass < 3; pass++)
        {
            Feature keep = null; double[] bx = null; double[] tu = null, tv = null;
            for (int c = 0; c < 2 && keep == null; c++)
            {
                doc.ClearSelection2(true);
                Face2 fc = FaceAt(doc, face);
                if (fc == null || !((Entity)fc).Select4(false, null)) return name + ": face not found at the point";
                doc.SketchManager.InsertSketch(true);
                Sketch sk = doc.SketchManager.ActiveSketch;
                MathTransform m2s = sk.ModelToSketchTransform;
                IMathPoint p = (IMathPoint)((IMathPoint)mu.CreatePoint(face)).MultiplyTransform(m2s);
                IMathVector dv = (IMathVector)((IMathVector)mu.CreateVector(dir)).MultiplyTransform(m2s);
                double[] pc = (double[])p.ArrayData, dd = (double[])dv.ArrayData;
                MathTransform s2m0 = (MathTransform)m2s.Inverse();
                double[] sz = (double[])((IMathVector)((IMathVector)mu.CreateVector(new double[] { 0, 0, 1 })).MultiplyTransform(s2m0)).ArrayData;
                double[] sxm = (double[])((IMathVector)((IMathVector)mu.CreateVector(new double[] { 1, 0, 0 })).MultiplyTransform(s2m0)).ArrayData;
                double[] fn = (double[])fc.Normal;
                bool mirror = sz[0] * fn[0] + sz[1] * fn[1] + sz[2] * fn[2] < 0;           // sketch seen from behind
                if (Math.Abs(dd[1]) > 0.1 * Math.Abs(dd[0]))
                {   // text rotation (TextFormat.Escapement) is unreliable on face sketches: only +-sketch x is supported
                    doc.SketchManager.AddToDB = false; DropOpenSketch(doc);
                    return string.Format("{0}: text direction must run along this face's sketch x axis = model ({1:F2}, {2:F2}, {3:F2})", name, sxm[0], sxm[1], sxm[2]);
                }
                // TextFormat.UpsideDown is ignored on face sketches, so the text always runs along +sketch x as seen from
                // outside (the sign of dir is not used); BackWards un-mirrors faces whose sketch is seen from behind
                bool backW = mirror, upside = false;
                double ux = 1, uy = 0, vx = 0, vy = 1;                                     // sketch x / y
                double L = 0.68 * h * text.Length;                                          // Arial bold advance estimate
                double sx = pc[0] - (L / 2 + shiftU), sy = pc[1] - (h / 2 + shiftV);
                doc.SketchManager.AddToDB = true;
                SketchText st = (SketchText)doc.InsertSketchText(sx, sy, 0, text, 0, 0, 0, 100, 100);
                if (st == null) { doc.SketchManager.AddToDB = false; DropOpenSketch(doc); return name + ": sketch text FAILED"; }
                TextFormat tf = (TextFormat)st.GetTextFormat();
                tf.TypeFaceName = "Arial"; tf.Bold = true; tf.CharHeight = h; tf.BackWards = backW; tf.UpsideDown = upside;
                st.SetTextFormat(false, tf);
                doc.SketchManager.AddToDB = false;
                // the sketch's u / v axes in model space, for the re-centring pass
                MathTransform s2m = (MathTransform)m2s.Inverse();
                tu = (double[])((IMathVector)((IMathVector)mu.CreateVector(new double[] { ux, uy, 0 })).MultiplyTransform(s2m)).ArrayData;
                tv = (double[])((IMathVector)((IMathVector)mu.CreateVector(new double[] { vx, vy, 0 })).MultiplyTransform(s2m)).ArrayData;
                Feature f = (Feature)doc.FeatureManager.FeatureCut4(true, false, c == 1,
                    (int)swEndConditions_e.swEndCondBlind, 0, depth, 0,
                    false, false, false, false, 0, 0, false, false, false, false, false, true, true, false, false, false,
                    (int)swStartConditions_e.swStartSketchPlane, 0, false, false);
                if (f == null) { DropOpenSketch(doc); doc.ClearSelection2(true); tried += " c" + c + ":null"; continue; }
                double dvol = v0 - Vol(doc);
                if (dvol > 1e-9)
                {
                    keep = f; bx = new double[] { 1e9, 1e9, 1e9, -1e9, -1e9, -1e9 };
                    object[] ff = (object[])f.GetFaces();
                    if (ff != null) foreach (object o in ff) { double[] b = (double[])((Face2)o).GetBox();
                        for (int k = 0; k < 3; k++) { bx[k] = Math.Min(bx[k], Math.Min(b[k], b[k + 3])); bx[k + 3] = Math.Max(bx[k + 3], Math.Max(b[k], b[k + 3])); } }
                    tried += string.Format(" c{0}:-{1:F1} mm3", c, dvol * 1e9);
                }
                else { tried += " c" + c + ":no material removed"; f.Select2(false, 0); doc.Extension.DeleteSelection2((int)swDeleteSelectionOptions_e.swDelete_Absorbed); }
            }
            if (keep == null) return name + ": FAILED (" + tried + ")";
            double[] mid = { (bx[0] + bx[3]) / 2, (bx[1] + bx[4]) / 2, (bx[2] + bx[5]) / 2 };
            double eu = 0, ev = 0;
            for (int k = 0; k < 3; k++) { eu += (mid[k] - face[k]) * tu[k]; ev += (mid[k] - face[k]) * tv[k]; }
            string box = string.Format("faces X {0:F1}..{1:F1} Y {2:F1}..{3:F1} Z {4:F1}..{5:F1} mm, off-centre {6:F2}/{7:F2} mm",
                bx[0] * 1000, bx[3] * 1000, bx[1] * 1000, bx[4] * 1000, bx[2] * 1000, bx[5] * 1000, eu * 1000, ev * 1000);
            if (pass == 2 || (Math.Abs(eu) < 3e-4 && Math.Abs(ev) < 3e-4))
            { keep.Name = name; return string.Format("{0}: ok '{1}' {2:F2} mm3 removed, {3} ({4})", name, text, (v0 - Vol(doc)) * 1e9, box, tried.Trim()); }
            shiftU += eu; shiftV += ev;
            keep.Select2(false, 0); doc.Extension.DeleteSelection2((int)swDeleteSelectionOptions_e.swDelete_Absorbed);
            tried += " | recentre";
        }
        return name + ": FAILED";
    }

    public static string PolyExtrudeM(ModelDoc2 doc, double[] xy, double y0, double y1, string name, bool merge)
    {
        if (Math.Abs(y1 - y0) < 1e-6) return name + ": zero height";
        string key = Math.Sign(y0) + "|" + Math.Sign(y1 - y0);
        int[] order = conv.ContainsKey(key) ? new int[] { conv[key] } : new int[] { 0, 1, 2, 3 };
        foreach (int c in order)
        {
            if (!SketchOn(doc, "Top Plane")) return "no Top Plane";
            int n = xy.Length / 2;
            for (int i = 0; i < n; i++)
            {
                int j = (i + 1) % n;
                doc.SketchManager.CreateLine(xy[2 * i], xy[2 * i + 1], 0, xy[2 * j], xy[2 * j + 1], 0);
            }
            doc.SketchManager.AddToDB = false;
            bool dir = (c & 1) == 1, flipStart = (c & 2) == 2;
            bool useOffset = Math.Abs(y0) > 1e-9;
            Feature f = (Feature)doc.FeatureManager.FeatureExtrusion3(true, false, dir,
                (int)swEndConditions_e.swEndCondBlind, 0, Math.Abs(y1 - y0), 0, false, false, false, false, 0, 0,
                false, false, false, false, merge, true, true,
                useOffset ? (int)swStartConditions_e.swStartOffset : (int)swStartConditions_e.swStartSketchPlane,
                Math.Abs(y0), flipStart);
            if (f == null) { doc.ClearSelection2(true); continue; }
            if (merge && conv.ContainsKey(key)) { f.Name = name; return name + ": ok (merged)"; }
            object[] ff = (object[])f.GetFaces();
            if (ff == null || ff.Length == 0) { f.Select2(false, 0); doc.EditDelete(); continue; }
            double[] bb = (double[])((Body2)((Face2)ff[0]).GetBody()).GetBodyBox();   // the feature's own body
            double lo = Math.Min(y0, y1), hi = Math.Max(y0, y1);
            if (Math.Abs(bb[1] - lo) < 2e-5 && Math.Abs(bb[4] - hi) < 2e-5)
            {
                conv[key] = c; f.Name = name; return name + ": ok";
            }
            f.Select2(false, 0); doc.EditDelete();                    // wrong side: undo and try the next convention
        }
        return name + ": FAILED";
    }

    // closed polygon on the Front Plane (sketch x = model X, sketch y = model Y, checked from the cut faces),
    // cut through all along model Z in both directions. Returns the Y range of the cut faces for verification.
    public static string PolyCutFrontThrough(ModelDoc2 doc, double[] xy, string name)
    {
        if (!SketchOn(doc, "Front Plane")) return "no Front Plane";
        int n = xy.Length / 2;
        for (int i = 0; i < n; i++) { int j = (i + 1) % n; doc.SketchManager.CreateLine(xy[2 * i], xy[2 * i + 1], 0, xy[2 * j], xy[2 * j + 1], 0); }
        doc.SketchManager.AddToDB = false;
        Feature f = (Feature)doc.FeatureManager.FeatureCut4(false, false, false,
            (int)swEndConditions_e.swEndCondThroughAll, (int)swEndConditions_e.swEndCondThroughAll, 0, 0,
            false, false, false, false, 0, 0, false, false, false, false, false, true, true, false, false, false,
            (int)swStartConditions_e.swStartSketchPlane, 0, false, false);
        if (f == null) { DropOpenSketch(doc); return name + ": FAILED"; }
        f.Name = name;
        double y0 = 1e9, y1 = -1e9, x0 = 1e9, x1 = -1e9, z0 = 1e9, z1 = -1e9;
        object[] ff = (object[])f.GetFaces();
        if (ff != null) foreach (object o in ff) { double[] b = (double[])((Face2)o).GetBox();
            x0 = Math.Min(x0, b[0]); y0 = Math.Min(y0, b[1]); z0 = Math.Min(z0, b[2]); x1 = Math.Max(x1, b[3]); y1 = Math.Max(y1, b[4]); z1 = Math.Max(z1, b[5]); }
        return string.Format("{0}: ok, cut faces X {1:F1}..{2:F1}  Y {3:F1}..{4:F1}  Z {5:F1}..{6:F1} mm", name, x0 * 1000, x1 * 1000, y0 * 1000, y1 * 1000, z0 * 1000, z1 * 1000);
    }

    // closed polygons in the model Z-Y plane (rows of (z, y) pairs; polys = list of flat arrays), on the Right Plane,
    // extruded mid-plane 'width' along model X and merged. The sketch-x <-> model-Z sign is found by checking where
    // the new faces landed (expected Z range zLo..zHi); a wrong guess is undone and redone mirrored.
    public static string PolysRightMid(ModelDoc2 doc, List<double[]> polys, double width, double zLo, double zHi, string name)
    {
        // (merged features report the faces they modified, so a face-box check is unreliable: profiles given here are
        // symmetric about Z = 0 and the caller checks the volume / bounding box instead)
        foreach (int sgn in new int[] { 1 })
        {
            if (!SketchOn(doc, "Right Plane")) return "no Right Plane";
            foreach (double[] p in polys)
            {
                int n = p.Length / 2;
                for (int i = 0; i < n; i++)
                {
                    int j = (i + 1) % n;
                    doc.SketchManager.CreateLine(sgn * p[2 * i], p[2 * i + 1], 0, sgn * p[2 * j], p[2 * j + 1], 0);
                }
            }
            doc.SketchManager.AddToDB = false;
            Feature f = (Feature)doc.FeatureManager.FeatureExtrusion3(true, false, false,
                (int)swEndConditions_e.swEndCondMidPlane, 0, width, 0, false, false, false, false, 0, 0,
                false, false, false, false, true, true, true, (int)swStartConditions_e.swStartSketchPlane, 0, false);
            if (f == null) { DropOpenSketch(doc); return name + ": extrude FAILED"; }
            f.Name = name;
            object[] bodies = (object[])((PartDoc)doc).GetBodies2((int)swBodyType_e.swSolidBody, true);
            return string.Format("{0}: ok ({1} solid bod{2})", name, bodies == null ? 0 : bodies.Length, bodies != null && bodies.Length == 1 ? "y" : "ies");
        }
        return name + ": FAILED (could not place the profile)";
    }

    // circles on the Top Plane (rows: x, z, radius in metres), extruded from Y = 0 up or down
    public static string CirclesTop(ModelDoc2 doc, double[] c, double depth, bool down, string name)
    {
        if (!SketchOn(doc, "Top Plane")) return "no Top Plane";
        for (int i = 0; i + 2 < c.Length; i += 3) doc.SketchManager.CreateCircleByRadius(c[i], -c[i + 1], 0, c[i + 2]);
        Feature f = Extrude(doc, depth, down, true);
        if (f == null) { DropOpenSketch(doc); return name + ": extrude FAILED"; }
        f.Name = name; return name + ": ok";
    }

    // a failed feature call leaves its sketch open: close it and delete that sketch
    static void DropOpenSketch(ModelDoc2 doc)
    {
        if (doc.SketchManager.ActiveSketch != null) doc.SketchManager.InsertSketch(true);
        Feature last = (Feature)doc.FeatureByPositionReverse(0);
        if (last != null && last.GetTypeName2() == "ProfileFeature") { doc.ClearSelection2(true); last.Select2(false, 0); doc.Extension.DeleteSelection2(0); }
        doc.ClearSelection2(true);
    }

    // 90-degree countersink: circle of radius r0 on the Top Plane (Y = 0) cut blind 'depth' toward -Y with the
    // wall drafted OUTWARD by 'deg', so the hole is r0 at Y = 0 and r0 + depth*tan(deg) at Y = -depth.
    // Tries the direction / draft-side flags and keeps the one with that geometry.
    public static string ConeCutDownTop(ModelDoc2 doc, double x, double z, double r0, double depth, double deg, string name)
    {
        double rWant = r0 + depth * Math.Tan(deg * Math.PI / 180);
        for (int c = 0; c < 4; c++)
        {
            if (!SketchOn(doc, "Top Plane")) return "no Top Plane";
            doc.SketchManager.CreateCircleByRadius(x, -z, 0, r0);
            doc.SketchManager.AddToDB = false;
            bool dir = c >= 2, outward = c == 0 || c == 2;          // (down, outward) first: the one that works on the Top Plane
            Feature f = (Feature)doc.FeatureManager.FeatureCut4(true, false, dir,
                (int)swEndConditions_e.swEndCondBlind, 0, depth, 0,
                true, false, outward, false, deg * Math.PI / 180, 0, false, false, false, false, false, true, true, false, false, false,
                (int)swStartConditions_e.swStartSketchPlane, 0, false, false);
            if (f == null) { DropOpenSketch(doc); continue; }
            double ymin = 1e9, xr = 0;
            object[] ff = (object[])f.GetFaces();
            if (ff != null) foreach (object o in ff) { double[] b = (double[])((Face2)o).GetBox(); ymin = Math.Min(ymin, Math.Min(b[1], b[4])); xr = Math.Max(xr, Math.Max(Math.Abs(b[0] - x), Math.Abs(b[3] - x))); }
            if (Math.Abs(ymin + depth) < 5e-5 && Math.Abs(xr - rWant) < 1e-4)
            { f.Name = name; return string.Format("{0}: ok (r {1:F2} -> {2:F2} mm over {3:F2} mm)", name, r0 * 1000, xr * 1000, depth * 1000); }
            f.Select2(false, 0); doc.Extension.DeleteSelection2(1);   // with its absorbed sketch
        }
        return name + ": FAILED";
    }

    // solid cone frustum on the Top Plane: radius r0 at Y = 0, extruded 'h' toward +Y drafted INWARD by 'deg'
    public static string ConeUpTop(ModelDoc2 doc, double x, double z, double r0, double h, double deg, bool merge, string name)
    {
        double rWant = r0 - h * Math.Tan(deg * Math.PI / 180);
        for (int c = 0; c < 4; c++)
        {
            if (!SketchOn(doc, "Top Plane")) return "no Top Plane";
            doc.SketchManager.CreateCircleByRadius(x, -z, 0, r0);
            doc.SketchManager.AddToDB = false;
            bool dir = c >= 2, outward = c == 1 || c == 3;
            Feature f = (Feature)doc.FeatureManager.FeatureExtrusion3(true, false, dir,
                (int)swEndConditions_e.swEndCondBlind, 0, h, 0, true, false, outward, false, deg * Math.PI / 180, 0,
                false, false, false, false, merge, true, true, (int)swStartConditions_e.swStartSketchPlane, 0, false);
            if (f == null) { DropOpenSketch(doc); continue; }
            double ymax = -1e9, rTop = 1e9;
            object[] ff = (object[])f.GetFaces();
            if (ff != null) foreach (object o in ff)
            {
                double[] b = (double[])((Face2)o).GetBox(); ymax = Math.Max(ymax, Math.Max(b[1], b[4]));
                if (Math.Abs(b[1] - b[4]) < 1e-7 && Math.Abs(b[1] - h) < 5e-5) rTop = (b[3] - b[0]) / 2;   // flat top face
            }
            if (Math.Abs(ymax - h) < 5e-5 && Math.Abs(rTop - rWant) < 1e-4)
            { f.Name = name; return string.Format("{0}: ok (r {1:F2} -> {2:F2} mm over {3:F2} mm)", name, r0 * 1000, rTop * 1000, h * 1000); }
            f.Select2(false, 0); doc.Extension.DeleteSelection2(1);
        }
        return name + ": FAILED";
    }

    // round holes through everything (Top Plane coords: rows of x, y, diameter)
    public static string HolesThrough(ModelDoc2 doc, double[] h, string name)
    {
        if (!SketchOn(doc, "Top Plane")) return "no Top Plane";
        for (int i = 0; i + 2 < h.Length; i += 3) doc.SketchManager.CreateCircleByRadius(h[i], h[i + 1], 0, h[i + 2] / 2);
        doc.SketchManager.AddToDB = false;
        Feature f = (Feature)doc.FeatureManager.FeatureCut4(false, false, false,
            (int)swEndConditions_e.swEndCondThroughAll, (int)swEndConditions_e.swEndCondThroughAll, 0, 0,
            false, false, false, false, 0, 0, false, false, false, false, false, true, true, false, false, false,
            (int)swStartConditions_e.swStartSketchPlane, 0, false, false);
        if (f == null) return name + ": FAILED"; f.Name = name; return name + ": ok";
    }

    // paths of all components whose file name contains 'match' (to re-point references later)
    public static string[] ComponentPaths(ModelDoc2 asmDoc)
    {
        var l = new System.Collections.Generic.List<string>();
        foreach (object o in (object[])((AssemblyDoc)asmDoc).GetComponents(true))
        {
            string p = ((Component2)o).GetPathName();
            if (!l.Contains(p)) l.Add(p);
        }
        return l.ToArray();
    }

    // re-point a reference inside a CLOSED assembly file
    public static string Repoint(string asmPath, string oldPath, string newPath)
    {
        bool ok = App.ReplaceReferencedDocument(asmPath, oldPath, newPath);
        return "repoint " + System.IO.Path.GetFileName(oldPath) + " -> " + newPath + ": " + ok;
    }

    // place a component with a rotation (9 values, row-major) and translation (metres)
    public static string Place(ModelDoc2 asmDoc, string compName, double[] rot, double x, double y, double z)
    {
        foreach (object o in (object[])((AssemblyDoc)asmDoc).GetComponents(true))
        {
            Component2 c = (Component2)o;
            if (c.Name2 != compName) continue;
            MathUtility mu = (MathUtility)App.GetMathUtility();
            c.Transform2 = (MathTransform)mu.CreateTransform(new double[] { rot[0], rot[1], rot[2], rot[3], rot[4], rot[5], rot[6], rot[7], rot[8], x, y, z, 1, 0, 0, 0 });
            asmDoc.ForceRebuild3(false);
            return "placed " + compName;
        }
        return "place: " + compName + " not found";
    }

    public static string Move(ModelDoc2 asmDoc, string compName, double x, double y, double z)
    {
        AssemblyDoc asm = (AssemblyDoc)asmDoc;
        foreach (object o in (object[])asm.GetComponents(true))
        {
            Component2 c = (Component2)o;
            if (c.Name2 != compName) continue;
            MathUtility mu = (MathUtility)App.GetMathUtility();
            c.Transform2 = (MathTransform)mu.CreateTransform(new double[] { 1, 0, 0, 0, 1, 0, 0, 0, 1, x, y, z, 1, 0, 0, 0 });
            asmDoc.ForceRebuild3(false);
            return "moved " + compName;
        }
        return "move: " + compName + " not found";
    }

    // rectangles on Top Plane (rows x1, z1, x2, z2 in metres) cut blind in BOTH directions: dA one way,
    // dB the other (the caller checks which way is up from the volume/box change)
    public static string RectCutsBoth(ModelDoc2 doc, double[] r, double dA, double dB, string name)
    {
        if (!SketchOn(doc, "Top Plane")) return "no Top Plane";
        for (int i = 0; i + 3 < r.Length; i += 4)
            doc.SketchManager.CreateCornerRectangle(r[i], -r[i + 1], 0, r[i + 2], -r[i + 3], 0);
        doc.SketchManager.AddToDB = false;
        Feature f = (Feature)doc.FeatureManager.FeatureCut4(false, false, false,
            (int)swEndConditions_e.swEndCondBlind, (int)swEndConditions_e.swEndCondBlind, dA, dB,
            false, false, false, false, 0, 0, false, false, false, false, false, true, true, false, false, false,
            (int)swStartConditions_e.swStartSketchPlane, 0, false, false);
        if (f == null) return name + ": cut FAILED";
        f.Name = name; return name + ": ok";
    }

    // one closed polygon on Top Plane (x, z pairs in metres) cut blind in both directions
    public static string PolyCutBoth(ModelDoc2 doc, double[] xz, double dA, double dB, string name)
    {
        if (!SketchOn(doc, "Top Plane")) return "no Top Plane";
        int n = xz.Length / 2;
        for (int i = 0; i < n; i++)
        {
            int j = (i + 1) % n;
            doc.SketchManager.CreateLine(xz[2 * i], -xz[2 * i + 1], 0, xz[2 * j], -xz[2 * j + 1], 0);
        }
        doc.SketchManager.AddToDB = false;
        Feature f = (Feature)doc.FeatureManager.FeatureCut4(false, false, false,
            (int)swEndConditions_e.swEndCondBlind, (int)swEndConditions_e.swEndCondBlind, dA, dB,
            false, false, false, false, 0, 0, false, false, false, false, false, true, true, false, false, false,
            (int)swStartConditions_e.swStartSketchPlane, 0, false, false);
        if (f == null) return name + ": cut FAILED";
        f.Name = name; return name + ": ok";
    }

    public static string ComOf(ModelDoc2 doc)
    {
        MassProperty mp = (MassProperty)doc.Extension.CreateMassProperty();
        double[] c = (double[])mp.CenterOfMass;
        return string.Format("volume {0:F2} cm3, COM ({1:F2}, {2:F2}, {3:F2}) mm", mp.Volume * 1e6, c[0] * 1000, c[1] * 1000, c[2] * 1000);
    }

    // ---------- edge picking + fillets (part coordinates in metres) ----------
    static string FaceKind(Face2 f)
    {
        Surface s = (Surface)f.GetSurface();
        if (s.IsCylinder()) { double[] p = (double[])s.CylinderParams; return "cyl" + Math.Round(p[6] * 1000, 1); }
        if (s.IsPlane()) { double[] p = (double[])s.PlaneParams; return string.Format("plane({0:F2},{1:F2},{2:F2})", p[0], p[1], p[2]); }
        return "other";
    }

    // edges whose straight-line midpoint lies in the box [x0,x1]x[y0,y1]x[z0,z1] (use |x| when absX),
    // optionally running mainly along Z, optionally touching a face of the given kind prefix
    public static List<Edge> FindEdges(ModelDoc2 doc, double ax0, double ax1, double y0, double y1, double z0, double z1,
                                       bool absX, bool alongZ, string facePrefix, StringBuilder log)
    {
        var res = new List<Edge>();
        foreach (object bo in (object[])((PartDoc)doc).GetBodies2((int)swBodyType_e.swSolidBody, true))
            foreach (object eo in (object[])((Body2)bo).GetEdges())
            {
                Edge e = (Edge)eo;
                Vertex va = (Vertex)e.GetStartVertex(), vb = (Vertex)e.GetEndVertex();
                if (va == null || vb == null) continue;
                double[] a = (double[])va.GetPoint(), b = (double[])vb.GetPoint();
                double mx = (a[0] + b[0]) / 2, my = (a[1] + b[1]) / 2, mz = (a[2] + b[2]) / 2;
                double xx = absX ? Math.Abs(mx) : mx;
                if (xx < ax0 || xx > ax1 || my < y0 || my > y1 || mz < z0 || mz > z1) continue;
                double dx = Math.Abs(a[0] - b[0]), dy = Math.Abs(a[1] - b[1]), dz = Math.Abs(a[2] - b[2]);
                if (alongZ && !(dz > dx && dz > dy)) continue;
                object[] fs = (object[])e.GetTwoAdjacentFaces2();
                string k1 = FaceKind((Face2)fs[0]), k2 = FaceKind((Face2)fs[1]);
                if (facePrefix != null && !k1.StartsWith(facePrefix) && !k2.StartsWith(facePrefix)) continue;
                res.Add(e);
                log.AppendLine(string.Format("    edge mid ({0:F1},{1:F1},{2:F1}) mm  faces {3} | {4}", mx * 1000, my * 1000, mz * 1000, k1, k2));
            }
        return res;
    }

    public static string Fillet(ModelDoc2 doc, List<Edge> edges, double r, string name)
    {
        if (edges.Count == 0) return name + ": no edges";
        doc.ClearSelection2(true);
        SelectData sd = (SelectData)((SelectionMgr)doc.SelectionManager).CreateSelectData();
        sd.Mark = 1;
        foreach (Edge e in edges) ((Entity)e).Select4(true, sd);
        Feature f = (Feature)doc.FeatureManager.FeatureFillet3(
            (int)swFeatureFilletOptions_e.swFeatureFilletUniformRadius | (int)swFeatureFilletOptions_e.swFeatureFilletPropagate,
            r, 0, 0, (int)swFeatureFilletType_e.swFeatureFilletType_Simple, 0, 0, null, null, null, null, null, null, null);
        if (f == null) return name + ": FAILED (" + edges.Count + " edges, r " + r * 1000 + " mm)";
        f.Name = name; return name + ": ok (" + edges.Count + " edges, r " + r * 1000 + " mm)";
    }

    // shin foot tab: 3 mm concave fillet where the tab meets the foot, 3 mm rounds on the tab tip corners
    public static string FilletFootTab(ModelDoc2 doc, double rRoot, double rTip)
    {
        var log = new StringBuilder();
        log.AppendLine("  root edges (tab top / tab sides meeting the foot):");
        var root = FindEdges(doc, 0, 0.0205, -0.0135, -0.0090, -0.001, 0.009, true, false, "cyl196", log);
        root.AddRange(FindEdges(doc, 0.019, 0.0225, -0.0135, -0.0090, -0.001, 0.009, true, true, null, log));
        log.AppendLine("  " + Fillet(doc, root, rRoot, "Tab root fillet"));
        log.AppendLine("  tip corner edges:");
        var tip = FindEdges(doc, 0.019, 0.0225, -0.0615, -0.0600, -0.001, 0.009, true, true, null, log);
        log.AppendLine("  " + Fillet(doc, tip, rTip, "Tab tip rounds"));
        doc.ForceRebuild3(false);
        return log.ToString();
    }

    public static string SetAbs(ModelDoc2 doc)
    {
        ((PartDoc)doc).SetMaterialPropertyName2("", "SOLIDWORKS Materials", "ABS");
        string db; string m = ((PartDoc)doc).GetMaterialPropertyName2("", out db);
        return "material: " + m;
    }

    public static string Report(ModelDoc2 doc)
    {
        doc.ForceRebuild3(false);
        MassProperty mp = (MassProperty)doc.Extension.CreateMassProperty();
        double[] b = (double[])((PartDoc)doc).GetPartBox(true);
        return string.Format("volume {0:F2} cm3, solid mass {1:F1} g | box x[{2:F1},{3:F1}] y[{4:F1},{5:F1}] z[{6:F1},{7:F1}] mm",
            mp.Volume * 1e6, mp.Mass * 1000, b[0] * 1000, b[3] * 1000, b[1] * 1000, b[4] * 1000, b[2] * 1000, b[5] * 1000);
    }

    public static string SaveAs(ModelDoc2 doc, string path)
    {
        int e = 0, w = 0;
        bool ok = doc.Extension.SaveAs(path, (int)swSaveAsVersion_e.swSaveAsCurrentVersion,
            (int)swSaveAsOptions_e.swSaveAsOptions_Silent, null, ref e, ref w);
        return "saved " + System.IO.Path.GetFileName(path) + ": " + ok + " (err " + e + ")";
    }

    public static string Save(ModelDoc2 doc)
    {
        int e = 0, w = 0;
        bool ok = doc.Save3((int)swSaveAsOptions_e.swSaveAsOptions_Silent, ref e, ref w);
        return "saved: " + ok + " (err " + e + ")";
    }

    public static void Close(ModelDoc2 doc) { App.CloseDoc(doc.GetTitle()); }

    // ----- assembly helpers -----
    public static string Replace(ModelDoc2 asmDoc, string compName, string newPath)
    {
        string title = System.IO.Path.GetFileNameWithoutExtension(asmDoc.GetPathName());
        asmDoc.ClearSelection2(true);
        bool sel = asmDoc.Extension.SelectByID2(compName + "@" + title, "COMPONENT", 0, 0, 0, false, 0, null, 0);
        if (!sel) return "select " + compName + " FAILED";
        bool ok = ((AssemblyDoc)asmDoc).ReplaceComponents2(newPath, "", true, 0, true);
        return "replace " + compName + " -> " + System.IO.Path.GetFileName(newPath) + ": " + ok;
    }

    public static string Add(ModelDoc2 asmDoc, string path, double x, double y, double z)
    {
        int e = 0, w = 0;
        App.OpenDoc6(path, (int)swDocumentTypes_e.swDocPART, (int)swOpenDocOptions_e.swOpenDocOptions_Silent, "", ref e, ref w);
        App.ActivateDoc3(asmDoc.GetTitle(), false, 0, ref e);
        Component2 c = ((AssemblyDoc)asmDoc).AddComponent5(path, 0, "", false, "", x, y, z);
        return c == null ? "add FAILED " + path : "added " + c.Name2;
    }

    public static string Suppress(ModelDoc2 asmDoc, string compName)
    {
        string title = System.IO.Path.GetFileNameWithoutExtension(asmDoc.GetPathName());
        asmDoc.ClearSelection2(true);
        if (!asmDoc.Extension.SelectByID2(compName + "@" + title, "COMPONENT", 0, 0, 0, false, 0, null, 0)) return "select " + compName + " FAILED";
        bool ok = asmDoc.EditSuppress2();
        return "suppressed " + compName + ": " + ok;
    }

    public static string MateErrors(ModelDoc2 doc)
    {
        var sb = new StringBuilder(); int n = 0;
        doc.ForceRebuild3(false);
        Feature f = (Feature)doc.FirstFeature();
        while (f != null)
        {
            if (f.GetTypeName2() == "MateGroup")
            {
                Feature m = (Feature)f.GetFirstSubFeature();
                while (m != null)
                {
                    bool w; int code = m.GetErrorCode2(out w);
                    if (code != 0 || w) { n++; sb.AppendLine("  mate issue: " + m.Name + " code " + code + (w ? " (warning)" : "")); }
                    m = (Feature)m.GetNextSubFeature();
                }
            }
            f = (Feature)f.GetNextFeature();
        }
        return "mate errors/warnings: " + n + "\n" + sb.ToString();
    }

    public static string Interference(ModelDoc2 asmDoc)
    {
        var sb = new StringBuilder();
        AssemblyDoc asm = (AssemblyDoc)asmDoc;
        InterferenceDetectionMgr idm = asm.InterferenceDetectionManager;
        idm.TreatCoincidenceAsInterference = false;
        object[] ints = (object[])idm.GetInterferences();
        sb.AppendLine("interferences: " + (ints == null ? 0 : ints.Length));
        if (ints != null)
            foreach (object io in ints)
            {
                IInterference it = (IInterference)io;
                var names = new System.Collections.Generic.List<string>();
                foreach (object co in (object[])it.Components) names.Add(((Component2)co).Name2);
                string bbs = "";
                try
                {
                    Body2 ib = (Body2)it.GetInterferenceBody();
                    double[] bb = (double[])ib.GetBodyBox();
                    bbs = string.Format("  bbox mm X {0:F1}..{3:F1} Y {1:F1}..{4:F1} Z {2:F1}..{5:F1}", bb[0] * 1000, bb[1] * 1000, bb[2] * 1000, bb[3] * 1000, bb[4] * 1000, bb[5] * 1000);
                }
                catch (Exception) { bbs = "  (no body)"; }
                sb.AppendLine(string.Format("  {0}  volume {1:F3} cm3{2}", string.Join(" <-> ", names.ToArray()), it.Volume * 1e6, bbs));
            }
        idm.Done();
        return sb.ToString();
    }
}


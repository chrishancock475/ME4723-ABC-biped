// BipedObjImport.cs - import settings for the generated meshes (Assets/BipedData/meshes/*.obj):
// metres as written (no unit conversion), normals recalculated with smoothing so the STL facets look solid.
using UnityEditor;

namespace AbcBiped.EditorTools
{
    public class BipedObjImport : AssetPostprocessor
    {
        void OnPreprocessModel()
        {
            if (!assetPath.Replace('\\', '/').Contains("BipedData/meshes/")) return;
            var mi = (ModelImporter)assetImporter;
            mi.globalScale = 1f;
            mi.useFileScale = false;
            mi.importNormals = ModelImporterNormals.Calculate;
            mi.normalSmoothingAngle = 35f;
            mi.importTangents = ModelImporterTangents.None;
            mi.materialImportMode = ModelImporterMaterialImportMode.None;
            mi.importAnimation = false;
            mi.importCameras = false;
            mi.importLights = false;
            mi.indexFormat = ModelImporterIndexFormat.UInt32;
            mi.bakeAxisConversion = false;
        }
    }
}

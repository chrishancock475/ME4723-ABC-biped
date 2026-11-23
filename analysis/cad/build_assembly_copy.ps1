# build_assembly_copy.ps1 - copy of the smaller-motor assembly with both feet swapped to the ch3 rocker-tab part.
# Only the new assembly file is written. Original parts/assemblies are checked before and after.
$swDir = "C:\Program Files\SOLIDWORKS Corp\SOLIDWORKS"
$refs = @("$swDir\SolidWorks.Interop.sldworks.dll", "$swDir\SolidWorks.Interop.swconst.dll")
Add-Type -Path $refs
Add-Type -TypeDefinition (Get-Content "$PSScriptRoot\SwTools.cs" -Raw) -ReferencedAssemblies $refs
$teamDir = "C:\Users\drago\Documents\capstone 3d printed parts"
$srcAsm = Join-Path $teamDir "arduino walker smaller motor robot assembly.SLDASM"
$outDir = Join-Path $PSScriptRoot "new_parts"
$newAsm = Join-Path $outDir "walker assy rocker tab feet.SLDASM"
$newPart = Join-Path $outDir "shin and foot linkage ch3 rocker tab.SLDPRT"
$watch = @(Get-ChildItem $teamDir -Include *.SLDPRT, *.SLDASM -Recurse) + @(Get-ChildItem "C:\Users\drago\Documents\bipedal robot parts" -Recurse -Filter "ServoMotor 2.SLDPRT")
$before = $watch | ForEach-Object { "$($_.FullName)|$($_.LastWriteTime.Ticks)" }
Copy-Item $srcAsm $newAsm -Force
[SwTools]::Connect($true)
try {
  [SwTools]::ReplaceInAssembly($newAsm, "shin and foot linkage ch2-1", $newPart, $outDir, "assembly_rocker_tab")
} finally { [SwTools]::CloseAll(); [SwTools]::Quit() }
$after = $watch | ForEach-Object { "$($_.FullName)|$((Get-Item $_.FullName).LastWriteTime.Ticks)" }
$changed = Compare-Object $before $after
if ($changed) { "WARNING - team files changed:"; $changed } else { "Team files unchanged: $($watch.Count) files checked." }

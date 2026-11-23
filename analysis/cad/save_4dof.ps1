# save_4dof.ps1 - freeze the current 4-DOF design: copy the working assembly and every part it uses into
# cad\4dof\ (assembly renamed "walker assy 4dof.SLDASM"), re-point the copy to those part copies, and copy the
# print STLs to "STL for printing\4dof". Nothing outside this project is written.
$swDir = "C:\Program Files\SOLIDWORKS Corp\SOLIDWORKS"
$refs = @("$swDir\SolidWorks.Interop.sldworks.dll", "$swDir\SolidWorks.Interop.swconst.dll")
Add-Type -Path $refs
Add-Type -TypeDefinition ("using System.Collections.Generic;`n" + (Get-Content "$PSScriptRoot\SwTools.cs" -Raw) + "`n" + ((Get-Content "$PSScriptRoot\SwBuild.cs" -Raw) -replace '(?m)^using [^\r\n]*;', '')) -ReferencedAssemblies $refs
$src = Join-Path $PSScriptRoot "new_parts\walker assy opt ABS.SLDASM"
$dir = Join-Path $PSScriptRoot "4dof"; New-Item -ItemType Directory -Force $dir | Out-Null
$asm = Join-Path $dir "walker assy 4dof.SLDASM"
Copy-Item $src $asm -Force
$log = @()
[SwTools]::Connect($false) | Out-Null
try {
  $a = [SwTools]::OpenEditable($asm)
  $paths = [SwBuild]::ComponentPaths($a) | Sort-Object -Unique
  [SwTools]::CloseAll()
  foreach ($p in $paths) {
    $dst = Join-Path $dir ([IO.Path]::GetFileName($p))
    Copy-Item $p $dst -Force
    $log += [SwBuild]::Repoint($asm, $p, $dst)
  }
  $a = [SwTools]::OpenEditable($asm)
  $now = [SwBuild]::ComponentPaths($a) | Sort-Object -Unique
  $outside = @($now | ? { -not $_.StartsWith($dir, [StringComparison]::OrdinalIgnoreCase) })
  $log += "components now referenced: $($now.Count); outside the 4dof folder: $($outside.Count) $($outside -join '; ')"
  $log += [SwBuild]::MateErrors($a)
  $log += [SwTools]::ExportViews($a, $dir, "assembly_4dof")
  $log += [SwBuild]::Save($a)
} catch { $log += "ERROR: " + $_.Exception.Message }
finally { [SwTools]::CloseAll(); [SwTools]::Quit() }
$stl = Join-Path (Split-Path (Split-Path $PSScriptRoot)) "STL for printing"
New-Item -ItemType Directory -Force (Join-Path $stl "4dof") | Out-Null
Get-ChildItem $stl -File | Copy-Item -Destination (Join-Path $stl "4dof") -Force
$log += "print STLs copied: " + ((Get-ChildItem (Join-Path $stl "4dof") -File).Name -join ', ')
$log | Tee-Object -FilePath (Join-Path $dir "save_4dof_log.txt")

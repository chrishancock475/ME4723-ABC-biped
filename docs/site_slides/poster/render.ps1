# render.ps1 <pptx> <png> [widthPx]  - export slide 1 of a deck to PNG through PowerPoint (read-only open, no window)
param([string]$In, [string]$Out, [int]$Width = 4800)
$ppt = New-Object -ComObject PowerPoint.Application
try {
    $pres = $ppt.Presentations.Open((Resolve-Path $In).Path, $true, $false, $false)   # ReadOnly, Untitled no, WithWindow no
    $ratio = $pres.PageSetup.SlideHeight / $pres.PageSetup.SlideWidth
    $pres.Slides.Item(1).Export($Out, "PNG", $Width, [int]($Width * $ratio))
    $pres.Close()
} finally {
    if ($ppt.Presentations.Count -eq 0) { $ppt.Quit() }
    [System.Runtime.InteropServices.Marshal]::ReleaseComObject($ppt) | Out-Null
}
"wrote $Out"

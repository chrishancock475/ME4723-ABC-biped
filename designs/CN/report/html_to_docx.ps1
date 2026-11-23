# html_to_docx.ps1 - convert the report HTML to Word (.docx) with the pictures embedded (Word runs hidden)
param([string]$html = "$PSScriptRoot\CN_design_analysis.html", [string]$docx = "$PSScriptRoot\Team_ABC_CN_Design_Analysis.docx")
$w = New-Object -ComObject Word.Application
$w.Visible = $false; $w.DisplayAlerts = 0
try {
  $d = $w.Documents.Open($html, $false, $true)
  foreach ($s in @($d.InlineShapes)) { if ($s.LinkFormat) { $s.LinkFormat.SavePictureWithDocument = $true; $s.LinkFormat.BreakLink() } }
  # fit wide pictures to the page
  $maxW = $d.PageSetup.PageWidth - $d.PageSetup.LeftMargin - $d.PageSetup.RightMargin
  foreach ($s in @($d.InlineShapes)) { if ($s.Width -gt $maxW) { $s.LockAspectRatio = -1; $s.Width = $maxW } }
  $d.SaveAs2($docx, 16)
  $d.Close($false)
  "saved $docx ({0:N0} bytes)" -f (Get-Item $docx).Length
} finally { $w.Quit() }

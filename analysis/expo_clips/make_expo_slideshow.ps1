# make_expo_slideshow.ps1 - one PowerPoint of the expo figures (docs/expo_judges/figures), in rubric order, built with
# the installed PowerPoint through COM (2026-12-06; user: "put all of these in one slideshow I can put on my computor").
# Output: docs/expo_judges/ABC_biped_expo_figures.pptx and .pdf. The two videos of docs/expo_video are embedded (they play
# in the .pptx; the .pdf shows only their first frame). 16:9; each figure fills its slide; the line to say is in
# the speaker notes. Run: powershell -ExecutionPolicy Bypass -File analysis/expo_clips/make_expo_slideshow.ps1
$root = Split-Path (Split-Path $PSScriptRoot)
$fig  = Join-Path $root 'docs\expo_judges\figures'
$vid  = Join-Path $root 'docs\expo_video'
$out  = Join-Path $root 'docs\expo_judges\ABC_biped_expo_figures.pptx'
$W = 960; $H = 540
$deck = @(
  @{t='title'},
  @{t='div'; head='Problem';  q='Was it worth solving?'},
  @{t='img'; f='P1_problem_tips_sideways';   n='A simple biped has nothing to lean with: lift a foot and it tips. The balance point is 31 mm outside the foot.'},
  @{t='img'; f='P2_cost_of_one_robot';       n='About $152 of parts in one robot, $169 out of pocket. The kit it is built on lists at $289. Four servos: no ankle, no hip roll.'},
  @{t='div'; head='Solution'; q='Is there proof it works?'},
  @{t='img'; f='S1_validation_scorecard';    n='Walk the judge down this table: every critical aspect, how it was tested, the result. Say the target not met yourself: several body lengths (best run 6 steps, about 0.29 m).'},
  @{t='img'; f='S4_self_righting';           n='Show after the judge does the push test. Motors off, it comes back from 9 and 11.6 degrees; it goes over at 15. The picture is an illustration with the timing measured on the robot.'},
  @{t='img'; f='S5_one_leg_balance';         n='4 to 5 seconds on one leg, hands off. The hand at the top is a spotter.'},
  @{t='img'; f='S6_knee_shake_before_after'; n='We found a 5.45 Hz shake in the standing knee and removed it: swing 14.6 to 3.4 degrees with one filter retuned.'},
  @{t='img'; f='S3_four_step_walk_record';   n='The robot''s own log of four steps in 57.9 s, hands off. Sideways tilt of about 5 degrees each step is the roll onto the tab.'},
  @{t='img'; f='S2_controls_progress';       n='Each set of controls and how many runs it finished. The working walk is 3 of 3; the fastest setting did four steps in 57.9 s but two repeats fell. Small counts, not rates.'},
  @{t='vid'; f='trials_controls_montage.mp4'; loop=$false; n='Video, 95 s: 17 successful runs in six control stages, 4 times faster, then the results card. It starts by itself. A tile turns grey where the camera recording ended (it stopped after 85 s); the result quoted is the robot''s log.'},
  @{t='div'; head='Innovation'; q='Is it creative?'},
  @{t='img'; f='I1_rocker_sole';             n='With the spare shin in your hand: the sole is an arc centred on the hip (leg 100 + 100 mm, radius 200 mm), so the leg rolls like a wheel and the hip stays level.'},
  @{t='img'; f='I2_inward_tab';              n='The tab reaches under the body: the balance point goes from 31 mm outside the foot to 15 mm inside, with no sideways joint.'},
  @{t='img'; f='I3_control_architecture';    n='Gain-scheduled LQR, an internal-model (Smith-type) predictor, a contact hold and a step sequencer, all on the robot. Not model predictive control.'},
  @{t='img'; f='I4_planned_foot_path';       n='A slow rolling gait: 48 mm step, 3.48 s planned per step, always balanced over the foot on the floor. Say quasi-static rolling-contact gait, not cycloidal.'},
  @{t='div'; head='The robot'; q='What is it, at a glance?'},
  @{t='img'; f='E1_robot_in_numbers';        n='Leave this on screen between judges.'},
  @{t='img'; f='E2_what_it_is_made_of';      n='When a judge asks what is inside. This is the earlier CAD with the one-piece shin; the robot now has the offset shins.'},
  @{t='img'; f='E3_cad_view';                n='CAD view (earlier revision with the one-piece shin).'},
  @{t='vid'; f='broll_montage.mp4'; loop=$true; n='B-roll, 116 s, loops until you move on: leave it running between judges. The walk in it is a four-step run of 2026-12-06 (71.4 s); the camera recording ends during step 3.'}
)
function Add-Text($s, $text, $x, $y, $w, $h, $size, $bold, $rgb) {
  $b = $s.Shapes.AddTextbox(1, $x, $y, $w, $h); $r = $b.TextFrame.TextRange
  $r.Text = $text; $r.Font.Name = 'Arial'; $r.Font.Size = $size; if ([int]$bold -ne 0) { $r.Font.Bold = [Microsoft.Office.Core.MsoTriState]::msoTrue }; $r.Font.Color.RGB = $rgb
  $b.TextFrame.WordWrap = -1; return $b
}
$white = 0xFFFFFF; $muted = 0xB8B0A8; $dark = 0x2B2622          # COM colours are BGR
Add-Type -AssemblyName office -ErrorAction SilentlyContinue
$pp = New-Object -ComObject PowerPoint.Application
try {
  $p = $pp.Presentations.Add(0)                                 # no window
  $p.PageSetup.SlideWidth = $W; $p.PageSetup.SlideHeight = $H
  $i = 0
  foreach ($d in $deck) {
    $i++; $s = $p.Slides.Add($i, 12)                            # 12 = blank layout
    if ($d.t -eq 'img') {
      $path = Join-Path $fig ($d.f + '.png'); if (-not (Test-Path $path)) { throw "missing $path" }
      $pic = $s.Shapes.AddPicture($path, 0, -1, 0, 0, $W, $H); $pic.AlternativeText = $d.f
      $s.NotesPage.Shapes.Placeholders(2).TextFrame.TextRange.Text = $d.n
    } elseif ($d.t -eq 'vid') {
      $path = Join-Path $vid $d.f; if (-not (Test-Path $path)) { throw "missing $path" }
      $s.FollowMasterBackground = 0; $s.Background.Fill.Solid(); $s.Background.Fill.ForeColor.RGB = 0
      $m = $s.Shapes.AddMediaObject2($path, 0, -1, 0, 0, $W, $H); $m.AlternativeText = $d.f      # embedded, not linked
      $ps = $m.AnimationSettings.PlaySettings; $ps.PlayOnEntry = -1; $ps.HideWhileNotPlaying = 0
      if ($d.loop) { $ps.LoopUntilStopped = -1 }
      $s.NotesPage.Shapes.Placeholders(2).TextFrame.TextRange.Text = $d.n
    } else {
      $s.FollowMasterBackground = 0; $s.Background.Fill.Solid(); $s.Background.Fill.ForeColor.RGB = $dark
      if ($d.t -eq 'title') {
        [void](Add-Text $s 'Team Autonomous Biped Controls' 60 150 840 70 44 -1 $white)
        [void](Add-Text $s 'Inverted Pendulum Based Balancing Bipedal Robot' 60 225 840 45 26 0 $white)
        [void](Add-Text $s 'G02  |  ME 4723 Capstone  |  Expo figures' 60 285 840 35 18 0 $muted)
        [void](Add-Text $s 'Four micro servos, an Arduino Nano 33 IoT, curved feet. It stands, rights itself, balances on one foot and walks.' 60 400 840 60 16 0 $muted)
        $s.NotesPage.Shapes.Placeholders(2).TextFrame.TextRange.Text = 'Figures in the order of the judges'' rubric: Problem, Solution, Innovation, then the robot at a glance. The line to say is in the notes of each slide.'
      } else {
        [void](Add-Text $s $d.head 60 185 840 90 66 -1 $white)
        [void](Add-Text $s $d.q 60 290 840 45 26 0 $muted)
      }
    }
  }
  if (Test-Path $out) { Remove-Item $out -Force }
  $p.SaveAs($out)
  $p.SaveAs(($out -replace '\.pptx$', '.pdf'), 32)              # 32 = PDF
  $png = Join-Path $env:TEMP 'abc_expo_slides'; if (Test-Path $png) { Remove-Item $png -Recurse -Force }
  $p.Export($png, 'PNG', 960, 540)                              # check images
  "slides: $($p.Slides.Count)  ->  $out"; "check images: $png"
  $p.Close()
} finally { $pp.Quit(); [void][Runtime.InteropServices.Marshal]::ReleaseComObject($pp) }

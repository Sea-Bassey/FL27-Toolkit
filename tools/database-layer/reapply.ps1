# FL27 reapply after a Mod Studio Build (Admin chat, 2026-11-22)
# Rebuilds our layer on top of a freshly built world: ratings/edits/skill cards/values (Player.bin),
# old rosters + free agents + squad fill (PlayerAssignment.bin), boots, gloves.
# Needs (do not delete): C:\Games\FL27_staging\rebuild_20261121\scripts, C:\Games\FL27_staging\admin_tools_20261120\tools,
#   Downloads\FL_key.bin, Documents\SPGAME\Football Life\2027\save_no-world\EDIT00000000,
#   Documents\FL26 tools\FL27_baseline_2026-11-09, anaconda3 python.
# Usage: run "Reapply after Build.bat".  -BuildOnly builds and compares, installs nothing.
param([switch]$BuildOnly)
$ErrorActionPreference='Stop'
if (Get-Process FL_2027 -EA SilentlyContinue) { Write-Host 'Close the game first.' -ForegroundColor Red; exit 1 }
$py="$env:USERPROFILE\anaconda3\python.exe"; $n='C:\Games\FL27_staging\rebuild_20261121'; $s="$n\scripts"
$sa='C:\Games\SP Football Life 2027\SiderAddons'; $lc="$sa\livecpk"; $ov="$lc\FL27_GigaPack_Overrides\common\etc\pesdb"
$log="$n\reapply_$(Get-Date -Format yyyyMMdd_HHmm).log"
# RESERVED (Tactics chat, 2026-11-24): its tactics step goes right after 'order_fix' when it is supplied. Nothing to run yet.
foreach($step in 'port1','port3','pa7','fa4','db12','order_fix','val2','sk2','check'){
  Write-Host "== $step"; $o = cmd /c "`"$py`" `"$s\$step.py`" 2>&1"; $code=$LASTEXITCODE; $o | Add-Content $log -Encoding UTF8; $o | Select-Object -Last 5
  if($code -ne 0){ Write-Host "STOPPED at $step. Nothing installed. Log: $log" -ForegroundColor Red; exit 1 }
}
$chk=Get-Content $log -Encoding UTF8 | Select-String 'missing players (\d+) missing teams (\d+) dup entry ids (\d+)' | Select-Object -Last 1
if(-not $chk -or $chk.Matches[0].Groups[1].Value -ne '0' -or $chk.Matches[0].Groups[2].Value -ne '0' -or $chk.Matches[0].Groups[3].Value -ne '0' -or -not (Get-Content $log -Encoding UTF8 | Select-String 'same id set True')){
  Write-Host "Check failed. Nothing installed. Log: $log" -ForegroundColor Red; exit 1 }
$new=@{ 'Player.bin'="$n\Player_override_values_cards.bin"; 'PlayerAssignment.bin'="$n\PlayerAssignment_fa.bin" }
foreach($k in $new.Keys){ $a=(Get-FileHash $new[$k] -A MD5).Hash; $b=if(Test-Path "$ov\$k"){(Get-FileHash "$ov\$k" -A MD5).Hash}else{'none'}; "{0}: new {1}  installed {2}  {3}" -f $k,$a.Substring(0,8),$b.Substring(0,[Math]::Min(8,$b.Length)),$(if($a -eq $b){'same'}else{'DIFFERENT'}) }
if($BuildOnly){ Write-Host 'Build only: nothing installed.'; exit 0 }
$b="$env:USERPROFILE\Documents\FL27-backups\admin\($(Get-Date -Format yyyy-MM-dd_HHmm))-reapply-after-build"; New-Item -ItemType Directory -Force "$b\boot-rotation" | Out-Null
Copy-Item "$ov\Player.bin","$ov\PlayerAssignment.bin" $b -EA SilentlyContinue
Copy-Item "$lc\FL27_Boots\common\character0\model\character\boots\BootsList.bin" $b; Copy-Item "$lc\FL27_Boots\boot-rotation\BootsList_*.bin" "$b\boot-rotation\"
Copy-Item "$lc\FL27_GigaPack_Overrides\common\character0\model\character\glove\GloveList.bin" $b -EA SilentlyContinue
New-Item -ItemType Directory -Force $ov | Out-Null
Copy-Item $new['Player.bin'] "$ov\Player.bin" -Force; Copy-Item $new['PlayerAssignment.bin'] "$ov\PlayerAssignment.bin" -Force
Copy-Item "$n\BootsList.bin" "$lc\FL27_Boots\common\character0\model\character\boots\BootsList.bin" -Force; Copy-Item "$n\boot-rotation\BootsList_*.bin" "$lc\FL27_Boots\boot-rotation\" -Force
$o = cmd /c "`"$py`" `"$s\apply_editboots.py`" 2>&1"; $o | Add-Content $log -Encoding UTF8; $o | Select-Object -Last 3
Write-Host "Installed. Backup: $b" -ForegroundColor Green
Write-Host 'Still to do by hand after a Build:'
Write-Host ' 1. Tell the Regens chat a Build ran (Mod Studio resets modules\fl26regen.lua). Current line:'
Select-String "$sa\modules\fl26regen.lua" -Pattern 'FLAGS\s*=' | Select-Object -First 1 | ForEach-Object { '    '+$_.Line.Trim() }
Write-Host ' 2. If the Build changed leagues or clubs: start a new Master League, and let the game recreate Edit data.'
Write-Host ' 3. Check sider.ini still has FL27_GigaPack_Overrides above _FL26Megapack:'
Select-String "$sa\sider.ini" -Pattern 'GigaPack_Overrides|_FL26Megapack"' | ForEach-Object { '    '+$_.LineNumber+': '+$_.Line.Trim() }

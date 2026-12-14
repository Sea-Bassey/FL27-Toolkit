# FL27 tactics install (Tactics chat). Rebuilds from the LIVE Edit file, verifies, backs up, installs. Exit code non-zero on any failure.
$ErrorActionPreference='Stop'
if (Get-Process FL_2027 -EA SilentlyContinue) { Write-Host 'Close the game first. Nothing installed.' -ForegroundColor Red; exit 1 }
$py="$env:USERPROFILE\anaconda3\python.exe"; $t='C:\Games\FL27_staging\tactics_20261123'
$live="$env:USERPROFILE\Documents\SPGAME\Football Life\2027\save\EDIT00000000"
$ov='C:\Games\SP Football Life 2027\SiderAddons\livecpk\FL27_GigaPack_Overrides\common\etc\pesdb'
foreach($s in 'build_batch1','verify_batch1'){ $o = cmd /c "`"$py`" -I `"$t\scripts\$s.py`" 2>&1"; $c=$LASTEXITCODE; $o | Select-Object -Last 4; if($c -ne 0){ Write-Host "STOPPED at $s. Nothing installed." -ForegroundColor Red; exit 1 } }
$stamp=Get-Date -Format 'yyyy-MM-dd_HHmm'; $b="$env:USERPROFILE\Documents\FL27-backups\tactics\($stamp)-tactics-install"
New-Item -ItemType Directory -Force "$b\save","$b\pesdb" | Out-Null
Copy-Item $live "$b\save\"; Copy-Item "$ov\Tactics.bin","$ov\TacticsFormation.bin" "$b\pesdb\" -EA SilentlyContinue
Copy-Item "$t\batch1\EDIT00000000" $live -Force; Copy-Item "$t\batch1\Tactics.bin","$t\batch1\TacticsFormation.bin" $ov -Force
if((Get-FileHash $live -A MD5).Hash -ne (Get-FileHash "$t\batch1\EDIT00000000" -A MD5).Hash){ Write-Host 'Copy check failed.' -ForegroundColor Red; exit 1 }
Add-Content "$env:USERPROFILE\Documents\FL27-backups\tactics\_index.txt" "$stamp | tactics-install | all built leagues (see batch1\report.txt): Edit file + override Tactics.bin/TacticsFormation.bin | copy save\EDIT00000000 back to the save folder; delete (or restore from pesdb\) the two Tactics files in FL27_GigaPack_Overrides\common\etc\pesdb"
Write-Host "Installed. Edit file md5 $((Get-FileHash $live -A MD5).Hash.Substring(0,8)). Backup: $b" -ForegroundColor Green
exit 0

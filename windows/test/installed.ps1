# Installs the published version, then the new one over it, and checks the icon Windows shows for the app.
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing
$exe = "$env:LOCALAPPDATA\Programs\rsmp3\RSMP3.exe"
function Install($setup) { $p = Start-Process $setup '/S' -PassThru; if (-not $p.WaitForExit(90000)) { throw "$setup hangs" }; if (-not (Test-Path $exe)) { Get-ChildItem "$env:LOCALAPPDATA\Programs" -Recurse -Depth 1 | Out-Host; throw 'not installed' } }
# How far the icon Windows gives for this file is from ours (0 = the same)
function Distance($file, $save) {
  $got = [System.Drawing.Icon]::ExtractAssociatedIcon($file).ToBitmap(); $got.Save("$PWD\dist\$save")
  $want = (New-Object System.Drawing.Icon "$PWD\ui\icon.ico", 32, 32).ToBitmap(); $sum = 0
  foreach ($x in 0..31) { foreach ($y in 0..31) { $a = $got.GetPixel($x, $y); $b = $want.GetPixel($x, $y); $sum += [Math]::Abs($a.R * $a.A - $b.R * $b.A) / 255 + [Math]::Abs($a.A - $b.A) } }
  $sum / 1024
}
$old = "$env:RUNNER_TEMP\old-setup.exe"
try { Invoke-WebRequest 'https://github.com/wn24s85fsv-alt/rsmp3player/releases/download/windows-latest/RSMP3-Setup.exe' -OutFile $old } catch { $old = $null }
if ($old) { Install $old; "published version: icon distance $(Distance $exe 'icon-old.png')" }
Install "$PWD\dist\RSMP3-Setup.exe"
"installed version: $((Get-Item $exe).VersionInfo.ProductVersion)"
if ((Get-Item $exe).VersionInfo.ProductVersion -notlike "1.0.$env:BUILD_NUMBER*") { throw 'the new version did not replace the old one' }
$d = Distance $exe 'icon-new.png'; "new version: icon distance $d"
if ($d -gt 12) { throw 'Windows does not show the RSMP3 icon' }
$link = "$env:APPDATA\Microsoft\Windows\Start Menu\Programs\RSMP3.lnk"
if (-not (Test-Path $link)) { throw 'no Start menu entry' }
$s = (New-Object -ComObject WScript.Shell).CreateShortcut($link); "shortcut: $($s.TargetPath) icon: $($s.IconLocation)"

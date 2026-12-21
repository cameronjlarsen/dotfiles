<#
  Safe komorebi restart for configs with layered workspace_rules.
  Cold start with open matching apps can panic (workspace.rs "there is no window")
  even with --clean-state. Boot with rules stripped, then restore + reload + docked restore.
#>
$ErrorActionPreference = 'Continue'
$real = Join-Path $env:USERPROFILE 'dotfiles\config\komorebi\komorebi.json'
$backup = Join-Path $env:TEMP ("komorebi.json.restart-backup-{0:HHmmss}.json" -f (Get-Date))

function Write-RestartLog([string]$Text) {
  try {
    Set-Content -Path (Join-Path $env:TEMP 'komorebi-restart-last.txt') -Value ("{0:o} {1}" -f (Get-Date), $Text) -Force
  } catch {}
}

Write-RestartLog 'start'
try { & komorebic stop --whkd 2>$null | Out-Null } catch {}
Get-Process komorebi, whkd -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
Start-Sleep -Seconds 1
Remove-Item (Join-Path $env:LOCALAPPDATA 'komorebi\komorebi.hwnd.json'),
            (Join-Path $env:LOCALAPPDATA 'komorebi\komorebi.sock') -Force -ErrorAction SilentlyContinue

Copy-Item $real $backup -Force

$stripPy = Join-Path $env:TEMP 'komorebi-strip-rules.py'
@(
  'import json, pathlib, sys'
  'p = pathlib.Path(sys.argv[1])'
  'data = json.loads(p.read_text(encoding="utf-8"))'
  'for m in data.get("monitors", []):'
  '    for w in m.get("workspaces", []):'
  '        w["workspace_rules"] = []'
  '        w["initial_workspace_rules"] = []'
  'p.write_text(json.dumps(data, indent=2) + "\n", encoding="utf-8")'
) | Set-Content -Path $stripPy -Encoding utf8
python $stripPy $real

$komorebic = Join-Path $env:USERPROFILE 'scoop\apps\komorebi\current\komorebic.exe'
if (-not (Test-Path $komorebic)) { $komorebic = 'komorebic' }
& $komorebic start --whkd --clean-state 2>&1 | Out-Null

$up = $false
for ($i = 0; $i -lt 30; $i++) {
  Start-Sleep -Milliseconds 400
  if (Get-Process komorebi -ErrorAction SilentlyContinue) {
    try {
      $raw = & komorebic state 2>$null
      if ($raw) { $null = $raw | ConvertFrom-Json; $up = $true; break }
    } catch {}
  }
}

Copy-Item $backup $real -Force

if (-not $up) {
  Write-RestartLog 'FAIL komorebi did not come up'
  exit 1
}

& komorebic reload-configuration 2>$null | Out-Null
Start-Sleep -Seconds 1

$dock = Join-Path $env:USERPROFILE 'dotfiles\config\komorebi\komorebi-dock.ps1'
if (Test-Path $dock) {
  & $dock -Mode docked 2>$null | Out-Null
} else {
  & komorebic enforce-workspace-rules 2>$null | Out-Null
  & komorebic retile 2>$null | Out-Null
}

Write-RestartLog 'OK'
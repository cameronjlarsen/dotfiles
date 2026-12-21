<#
  Thin dock / undock helper for komorebi.
  Docked: ensure-workspaces + park ONE window per app (no enforce-workspace-rules:
    in 0.1.41 that command clears the "already moved" set and re-applies initial rules
    to every open window, which yanked extra Zen windows back to ws1).
  Undocked: laptop-only placer onto workspaces 1-5.
  Apps already on their target workspace are left alone, so extra windows stay put.
#>
param(
    [Parameter(Mandatory)]
    [ValidateSet('docked', 'undocked')]
    [string] $Mode
)

$ErrorActionPreference = 'Stop'
$T3 = 'T3 Code (Nightly).exe'

function Write-LastRun([string]$Text) {
    try {
        Set-Content -Path "$env:TEMP\komorebi-dock-last-run.txt" -Value ("{0:o} {1}" -f (Get-Date), $Text) -Force
    } catch {}
}

function Get-KomorebiState {
    $raw = komorebic state 2>&1
    if ($LASTEXITCODE -ne 0) { throw "komorebic state failed: $raw" }
    return ($raw | ConvertFrom-Json)
}

function Test-ExeOnWorkspace([string]$Exe, [int]$Monitor, [int]$Workspace) {
    $state = Get-KomorebiState
    $ws = @($state.monitors.elements)[$Monitor].workspaces.elements[$Workspace]
    if ($null -eq $ws) { return $false }
    $wins = @($ws.containers.elements | ForEach-Object { $_.windows.elements }) +
            @($ws.floating_windows.elements) +
            @($ws.monocle_container.windows.elements) +
            @($ws.maximized_window)
    return [bool](@($wins | Where-Object { $_ -and $_.exe -ieq $Exe }).Count)
}

# Moves one window of $Exe to monitor/workspace unless one is already there.
function Place-Exe([string]$Exe, [int]$Monitor, [int]$Workspace) {
    try { if (Test-ExeOnWorkspace $Exe $Monitor $Workspace) { return } } catch {}
    komorebic eager-focus $Exe 2>$null | Out-Null
    if ($LASTEXITCODE -ne 0) { return }
    komorebic send-to-monitor-workspace $Monitor $Workspace 2>$null | Out-Null
}

Write-LastRun "Mode=$Mode start"

switch ($Mode) {
    'docked' {
        $state = Get-KomorebiState
        $count = @($state.monitors.elements).Count
        if ($count -lt 2) {
            Write-LastRun "Mode=docked SKIPPED count=$count"
            Write-Host "Docked restore skipped: only $count monitor (laptop-only). Plug in externals, wait a beat, then alt+ctrl+d again."
            exit 0
        }

        $bySerial = @{}
        for ($i = 0; $i -lt $count; $i++) {
            $ser = [string]$state.monitors.elements[$i].serial_number_id
            $bySerial[$ser] = $i
        }

        $center = $bySerial['15280018D2X00']
        $right  = $bySerial['1528001902X00']
        $laptop = $bySerial['0']
        $homePrimary = $bySerial['NDRWF7CF0H1L']
        $homeSecondary = $bySerial['16843009']

        if ($null -ne $center) { komorebic ensure-workspaces $center 5 2>$null | Out-Null }
        if ($null -ne $right)  { komorebic ensure-workspaces $right 3 2>$null | Out-Null }
        if ($null -ne $laptop) { komorebic ensure-workspaces $laptop 5 2>$null | Out-Null }
        if ($null -ne $homePrimary) { komorebic ensure-workspaces $homePrimary 5 2>$null | Out-Null }
        if ($null -ne $homeSecondary) { komorebic ensure-workspaces $homeSecondary 3 2>$null | Out-Null }

        # Main screen: work center, else home primary.
        $main = if ($null -ne $center) { $center } else { $homePrimary }
        if ($null -ne $main) {
            Place-Exe 'zen.exe'   $main 0
            Place-Exe 'Slack.exe' $main 1
            Place-Exe 'olk.exe'   $main 2
            Place-Exe $T3         $main 3
        }

        # Grok Bot: laptop ws1; if the lid is closed (no laptop monitor), home secondary ws1.
        $grokMon = if ($null -ne $laptop) { $laptop } elseif ($null -ne $homeSecondary) { $homeSecondary } elseif ($null -ne $right) { $right } else { $null }
        if ($null -ne $grokMon) { Place-Exe 'Grok Bot.exe' $grokMon 0 }

        komorebic retile 2>$null | Out-Null

        Write-LastRun "Mode=docked OK count=$count main=$main laptop=$laptop grok=$grokMon"
        Write-Host "Docked: ensure-workspaces + parked one window per app ($count monitors; main=$main laptop=$laptop grok=$grokMon)."
    }
    'undocked' {
        komorebic ensure-workspaces 0 5 2>$null | Out-Null
        if ($LASTEXITCODE -ne 0) { throw 'ensure-workspaces 0 5 failed' }

        Place-Exe 'zen.exe'      0 0
        Place-Exe 'Slack.exe'    0 1
        Place-Exe 'olk.exe'      0 2
        Place-Exe $T3            0 3
        Place-Exe 'Grok Bot.exe' 0 4

        komorebic retile 2>$null | Out-Null
        Write-LastRun 'Mode=undocked OK placed'
        Write-Host 'Undocked tidy: placed apps onto laptop workspaces 1-5 (Zen, Slack, Outlook, T3, Grok).'
    }
}
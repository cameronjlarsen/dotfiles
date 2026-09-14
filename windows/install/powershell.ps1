# Skip interactive tooling in dumb/agent shells (TERM=dumb, CURSOR_AGENT=1).
# Remove this block to roll back fast-path profile loading.
if ($env:TERM -eq 'dumb' -or $env:CURSOR_AGENT -eq '1') { return }

#Module imports
$script:cacheDir = Join-Path $env:LOCALAPPDATA 'pwsh-init-cache'
if (-not (Test-Path $script:cacheDir)) { New-Item -ItemType Directory -Path $script:cacheDir -Force | Out-Null }

# Skips the module scan after the first verified run; delete this file to force a recheck (e.g. after uninstalling PSCompletions).
$pscVerifiedMarker = Join-Path $script:cacheDir 'PSCompletions.verified'
if (-not (Test-Path $pscVerifiedMarker)) {
    if (-not (Get-Module -ListAvailable -Name PSCompletions)) {
        Install-Module PSCompletions -Scope CurrentUser -Repository PSGallery -Force
    }
    New-Item -ItemType File -Path $pscVerifiedMarker -Force | Out-Null
}

$script:PSCompletionsLoaded = $false
function Initialize-PSCompletions {
    if ($script:PSCompletionsLoaded) { return }
    if (Get-Module -ListAvailable -Name PSCompletions) {
        Import-Module PSCompletions -ErrorAction SilentlyContinue
    }
    $script:PSCompletionsLoaded = $true
}

function psc {
    Initialize-PSCompletions
    if (Get-Command psc -ErrorAction SilentlyContinue) {
        Remove-Item Function:psc -ErrorAction SilentlyContinue
        & (Get-Command psc -ErrorAction SilentlyContinue) @args
    }
}

$script:TerminalIconsLoaded = $false
function Enable-TerminalIcons {
    if ($script:TerminalIconsLoaded) { return }
    if (Get-Module -ListAvailable -Name Terminal-Icons) {
        Import-Module Terminal-Icons -ErrorAction SilentlyContinue
    }
    $script:TerminalIconsLoaded = $true
}

$script:PSFzfLoaded = $false
function Initialize-PsFzf {
    if ($script:PSFzfLoaded) { return }
    if (Get-Module -ListAvailable -Name PSFzf) {
        Import-Module PSFzf -ErrorAction SilentlyContinue
    }
    $script:PSFzfLoaded = $true
}

if (-not (Get-Module -Name PSReadLine)) {
    Import-Module -Name PSReadLine
}

Set-PsReadlineOption -EditMode Vi
Set-PsReadlineOption -BellStyle None
if ($Host.UI.SupportsVirtualTerminal -and -not [System.Console]::IsOutputRedirected) {
    Set-PsReadLineOption -PredictionSource History
}

# Aliases
Set-Alias cat 'bat'
Set-Alias catt 'bat --theme=Catppuccin-mocha'

function ls { eza --color=auto --icons=auto --group-directories-first @args }
function la { eza --color=auto --icons=auto --group-directories-first --all --git @args }
function ll { eza --color=auto --icons=auto --group-directories-first --all --git --long @args }
function l { eza --color=auto --icons=auto --group-directories-first --all --git --long @args }
function make-link ($target, $link) {
    $currentPath = (Get-Location).ProviderPath
    $linkPath = if ([System.IO.Path]::IsPathRooted($link)) {
        [System.IO.Path]::GetFullPath($link)
    }
    else {
        [System.IO.Path]::GetFullPath((Join-Path $currentPath $link))
    }
    $linkParent = Split-Path -Path $linkPath -Parent

    $targetPath = if ([System.IO.Path]::IsPathRooted($target)) {
        [System.IO.Path]::GetFullPath($target)
    }
    else {
        [System.IO.Path]::GetFullPath((Join-Path $currentPath $target))
    }

    $targetValue = if ([System.IO.Path]::IsPathRooted($target)) {
        $targetPath
    }
    else {
        [System.IO.Path]::GetRelativePath($linkParent, $targetPath)
    }

    $targetIsDirectory = Test-Path -LiteralPath $targetPath -PathType Container
    $mklinkArgs = if ($targetIsDirectory) {
        @('/c', 'mklink', '/D', $linkPath, $targetValue)
    }
    else {
        @('/c', 'mklink', $linkPath, $targetValue)
    }

    $mklinkOutput = & cmd.exe @mklinkArgs 2>&1
    if ($LASTEXITCODE -ne 0) {
        throw ($mklinkOutput | Out-String).Trim()
    }
}

# Key bindings
Set-PSReadLineKeyHandler -Key Tab -ScriptBlock {
    Initialize-PsFzf
    if (Get-Command Invoke-FzfTabCompletion -ErrorAction SilentlyContinue) {
        Invoke-FzfTabCompletion
    }
    else {
        [Microsoft.PowerShell.PSConsoleReadLine]::TabCompleteNext()
    }
}
Set-PSReadLineKeyHandler -Key Ctrl+t -ScriptBlock {
    Initialize-PsFzf
    if (Get-Command Invoke-FzfPsReadlineHandlerProvider -ErrorAction SilentlyContinue) {
        Invoke-FzfPsReadlineHandlerProvider
    }
    else {
        [Microsoft.PowerShell.PSConsoleReadLine]::TabCompleteNext()
    }
}
Set-PSReadLineKeyHandler -Key Ctrl+r -ScriptBlock {
    Initialize-PsFzf
    if (Get-Command Invoke-FzfPsReadlineHandlerHistory -ErrorAction SilentlyContinue) {
        Invoke-FzfPsReadlineHandlerHistory
    }
    else {
        [Microsoft.PowerShell.PSConsoleReadLine]::ReverseSearchHistory()
    }
}
Set-PSReadLineKeyHandler -Key Alt+c -ScriptBlock {
    Initialize-PsFzf
    if (Get-Command Invoke-FzfPsReadlineHandlerSetLocation -ErrorAction SilentlyContinue) {
        Invoke-FzfPsReadlineHandlerSetLocation
    }
}
Set-PSReadLineKeyHandler -Key Alt+a -ScriptBlock {
    Initialize-PsFzf
    if (Get-Command Invoke-FzfPsReadlineHandlerHistoryArgs -ErrorAction SilentlyContinue) {
        Invoke-FzfPsReadlineHandlerHistoryArgs
    }
}

# Environment variables
$ENV:FZF_DEFAULT_OPTS=@"
--color=bg+:#313244,bg:#1e1e2e,spinner:#f5e0dc,hl:#f38ba8
--color=fg:#cdd6f4,header:#f38ba8,info:#cba6f7,pointer:#f5e0dc
--color=marker:#b4befe,fg+:#cdd6f4,prompt:#cba6f7,hl+:#f38ba8
--color=border:#b4befe
--height=50% --layout=reverse --info=inline --border=rounded --margin=1 --padding=1
"@

$ENV:FZF_CTRL_T_OPTS=@"
--preview 'bat -n --color=always {}'
--bind 'ctrl-/:change-preview-window(down|hidden|)'
"@

$ENV:FZF_CTRL_R_OPTS=@"
--preview 'echo {}' --preview-window up:3:hidden:wrap
--bind 'ctrl-/:toggle-preview'
--bind 'ctrl-y:execute-silent(echo {} | pbcopy)+abort'
--color header:italic
--header 'Press CTRL-Y to copy command into cliboard'
"@

$ENV:FZF_ALT_C_OPTS="--preview 'tree -C {}'"

# zoxide/starship/git-wt print a static init script, so their output is cached to disk (one file
# per tool, since some outputs contain a `using` statement that must be first in whatever it's
# evaluated in) and re-run only via Update-ShellInitCache (call it after upgrading any of these
# tools). starship needs --print-full-init: its plain `init` output is a lazy stub that re-spawns
# starship.exe on every launch anyway, defeating the cache. fnm's `env --use-on-cd` is NOT cached:
# it mints a per-process "multishell" directory so each shell can have its own active Node
# version, and caching that output pins every shell to one stale process's directory, breaking
# that isolation (confirmed: a shell using the cached PATH would follow the same symlink another
# shell's `fnm use` just repointed).
$script:initCacheFiles = [ordered]@{
    zoxide          = Join-Path $script:cacheDir 'shell-init-zoxide.ps1'
    fnmCompletions  = Join-Path $script:cacheDir 'shell-init-fnm-completions.ps1'
    starship        = Join-Path $script:cacheDir 'shell-init-starship.ps1'
    gitwt           = Join-Path $script:cacheDir 'shell-init-gitwt.ps1'
}

function Update-ShellInitCache {
    Set-Content -Path $script:initCacheFiles.zoxide -Value $(if (Get-Command zoxide -ErrorAction SilentlyContinue) { zoxide init powershell | Out-String } else { "" }) -Encoding utf8
    Set-Content -Path $script:initCacheFiles.fnmCompletions -Value $(if (Get-Command fnm -ErrorAction SilentlyContinue) { fnm completions | Out-String } else { "" }) -Encoding utf8
    Set-Content -Path $script:initCacheFiles.starship -Value $(if (Get-Command starship -ErrorAction SilentlyContinue) { starship init powershell --print-full-init | Out-String } else { "" }) -Encoding utf8

    # git-wt's own generated init script re-spawns git-wt.exe every shell launch just to fetch its
    # tab-completion registration, which is static (a function of the installed binary, not of
    # session state). Resolve that spawn once here via the same env vars git-wt's own generator
    # uses, and splice the result in with the static function wrapper (extracted via the language
    # parser, not text matching, so it survives cosmetic changes to git-wt's generated comments).
    # Falls back to caching the raw (spawn-per-launch) generator if that shape ever changes.
    $gitwtCache = ""
    $gitwtCmd = Get-Command git-wt -ErrorAction SilentlyContinue
    if ($gitwtCmd) {
        $raw = git-wt config shell init powershell | Out-String
        $tokens = $null; $parseErrors = $null
        $ast = [System.Management.Automation.Language.Parser]::ParseInput($raw, [ref]$tokens, [ref]$parseErrors)
        $funcAst = $ast.Find({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq 'git-wt' }, $true)
        if ($funcAst -and -not $parseErrors) {
            $prevComplete = $env:COMPLETE; $prevName = $env:WORKTRUNK_COMPLETE_NAME
            $env:COMPLETE = 'powershell'; $env:WORKTRUNK_COMPLETE_NAME = 'git-wt'
            try {
                $completionScript = & $gitwtCmd.Source 2>$null | Out-String
            } finally {
                if ($null -eq $prevComplete) { Remove-Item Env:\COMPLETE -ErrorAction SilentlyContinue } else { $env:COMPLETE = $prevComplete }
                if ($null -eq $prevName) { Remove-Item Env:\WORKTRUNK_COMPLETE_NAME -ErrorAction SilentlyContinue } else { $env:WORKTRUNK_COMPLETE_NAME = $prevName }
            }
            $gitwtCache = $funcAst.Extent.Text + "`n" + $completionScript
        } else {
            $gitwtCache = $raw
        }
    }
    Set-Content -Path $script:initCacheFiles.gitwt -Value $gitwtCache -Encoding utf8
}

if ($script:initCacheFiles.Values | Where-Object { -not (Test-Path $_) }) { Update-ShellInitCache }

Invoke-Expression (Get-Content -Path $script:initCacheFiles.zoxide -Raw)
if (Get-Command fnm -ErrorAction SilentlyContinue) {
    fnm env --use-on-cd | Out-String | Invoke-Expression
}
Invoke-Expression (Get-Content -Path $script:initCacheFiles.fnmCompletions -Raw)
Invoke-Expression (Get-Content -Path $script:initCacheFiles.starship -Raw)
$prompt = ""
function Invoke-Starship-PreCommand {
    $current_location = $executionContext.SessionState.Path.CurrentLocation
    if ($current_location.Provider.Name -eq "FileSystem") {
        $ansi_escape = [char]27
        $provider_path = $current_location.ProviderPath -replace "\\", "/"
        $prompt = "$ansi_escape]7;file://${env:COMPUTERNAME}/${provider_path}$ansi_escape\"
    }
    $host.ui.Write($prompt)
}


Invoke-Expression (Get-Content -Path $script:initCacheFiles.gitwt -Raw)

# Skip interactive tooling in dumb/agent shells (TERM=dumb, CURSOR_AGENT=1).
# Remove this block to roll back fast-path profile loading.
if ($env:TERM -eq 'dumb' -or $env:CURSOR_AGENT -eq '1') { return }

#Module imports
$script:cacheDir = Join-Path $env:LOCALAPPDATA 'pwsh-init-cache'
if (-not [System.IO.Directory]::Exists($script:cacheDir)) { New-Item -ItemType Directory -Path $script:cacheDir -Force | Out-Null }

# Skips the module scan after the first verified run; delete this file to force a recheck (e.g. after uninstalling PSCompletions).
$pscVerifiedMarker = Join-Path $script:cacheDir 'PSCompletions.verified'
if (-not [System.IO.File]::Exists($pscVerifiedMarker)) {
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

$psrlModule = Get-Module -Name PSReadLine
if (-not $psrlModule) {
    Import-Module -Name PSReadLine
    $psrlModule = Get-Module -Name PSReadLine
}

$psrlOptions = @{
    EditMode  = 'Vi'
    BellStyle = 'None'
}
if ($Host.UI.SupportsVirtualTerminal -and -not [System.Console]::IsOutputRedirected -and $psrlModule.Version -ge [version]'2.1.0') {
    $psrlOptions.PredictionSource = 'History'
}
Set-PSReadLineOption @psrlOptions

# Aliases
Set-Alias -Name cat -Value 'bat' -Force -Option AllScope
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
Set-PSReadLineKeyHandler -Key Ctrl+r -ViMode Command -ScriptBlock {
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

# starship/zoxide/git-wt print static init scripts, so they are combined into a single
# dot-sourced cache file (avoiding multiple file reads and Invoke-Expression/AMSI passes) and
# regenerated via Update-ShellInitCache (run it after upgrading any of these tools or changing
# starship.toml's continuation_prompt). fnm completions has a top-level `using namespace` so it
# stays in its own file and is lazy-loaded on first `fnm <Tab>`. fnm's `env --use-on-cd` is NOT
# cached because each shell needs its own multishell junction for Node version isolation; instead,
# it is lazy-initialized on the first `fnm` call or `cd` into a directory with a Node version file
# (default Node is already on PATH via aliases\default).
$script:combinedInitCache   = Join-Path $script:cacheDir 'shell-init-combined.ps1'
$script:fnmCompletionsCache = Join-Path $script:cacheDir 'shell-init-fnm-completions.ps1'

function Update-ShellInitCache {
    $utf8Bom = [System.Text.UTF8Encoding]::new($true)

    $fnmComp = if (Get-Command fnm -ErrorAction SilentlyContinue) { fnm completions | Out-String } else { "" }
    [System.IO.File]::WriteAllText($script:fnmCompletionsCache, $fnmComp, $utf8Bom)

    # starship --print-full-init still emits an Invoke-Native call to `starship prompt --continuation`
    # on every launch even though continuation_prompt is static. Bake that output once at cache time
    # via the AST parser (falling back to the raw init script if that shape ever changes).
    $starshipCache = ""
    $starshipCmd = Get-Command starship -ErrorAction SilentlyContinue
    if ($starshipCmd) {
        $rawStarship = & $starshipCmd.Source init powershell --print-full-init | Out-String
        $prevTerm = $env:TERM
        if ($env:TERM -eq 'dumb') { Remove-Item Env:\TERM -ErrorAction SilentlyContinue }
        try {
            $contOutput = (& $starshipCmd.Source prompt --continuation) -join "`n"
        } finally {
            if ($null -ne $prevTerm) { $env:TERM = $prevTerm }
        }
        $tokens = $null; $parseErrors = $null
        $ast = [System.Management.Automation.Language.Parser]::ParseInput($rawStarship, [ref]$tokens, [ref]$parseErrors)
        $contCmd = $ast.Find({
            param($n)
            $n -is [System.Management.Automation.Language.CommandAst] -and
            $n.GetCommandName() -eq 'Set-PSReadLineOption' -and
            $n.Extent.Text -match '-ContinuationPrompt' -and
            $n.Extent.Text -match 'Invoke-Native'
        }, $true)
        if ($contCmd -and -not $parseErrors -and $contOutput) {
            $escapedCont = $contOutput.Replace("'", "''")
            $replacement = "Set-PSReadLineOption -ContinuationPrompt '$escapedCont'"
            $starshipCache = $rawStarship.Substring(0, $contCmd.Extent.StartOffset) + $replacement + $rawStarship.Substring($contCmd.Extent.EndOffset)
        } else {
            $starshipCache = $rawStarship
        }
    }

    $zoxideCache = if (Get-Command zoxide -ErrorAction SilentlyContinue) { zoxide init powershell | Out-String } else { "" }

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

    # Order matters: starship replaces `prompt`. zoxide must init AFTER starship so its
    # prompt wrapper (which records cds) is not wiped. See zoxide PowerShell docs.
    $combined = ($starshipCache, $zoxideCache, $gitwtCache) -join "`n"
    [System.IO.File]::WriteAllText($script:combinedInitCache, $combined, $utf8Bom)

    # Remove superseded per-tool cache files from earlier versions of this profile.
    foreach ($old in 'shell-init-zoxide.ps1', 'shell-init-starship.ps1', 'shell-init-gitwt.ps1') {
        $oldPath = Join-Path $script:cacheDir $old
        if ([System.IO.File]::Exists($oldPath)) { Remove-Item -LiteralPath $oldPath -Force -ErrorAction SilentlyContinue }
    }
}

if (-not [System.IO.File]::Exists($script:combinedInitCache) -or -not [System.IO.File]::Exists($script:fnmCompletionsCache)) {
    Update-ShellInitCache
}

# Lazy fnm initialization: avoids spawning fnm.exe (and minting a multishell junction) on every
# shell launch while preserving per-shell Node version isolation on first `fnm` or version-file `cd`.
$script:FnmInitialized = $false
$script:FnmCompletionsLoaded = $false
function Initialize-Fnm {
    if ($script:FnmInitialized) { return }
    $script:FnmInitialized = $true
    Remove-Item Function:\fnm -ErrorAction SilentlyContinue
    $directFnm = Join-Path $env:USERPROFILE 'scoop\apps\fnm\current\fnm.exe'
    $fnmExe = if ([System.IO.File]::Exists($directFnm)) {
        $directFnm
    } else {
        (Get-Command fnm -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1).Source
    }
    if ($fnmExe) {
        & $fnmExe env --use-on-cd | Out-String | Invoke-Expression
    }
}

function global:fnm {
    Initialize-Fnm
    $fnmCmd = Get-Command fnm -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($fnmCmd) { & $fnmCmd.Source @args }
}

function global:Set-FnmOnLoad {
    $dir = $PWD.ProviderPath
    if ([System.IO.File]::Exists((Join-Path $dir '.nvmrc')) -or
        [System.IO.File]::Exists((Join-Path $dir '.node-version')) -or
        [System.IO.File]::Exists((Join-Path $dir 'package.json'))) {
        Initialize-Fnm
        & fnm use --silent-if-unchanged
    }
}
function global:Set-LocationWithFnm {
    param($path)
    if ($null -eq $path) { Set-Location } else { Set-Location $path }
    Set-FnmOnLoad
}
Set-Alias -Scope global cd_with_fnm Set-LocationWithFnm
Set-Alias -Option AllScope -Scope global cd Set-LocationWithFnm

# Lazy-load 42KB fnm tab completions on first `fnm <Tab>`.
Register-ArgumentCompleter -CommandName 'fnm' -ScriptBlock {
    param($commandName, $parameterName, $wordToComplete, $commandAst, $fakeBoundParameters)
    Initialize-Fnm
    if (-not $script:FnmCompletionsLoaded -and [System.IO.File]::Exists($script:fnmCompletionsCache)) {
        $script:FnmCompletionsLoaded = $true
        . $script:fnmCompletionsCache
    }
    $line = $commandAst.Extent.Text
    if ($wordToComplete -eq '' -and -not $line.EndsWith(' ')) { $line += ' ' }
    (TabExpansion2 -inputScript $line -cursorColumn $line.Length).CompletionMatches
}
Register-ArgumentCompleter -Native -CommandName 'fnm' -ScriptBlock {
    param($wordToComplete, $commandAst, $cursorPosition)
    if (-not $script:FnmCompletionsLoaded -and [System.IO.File]::Exists($script:fnmCompletionsCache)) {
        $script:FnmCompletionsLoaded = $true
        . $script:fnmCompletionsCache
    }
    $line = $commandAst.Extent.Text.PadRight($cursorPosition)
    (TabExpansion2 -inputScript $line -cursorColumn $cursorPosition).CompletionMatches
}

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

. $script:combinedInitCache

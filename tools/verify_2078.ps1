<#
.SYNOPSIS
    Offline verification suite for Edgerunners 2078 (Patch 2.51).
    Compiles strictly against %LOCALAPPDATA%\cp_broker\vanilla_251_cache with
    zero <GameDir> or <SavedGames> mutation.
#>

[CmdletBinding()]
param(
    [switch]$RunNegativeCompileTest,
    [switch]$WolvenKitCheck,
    [switch]$RequireWolvenKit,
    [string]$CacheDir = '',
    [string]$WkitCli = '',
    [switch]$InternalSccCompile,
    [string]$InternalDllPath = '',
    [string]$InternalShadowR6 = '',
    [string]$InternalBaseCache = '',
    [string]$InternalOutCache = '',
    [string]$InternalScriptsDir = ''
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

if ($InternalSccCompile) {
    $escapedDll = $InternalDllPath.Replace('\', '\\')
    $typeName = 'Cb2078SccLibNativeWorker'
    if (-not ([System.Management.Automation.PSTypeName]$typeName).Type) {
        $csharp = @"
using System;
using System.Runtime.InteropServices;
using System.Text;

public static class $typeName {
    [DllImport("$escapedDll", CallingConvention = CallingConvention.Cdecl, CharSet = CharSet.Ansi)]
    public static extern IntPtr scc_settings_new(string r6Dir);

    [DllImport("$escapedDll", CallingConvention = CallingConvention.Cdecl, CharSet = CharSet.Ansi)]
    public static extern void scc_settings_set_custom_cache_file(IntPtr settings, string path);

    [DllImport("$escapedDll", CallingConvention = CallingConvention.Cdecl, CharSet = CharSet.Ansi)]
    public static extern void scc_settings_set_output_cache_file(IntPtr settings, string path);

    [DllImport("$escapedDll", CallingConvention = CallingConvention.Cdecl, CharSet = CharSet.Ansi)]
    public static extern void scc_settings_add_script_path(IntPtr settings, string path);

    [DllImport("$escapedDll", CallingConvention = CallingConvention.Cdecl)]
    public static extern void scc_settings_disable_error_popup(IntPtr settings);

    [DllImport("$escapedDll", CallingConvention = CallingConvention.Cdecl)]
    public static extern IntPtr scc_compile(IntPtr settings);

    [DllImport("$escapedDll", CallingConvention = CallingConvention.Cdecl)]
    public static extern IntPtr scc_get_success(IntPtr res);

    [DllImport("$escapedDll", CallingConvention = CallingConvention.Cdecl)]
    public static extern UIntPtr scc_copy_error(IntPtr res, byte[] buf, UIntPtr size);

    [DllImport("$escapedDll", CallingConvention = CallingConvention.Cdecl)]
    public static extern void scc_free_result(IntPtr res);

    public static string CompileScripts(string shadowR6, string baseCache, string outCache, string scriptsDir, out bool ok) {
        IntPtr settings = scc_settings_new(shadowR6);
        if (settings == IntPtr.Zero) {
            ok = false;
            return "scc_settings_new returned NULL";
        }
        scc_settings_disable_error_popup(settings);
        scc_settings_set_custom_cache_file(settings, baseCache);
        scc_settings_set_output_cache_file(settings, outCache);
        scc_settings_add_script_path(settings, scriptsDir);

        IntPtr res = scc_compile(settings);
        if (res == IntPtr.Zero) {
            ok = false;
            return "scc_compile returned NULL";
        }
        try {
            IntPtr succ = scc_get_success(res);
            if (succ != IntPtr.Zero) {
                ok = true;
                return "";
            }
            ok = false;
            byte[] buf = new byte[16384];
            UIntPtr written = scc_copy_error(res, buf, (UIntPtr)buf.Length);
            int len = (int)written.ToUInt64();
            if (len <= 0) {
                return "Compilation failed with empty error buffer.";
            }
            if (len > buf.Length) {
                len = buf.Length;
            }
            return Encoding.UTF8.GetString(buf, 0, len).TrimEnd('\0');
        } finally {
            scc_free_result(res);
        }
    }
}
"@
        Add-Type -TypeDefinition $csharp -Language CSharp
    }
    $ok = $false
    $err = [Cb2078SccLibNativeWorker]::CompileScripts($InternalShadowR6, $InternalBaseCache, $InternalOutCache, $InternalScriptsDir, [ref]$ok)
    if ($ok) {
        Write-Output 'SCC_WORKER_OK'
        exit 0
    }
    [Console]::Error.WriteLine($err)
    exit 1
}

$RepoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
if ([string]::IsNullOrWhiteSpace($CacheDir)) {
    $CacheDir = Join-Path (Join-Path $env:LOCALAPPDATA 'cp_broker') 'vanilla_251_cache'
}
$TempRoot = Join-Path $env:TEMP ("cb2078_verify_{0}_{1}" -f $PID, [guid]::NewGuid().ToString('N').Substring(0, 8))

$Failures = New-Object System.Collections.Generic.List[string]
$Warnings = New-Object System.Collections.Generic.List[string]

function Add-Failure {
    param([string]$Message)
    Write-Host "[FAIL] $Message" -ForegroundColor Red
    $script:Failures.Add($Message) | Out-Null
}

function Add-Warning {
    param([string]$Message)
    Write-Host "[WARN] $Message" -ForegroundColor Yellow
    $script:Warnings.Add($Message) | Out-Null
}

function Write-Pass {
    param([string]$Message)
    Write-Host "[PASS] $Message" -ForegroundColor Green
}

function Resolve-WkitCliOptional {
    param([string]$ExplicitPath, [string]$RepoDir)
    if (-not [string]::IsNullOrWhiteSpace($ExplicitPath)) {
        if (Test-Path -LiteralPath $ExplicitPath) { return (Resolve-Path -LiteralPath $ExplicitPath).Path }
        return ''
    }
    if (-not [string]::IsNullOrWhiteSpace($env:WOLVENKIT_CLI)) {
        if (Test-Path -LiteralPath $env:WOLVENKIT_CLI) { return (Resolve-Path -LiteralPath $env:WOLVENKIT_CLI).Path }
        return ''
    }
    $localCli = Join-Path $RepoDir 'tools\WolvenKit.Console\WolvenKit.CLI.exe'
    if (Test-Path -LiteralPath $localCli) { return (Resolve-Path -LiteralPath $localCli).Path }
    $parentDir = Split-Path -Path $RepoDir -Parent
    if (-not [string]::IsNullOrWhiteSpace($parentDir)) {
        $siblingCli = Join-Path $parentDir 'cb2076\tools\WolvenKit.Console\WolvenKit.CLI.exe'
        if (Test-Path -LiteralPath $siblingCli) { return (Resolve-Path -LiteralPath $siblingCli).Path }
    }
    $cmd = Get-Command 'WolvenKit.CLI.exe' -ErrorAction SilentlyContinue
    if ($null -ne $cmd -and -not [string]::IsNullOrWhiteSpace($cmd.Source)) { return $cmd.Source }
    return ''
}

function Invoke-Wkit {
    param([string]$CliPath, [string[]]$Arguments)
    $prevEap = $ErrorActionPreference
    try {
        $ErrorActionPreference = 'Continue'
        $out = & $CliPath @Arguments 2>&1 | Out-String
        $code = $LASTEXITCODE
        if ($code -ne 0) {
            throw "WolvenKit.CLI.exe ($($Arguments -join ' ')) failed with exit ${code}:`n$out"
        }
        if ($out -match '\[\s*\d+:\s*Error') {
            throw "WolvenKit.CLI.exe ($($Arguments -join ' ')) reported error output:`n$out"
        }
        return $out
    } finally {
        $ErrorActionPreference = $prevEap
    }
}

function Strip-RedsLine {
    param([string]$Line)
    $s = [regex]::Replace($Line, '"(?:\\.|[^"\\])*"', '""')
    $idx = $s.IndexOf('//')
    if ($idx -ge 0) {
        $s = $s.Substring(0, $idx)
    }
    return $s
}

Write-Host '=== Edgerunners 2078 Offline Verification ==='
Write-Host "RepoRoot: $RepoRoot"
Write-Host "CacheDir: $CacheDir"

$ScriptsDir = Join-Path $RepoRoot 'r6\scripts\Edgerunners2078'
$TweaksDir = Join-Path $RepoRoot 'r6\tweaks\Edgerunners2078'
$SourceOnscreens = Join-Path $RepoRoot 'source\archive\edgerunners2078\localization\en-us\onscreens.json'
$SourceJournal = Join-Path $RepoRoot 'source\archive\edgerunners2078\journal\edgerunners2078.journal.json'
$XlManifest = Join-Path $RepoRoot 'archive\pc\mod\edgerunners2078.xl'
$ArchiveModDir = Join-Path $RepoRoot 'archive\pc\mod'
$LocArchive = Join-Path $ArchiveModDir 'Edgerunners2078_Loc.archive'
$JournalArchive = Join-Path $ArchiveModDir 'Edgerunners2078_Journal.archive'
$ArchDoc = Join-Path $RepoRoot 'docs\ARCHITECTURE.md'

try {
    # =========================================================================
    # Check 0: Static Patch 2.51, PS 5.1 & Privacy Hygiene Guards
    # =========================================================================
    Write-Host "`n--- Check 0: Static Patch 2.51, PS 5.1 & Privacy Guards ---"

    $redsFiles = @(Get-ChildItem -LiteralPath $ScriptsDir -Filter '*.reds' -File -ErrorAction Stop | Sort-Object Name)
    if ($redsFiles.Count -lt 1) {
        Add-Failure "No .reds files found under '$ScriptsDir'."
    }

    $StructNewPattern = '\bnew\s+(Vector[234]|EulerAngles|Quaternion|WorldPosition|WorldTransform|MountingSlotId|AIPositionSpec|MappinData|ListChoiceHubData|ListChoiceData|DialogChoiceHubs|SimpleScreenMessage|CustomQuestNotificationData|EntityID|StatsObjectID|ItemID|DelayID|GameTime|SHitStatusEffect|SItemStack|NodeRef|inkMargin|HDRColor|QueryFilter|TraceResult)\s*\('
    $IndoorFuncPattern = '(?i)(Vik|Clinic|Indoor|Konpeki|Motel|Room|Judy|AllFoods|Apt|Apartment)'
    $ProhibitedGiClassPattern = '^(MenuScenario_|CreditsGameController$|inkLogicController$|MessengerDialogViewController$)'
    $ProhibitedGiOnInitClassPattern = '(inkHUDGameController|HUDProgressBarController|BaseSubtitlesGameController|healthbarWidgetGameController)'
    $Check0Abort = $false

    foreach ($rf in $redsFiles) {
        $raw = Get-Content -LiteralPath $rf.FullName -Raw -Encoding UTF8
        $lines = Get-Content -LiteralPath $rf.FullName -Encoding UTF8

        # Global-namespace ScriptableSystemRequest rule
        if ($raw -match 'extends\s+ScriptableSystemRequest\b' -and $raw -match '(?m)^\s*module\s+') {
            Add-Failure "$($rf.Name): ScriptableSystemRequest subclass must be in global namespace (remove 'module' header)."
        }

        # Zero Codeware dependency
        if ($raw -match '\bCodeware\b') {
            Add-Failure "$($rf.Name): forbidden Codeware reference detected."
        }

        $currentClass = ''
        $currentFunc = ''
        $inFuncBody = $false
        $funcBraceDepth = 0
        $pendingWrapClass = ''

        for ($i = 0; $i -lt $lines.Count; $i++) {
            $line = $lines[$i]
            if ($line -match '^\s*//') { continue }
            $code = Strip-RedsLine $line

            if ($code -match '@wrapMethod\s*\(\s*([A-Za-z0-9_]+)\s*\)') {
                $pendingWrapClass = $Matches[1]
            } elseif ($code -match '\bclass\s+([A-Za-z0-9_]+)\b') {
                $currentClass = $Matches[1]
                $pendingWrapClass = ''
            }

            if ($code -match '\bfunc\s+([A-Za-z0-9_]+)\s*\(') {
                $currentFunc = $Matches[1]
                $inFuncBody = $false
                $funcBraceDepth = 0
                if (-not [string]::IsNullOrEmpty($pendingWrapClass)) {
                    $currentClass = $pendingWrapClass
                    $pendingWrapClass = ''
                }
            }

            if ($code -match '\bpersistent\s+let\b') {
                Add-Failure "$($rf.Name):$($i + 1) forbidden 'persistent let' on ScriptableSystem -> use QuestsSystem facts."
                $Check0Abort = $true
            }
            if ($code -match $StructNewPattern) {
                Add-Failure "$($rf.Name):$($i + 1) forbidden struct 'new' triggers REDscript 1.0.5 migration popup -> $($line.Trim())"
                $Check0Abort = $true
            }
            if ($code -match '\bnew\s+inkBorder\s*\(') {
                Add-Failure "$($rf.Name):$($i + 1) forbidden 'new inkBorder()' (abstract class)."
                $Check0Abort = $true
            }
            if ($code -match '^\s*(private|protected)?\s*enum\s+\w+') {
                Add-Failure "$($rf.Name):$($i + 1) non-public enum -> use 'public enum'."
                $Check0Abort = $true
            }

            # Bare GetGameInstance() in prohibited UI/HUD contexts
            if ($code -match '(?<![A-Za-z0-9_\.])GetGameInstance\s*\(\s*\)') {
                if ($currentClass -match $ProhibitedGiClassPattern) {
                    Add-Failure "$($rf.Name):$($i + 1) bare GetGameInstance() in prohibited class '$currentClass'."
                } elseif ($currentFunc -eq 'OnInitialize' -and $currentClass -match $ProhibitedGiOnInitClassPattern) {
                    Add-Failure "$($rf.Name):$($i + 1) bare GetGameInstance() inside '$currentClass.OnInitialize()'."
                }
            }

            # Indoor raycast / teleport guard
            if (-not [string]::IsNullOrEmpty($currentFunc) -and $currentFunc -match $IndoorFuncPattern) {
                if (($code -match '\bTeleportToGroundSafe\s*\(' -and $code -notmatch '\bfunc\s+TeleportToGroundSafe\s*\(') -or
                    ($code -match '\bProbeGroundZ(?:Hit)?\s*\(' -and $code -notmatch '\bfunc\s+ProbeGroundZ(?:Hit)?\s*\(')) {
                    Add-Failure "$($rf.Name):$($i + 1) indoor func '$currentFunc' calls outdoor ground helper."
                }
            }

            # Teardown-safe OnDetach() guard
            if ($currentFunc -eq 'OnDetach') {
                if ($code -match '\b(RequestDespawn|CancelSpawnRequest|TogglePreventionActive|ClearStrategyPreCheckRequests|ResetChaseManager)\b') {
                    Add-Failure "$($rf.Name):$($i + 1) forbidden native despawn/reset call inside OnDetach()."
                }
            }

            if (-not [string]::IsNullOrEmpty($currentFunc)) {
                $openCount = ([regex]::Matches($code, '\{')).Count
                $closeCount = ([regex]::Matches($code, '\}')).Count
                if ($openCount -gt 0) { $inFuncBody = $true }
                $funcBraceDepth += ($openCount - $closeCount)
                if ($inFuncBody -and $funcBraceDepth -le 0) {
                    $currentFunc = ''
                    $inFuncBody = $false
                    $funcBraceDepth = 0
                }
            }
        }
    }

    if ($Check0Abort) {
        Write-Host "`nAborting before scc_compile due to REDscript 1.0.5 static hazards." -ForegroundColor Red
        exit 1
    }
    if ($Failures.Count -eq 0) {
        Write-Pass "REDscript 1.0.5 static guardrails passed across $($redsFiles.Count) files."
    }

    # PowerShell 5.1 parse + strictly 7-bit ASCII check for all tools/*.ps1
    $psFiles = @(Get-ChildItem -LiteralPath (Join-Path $RepoRoot 'tools') -Filter '*.ps1' -File -ErrorAction Stop | Sort-Object Name)
    $psErrors = 0
    foreach ($pf in $psFiles) {
        $bytes = [System.IO.File]::ReadAllBytes($pf.FullName)
        $nonAscii = $false
        for ($b = 0; $b -lt $bytes.Length; $b++) {
            if ($bytes[$b] -gt 0x7F) {
                $nonAscii = $true
                break
            }
        }
        if ($nonAscii) {
            Add-Failure "tools/$($pf.Name): contains non-ASCII byte (> 0x7F)."
            $psErrors += 1
        }
        $tokens = $null
        $parseErrs = $null
        $null = [System.Management.Automation.Language.Parser]::ParseFile($pf.FullName, [ref]$tokens, [ref]$parseErrs)
        if ($null -ne $parseErrs -and $parseErrs.Count -gt 0) {
            Add-Failure "tools/$($pf.Name): PS 5.1 parse error: $($parseErrs[0].Message)"
            $psErrors += 1
        }
    }
    if ($psErrors -eq 0) {
        Write-Pass "All $($psFiles.Count) tools/*.ps1 scripts are strictly 7-bit ASCII and PS 5.1 parse-clean."
    }

    # Dynamic privacy leak scan across r6/, source/, archive/, tools/, docs/
    $scanDirs = @('r6', 'source', 'archive', 'tools', 'docs')
    $privHits = 0
    $curUser = [string]$env:USERNAME
    $userPathRegex = if (-not [string]::IsNullOrWhiteSpace($curUser)) { '(?i)[A-Z]:\\Users\\' + [regex]::Escape($curUser) + '\\' } else { '' }
    $genericUserPathRegex = '(?i)[A-Z]:\\Users\\(?!<name>|<user>|<username>)[A-Za-z0-9._-]+\\'
    $steamIdRegex = '(?i)Steam\\userdata\\\d+\\1091500'
    $emailRegex = '(?i)\b[A-Z0-9._%+-]+@[A-Z0-9.-]+\.[A-Z]{2,}\b'
    $allowedEmail = '6239170+flowac@users.noreply.github.com'

    foreach ($relDir in $scanDirs) {
        $absDir = Join-Path $RepoRoot $relDir
        if (-not (Test-Path -LiteralPath $absDir)) { continue }
        $files = @(Get-ChildItem -LiteralPath $absDir -Recurse -File | Where-Object {
            $_.FullName -notmatch '\\tools\\test_saves\\' -and
            $_.FullName -notmatch '\\tools\\test_results\\' -and
            $_.FullName -notmatch '\\tools\\WolvenKit' -and
            $_.Extension -in @('.reds', '.yaml', '.yml', '.xl', '.json', '.ps1', '.md', '.txt')
        })
        foreach ($f in $files) {
            $txt = Get-Content -LiteralPath $f.FullName -Raw -Encoding UTF8
            $relPath = $f.FullName.Substring($RepoRoot.Length + 1)
            if (-not [string]::IsNullOrEmpty($userPathRegex) -and $txt -match $userPathRegex) {
                Add-Failure "Privacy leak ($relPath): matched local username path."
                $privHits += 1
            } elseif ($txt -match $genericUserPathRegex) {
                Add-Failure "Privacy leak ($relPath): matched hardcoded C:\Users\<user>\ path."
                $privHits += 1
            }
            if ($txt -match $steamIdRegex) {
                Add-Failure "Privacy leak ($relPath): matched real Steam userdata numeric ID."
                $privHits += 1
            }
            foreach ($m in [regex]::Matches($txt, $emailRegex)) {
                if ($m.Value -ine $allowedEmail) {
                    Add-Failure "Privacy leak ($relPath): unexpected email '$($m.Value)'."
                    $privHits += 1
                }
            }
        }
    }
    if ($privHits -eq 0) {
        Write-Pass 'Dynamic privacy scan passed (zero leaked user paths, Steam IDs, or personal emails).'
    }

    $hygieneScript = Join-Path $RepoRoot 'tools\check_repo_hygiene.ps1'
    if (-not (Test-Path -LiteralPath $hygieneScript)) {
        Add-Failure "Missing repo hygiene shim: $hygieneScript"
    } else {
        $prevEapH = $ErrorActionPreference
        try {
            $ErrorActionPreference = 'Continue'
            $hygieneOut = & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $hygieneScript -RepoRoot $RepoRoot 2>&1 | Out-String
            $hygieneCode = $LASTEXITCODE
        } finally {
            $ErrorActionPreference = $prevEapH
        }
        if ($hygieneCode -ne 0) {
            Add-Failure ("Shared repo hygiene gate failed (exit {0}): {1}" -f $hygieneCode, $hygieneOut.Trim())
        } else {
            $summaryLine = ($hygieneOut -split "`r?`n" | Where-Object { -not [string]::IsNullOrWhiteSpace($_) } | Select-Object -Last 1)
            Write-Pass ("Shared repo hygiene gate passed ({0})." -f $summaryLine)
        }
    }

    # =========================================================================
    # Check 1: Offline Shadow-Root Compile against Immutable Vanilla 2.51 Cache
    # =========================================================================
    Write-Host "`n--- Check 1: Offline Shadow-Root 2.51 REDscript Compile ---"

    $initCacheScript = Join-Path $RepoRoot 'tools\init_vanilla_cache.ps1'
    $prevEap = $ErrorActionPreference
    try {
        $ErrorActionPreference = 'Continue'
        $cacheOut = & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $initCacheScript -VerifyOnly -CacheDir $CacheDir 2>&1 | Out-String
        $cacheCode = $LASTEXITCODE
    } finally {
        $ErrorActionPreference = $prevEap
    }
    if ($cacheCode -ne 0) {
        Add-Failure "Vanilla 2.51 cache verification failed (exit $cacheCode): $cacheOut"
    } else {
        Write-Pass "Immutable vanilla 2.51 cache verified: $($cacheOut.Trim())"

        $SccLibPath = Join-Path $CacheDir 'scc_lib.dll'
        $VanillaBundlePath = Join-Path $CacheDir 'final.redscripts.bk'
        $WorkspaceScriptsDir = Join-Path $RepoRoot 'r6\scripts'

        if (Test-Path -LiteralPath $TempRoot) {
            Remove-Item -LiteralPath $TempRoot -Recurse -Force
        }
        $ShadowR6 = Join-Path $TempRoot 'shadow_game\r6'
        $ShadowCacheDir = Join-Path $ShadowR6 'cache'
        $ShadowBaseCache = Join-Path $ShadowCacheDir 'final.redscripts'
        $ShadowOutCache = Join-Path $TempRoot 'out_final.redscripts'
        New-Item -ItemType Directory -Path $ShadowCacheDir -Force | Out-Null
        Copy-Item -LiteralPath $VanillaBundlePath -Destination $ShadowBaseCache -Force

        function Invoke-SccWorker {
            param([string]$DllPath, [string]$ShadowR6Dir, [string]$BaseCachePath, [string]$OutCachePath, [string]$TargetScriptsDir)
            $prevEapW = $ErrorActionPreference
            try {
                $ErrorActionPreference = 'Continue'
                $out = & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $PSCommandPath `
                    -InternalSccCompile `
                    -InternalDllPath $DllPath `
                    -InternalShadowR6 $ShadowR6Dir `
                    -InternalBaseCache $BaseCachePath `
                    -InternalOutCache $OutCachePath `
                    -InternalScriptsDir $TargetScriptsDir 2>&1 | Out-String
                $code = $LASTEXITCODE
                return @{
                    ExitCode = $code
                    Output   = $out
                }
            } finally {
                $ErrorActionPreference = $prevEapW
            }
        }

        $res = Invoke-SccWorker -DllPath $SccLibPath -ShadowR6Dir $ShadowR6 -BaseCachePath $ShadowBaseCache -OutCachePath $ShadowOutCache -TargetScriptsDir $WorkspaceScriptsDir
        $sccText = [string]$res.Output
        $hasDiagErrors = ($sccText -match '(?i)\berror\[') -or ($sccText -match '(?i)Completed with \d+ warnings? and [1-9]\d* errors?')
        $hasDiagWarnings = ($sccText -match '(?i)\bwarning\[') -or ($sccText -match '(?i)Completed with [1-9]\d* warnings?')

        if ($res.ExitCode -eq 0 -and (Test-Path -LiteralPath $ShadowOutCache) -and -not $hasDiagErrors -and -not $hasDiagWarnings) {
            $outLen = (Get-Item -LiteralPath $ShadowOutCache).Length
            Write-Pass "Offline shadow-root REDscript compile succeeded with 0 errors and 0 warnings (output: $outLen bytes in TEMP)."
        } else {
            Add-Failure "Offline REDscript compilation failed (exit=$($res.ExitCode), diagErrors=$hasDiagErrors, diagWarnings=$hasDiagWarnings):`n$sccText"
        }

        if ($RunNegativeCompileTest) {
            $NegScriptsDir = Join-Path $TempRoot 'neg_scripts'
            $NegOutCache = Join-Path $TempRoot 'neg_final.redscripts'
            Copy-Item -LiteralPath $WorkspaceScriptsDir -Destination $NegScriptsDir -Recurse -Force
            $NegBrokenFile = Join-Path $NegScriptsDir 'Edgerunners2078\Edgerunners2078Config.reds'
            Add-Content -LiteralPath $NegBrokenFile -Value "`npublic func __IntentionalSyntaxError( -> Void { !!! }"
            $negRes = Invoke-SccWorker -DllPath $SccLibPath -ShadowR6Dir $ShadowR6 -BaseCachePath $ShadowBaseCache -OutCachePath $NegOutCache -TargetScriptsDir $NegScriptsDir
            $negText = [string]$negRes.Output
            $negCaught = ($negRes.ExitCode -ne 0) -or ($negText -match '(?i)\berror\[')
            if ($negCaught -and -not [string]::IsNullOrWhiteSpace($negText)) {
                Write-Pass 'Negative compile test caught deliberate syntax error as expected.'
            } else {
                Add-Failure "Negative compile test FAILED to catch deliberate syntax error (exit=$($negRes.ExitCode))."
            }
        }
    }

    # =========================================================================
    # Check 2: Cross-File Parity, Manifest & Fact Registry Checks
    # =========================================================================
    Write-Host "`n--- Check 2: Cross-File Parity, Manifest & Fact Registry ---"

    $locKeys = @{}
    if (-not (Test-Path -LiteralPath $SourceOnscreens)) {
        Add-Failure "Missing source onscreens.json at '$SourceOnscreens'."
    } else {
        $locObj = Get-Content -LiteralPath $SourceOnscreens -Raw -Encoding UTF8 | ConvertFrom-Json
        $entries = @()
        if ($null -ne $locObj.Data.RootChunk.root.PSObject.Properties['Data'] -and $null -ne $locObj.Data.RootChunk.root.Data) {
            $entries = @($locObj.Data.RootChunk.root.Data.entries)
        } else {
            $entries = @($locObj.Data.RootChunk.root.entries)
        }
        $locBad = 0
        foreach ($e in $entries) {
            $sk = [string]$e.secondaryKey
            $pk = [string]$e.primaryKey
            $fv = [string]$e.femaleVariant
            if ([string]::IsNullOrWhiteSpace($sk)) {
                Add-Failure 'onscreens.json has entry with empty secondaryKey.'
                $locBad += 1
            } elseif ($locKeys.ContainsKey($sk)) {
                Add-Failure "onscreens.json duplicate secondaryKey: '$sk'."
                $locBad += 1
            } else {
                $locKeys[$sk] = $fv
            }
            if ($pk -ne '0') {
                Add-Failure "onscreens.json entry '$sk' has primaryKey='$pk' (expected '0')."
                $locBad += 1
            }
            if ([string]::IsNullOrWhiteSpace($fv)) {
                Add-Failure "onscreens.json entry '$sk' has empty femaleVariant."
                $locBad += 1
            }
            if ($sk -like 'Edgerunners2078_VO_*') {
                Add-Failure "onscreens.json contains forbidden VO key '$sk' ('L' < 'V' priority would shadow Edgerunners2078_Voices_*.archive)."
                $locBad += 1
            }
        }
        if ($locBad -eq 0 -and $locKeys.Count -gt 0) {
            Write-Pass "Validated onscreens.json ($($locKeys.Count) unique entries, primaryKey=='0', zero Edgerunners2078_VO_* leaks)."
        }
    }

    # Journal validation + key parity
    $expectedObjectiveCount = 0
    if (-not (Test-Path -LiteralPath $SourceJournal)) {
        Add-Failure "Missing source journal at '$SourceJournal'."
    } else {
        $jRaw = Get-Content -LiteralPath $SourceJournal -Raw -Encoding UTF8
        if ($jRaw -match 'LocKey#') {
            Add-Failure 'edgerunners2078.journal.json contains forbidden LocKey# prefix.'
        }
        $jObj = $jRaw | ConvertFrom-Json
        $missingJournalKeys = 0
        foreach ($m in [regex]::Matches($jRaw, '"(Edgerunners2078_[A-Za-z0-9_]+)"')) {
            $k = $m.Groups[1].Value
            if (-not $locKeys.ContainsKey($k)) {
                Add-Failure "Journal references missing onscreens key: '$k'."
                $missingJournalKeys += 1
            }
        }
        # Validate pins & Lucy contact structure
        $rootEntries = @($jObj.Data.RootChunk.entry.Data.entries)
        $questsFolder = $rootEntries | Where-Object { $_.Data.id -eq 'quests' } | Select-Object -First 1
        $contactsFolder = $rootEntries | Where-Object { $_.Data.id -eq 'contacts' } | Select-Object -First 1
        if ($null -eq $questsFolder) {
            Add-Failure 'Journal missing quests primary folder.'
        } else {
            $sideFolder = @($questsFolder.Data.entries) | Where-Object { $_.Data.id -eq 'side_quest' } | Select-Object -First 1
            $quest = @($sideFolder.Data.entries) | Where-Object { $_.Data.id -eq 'edgerunners_2078' } | Select-Object -First 1
            $phase = @($quest.Data.entries) | Where-Object { $_.Data.'$type' -eq 'gameJournalQuestPhase' } | Select-Object -First 1
            $objectives = @($phase.Data.entries)
            $expectedObjectiveCount = $objectives.Count
            foreach ($obj in $objectives) {
                $pins = @($obj.Data.entries)
                if ($pins.Count -lt 1) {
                    Add-Failure "Journal objective '$($obj.Data.id)' has no map pin."
                    continue
                }
                foreach ($pin in $pins) {
                    if ($pin.Data.'$type' -ne 'gameJournalQuestMultiMapPin') {
                        Add-Failure "Objective '$($obj.Data.id)' pin must be gameJournalQuestMultiMapPin."
                    }
                    if ([int]$pin.Data.enableGPS -ne 1) {
                        Add-Failure "Objective '$($obj.Data.id)' pin enableGPS != 1."
                    }
                    $refs = @($pin.Data.references)
                    if ($refs.Count -ne 1 -or [string]$refs[0].'$value' -ne '#mq033_the_star') {
                        Add-Failure "Objective '$($obj.Data.id)' pin must reference '#mq033_the_star'."
                    }
                    $ox = [double]$pin.Data.offset.X
                    $oy = [double]$pin.Data.offset.Y
                    if ([Math]::Abs($ox) -lt 1.0 -and [Math]::Abs($oy) -lt 1.0) {
                        Add-Failure "Objective '$($obj.Data.id)' pin has origin offset (0,0)."
                    }
                }
            }
        }
        if ($null -eq $contactsFolder) {
            Add-Failure 'Journal missing contacts primary folder.'
        } else {
            $lucyContact = @($contactsFolder.Data.entries) | Where-Object { $_.Data.id -eq 'edgerunners2078_lucy' } | Select-Object -First 1
            if ($null -eq $lucyContact) {
                Add-Failure 'Journal missing edgerunners2078_lucy contact.'
            }
        }
        if ($missingJournalKeys -eq 0) {
            Write-Pass "Validated edgerunners2078.journal.json ($expectedObjectiveCount objectives with gameJournalQuestMultiMapPin + Lucy SMS thread)."
        }
    }

    # YAML LocKey parity & TweakXL property guards
    $yamlFiles = @(Get-ChildItem -LiteralPath $TweaksDir -Filter '*.yaml' -File -ErrorAction Stop)
    $missingYamlKeys = 0
    $invalidYamlProps = 0
    foreach ($yf in $yamlFiles) {
        $yRaw = Get-Content -LiteralPath $yf.FullName -Raw -Encoding UTF8
        if ($yRaw -match '(?m)^\s*isPrevention\s*:') {
            Add-Failure "YAML ($($yf.Name)) uses invalid TweakXL property 'isPrevention'; use '- !append-once DoNotTriggerPrevention' in tags instead."
            $invalidYamlProps += 1
        }
        foreach ($m in [regex]::Matches($yRaw, 'LocKey#(Edgerunners2078_[A-Za-z0-9_]+)')) {
            $k = $m.Groups[1].Value
            if (-not $locKeys.ContainsKey($k)) {
                Add-Failure "YAML ($($yf.Name)) references missing onscreens key: '$k'."
                $missingYamlKeys += 1
            }
        }
    }
    if ($missingYamlKeys -eq 0 -and $invalidYamlProps -eq 0) {
        Write-Pass "YAML LocKey# parity and TweakXL property guards verified across $($yamlFiles.Count) tweak file(s)."
    }

    # REDscript localization key parity + Edgerunners2078_VO_* inventory
    $missingRedsKeys = 0
    $redsVoKeys = New-Object 'System.Collections.Generic.HashSet[string]' ([StringComparer]::Ordinal)
    foreach ($rf in $redsFiles) {
        $rRaw = Get-Content -LiteralPath $rf.FullName -Raw -Encoding UTF8
        foreach ($m in [regex]::Matches($rRaw, '(?:n"|LocKey#)(Edgerunners2078_(?:NPC|Journal|Dlg|Sub|Banner)_[A-Za-z0-9_]+)')) {
            $k = $m.Groups[1].Value
            if (-not $locKeys.ContainsKey($k)) {
                Add-Failure "REDscript ($($rf.Name)) references missing onscreens key: '$k'."
                $missingRedsKeys += 1
            }
        }
        foreach ($vm in [regex]::Matches($rRaw, 'n"(Edgerunners2078_VO_[A-Za-z0-9_]+)"')) {
            [void]$redsVoKeys.Add($vm.Groups[1].Value)
        }
    }
    if ($missingRedsKeys -eq 0) {
        Write-Pass 'REDscript localization key parity verified (100% present in onscreens.json).'
    }
    if ($redsVoKeys.Count -ne 44) {
        Add-Failure "REDscript Edgerunners2078_VO_* key count mismatch: found $($redsVoKeys.Count) (expected 44 = 43 clips + pack_id)."
    } else {
        Write-Pass "REDscript Edgerunners2078_VO_* inventory verified ($($redsVoKeys.Count) keys)."
    }

    # Manifest & packed archive checks
    if (-not (Test-Path -LiteralPath $XlManifest)) {
        Add-Failure "Missing ArchiveXL manifest at '$XlManifest'."
    } else {
        $xlRaw = Get-Content -LiteralPath $XlManifest -Raw -Encoding UTF8
        if ($xlRaw -notmatch [regex]::Escape('edgerunners2078\localization\en-us\onscreens.json') -or
            $xlRaw -notmatch [regex]::Escape('edgerunners2078\localization\en-us\onscreens_voice.json') -or
            $xlRaw -notmatch [regex]::Escape('edgerunners2078\journal\edgerunners2078.journal')) {
            Add-Failure 'edgerunners2078.xl does not reference onscreens.json, onscreens_voice.json, and edgerunners2078.journal.'
        } else {
            Write-Pass 'edgerunners2078.xl depot paths verified (onscreens.json, onscreens_voice.json, edgerunners2078.journal).'
        }
    }
    foreach ($arch in @($LocArchive, $JournalArchive)) {
        if (-not (Test-Path -LiteralPath $arch) -or (Get-Item -LiteralPath $arch).Length -le 0) {
            Add-Failure "Missing or empty packed archive: '$arch'."
        }
    }
    $looseModJsons = @(Get-ChildItem -LiteralPath $ArchiveModDir -Filter '*.json' -File -ErrorAction SilentlyContinue)
    if ($looseModJsons.Count -gt 0) {
        Add-Failure "Loose .json files found in archive/pc/mod/: $($looseModJsons.Name -join ', ')"
    } elseif ((Test-Path -LiteralPath $LocArchive) -and (Test-Path -LiteralPath $JournalArchive)) {
        Write-Pass 'Packed archives exist, are non-empty, and archive/pc/mod/ has zero loose .json files.'
    }

    # Fact-registry parity against docs/ARCHITECTURE.md
    if (-not (Test-Path -LiteralPath $ArchDoc)) {
        Add-Failure "Missing architecture doc at '$ArchDoc'."
    } else {
        $archRaw = Get-Content -LiteralPath $ArchDoc -Raw -Encoding UTF8
        $docFacts = @{}
        foreach ($m in [regex]::Matches($archRaw, '\b(edgerunners2078_[a-z0-9_]+)\b')) {
            $docFacts[$m.Groups[1].Value] = $true
        }
        $missingFacts = 0
        $checkedFacts = @{}
        foreach ($rf in $redsFiles) {
            $rRaw = Get-Content -LiteralPath $rf.FullName -Raw -Encoding UTF8
            foreach ($m in [regex]::Matches($rRaw, 'n"(edgerunners2078_[a-z0-9_]+)"')) {
                $factName = $m.Groups[1].Value
                $checkedFacts[$factName] = $true
                if (-not $docFacts.ContainsKey($factName)) {
                    Add-Failure "Fact '$factName' in $($rf.Name) is missing from docs/ARCHITECTURE.md."
                    $missingFacts += 1
                }
            }
        }
        if ($missingFacts -eq 0 -and $checkedFacts.Count -gt 0) {
            Write-Pass "Fact-registry parity verified ($($checkedFacts.Count) edgerunners2078_* facts documented in docs/ARCHITECTURE.md)."
        }
    }

    # Dev-only CET 1.39 harness presence & zero-Edgerunners2076 isolation check
    $cetInit = Join-Path $RepoRoot 'tools\cet_dev_harness\init.lua'
    $cetScenarios = Join-Path $RepoRoot 'tools\cet_dev_harness\scenarios.lua'
    if (-not (Test-Path -LiteralPath $cetInit) -or -not (Test-Path -LiteralPath $cetScenarios)) {
        Add-Failure 'Missing tools/cet_dev_harness/init.lua or scenarios.lua.'
    } else {
        $cetBad = 0
        foreach ($cf in @($cetInit, $cetScenarios)) {
            $cRaw = Get-Content -LiteralPath $cf -Raw -Encoding UTF8
            if ($cRaw -match 'Edgerunners2076(?!_VO_pack_id)') {
                Add-Failure "CET harness ($(Split-Path $cf -Leaf)) contains forbidden Edgerunners2076 reference."
                $cetBad += 1
            }
        }
        if ($cetBad -eq 0) {
            Write-Pass 'CET 1.39 dev harness (init.lua, scenarios.lua) present with zero Edgerunners2076 references.'
        }
    }

    # =========================================================================
    # Check 3: Opt-In WolvenKit CLI Round-Trip Verification (-WolvenKitCheck)
    # =========================================================================
    if ($WolvenKitCheck) {
        Write-Host "`n--- Check 3: WolvenKit CLI Archive Round-Trip Check ---"
        $resolvedWkit = Resolve-WkitCliOptional -ExplicitPath $WkitCli -RepoDir $RepoRoot
        if ([string]::IsNullOrWhiteSpace($resolvedWkit)) {
            if ($RequireWolvenKit) {
                Add-Failure 'WolvenKit.CLI.exe not found and -RequireWolvenKit was specified.'
            } else {
                Add-Warning 'WolvenKit.CLI.exe not found; skipping Check 3.'
            }
        } else {
            $localDotnet = Join-Path $env:LOCALAPPDATA 'Microsoft\dotnet'
            $prevDotnet = $env:DOTNET_ROOT
            if ([string]::IsNullOrWhiteSpace($env:DOTNET_ROOT) -and (Test-Path -LiteralPath $localDotnet)) {
                $env:DOTNET_ROOT = $localDotnet
            }
            try {
                $wver = (Invoke-Wkit -CliPath $resolvedWkit -Arguments @('--version')).Trim()
                Write-Pass "WolvenKit CLI probe OK: $wver"

                $c3Unbundle = Join-Path $TempRoot 'c3_unbundle'
                $c3Rt = Join-Path $TempRoot 'c3_rt'
                New-Item -ItemType Directory -Path $c3Unbundle, $c3Rt -Force | Out-Null

                # Round-trip Loc archive
                $locDepot = 'edgerunners2078\localization\en-us\onscreens.json'
                $locInfo = Invoke-Wkit -CliPath $resolvedWkit -Arguments @('archiveinfo', '-l', $LocArchive)
                if ($locInfo -notmatch [regex]::Escape($locDepot)) {
                    Add-Failure "Check 3: Edgerunners2078_Loc.archive missing depot '$locDepot'."
                } else {
                    Invoke-Wkit -CliPath $resolvedWkit -Arguments @('unbundle', $LocArchive, '-o', $c3Unbundle) | Out-Null
                    Invoke-Wkit -CliPath $resolvedWkit -Arguments @('convert', 'serialize', (Join-Path $c3Unbundle $locDepot), '-o', $c3Rt) | Out-Null
                    $rtLoc = Get-Content -LiteralPath (Join-Path $c3Rt 'onscreens.json.json') -Raw -Encoding UTF8 | ConvertFrom-Json
                    $rtEntries = @($rtLoc.Data.RootChunk.root.Data.entries)
                    if ($rtEntries.Count -ne $locKeys.Count) {
                        Add-Failure "Check 3: Loc round-trip entry count mismatch ($($rtEntries.Count) vs $($locKeys.Count))."
                    } else {
                        $badPk = @($rtEntries | Where-Object { [string]$_.primaryKey -ne '0' }).Count
                        if ($badPk -gt 0) {
                            Add-Failure "Check 3: Loc round-trip found $badPk entries with primaryKey != '0'."
                        } else {
                            Write-Pass "Check 3: Edgerunners2078_Loc.archive round-trip verified ($($rtEntries.Count) entries, primaryKey=='0')."
                        }
                    }
                }

                # Round-trip Journal archive
                $jDepot = 'edgerunners2078\journal\edgerunners2078.journal'
                $jInfo = Invoke-Wkit -CliPath $resolvedWkit -Arguments @('archiveinfo', '-l', $JournalArchive)
                if ($jInfo -notmatch [regex]::Escape($jDepot)) {
                    Add-Failure "Check 3: Edgerunners2078_Journal.archive missing depot '$jDepot'."
                } else {
                    Invoke-Wkit -CliPath $resolvedWkit -Arguments @('unbundle', $JournalArchive, '-o', $c3Unbundle) | Out-Null
                    Invoke-Wkit -CliPath $resolvedWkit -Arguments @('convert', 'serialize', (Join-Path $c3Unbundle $jDepot), '-o', $c3Rt) | Out-Null
                    $rtJRaw = Get-Content -LiteralPath (Join-Path $c3Rt 'edgerunners2078.journal.json') -Raw -Encoding UTF8
                    if ($rtJRaw -match 'LocKey#') {
                        Add-Failure 'Check 3: Journal round-trip contains forbidden LocKey#.'
                    } else {
                        $rtJObj = $rtJRaw | ConvertFrom-Json
                        $rtRoot = @($rtJObj.Data.RootChunk.entry.Data.entries)
                        $rtQuests = $rtRoot | Where-Object { $_.Data.id -eq 'quests' } | Select-Object -First 1
                        $rtSide = @($rtQuests.Data.entries) | Where-Object { $_.Data.id -eq 'side_quest' } | Select-Object -First 1
                        $rtQuest = @($rtSide.Data.entries) | Where-Object { $_.Data.id -eq 'edgerunners_2078' } | Select-Object -First 1
                        $rtPhase = @($rtQuest.Data.entries) | Where-Object { $_.Data.'$type' -eq 'gameJournalQuestPhase' } | Select-Object -First 1
                        $rtObjs = @($rtPhase.Data.entries)
                        $pinOk = ($rtObjs.Count -eq $expectedObjectiveCount)
                        foreach ($o in $rtObjs) {
                            $p = @($o.Data.entries)[0]
                            if ($null -eq $p -or $p.Data.'$type' -ne 'gameJournalQuestMultiMapPin' -or [int]$p.Data.enableGPS -ne 1 -or [string](@($p.Data.references)[0].'$value') -ne '#mq033_the_star') {
                                $pinOk = $false
                            }
                        }
                        $rtContacts = $rtRoot | Where-Object { $_.Data.id -eq 'contacts' } | Select-Object -First 1
                        $rtLucy = @($rtContacts.Data.entries) | Where-Object { $_.Data.id -eq 'edgerunners2078_lucy' } | Select-Object -First 1
                        if (-not $pinOk -or $null -eq $rtLucy) {
                            Add-Failure 'Check 3: Journal round-trip failed pin or Lucy SMS thread assertions.'
                        } else {
                            Write-Pass "Check 3: Edgerunners2078_Journal.archive round-trip verified ($($rtObjs.Count) objectives, #mq033_the_star pins, Lucy SMS thread)."
                        }
                    }
                }

                # Check 3C: Pure-Wwise Audio Bank & Voice Pack Archives
                $audioArchive = Join-Path $ArchiveModDir 'Edgerunners2078_Audio.archive'
                $fvVoiceArchive = Join-Path $ArchiveModDir 'Edgerunners2078_Voices_FrenchVanilla.archive'
                $cbVoiceArchive = Join-Path $RepoRoot 'optional_voice_packs\Edgerunners2078_Voices_Chatterbox.archive'
                $expectedSfxBnkSize = 15142766L

                if (-not (Test-Path -LiteralPath $audioArchive -PathType Leaf)) {
                    Add-Failure "Check 3C: Missing required Edgerunners2078_Audio.archive at '$audioArchive'."
                } else {
                    $audInfo = Invoke-Wkit -CliPath $resolvedWkit -Arguments @('archiveinfo', '-l', $audioArchive)
                    if ($audInfo -notmatch [regex]::Escape('base\sound\soundbanks\sfx_container.bnk')) {
                        Add-Failure 'Check 3C: Edgerunners2078_Audio.archive missing base\sound\soundbanks\sfx_container.bnk.'
                    } elseif ($audInfo -match '(?i)cp_music\.bnk|radio\.bnk') {
                        Add-Failure 'Check 3C: Edgerunners2078_Audio.archive violates co-install isolation (contains cp_music.bnk or radio.bnk).'
                    } else {
                        $c3AudioUnb = Join-Path $TempRoot 'c3_audio'
                        New-Item -ItemType Directory -Path $c3AudioUnb -Force | Out-Null
                        Invoke-Wkit -CliPath $resolvedWkit -Arguments @('unbundle', $audioArchive, '-o', $c3AudioUnb) | Out-Null
                        $extBnk = Join-Path $c3AudioUnb 'base\sound\soundbanks\sfx_container.bnk'
                        if (-not (Test-Path -LiteralPath $extBnk -PathType Leaf)) {
                            Add-Failure 'Check 3C: Failed to extract sfx_container.bnk from Edgerunners2078_Audio.archive.'
                        } else {
                            $bnkLen = (Get-Item -LiteralPath $extBnk).Length
                            if ($bnkLen -ne $expectedSfxBnkSize) {
                                Add-Failure "Check 3C: sfx_container.bnk size mismatch ($bnkLen != $expectedSfxBnkSize)."
                            } else {
                                Write-Pass "Check 3C: Edgerunners2078_Audio.archive verified (sfx_container.bnk=$bnkLen B, zero cp_music/radio override)."
                            }
                        }
                    }
                }

                $voicePacksToVerify = @(
                    @{ Path = $fvVoiceArchive; Required = $true;  ExpectedPackId = 'FrenchVanilla'; Tag = 'fv' },
                    @{ Path = $cbVoiceArchive; Required = $false; ExpectedPackId = 'Chatterbox';    Tag = 'cb' }
                )
                foreach ($vp in $voicePacksToVerify) {
                    if (-not (Test-Path -LiteralPath $vp.Path -PathType Leaf)) {
                        if ($vp.Required) {
                            Add-Failure "Check 3C: Missing required voice pack archive '$($vp.Path)'."
                        }
                        continue
                    }
                    $vpUnb = Join-Path $TempRoot ("c3_vp_" + $vp.Tag)
                    $vpRt  = Join-Path $TempRoot ("c3_vp_rt_" + $vp.Tag)
                    New-Item -ItemType Directory -Path $vpUnb, $vpRt -Force | Out-Null
                    Invoke-Wkit -CliPath $resolvedWkit -Arguments @('unbundle', $vp.Path, '-o', $vpUnb) | Out-Null

                    $wemBad = 0
                    for ($sid = 207800001; $sid -le 207800043; $sid++) {
                        $wp = Join-Path $vpUnb "base\sound\soundbanks\media\${sid}.wem"
                        if (-not (Test-Path -LiteralPath $wp -PathType Leaf)) {
                            Add-Failure "Check 3C ($($vp.ExpectedPackId)): missing ${sid}.wem."
                            $wemBad += 1
                            continue
                        }
                        $fs = [System.IO.File]::OpenRead($wp)
                        try {
                            if ($fs.Length -lt 0x64) {
                                Add-Failure "Check 3C ($($vp.ExpectedPackId)): ${sid}.wem too small ($($fs.Length) B)."
                                $wemBad += 1
                                continue
                            }
                            $hdr = New-Object byte[] 0x60
                            $null = $fs.Read($hdr, 0, 0x60)
                            $riff = [System.Text.Encoding]::ASCII.GetString($hdr, 0, 4)
                            $wave = [System.Text.Encoding]::ASCII.GetString($hdr, 8, 4)
                            $dtag = [System.Text.Encoding]::ASCII.GetString($hdr, 0x58, 4)
                            $dsz  = [System.BitConverter]::ToUInt32($hdr, 0x5C)
                            if ($riff -ne 'RIFF' -or $wave -ne 'WAVE' -or $dtag -ne 'data' -or $dsz -eq 0 -or ($dsz % 4) -ne 0 -or (0x60L + $dsz) -ne $fs.Length) {
                                Add-Failure "Check 3C ($($vp.ExpectedPackId)): ${sid}.wem failed 0x60-aligned AkPCM header check."
                                $wemBad += 1
                            }
                        } finally {
                            $fs.Dispose()
                        }
                    }

                    $voLocDepot = 'edgerunners2078\localization\en-us\onscreens_voice.json'
                    $extVoLoc = Join-Path $vpUnb $voLocDepot
                    if (-not (Test-Path -LiteralPath $extVoLoc -PathType Leaf)) {
                        Add-Failure "Check 3C ($($vp.ExpectedPackId)): missing $voLocDepot."
                    } else {
                        Invoke-Wkit -CliPath $resolvedWkit -Arguments @('convert', 'serialize', $extVoLoc, '-o', $vpRt) | Out-Null
                        $rtVoObj = Get-Content -LiteralPath (Join-Path $vpRt 'onscreens_voice.json.json') -Raw -Encoding UTF8 | ConvertFrom-Json
                        $rtVoEntries = @($rtVoObj.Data.RootChunk.root.Data.entries)
                        $voMap = @{}
                        $voBad = 0
                        foreach ($ve in $rtVoEntries) {
                            $vsk = [string]$ve.secondaryKey
                            $vpk = [string]$ve.primaryKey
                            $vfv = [string]$ve.femaleVariant
                            if ($vpk -ne '0' -or [string]::IsNullOrWhiteSpace($vsk) -or [string]::IsNullOrWhiteSpace($vfv)) {
                                $voBad += 1
                            } else {
                                $voMap[$vsk] = $vfv
                            }
                        }
                        if ($rtVoEntries.Count -ne 44 -or $voBad -gt 0) {
                            Add-Failure "Check 3C ($($vp.ExpectedPackId)): onscreens_voice.json invalid (count=$($rtVoEntries.Count), bad=$voBad)."
                        } elseif (-not $voMap.ContainsKey('Edgerunners2078_VO_pack_id') -or $voMap['Edgerunners2078_VO_pack_id'] -ne $vp.ExpectedPackId) {
                            Add-Failure "Check 3C ($($vp.ExpectedPackId)): Edgerunners2078_VO_pack_id mismatch."
                        } else {
                            $missingVoKeys = 0
                            foreach ($rk in $redsVoKeys) {
                                if (-not $voMap.ContainsKey($rk)) {
                                    Add-Failure "Check 3C ($($vp.ExpectedPackId)): missing REDscript VO key '$rk'."
                                    $missingVoKeys += 1
                                }
                            }
                            if ($wemBad -eq 0 -and $missingVoKeys -eq 0) {
                                Write-Pass "Check 3C: $(Split-Path $vp.Path -Leaf) verified (43 0x60-aligned WEMs, 44 VO LocKeys, pack_id='$($vp.ExpectedPackId)')."
                            }
                        }
                    }
                }
            } finally {
                $env:DOTNET_ROOT = $prevDotnet
            }
        }
    }
} finally {
    if (Test-Path -LiteralPath $TempRoot) {
        Remove-Item -LiteralPath $TempRoot -Recurse -Force -ErrorAction SilentlyContinue
    }
}

Write-Host "`n=== Verification Summary ==="
Write-Host "Failures: $($Failures.Count) | Warnings: $($Warnings.Count)"
if ($Failures.Count -gt 0) {
    exit 1
}
exit 0

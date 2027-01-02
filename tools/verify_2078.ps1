<#
.SYNOPSIS
    Offline verification suite for Edgerunners 2078 (Patch 2.51).
    Compiles strictly against %LOCALAPPDATA%\cp_broker\vanilla_251_cache (plus pinned
    Codeware 1.23.1 + Audioware 1.12.3 dep_scripts) with zero <GameDir> or <SavedGames> mutation.
#>

[CmdletBinding()]
param(
    [switch]$RunNegativeCompileTest,
    [switch]$WolvenKitCheck,
    [switch]$RequireWolvenKit,
    [string]$CacheDir = '',
    [string]$WkitCli = ''
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$RepoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
if ([string]::IsNullOrWhiteSpace($CacheDir)) {
    $CacheDir = Join-Path (Join-Path $env:LOCALAPPDATA 'cp_broker') 'vanilla_251_cache'
}
$CacheFull = [System.IO.Path]::GetFullPath($CacheDir).TrimEnd('\', '/')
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

function Remove-DirWithRetry {
    param(
        [string]$Path,
        [int]$MaxAttempts = 5,
        [int]$DelayMs = 150
    )
    if ([string]::IsNullOrWhiteSpace($Path) -or (-not [System.IO.Directory]::Exists($Path))) {
        return
    }
    for ($attempt = 1; $attempt -le $MaxAttempts; $attempt++) {
        try {
            [System.IO.Directory]::Delete($Path, $true)
            return
        } catch {
            if ($attempt -eq $MaxAttempts) {
                return
            }
            [GC]::Collect()
            [GC]::WaitForPendingFinalizers()
            Start-Sleep -Milliseconds $DelayMs
        }
    }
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

function Strip-Cb2078YamlComment {
    param([string]$Line)
    $inSingle = $false
    $inDouble = $false
    $len = $Line.Length
    for ($i = 0; $i -lt $len; $i++) {
        $ch = $Line[$i]
        if ($inDouble) {
            if ($ch -eq '\' -and ($i + 1) -lt $len) {
                $i++
                continue
            }
            if ($ch -eq '"') {
                $inDouble = $false
            }
            continue
        }
        if ($inSingle) {
            if ($ch -eq "'" -and ($i + 1) -lt $len -and $Line[$i + 1] -eq "'") {
                $i++
                continue
            }
            if ($ch -eq "'") {
                $inSingle = $false
            }
            continue
        }
        if ($ch -eq '"') {
            $inDouble = $true
            continue
        }
        if ($ch -eq "'") {
            $inSingle = $true
            continue
        }
        if ($ch -eq '#') {
            if ($i -eq 0 -or $Line[$i - 1] -eq ' ' -or $Line[$i - 1] -eq "`t") {
                return $Line.Substring(0, $i)
            }
        }
    }
    return $Line
}

function Unquote-Cb2078YamlScalar {
    param([string]$Raw)
    $v = $Raw.Trim()
    if ($v.Length -eq 0) {
        return @{ Ok = $true; Value = ''; Quoted = $false }
    }
    $first = $v[0]
    if ($first -eq '"') {
        if ($v.Length -lt 2 -or $v[$v.Length - 1] -ne '"') {
            return @{ Ok = $false; Value = $v; Quoted = $true }
        }
        $inner = $v.Substring(1, $v.Length - 2)
        $sb = New-Object System.Text.StringBuilder
        for ($i = 0; $i -lt $inner.Length; $i++) {
            $ch = $inner[$i]
            if ($ch -eq '\' -and ($i + 1) -lt $inner.Length) {
                $nxt = $inner[$i + 1]
                if ($nxt -eq '"' -or $nxt -eq '\') {
                    [void]$sb.Append($nxt)
                    $i++
                    continue
                }
            }
            [void]$sb.Append($ch)
        }
        return @{ Ok = $true; Value = $sb.ToString(); Quoted = $true }
    }
    if ($first -eq "'") {
        if ($v.Length -lt 2 -or $v[$v.Length - 1] -ne "'") {
            return @{ Ok = $false; Value = $v; Quoted = $true }
        }
        $inner = $v.Substring(1, $v.Length - 2).Replace("''", "'")
        return @{ Ok = $true; Value = $inner; Quoted = $true }
    }
    return @{ Ok = $true; Value = $v; Quoted = $false }
}

function Split-Cb2078YamlKeyValue {
    param([string]$TrimmedLine)
    $inSingle = $false
    $inDouble = $false
    $len = $TrimmedLine.Length
    for ($i = 0; $i -lt $len; $i++) {
        $ch = $TrimmedLine[$i]
        if ($inDouble) {
            if ($ch -eq '\' -and ($i + 1) -lt $len) {
                $i++
                continue
            }
            if ($ch -eq '"') {
                $inDouble = $false
            }
            continue
        }
        if ($inSingle) {
            if ($ch -eq "'" -and ($i + 1) -lt $len -and $TrimmedLine[$i + 1] -eq "'") {
                $i++
                continue
            }
            if ($ch -eq "'") {
                $inSingle = $false
            }
            continue
        }
        if ($ch -eq '"') {
            $inDouble = $true
            continue
        }
        if ($ch -eq "'") {
            $inSingle = $true
            continue
        }
        if ($ch -eq ':') {
            $atEnd = (($i + 1) -eq $len)
            $followedByWs = ((-not $atEnd) -and ($TrimmedLine[$i + 1] -eq ' ' -or $TrimmedLine[$i + 1] -eq "`t"))
            if ($atEnd -or $followedByWs) {
                $rawKey = $TrimmedLine.Substring(0, $i).Trim()
                $rawVal = if ($atEnd) { '' } else { $TrimmedLine.Substring($i + 1).Trim() }
                if ($rawKey.Length -eq 0) {
                    return $null
                }
                return @{ RawKey = $rawKey; RawVal = $rawVal }
            }
        }
    }
    return $null
}

function Parse-Cb2078AudioManifest {
    param(
        [string]$ManifestDir,
        [string[]]$Lines
    )
    $errs = New-Object System.Collections.ArrayList
    $rootNorm = [System.IO.Path]::GetFullPath($ManifestDir).TrimEnd('\', '/')
    $audioSections = @('sfx', 'onos', 'voices', 'music', 'playlist', 'jingles', 'dialogs')
    $inlineAudioSections = @('sfx', 'onos', 'voices', 'music', 'jingles')
    $semverRegex = '^\d+\.\d+\.\d+(?:-[0-9A-Za-z.-]+)?(?:\+[0-9A-Za-z.-]+)?$'
    $hasVersion = $false
    $currentSection = $null
    $sectionEntryIndent = -1
    $seenIds = New-Object 'System.Collections.Generic.HashSet[string]' ([System.StringComparer]::Ordinal)
    $refs = New-Object System.Collections.ArrayList

    foreach ($rawLn in $Lines) {
        if ($null -eq $rawLn) { continue }
        $ln = Strip-Cb2078YamlComment -Line $rawLn
        if ([string]::IsNullOrWhiteSpace($ln)) { continue }

        $trimmed = $ln.TrimStart(" `t")
        $indent = $ln.Length - $trimmed.Length

        if ($trimmed.StartsWith('- ') -or $trimmed -eq '-') {
            if ($null -ne $currentSection -and $indent -gt 0) {
                $itemRaw = if ($trimmed.Length -gt 1) { $trimmed.Substring(1).Trim() } else { '' }
                if ($itemRaw.Length -eq 0) { continue }
                $itemKv = Split-Cb2078YamlKeyValue -TrimmedLine $itemRaw
                if ($null -ne $itemKv) {
                    $ikUnq = Unquote-Cb2078YamlScalar -Raw $itemKv.RawKey
                    if (-not $ikUnq.Ok) {
                        [void]$errs.Add("malformed quoted key: $($itemKv.RawKey)")
                        continue
                    }
                    if ($ikUnq.Value -eq 'file') {
                        $ivUnq = Unquote-Cb2078YamlScalar -Raw $itemKv.RawVal
                        if (-not $ivUnq.Ok) {
                            [void]$errs.Add("malformed quoted audio path: $($itemKv.RawVal)")
                        } else {
                            [void]$refs.Add($ivUnq.Value.Trim())
                        }
                    }
                } else {
                    $ivUnq = Unquote-Cb2078YamlScalar -Raw $itemRaw
                    if (-not $ivUnq.Ok) {
                        [void]$errs.Add("malformed quoted audio path: $itemRaw")
                    } else {
                        [void]$refs.Add($ivUnq.Value.Trim())
                    }
                }
            }
            continue
        }

        $kv = Split-Cb2078YamlKeyValue -TrimmedLine $trimmed
        if ($null -eq $kv) { continue }

        $kUnq = Unquote-Cb2078YamlScalar -Raw $kv.RawKey
        if (-not $kUnq.Ok) {
            [void]$errs.Add("malformed quoted key: $($kv.RawKey)")
            continue
        }
        $keyName = $kUnq.Value
        $rawVal = $kv.RawVal

        if ($indent -eq 0) {
            $sectionEntryIndent = -1
            if ($keyName -eq 'version') {
                $currentSection = $null
                $vUnq = Unquote-Cb2078YamlScalar -Raw $rawVal
                if (-not $vUnq.Ok) {
                    [void]$errs.Add("malformed quoted version: $rawVal")
                } elseif (-not [string]::IsNullOrWhiteSpace($vUnq.Value)) {
                    if ($vUnq.Value -notmatch $semverRegex) {
                        [void]$errs.Add("invalid SemVer version: $($vUnq.Value)")
                    } else {
                        $hasVersion = $true
                    }
                }
            } elseif ($audioSections -contains $keyName) {
                $currentSection = $keyName
            } else {
                $currentSection = $null
            }
            continue
        }

        if ($null -eq $currentSection) { continue }

        if ($sectionEntryIndent -lt 0 -or $indent -lt $sectionEntryIndent) {
            $sectionEntryIndent = $indent
        }

        if ($indent -eq $sectionEntryIndent) {
            if (-not $seenIds.Add($keyName)) {
                [void]$errs.Add("duplicate audio id: $keyName")
            }
            if ($rawVal.Length -gt 0 -and ($inlineAudioSections -contains $currentSection)) {
                $vUnq = Unquote-Cb2078YamlScalar -Raw $rawVal
                if (-not $vUnq.Ok) {
                    [void]$errs.Add("malformed quoted audio path for '$keyName': $rawVal")
                } else {
                    [void]$refs.Add($vUnq.Value.Trim())
                }
            }
            continue
        }

        if ($keyName -eq 'file') {
            $vUnq = Unquote-Cb2078YamlScalar -Raw $rawVal
            if (-not $vUnq.Ok) {
                [void]$errs.Add("malformed quoted audio path: $rawVal")
            } else {
                [void]$refs.Add($vUnq.Value.Trim())
            }
        } elseif (($currentSection -eq 'voices' -or $currentSection -eq 'onos') -and ($keyName -eq 'fem' -or $keyName -eq 'male') -and $rawVal.Length -gt 0) {
            $vUnq = Unquote-Cb2078YamlScalar -Raw $rawVal
            if (-not $vUnq.Ok) {
                [void]$errs.Add("malformed quoted audio path: $rawVal")
            } else {
                [void]$refs.Add($vUnq.Value.Trim())
            }
        }
    }

    if (-not $hasVersion) {
        [void]$errs.Add('missing top-level version field')
    }
    if ($refs.Count -eq 0) {
        [void]$errs.Add('no audio file references found')
    }
    foreach ($rel in $refs) {
        if ([string]::IsNullOrWhiteSpace($rel)) {
            [void]$errs.Add('empty audio path')
            continue
        }
        if ([System.IO.Path]::IsPathRooted($rel) -or $rel -match '^[A-Za-z]:' -or $rel.StartsWith('/') -or $rel.StartsWith('\')) {
            [void]$errs.Add("rooted audio path not allowed: $rel")
            continue
        }
        $ext = [System.IO.Path]::GetExtension($rel).ToLowerInvariant()
        if ($ext -notin @('.wav', '.ogg', '.mp3', '.flac')) {
            [void]$errs.Add("unsupported audio extension '$ext': $rel")
        }
        $full = $null
        try {
            $full = [System.IO.Path]::GetFullPath((Join-Path $rootNorm $rel))
        } catch {
            [void]$errs.Add("invalid audio path: $rel")
            continue
        }
        if (-not $full.StartsWith(($rootNorm + '\'), [StringComparison]::OrdinalIgnoreCase)) {
            [void]$errs.Add("audio path escapes manifest folder: $rel")
            continue
        }
        if (-not [System.IO.File]::Exists($full)) {
            [void]$errs.Add("missing audio file: $rel")
        } elseif ((New-Object System.IO.FileInfo($full)).Length -le 0) {
            [void]$errs.Add("empty audio file: $rel")
        }
    }

    return @{
        Errors = @($errs)
        Ids    = $seenIds
        Refs   = @($refs)
    }
}

function Invoke-IsolatedSccCompile {
    param(
        [string]$SourceScriptsDir,
        [string]$SccDll,
        [string]$VanillaBundle,
        [string]$DepScriptsDir,
        [string]$Label
    )
    $workTmp = Join-Path $env:TEMP ("cb2078_scc_{0}_{1}_{2}" -f $Label, $PID, ([Guid]::NewGuid().ToString('N').Substring(0, 8)))
    [System.IO.Directory]::CreateDirectory($workTmp) | Out-Null
    $r6Dir      = Join-Path $workTmp 'r6'
    $r6CacheDir = Join-Path $r6Dir 'cache'
    $r6Scripts  = Join-Path $r6Dir 'scripts'
    $modDest    = Join-Path $r6Scripts 'Edgerunners2078'
    [System.IO.Directory]::CreateDirectory($r6CacheDir) | Out-Null
    [System.IO.Directory]::CreateDirectory($modDest) | Out-Null

    try {
        $tmpBk = Join-Path $r6CacheDir 'final.redscripts.bk'
        [System.IO.File]::Copy($VanillaBundle, $tmpBk, $true)
        $fiBk = New-Object System.IO.FileInfo($tmpBk)
        if ($fiBk.IsReadOnly) {
            $fiBk.IsReadOnly = $false
        }
        foreach ($f in @(Get-ChildItem -LiteralPath $SourceScriptsDir -Filter '*.reds' -File)) {
            [System.IO.File]::Copy($f.FullName, (Join-Path $modDest $f.Name), $true)
        }
        foreach ($depName in @('Codeware', 'Audioware')) {
            $depSrcDir = Join-Path $DepScriptsDir $depName
            $depDstDir = Join-Path $r6Scripts $depName
            if ([System.IO.Directory]::Exists($depDstDir)) {
                Remove-DirWithRetry -Path $depDstDir
            }
            if ([System.IO.Directory]::Exists($depSrcDir)) {
                Copy-Item -LiteralPath $depSrcDir -Destination $depDstDir -Recurse -Force
            }
        }

        $workerScript = Join-Path $workTmp 'scc_worker.ps1'
        $workerCode = @'
param([string]$SccDllPath, [string]$R6DirPath, [string]$CacheOutFile, [string]$ErrOutFile, [string]$RcOutFile)
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$cs = @"
using System;
using System.IO;
using System.Runtime.InteropServices;
using System.Text;

public static class Cb2078SccLibNativeWorker {
    [DllImport("kernel32.dll", SetLastError = true, CharSet = CharSet.Unicode)]
    public static extern IntPtr LoadLibraryW(string lpFileName);

    [DllImport("kernel32.dll")]
    public static extern IntPtr GetCurrentProcess();

    [DllImport("kernel32.dll", SetLastError = true)]
    public static extern bool TerminateProcess(IntPtr hProcess, uint uExitCode);

    [DllImport("scc_lib.dll", CallingConvention = CallingConvention.Cdecl, CharSet = CharSet.Ansi)]
    public static extern IntPtr scc_settings_new(string r6_dir);

    [DllImport("scc_lib.dll", CallingConvention = CallingConvention.Cdecl, CharSet = CharSet.Ansi)]
    public static extern void scc_settings_set_custom_cache_file(IntPtr settings, string cache_file);

    [DllImport("scc_lib.dll", CallingConvention = CallingConvention.Cdecl)]
    public static extern void scc_settings_disable_error_popup(IntPtr settings);

    [DllImport("scc_lib.dll", CallingConvention = CallingConvention.Cdecl, CharSet = CharSet.Ansi)]
    public static extern IntPtr scc_compile(IntPtr settings);

    [DllImport("scc_lib.dll", CallingConvention = CallingConvention.Cdecl)]
    public static extern IntPtr scc_get_success(IntPtr result);

    public static void RunAndTerminate(string dllPath, string r6Dir, string cacheFile, string errFile, string rcFile) {
        string errMsg = "";
        int rc = 0;
        IntPtr mod = LoadLibraryW(dllPath);
        if (mod == IntPtr.Zero) {
            errMsg = "LoadLibraryW failed: " + Marshal.GetLastWin32Error();
            rc = 2;
        } else {
            IntPtr settings = scc_settings_new(r6Dir);
            if (settings == IntPtr.Zero) {
                errMsg = "scc_settings_new returned null";
                rc = 3;
            } else {
                scc_settings_disable_error_popup(settings);
                scc_settings_set_custom_cache_file(settings, cacheFile);
                IntPtr res = scc_compile(settings);
                if (res == IntPtr.Zero) {
                    errMsg = "scc_compile returned null";
                    rc = 4;
                } else {
                    IntPtr ok = scc_get_success(res);
                    if (ok != IntPtr.Zero) {
                        rc = 0;
                    } else {
                        errMsg = "scc_compile returned error (see redscript_rCURRENT.log)";
                        rc = 1;
                    }
                }
            }
        }
        if (!string.IsNullOrEmpty(errMsg)) {
            File.WriteAllText(errFile, errMsg, new UTF8Encoding(false));
        }
        File.WriteAllText(rcFile, rc.ToString(), new UTF8Encoding(false));
        TerminateProcess(GetCurrentProcess(), (uint)rc);
    }
}
"@
Add-Type -TypeDefinition $cs -Language CSharp
[Cb2078SccLibNativeWorker]::RunAndTerminate($SccDllPath, $R6DirPath, $CacheOutFile, $ErrOutFile, $RcOutFile)
'@
        $utf8 = New-Object System.Text.UTF8Encoding($false)
        [System.IO.File]::WriteAllText($workerScript, $workerCode, $utf8)

        $cacheOut   = Join-Path $r6CacheDir 'final.redscripts'
        $stdoutFile = Join-Path $workTmp 'worker_stdout.txt'
        $stderrFile = Join-Path $workTmp 'worker_stderr.txt'
        $errOutFile = Join-Path $workTmp 'worker_scc_err.txt'
        $rcOutFile  = Join-Path $workTmp 'worker_rc.txt'
        $logPath    = Join-Path (Join-Path $r6Dir 'logs') 'redscript_rCURRENT.log'
        $argStr = "-NoProfile -ExecutionPolicy Bypass -File `"$workerScript`" `"$SccDll`" `"$r6Dir`" `"$cacheOut`" `"$errOutFile`" `"$rcOutFile`""
        $proc = Start-Process -FilePath 'powershell.exe' -ArgumentList $argStr -NoNewWindow -PassThru -RedirectStandardOutput $stdoutFile -RedirectStandardError $stderrFile
        $null = $proc.Handle

        $deadline = [DateTime]::UtcNow.AddSeconds(120)
        $logDetectedState = ''
        while (-not $proc.HasExited -and [DateTime]::UtcNow -lt $deadline) {
            if ([System.IO.File]::Exists($logPath)) {
                try {
                    $fs = New-Object System.IO.FileStream($logPath, [System.IO.FileMode]::Open, [System.IO.FileAccess]::Read, [System.IO.FileShare]::ReadWrite)
                    $sr = New-Object System.IO.StreamReader($fs)
                    $curLog = $sr.ReadToEnd()
                    $sr.Dispose()
                    $fs.Dispose()
                    if ($curLog -match 'Compilation failed:') {
                        $logDetectedState = 'FAILED'
                        break
                    } elseif ($curLog -match 'Compilation successful') {
                        $logDetectedState = 'SUCCESS'
                        break
                    }
                } catch {}
            }
            Start-Sleep -Milliseconds 250
        }

        if (-not $proc.HasExited) {
            Start-Sleep -Milliseconds 250
            try { & taskkill.exe /PID $proc.Id /T /F 2>$null | Out-Null } catch {}
            try { if (-not $proc.HasExited) { $proc.Kill() } } catch {}
            try { $proc.WaitForExit(3000) | Out-Null } catch {}
        }

        $readSharedWithRetry = {
            param([string]$FilePath)
            if (-not [System.IO.File]::Exists($FilePath)) { return '' }
            for ($attempt = 1; $attempt -le 5; $attempt++) {
                try {
                    $fsR = New-Object System.IO.FileStream($FilePath, [System.IO.FileMode]::Open, [System.IO.FileAccess]::Read, [System.IO.FileShare]::ReadWrite)
                    try {
                        $srR = New-Object System.IO.StreamReader($fsR, [System.Text.Encoding]::UTF8, $true)
                        try {
                            return $srR.ReadToEnd()
                        } finally {
                            $srR.Dispose()
                        }
                    } finally {
                        $fsR.Dispose()
                    }
                } catch [System.IO.IOException] {
                    if ($attempt -ge 5) { throw }
                    Start-Sleep -Milliseconds 150
                }
            }
            return ''
        }

        $exitCode = 124
        if ([System.IO.File]::Exists($rcOutFile)) {
            $rcText = (& $readSharedWithRetry $rcOutFile).Trim()
            if (-not [string]::IsNullOrWhiteSpace($rcText)) {
                $exitCode = [int]$rcText
            }
        } elseif ($logDetectedState -eq 'FAILED') {
            $exitCode = 1
        } elseif ($logDetectedState -eq 'SUCCESS') {
            $exitCode = 0
        } elseif ($proc.HasExited -and $null -ne $proc.ExitCode) {
            $exitCode = [int]$proc.ExitCode
        }

        $stdout = if ([System.IO.File]::Exists($stdoutFile)) { & $readSharedWithRetry $stdoutFile } else { '' }
        $stderr = if ([System.IO.File]::Exists($errOutFile)) { & $readSharedWithRetry $errOutFile } elseif ([System.IO.File]::Exists($stderrFile)) { & $readSharedWithRetry $stderrFile } else { '' }

        $warnText = ''
        $errLogText = ''
        if ([System.IO.File]::Exists($logPath)) {
            $logRaw = & $readSharedWithRetry $logPath
            $logLines = @($logRaw -split "`r?`n")
            $warnLines = New-Object System.Collections.ArrayList
            for ($wi = 0; $wi -lt $logLines.Length; $wi++) {
                if ($logLines[$wi] -match '\bWARN\b') {
                    [void]$warnLines.Add($logLines[$wi])
                    for ($wj = $wi + 1; $wj -lt [Math]::Min($logLines.Length, $wi + 5); $wj++) {
                        if ($logLines[$wj] -match '^\s*-->') { [void]$warnLines.Add($logLines[$wj].Trim()); break }
                        if ($logLines[$wj] -match '^\s*\[?(INFO|WARN|ERROR)') { break }
                    }
                }
            }
            if ($warnLines.Count -gt 0) {
                $warnText = ($warnLines -join "`n")
            }
            if ($exitCode -ne 0) {
                $errLogText = (($logLines | Select-Object -Last 80) -join "`n")
            }
        }
        $combinedErr = $stderr
        if (-not [string]::IsNullOrWhiteSpace($errLogText)) {
            $combinedErr = $combinedErr.Trim() + "`n" + $errLogText
        }
        return @{
            ExitCode = $exitCode
            Stdout   = $stdout
            Stderr   = $combinedErr
            Warnings = $warnText
        }
    } finally {
        Remove-DirWithRetry -Path $workTmp
    }
}

Write-Host '=== Edgerunners 2078 Offline Verification ==='
Write-Host "RepoRoot: $RepoRoot"
Write-Host "CacheDir: $CacheFull"

$ScriptsDir = Join-Path $RepoRoot 'r6\scripts\Edgerunners2078'
$TweaksDir = Join-Path $RepoRoot 'r6\tweaks\Edgerunners2078'
$AudiowareDir = Join-Path $RepoRoot 'r6\audioware\Edgerunners2078'
$SourceOnscreens = Join-Path $RepoRoot 'source\archive\edgerunners2078\localization\en-us\onscreens.json'
$SourceJournal = Join-Path $RepoRoot 'source\archive\edgerunners2078\journal\edgerunners2078.journal.json'
$XlManifest = Join-Path $RepoRoot 'archive\pc\mod\edgerunners2078.xl'
$ArchiveModDir = Join-Path $RepoRoot 'archive\pc\mod'
$LocArchive = Join-Path $ArchiveModDir 'Edgerunners2078_Loc.archive'
$JournalArchive = Join-Path $ArchiveModDir 'Edgerunners2078_Journal.archive'
$ArchDoc = Join-Path $RepoRoot 'docs\ARCHITECTURE.md'

$ManifestClipIds = New-Object 'System.Collections.Generic.HashSet[string]' ([System.StringComparer]::Ordinal)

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

        # Codeware 1.23.1 owns MeshComponent.visualScale (ADD_FIELD_CONFLICT)
        if ($raw -match '@addField\s*\(\s*MeshComponent\s*\)\s*(?:public\s+|private\s+|protected\s+)?let\s+visualScale\b') {
            Add-Failure "$($rf.Name): forbidden @addField(MeshComponent) visualScale conflicts with Codeware 1.23.1."
            $Check0Abort = $true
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

    # PowerShell 5.1 parse + strictly 7-bit ASCII (zero BOM) check for all tools/*.ps1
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
            Add-Failure "tools/$($pf.Name): contains non-ASCII byte (> 0x7F) or UTF-8 BOM."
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
        Write-Pass "All $($psFiles.Count) tools/*.ps1 scripts are strictly 7-bit ASCII (zero BOM) and PS 5.1 parse-clean."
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
    # Check 0.4: Audioware audios.yml Manifest & 86 Voice Assets Validation
    # =========================================================================
    Write-Host "`n--- Check 0.4: Audioware Manifest & Voice Asset Validation ---"

    $awSelfTestFailed = $false
    $tmpAwTest = Join-Path $env:TEMP ("cb2078_aw_selftest_{0}_{1}" -f $PID, ([Guid]::NewGuid().ToString('N').Substring(0, 8)))
    New-Item -ItemType Directory -Force -Path (Join-Path $tmpAwTest 'sub') | Out-Null
    try {
        [System.IO.File]::WriteAllText((Join-Path $tmpAwTest 'a.ogg'), 'OggS')
        [System.IO.File]::WriteAllText((Join-Path $tmpAwTest 'empty.ogg'), '')
        [System.IO.File]::WriteAllText((Join-Path $tmpAwTest 'sub\track#1.ogg'), 'OggS')

        $goodSample = @(
            'version: 1.0.0 # semver comment',
            'sfx:',
            '  vo_a: a.ogg # trailing comment',
            '  vo_dq: "a.ogg" # double-quoted inline',
            "  vo_sq: 'a.ogg' # single-quoted inline",
            '  cb2078.vo_dot: "sub/track#1.ogg" # hash inside quotes',
            '  "vo_qkey": ''sub/track#1.ogg''',
            '  vo_nested:',
            '    file: "a.ogg"',
            '    settings:',
            '      volume: 1.0',
            'playlist:',
            '  pl_1:',
            '    - "a.ogg"',
            "    - file: 'sub/track#1.ogg'"
        )
        $goodRes = Parse-Cb2078AudioManifest -ManifestDir $tmpAwTest -Lines $goodSample
        if ($goodRes.Errors.Count -ne 0) {
            Add-Failure ("Check 0.4 positive self-test failed: " + ($goodRes.Errors -join '; '))
            $awSelfTestFailed = $true
        }

        $negVer = (Parse-Cb2078AudioManifest -ManifestDir $tmpAwTest -Lines @('version: # TODO', 'sfx:', '  vo_a: a.ogg')).Errors
        if (($negVer -join "`n") -notmatch 'missing top-level version field') {
            Add-Failure 'Check 0.4 self-test failed to reject comment-only version line.'
            $awSelfTestFailed = $true
        }

        $negBadSemver = (Parse-Cb2078AudioManifest -ManifestDir $tmpAwTest -Lines @('version: v1', 'sfx:', '  vo_a: a.ogg')).Errors
        if (($negBadSemver -join "`n") -notmatch 'invalid SemVer version') {
            Add-Failure 'Check 0.4 self-test failed to reject non-SemVer version.'
            $awSelfTestFailed = $true
        }

        $negMissing = (Parse-Cb2078AudioManifest -ManifestDir $tmpAwTest -Lines @('version: 1.0.0', 'sfx:', '  missing_q: "nope.ogg"')).Errors
        if (($negMissing -join "`n") -notmatch 'missing audio file:\s*nope\.ogg') {
            Add-Failure 'Check 0.4 self-test failed to reject quoted missing file.'
            $awSelfTestFailed = $true
        }

        $negEmpty = (Parse-Cb2078AudioManifest -ManifestDir $tmpAwTest -Lines @('version: 1.0.0', 'sfx:', '  empty_q: "empty.ogg"')).Errors
        if (($negEmpty -join "`n") -notmatch 'empty audio file:\s*empty\.ogg') {
            Add-Failure 'Check 0.4 self-test failed to reject 0-byte audio file.'
            $awSelfTestFailed = $true
        }

        $negRoot = (Parse-Cb2078AudioManifest -ManifestDir $tmpAwTest -Lines @(
            'version: 1.0.0',
            'sfx:',
            '  win_abs: C:\foo.ogg',
            '  win_abs_q: "C:/foo.ogg"',
            '  unix_abs: /abs.ogg',
            "  unix_abs_sq: '/abs2.ogg'"
        )).Errors
        if (@($negRoot | Where-Object { $_ -match 'rooted audio path not allowed' }).Count -lt 4) {
            Add-Failure 'Check 0.4 self-test failed to reject all 4 rooted paths.'
            $awSelfTestFailed = $true
        }

        $negEsc = (Parse-Cb2078AudioManifest -ManifestDir $tmpAwTest -Lines @(
            'version: 1.0.0',
            'sfx:',
            '  escape_inline: "../outside.ogg"',
            '  escape_nested:',
            '    file: ../outside2.ogg'
        )).Errors
        if (@($negEsc | Where-Object { $_ -match 'escapes manifest folder' }).Count -lt 2) {
            Add-Failure 'Check 0.4 self-test failed to reject path traversal.'
            $awSelfTestFailed = $true
        }

        $negExt = (Parse-Cb2078AudioManifest -ManifestDir $tmpAwTest -Lines @('version: 1.0.0', 'sfx:', '  bad_ext: "bad.aac"')).Errors
        if (($negExt -join "`n") -notmatch 'unsupported audio extension') {
            Add-Failure 'Check 0.4 self-test failed to reject unsupported audio extension.'
            $awSelfTestFailed = $true
        }

        $negDup = (Parse-Cb2078AudioManifest -ManifestDir $tmpAwTest -Lines @(
            'version: 1.0.0',
            'sfx:',
            '  dup_id: a.ogg',
            '  "dup_id": "a.ogg"'
        )).Errors
        if (($negDup -join "`n") -notmatch 'duplicate audio id:\s*dup_id') {
            Add-Failure 'Check 0.4 self-test failed to reject duplicate audio ID.'
            $awSelfTestFailed = $true
        }
    } finally {
        Remove-DirWithRetry -Path $tmpAwTest
    }

    $awManifestFile = Join-Path $AudiowareDir 'audios.yml'
    if (-not [System.IO.Directory]::Exists($AudiowareDir) -or -not [System.IO.File]::Exists($awManifestFile)) {
        Add-Failure "Check 0.4: Missing required Audioware manifest at '$awManifestFile'."
    } else {
        $awManifestFiles = @(Get-ChildItem -LiteralPath $AudiowareDir -File | Where-Object { $_.Extension -in @('.yml', '.yaml') } | Sort-Object Name)
        $awErrCount = 0
        $allAwIds = New-Object 'System.Collections.Generic.HashSet[string]' ([System.StringComparer]::Ordinal)
        foreach ($mf in $awManifestFiles) {
            $parsed = Parse-Cb2078AudioManifest -ManifestDir $AudiowareDir -Lines ([System.IO.File]::ReadAllLines($mf.FullName))
            foreach ($pe in $parsed.Errors) {
                Add-Failure "Check 0.4 ($($mf.Name)): $pe"
                $awErrCount += 1
            }
            foreach ($aid in $parsed.Ids) {
                if (-not $allAwIds.Add($aid)) {
                    Add-Failure "Check 0.4: duplicate audio ID across manifests: '$aid'."
                    $awErrCount += 1
                }
            }
        }

        $fvClips = New-Object 'System.Collections.Generic.HashSet[string]' ([System.StringComparer]::Ordinal)
        $cbClips = New-Object 'System.Collections.Generic.HashSet[string]' ([System.StringComparer]::Ordinal)
        foreach ($aid in $allAwIds) {
            if ($aid.StartsWith('fv_', [StringComparison]::Ordinal)) {
                [void]$fvClips.Add($aid.Substring(3))
            } elseif ($aid.StartsWith('cb_', [StringComparison]::Ordinal)) {
                [void]$cbClips.Add($aid.Substring(3))
            }
        }
        if ($fvClips.Count -ne 43 -or $cbClips.Count -ne 43 -or $allAwIds.Count -ne 86) {
            Add-Failure "Check 0.4: audios.yml must define exactly 86 voice entries (43 fv_* + 43 cb_*); found total=$($allAwIds.Count), fv=$($fvClips.Count), cb=$($cbClips.Count)."
            $awErrCount += 1
        } else {
            foreach ($cid in $fvClips) {
                if (-not $cbClips.Contains($cid)) {
                    Add-Failure "Check 0.4: clip '$cid' present under fv_ but missing under cb_ in audios.yml."
                    $awErrCount += 1
                } else {
                    [void]$ManifestClipIds.Add($cid)
                }
            }
            foreach ($cid in $cbClips) {
                if (-not $fvClips.Contains($cid)) {
                    Add-Failure "Check 0.4: clip '$cid' present under cb_ but missing under fv_ in audios.yml."
                    $awErrCount += 1
                }
            }
        }

        if (-not $awSelfTestFailed -and $awErrCount -eq 0) {
            Write-Pass "Check 0.4: Audioware manifest validated (86 non-empty voice assets: 43 fv_* + 43 cb_*, parser self-test OK)."
        }
    }

    # =========================================================================
    # Check 1: Offline Shadow-Root 2.51 REDscript Compile (with dep_scripts)
    # =========================================================================
    Write-Host "`n--- Check 1: Offline Shadow-Root 2.51 REDscript Compile ---"

    $initCacheScript = Join-Path $RepoRoot 'tools\init_vanilla_cache.ps1'
    $syncDepScript = Join-Path $RepoRoot 'tools\sync_dep_scripts.ps1'
    $prevEap = $ErrorActionPreference
    try {
        $ErrorActionPreference = 'Continue'
        $cacheOut = & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $initCacheScript -VerifyOnly -CacheDir $CacheFull 2>&1 | Out-String
        $cacheCode = $LASTEXITCODE
    } finally {
        $ErrorActionPreference = $prevEap
    }
    if ($cacheCode -ne 0) {
        Add-Failure "Vanilla 2.51 cache verification failed (exit $cacheCode): $cacheOut"
    } else {
        Write-Pass "Immutable vanilla 2.51 cache verified: $($cacheOut.Trim())"

        $prevEapD = $ErrorActionPreference
        try {
            $ErrorActionPreference = 'Continue'
            $depOut = & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $syncDepScript -VerifyOnly -CacheDir $CacheFull 2>&1 | Out-String
            $depCode = $LASTEXITCODE
        } finally {
            $ErrorActionPreference = $prevEapD
        }
        if ($depCode -ne 0) {
            Add-Failure "Pinned Codeware/Audioware dep_scripts cache verification failed (exit $depCode): $($depOut.Trim())"
        } else {
            Write-Pass "Pinned dependency script cache verified: $($depOut.Trim())"

            $SccLibPath = Join-Path $CacheFull 'scc_lib.dll'
            $VanillaBundlePath = Join-Path $CacheFull 'final.redscripts.bk'
            $DepScriptsRoot = Join-Path $CacheFull 'dep_scripts'

            $compRes = Invoke-IsolatedSccCompile -SourceScriptsDir $ScriptsDir -SccDll $SccLibPath -VanillaBundle $VanillaBundlePath -DepScriptsDir $DepScriptsRoot -Label 'pos'
            if ($compRes.ExitCode -ne 0) {
                Add-Failure ("Offline REDscript compilation failed (exit=$($compRes.ExitCode)):`n" + $compRes.Stderr)
            } elseif (-not [string]::IsNullOrWhiteSpace($compRes.Warnings)) {
                Add-Failure ("Offline REDscript compilation emitted warnings (0 warnings required):`n" + $compRes.Warnings)
            } else {
                Write-Pass 'Offline shadow-root REDscript compile (with pinned Codeware 1.23.1 + Audioware 1.12.3 staged) succeeded with 0 errors and 0 warnings.'
            }

            if ($RunNegativeCompileTest) {
                $negDir = Join-Path $env:TEMP ("cb2078_negsrc_{0}_{1}" -f $PID, ([Guid]::NewGuid().ToString('N').Substring(0, 8)))
                [System.IO.Directory]::CreateDirectory($negDir) | Out-Null
                try {
                    foreach ($rf in $redsFiles) {
                        [System.IO.File]::Copy($rf.FullName, (Join-Path $negDir $rf.Name), $true)
                    }
                    $negBrokenFile = Join-Path $negDir 'Edgerunners2078Config.reds'
                    Add-Content -LiteralPath $negBrokenFile -Value "`npublic func __IntentionalSyntaxError( -> Void { !!! }"
                    $negRes = Invoke-IsolatedSccCompile -SourceScriptsDir $negDir -SccDll $SccLibPath -VanillaBundle $VanillaBundlePath -DepScriptsDir $DepScriptsRoot -Label 'neg'
                    if ($negRes.ExitCode -eq 0 -or $negRes.ExitCode -eq 124) {
                        Add-Failure "Negative compile test FAILED to catch deliberate syntax error promptly (exit=$($negRes.ExitCode))."
                    } else {
                        Write-Pass "Negative compile test caught deliberate syntax error as expected (exit=$($negRes.ExitCode))."
                    }
                } finally {
                    Remove-DirWithRetry -Path $negDir
                }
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
                Add-Failure "onscreens.json contains forbidden VO key '$sk' (voice subtitles belong in Codeware ModLocalizationProvider, not onscreens.json)."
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

    # REDscript localization key parity + 43-clip audios.yml parity
    $missingRedsKeys = 0
    $allRedsRawSb = New-Object System.Text.StringBuilder
    foreach ($rf in $redsFiles) {
        $rRaw = Get-Content -LiteralPath $rf.FullName -Raw -Encoding UTF8
        [void]$allRedsRawSb.AppendLine($rRaw)
        foreach ($m in [regex]::Matches($rRaw, '(?:n"|LocKey#)(Edgerunners2078_(?:NPC|Journal|Dlg|Sub|Banner)_[A-Za-z0-9_]+)')) {
            $k = $m.Groups[1].Value
            if (-not $locKeys.ContainsKey($k)) {
                Add-Failure "REDscript ($($rf.Name)) references missing onscreens key: '$k'."
                $missingRedsKeys += 1
            }
        }
    }
    if ($missingRedsKeys -eq 0) {
        Write-Pass 'REDscript localization key parity verified (100% present in onscreens.json).'
    }

    $allRedsRaw = $allRedsRawSb.ToString()
    $deadWwiseRegex = 'n"(?:vo_test_ui_|w_test_|test_beep_|test_env_|test_foliage_|test_grouping_|test_occlusion_|test_palmtree|test_sound_3d_)[A-Za-z0-9_]*"'
    $deadWwiseHits = 0
    foreach ($rf in $redsFiles) {
        $rRaw = Get-Content -LiteralPath $rf.FullName -Raw -Encoding UTF8
        foreach ($m in [regex]::Matches($rRaw, $deadWwiseRegex)) {
            Add-Failure "Check 2 ($($rf.Name)): forbidden retired dead-Wwise event $($m.Value) (use Audioware audios.yml IDs instead)."
            $deadWwiseHits += 1
        }
    }
    if ($deadWwiseHits -eq 0) {
        Write-Pass 'Dead-Wwise event ban verified (zero retired vo_test_ui_*/w_test_*/test_beep_* events in REDscript).'
    }

    $missingAudioClips = 0
    if ($ManifestClipIds.Count -ne 43) {
        Add-Failure "Check 2: expected 43 canonical clip IDs from audios.yml, found $($ManifestClipIds.Count)."
    } else {
        foreach ($cid in $ManifestClipIds) {
            $clipPat = '(?:"' + [regex]::Escape($cid) + '"|\b(?:Edgerunners2078_VO_|fv_|cb_)' + [regex]::Escape($cid) + '\b)'
            if ($allRedsRaw -notmatch $clipPat) {
                Add-Failure "Check 2: audios.yml clip '$cid' is not referenced in r6/scripts/Edgerunners2078/*.reds."
                $missingAudioClips += 1
            }
        }
        if ($missingAudioClips -eq 0) {
            Write-Pass "REDscript <-> audios.yml 43-clip parity verified (43/43 clips matched)."
        }
    }

    # Manifest & packed archive checks (Loc + Journal only; .bnk/.wem archives retired)
    if (-not (Test-Path -LiteralPath $XlManifest)) {
        Add-Failure "Missing ArchiveXL manifest at '$XlManifest'."
    } else {
        $xlRaw = Get-Content -LiteralPath $XlManifest -Raw -Encoding UTF8
        if ($xlRaw -match 'onscreens_voice\.json') {
            Add-Failure 'edgerunners2078.xl still references retired onscreens_voice.json.'
        } elseif ($xlRaw -notmatch [regex]::Escape('edgerunners2078\localization\en-us\onscreens.json') -or
                  $xlRaw -notmatch [regex]::Escape('edgerunners2078\journal\edgerunners2078.journal')) {
            Add-Failure 'edgerunners2078.xl does not reference onscreens.json and edgerunners2078.journal.'
        } else {
            Write-Pass 'edgerunners2078.xl depot paths verified (onscreens.json, edgerunners2078.journal; onscreens_voice.json retired).'
        }
    }
    foreach ($arch in @($LocArchive, $JournalArchive)) {
        if (-not (Test-Path -LiteralPath $arch) -or (Get-Item -LiteralPath $arch).Length -le 0) {
            Add-Failure "Missing or empty packed archive: '$arch'."
        }
    }
    $retiredArchives = @(
        Get-ChildItem -LiteralPath $ArchiveModDir -Filter 'Edgerunners2078_Audio.archive' -File -ErrorAction SilentlyContinue
        Get-ChildItem -LiteralPath $ArchiveModDir -Filter 'Edgerunners2078_Voices_*.archive' -File -ErrorAction SilentlyContinue
    )
    if ($retiredArchives.Count -gt 0) {
        Add-Failure "Retired Wwise audio/voice archives still present in archive/pc/mod/: $($retiredArchives.Name -join ', ')"
    }
    $optVoiceDir = Join-Path $RepoRoot 'optional_voice_packs'
    if ([System.IO.Directory]::Exists($optVoiceDir)) {
        $retiredOpt = @(Get-ChildItem -LiteralPath $optVoiceDir -Filter 'Edgerunners2078_Voices_*.archive' -File -ErrorAction SilentlyContinue)
        if ($retiredOpt.Count -gt 0) {
            Add-Failure "Retired voice archives still present in optional_voice_packs/: $($retiredOpt.Name -join ', ')"
        }
    }
    $looseModJsons = @(Get-ChildItem -LiteralPath $ArchiveModDir -Filter '*.json' -File -ErrorAction SilentlyContinue)
    if ($looseModJsons.Count -gt 0) {
        Add-Failure "Loose .json files found in archive/pc/mod/: $($looseModJsons.Name -join ', ')"
    } elseif ((Test-Path -LiteralPath $LocArchive) -and (Test-Path -LiteralPath $JournalArchive) -and $retiredArchives.Count -eq 0) {
        Write-Pass 'Packed Loc/Journal archives exist, zero retired .bnk/.wem archives, and archive/pc/mod/ has zero loose .json files.'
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

    # Dev-only CET 1.39 harness presence & co-install isolation check
    $cetInit = Join-Path $RepoRoot 'tools\cet_dev_harness\init.lua'
    $cetScenarios = Join-Path $RepoRoot 'tools\cet_dev_harness\scenarios.lua'
    $cetScenariosDir = Join-Path $RepoRoot 'tools\cet_dev_harness\scenarios'
    if (-not (Test-Path -LiteralPath $cetInit) -or -not (Test-Path -LiteralPath $cetScenarios)) {
        Add-Failure 'Missing tools/cet_dev_harness/init.lua or scenarios.lua.'
    } else {
        $cetFiles = New-Object System.Collections.Generic.List[string]
        $cetFiles.Add($cetInit) | Out-Null
        $cetFiles.Add($cetScenarios) | Out-Null
        $shardedLuaFiles = @()
        if ([System.IO.Directory]::Exists($cetScenariosDir)) {
            $shardedLuaFiles = @(Get-ChildItem -LiteralPath $cetScenariosDir -Filter '*.lua' -File | Sort-Object Name)
            foreach ($sf in $shardedLuaFiles) {
                $cetFiles.Add($sf.FullName) | Out-Null
            }
        }
        $cetBad = 0
        $isSharded = ($shardedLuaFiles.Count -gt 0)
        foreach ($cf in $cetFiles) {
            $cRaw = Get-Content -LiteralPath $cf -Raw -Encoding UTF8
            $cLeaf = $cf.Substring($RepoRoot.Length + 1)
            if ($isSharded) {
                if ($cRaw -match 'Edgerunners2076_VO_pack_id') {
                    Add-Failure "CET harness ($cLeaf) contains forbidden Edgerunners2076_VO_pack_id hard dependency."
                    $cetBad += 1
                }
                foreach ($line in ($cRaw -split "`r?`n")) {
                    if ($line -match '^\s*--') { continue }
                    if ($line -match 'Edgerunners2076' -and $line -notmatch 'ScriptableSystemsContainer|GetSystem|coinstall|co_install|cb2076') {
                        Add-Failure "CET harness ($cLeaf) contains non-probe Edgerunners2076 reference: $($line.Trim())"
                        $cetBad += 1
                    }
                }
            } else {
                if ($cRaw -match 'Edgerunners2076(?!_VO_pack_id)') {
                    Add-Failure "CET harness ($cLeaf) contains forbidden Edgerunners2076 reference."
                    $cetBad += 1
                }
            }
        }
        if ($cetBad -eq 0) {
            Write-Pass "CET 1.39 dev harness checked ($($cetFiles.Count) file(s), sharded=$isSharded)."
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
            } finally {
                $env:DOTNET_ROOT = $prevDotnet
            }
        }
    }
} finally {
    Remove-DirWithRetry -Path $TempRoot
}

Write-Host "`n=== Verification Summary ==="
Write-Host "Failures: $($Failures.Count) | Warnings: $($Warnings.Count)"
if ($Failures.Count -gt 0) {
    exit 1
}
exit 0

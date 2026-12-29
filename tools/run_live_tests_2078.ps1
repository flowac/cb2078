<#
.SYNOPSIS
    cp_lock.ps1-integrated Live GITL Test Runner for Edgerunners 2078 (Patch 2.51).
    Implements global active_save_journal.json (schemaVersion 1), managed_game.json
    (Win32 FILETIME ticks), File-RPC v2, log/crash diffing, DPI-aware screenshots,
    and a 100% offline -SelfTest suite.
#>

[CmdletBinding()]
param(
    [switch]$Attach,
    [switch]$LaunchGame,
    [switch]$WarmServe,
    [switch]$WarmSend,
    [switch]$ReloadSave,
    [switch]$WarmStatus,
    [switch]$StopWarm,
    [int]$IdleTimeoutSec = 600,
    [switch]$DeployMod,
    [switch]$SelfTest,
    [switch]$AllowDestructive,
    [switch]$ExitAfterRun,
    [string]$SaveFixture = '',
    [ValidateSet('smoke', 'step3', 'step4', 'voice', 'all', 'gameplay', 'full', 'freeroam')]
    [string]$Suite = 'smoke',
    [ValidateSet('FrenchVanilla', 'Chatterbox', 'None')]
    [string]$VoicePackMode = 'FrenchVanilla',
    [string[]]$Scenarios = @(),
    [string]$CetModName = 'Edgerunners2078Dev',
    [string]$GameDir = 'C:\Program Files (x86)\Steam\steamapps\common\Cyberpunk 2077',
    [int]$TimeoutSec = 120,
    [int]$HangThresholdSec = 45,
    [int]$MaxRunSeconds = 540,
    [int]$KeepBackupZips = 8
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$RepoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$CpGitlCommonModule = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..\..\cp-devkit\tools\CpGitlCommon.psm1'))
if (-not [System.IO.File]::Exists($CpGitlCommonModule)) {
    throw "Missing shared CpGitlCommon module: '$CpGitlCommonModule'."
}
Import-Module $CpGitlCommonModule -DisableNameChecking -ErrorAction Stop
$BrokerPaths = Resolve-CpBrokerPaths
$BrokerRoot = $BrokerPaths.BrokerRoot
$BrokerStateDir = $BrokerPaths.StateDir
$ManagedGamePath = $BrokerPaths.ManagedGamePath
$HumanActivityPath = $BrokerPaths.HumanActivityPath
$LastManagedExitPath = $BrokerPaths.LastManagedExitPath
$SaveJournalPath = $BrokerPaths.ActiveJournalPath
$SaveBackupsDir = $BrokerPaths.BackupsDir
$SavedGamesDir = Join-Path (Join-Path (Join-Path $env:USERPROFILE 'Saved Games') 'CD Projekt Red') 'Cyberpunk 2077'
$ResultsBaseDir = Join-Path $RepoRoot 'tools\test_results'
$RunId = "{0}_{1}" -f ([DateTime]::UtcNow.ToString('yyyyMMdd_HHmmss')), ([Guid]::NewGuid().ToString('N').Substring(0, 8))

Add-Type -AssemblyName System.Windows.Forms -ErrorAction SilentlyContinue

function Invoke-GitlKeyPulse {
    param(
        [IntPtr]$Hwnd,
        [string]$KeyName,
        [int]$Count = 1
    )
    if ($Hwnd -eq [IntPtr]::Zero) { return $false }
    $k = $KeyName.ToLowerInvariant()
    $vk = [uint16]0
    $scan = [uint16]0
    $ext = $false
    switch ($k) {
        'space'  { $vk = 0x20; $scan = 0x39; $ext = $false }
        'f'      { $vk = 0x46; $scan = 0x21; $ext = $false }
        'down'   { $vk = 0x28; $scan = 0x50; $ext = $true  }
        'up'     { $vk = 0x26; $scan = 0x48; $ext = $true  }
        'enter'  { $vk = 0x0D; $scan = 0x1C; $ext = $false }
        'escape' { $vk = 0x1B; $scan = 0x01; $ext = $false }
        'e'      { $vk = 0x45; $scan = 0x12; $ext = $false }
        'r'      { $vk = 0x52; $scan = 0x13; $ext = $false }
        'f5'     { $vk = 0x74; $scan = 0x3F; $ext = $false }
        default  { return $false }
    }
    $n = [Math]::Max(1, [Math]::Min(10, $Count))
    for ($i = 0; $i -lt $n; $i++) {
        $ok = [CpGitlNativeV1]::SendKeyPulse($Hwnd, $vk, $scan, $ext, $true)
        if (-not $ok) { return $false }
        if ($i -lt ($n - 1)) {
            Start-Sleep -Milliseconds 90
        }
    }
    return $true
}

$script:LastSpacePulseUtc = [DateTime]::MinValue

function Invoke-AutoSkipSpaceIfNeeded {
    param(
        [string]$ModDir,
        [int]$TargetPid,
        [bool]$AllowLoadingSkipPulse = $false,
        [datetime]$BootStartUtc = [DateTime]::MinValue
    )
    $nowUtc = [DateTime]::UtcNow
    if (($nowUtc - $script:LastSpacePulseUtc).TotalSeconds -lt 1.5) { return }
    $readyPath = Join-Path $ModDir 'gitl_ready.json'
    $needsSpace = $false

    $rItem = Get-Item -LiteralPath $readyPath -ErrorAction SilentlyContinue
    if ($null -ne $rItem) {
        try {
            $raw = Get-Content -LiteralPath $readyPath -Raw -Encoding UTF8 -ErrorAction Stop
            if ([string]::IsNullOrWhiteSpace($raw)) { return }
            $st = $raw | ConvertFrom-Json
            $simAdvancing = ($null -ne $st.PSObject.Properties['simAdvancing'] -and [bool]$st.simAdvancing)
            $onMainMenu = ($null -ne $st.PSObject.Properties['onMainMenu'] -and [bool]$st.onMainMenu)
            if ($simAdvancing -or $onMainMenu) { return }

            if ($null -ne $st.PSObject.Properties['inEngagement'] -and [bool]$st.inEngagement) { $needsSpace = $true }
            if ($null -ne $st.PSObject.Properties['inInitUser'] -and [bool]$st.inInitUser) { $needsSpace = $true }
            if ($null -ne $st.PSObject.Properties['loadingSkipReady'] -and [bool]$st.loadingSkipReady) { $needsSpace = $true }
            if ($null -ne $st.PSObject.Properties['inInitialLoading'] -and [bool]$st.inInitialLoading) { $needsSpace = $true }
            if (-not $needsSpace -and $AllowLoadingSkipPulse) {
                $isPreGame = ($null -ne $st.PSObject.Properties['isPreGame'] -and [bool]$st.isPreGame)
                if (-not $isPreGame) {
                    $needsSpace = $true
                } elseif ($BootStartUtc -ne [DateTime]::MinValue -and ($nowUtc - $BootStartUtc).TotalSeconds -ge 8.0) {
                    $needsSpace = $true
                }
            }
        } catch {
            return
        }
    } elseif ($AllowLoadingSkipPulse -and $BootStartUtc -ne [DateTime]::MinValue -and ($nowUtc - $BootStartUtc).TotalSeconds -ge 8.0) {
        $needsSpace = $true
    }

    if (-not $needsSpace) { return }
    $proc = Get-Process -Id $TargetPid -ErrorAction SilentlyContinue
    if ($null -ne $proc -and $proc.MainWindowHandle -ne [IntPtr]::Zero) {
        $script:LastSpacePulseUtc = $nowUtc
        $null = Send-CpSpacePulse -Hwnd $proc.MainWindowHandle -TryActivate $true
    }
}

# ---------------------------------------------------------------------------
# Atomic File & Path Helpers
# ---------------------------------------------------------------------------

function Write-TextAtomic {
    param([string]$Path, [string]$Content)
    $dir = [System.IO.Path]::GetDirectoryName($Path)
    if (-not [System.IO.Directory]::Exists($dir)) {
        [System.IO.Directory]::CreateDirectory($dir) | Out-Null
    }
    $tmp = "{0}.tmp.{1}.{2}" -f $Path, $PID, ([Guid]::NewGuid().ToString('N').Substring(0, 8))
    $utf8NoBom = New-Object System.Text.UTF8Encoding($false)
    [System.IO.File]::WriteAllText($tmp, $Content, $utf8NoBom)
    try {
        if ([System.IO.File]::Exists($Path)) {
            [System.IO.File]::Replace($tmp, $Path, [NullString]::Value)
        } else {
            [System.IO.File]::Move($tmp, $Path)
        }
    } finally {
        if ([System.IO.File]::Exists($tmp)) {
            try { [System.IO.File]::Delete($tmp) } catch {}
        }
    }
}

function Normalize-DirPath {
    param([string]$Path)
    if ([string]::IsNullOrWhiteSpace($Path)) { return '' }
    return [System.IO.Path]::GetFullPath($Path).TrimEnd('\', '/')
}

function Get-StringSha256 {
    param([string]$Text)
    $sha = [System.Security.Cryptography.SHA256]::Create()
    try {
        $bytes = [System.Text.Encoding]::UTF8.GetBytes($Text)
        $hash = $sha.ComputeHash($bytes)
        return ([System.BitConverter]::ToString($hash)).Replace('-', '').ToUpperInvariant()
    } finally {
        $sha.Dispose()
    }
}

# ---------------------------------------------------------------------------
# Managed Game Record (Win32 FILETIME ticks contract with cp_lock.ps1)
# ---------------------------------------------------------------------------

function Get-ProcessFileTimeTicks {
    param([System.Diagnostics.Process]$Process)
    if ($null -eq $Process) { return [long]0 }
    $nativeTicks = Get-CpProcessCreationTicks -TargetPid $Process.Id
    if ($nativeTicks -gt 0) { return [long]$nativeTicks }
    return [long]$Process.StartTime.ToUniversalTime().ToFileTimeUtc()
}

$script:LastManagedHeartbeatUtc2078 = [DateTime]::MinValue

function Invoke-MaybeManagedGameHeartbeat2078 {
    param(
        [int]$GamePid,
        [long]$StartTicks,
        [string]$ExePath,
        [string]$CurrentRunId
    )
    if ($GamePid -le 0 -or $StartTicks -le 0) { return }
    $now = [DateTime]::UtcNow
    if (($now - $script:LastManagedHeartbeatUtc2078).TotalSeconds -lt 5.0) { return }
    $script:LastManagedHeartbeatUtc2078 = $now
    try {
        Update-CpManagedGameHeartbeat -RecordPath $ManagedGamePath -GamePid $GamePid -StartFileTimeTicks $StartTicks -ExePath $ExePath -RunId $CurrentRunId
    } catch {}
}

function Write-ManagedGameRecord {
    param(
        [string]$RecordPath,
        [int]$GamePid,
        [long]$StartFileTimeTicks,
        [string]$ExePath,
        [string]$CurrentRunId
    )
    Write-CpManagedGameRecord -RecordPath $RecordPath -GamePid $GamePid -StartFileTimeTicks $StartFileTimeTicks -ExePath $ExePath -RunId $CurrentRunId
}

function Stop-ManagedCyberpunkProcess {
    param(
        [int]$ExpectedPid,
        [long]$ExpectedFileTimeTicks,
        [string]$RecordPath
    )
    Stop-CpManagedCyberpunkProcess -ExpectedPid $ExpectedPid -ExpectedFileTimeTicks $ExpectedFileTimeTicks -RecordPath $RecordPath
    return $true
}

# ---------------------------------------------------------------------------
# CET Harness Mod Directory Resolution
# ---------------------------------------------------------------------------

function Resolve-CetHarnessModDir {
    param([string]$CetModsRoot, [string]$PreferredModName = 'Edgerunners2078Dev')
    if (-not (Test-Path -LiteralPath $CetModsRoot)) {
        throw "CET mods directory not found: '$CetModsRoot'."
    }
    $preferred = Join-Path $CetModsRoot $PreferredModName
    if (Test-Path -LiteralPath (Join-Path $preferred 'init.lua')) {
        $raw = Get-Content -LiteralPath (Join-Path $preferred 'init.lua') -Raw -Encoding UTF8
        if ($raw -match 'Edgerunners2078StateSystem') {
            return $preferred
        }
    }
    $found = New-Object System.Collections.Generic.List[string]
    foreach ($d in @(Get-ChildItem -LiteralPath $CetModsRoot -Directory -ErrorAction SilentlyContinue)) {
        $initPath = Join-Path $d.FullName 'init.lua'
        if (Test-Path -LiteralPath $initPath) {
            $raw = Get-Content -LiteralPath $initPath -Raw -Encoding UTF8
            if ($raw -match 'Edgerunners2078StateSystem') {
                $found.Add($d.FullName) | Out-Null
            }
        }
    }
    if ($found.Count -eq 1) {
        return $found[0]
    }
    if ($found.Count -eq 0) {
        throw "No Edgerunners2078 CET harness found under '$CetModsRoot'."
    }
    throw "Multiple Edgerunners2078 CET harnesses found under '$CetModsRoot': $($found -join ', ')"
}

# ---------------------------------------------------------------------------
# Global Save Journal (schemaVersion 1, zip-slip check, extract-before-delete)
# ---------------------------------------------------------------------------

function Test-ZipSlipSafe {
    param([string]$ZipPath, [string]$ExtractRoot)
    $normRoot = (Normalize-DirPath $ExtractRoot) + [System.IO.Path]::DirectorySeparatorChar
    $zip = [System.IO.Compression.ZipFile]::OpenRead($ZipPath)
    try {
        foreach ($entry in $zip.Entries) {
            $dest = [System.IO.Path]::GetFullPath((Join-Path $ExtractRoot $entry.FullName))
            if (-not $dest.StartsWith($normRoot, [StringComparison]::OrdinalIgnoreCase)) {
                return $false
            }
        }
        return $true
    } finally {
        $zip.Dispose()
    }
}

function Invoke-PruneSaveBackups {
    param(
        [string]$BackupsDir,
        [string]$JournalPath = '',
        [int]$KeepCount = 8
    )
    if ($KeepCount -lt 0) { $KeepCount = 0 }
    return (Invoke-CpPruneSaveBackups -BackupsDir $BackupsDir -JournalPath $JournalPath -KeepLatest $KeepCount)
}

function Get-SaveDirNewestWriteUtcTicks {
    param([string]$DirPath)
    if ([string]::IsNullOrWhiteSpace($DirPath) -or -not (Test-Path -LiteralPath $DirPath)) { return [long]0 }
    $newest = [long]0
    try {
        foreach ($f in [System.IO.Directory]::GetFiles($DirPath, '*', [System.IO.SearchOption]::AllDirectories)) {
            try {
                $t = [System.IO.File]::GetLastWriteTimeUtc($f).Ticks
                if ($t -gt $newest) { $newest = $t }
            } catch {}
        }
    } catch {}
    if ($newest -le 0) {
        try { $newest = [System.IO.Directory]::GetLastWriteTimeUtc($DirPath).Ticks } catch {}
    }
    return $newest
}

function Write-LastManagedExitRecord {
    param(
        [string]$RecordPath = $LastManagedExitPath,
        [int]$GamePid = 0,
        [long]$StartFileTimeTicks = 0,
        [string]$CurrentRunId = '',
        [long]$ExitUtcTicks = 0,
        [long]$SavesSettledUtcTicks = 0
    )
    Write-CpLastManagedExit -RecordPath $RecordPath -GamePid $GamePid -StartFileTimeTicks $StartFileTimeTicks -RunId $CurrentRunId -ExitUtcTicks $ExitUtcTicks -SavesSettledUtcTicks $SavesSettledUtcTicks
}

function Invoke-SaveJournalRecovery {
    param(
        [string]$JournalPath,
        [string]$ExpectedSavedGamesDir,
        [bool]$GameIsRunning = $false,
        [string]$BackupsDir = '',
        [int]$KeepCount = -1,
        [bool]$WitnessedManagedCleanup = $false,
        [string]$StateDir = $BrokerStateDir
    )
    $effectiveKeep = if ($KeepCount -ge 0) { $KeepCount } else { $KeepBackupZips }
    $res = Invoke-CpSaveJournalRecovery `
        -JournalPath $JournalPath `
        -ExpectedSavedGamesDir $ExpectedSavedGamesDir `
        -BrokerStateDir $StateDir `
        -GameIsRunning $GameIsRunning `
        -WitnessedManagedCleanup $WitnessedManagedCleanup `
        -ThrowOnGameRunning `
        -BackupsDir $BackupsDir `
        -KeepBackupZips $effectiveKeep
    return [bool]$res.Recovered
}

function Stage-DisposableSaveFixture {
    param(
        [string]$FixtureDir,
        [string]$TargetSavedGamesDir,
        [string]$JournalPath,
        [string]$BackupsDir,
        [string]$CurrentRunId
    )
    if ([System.IO.File]::Exists($JournalPath)) {
        throw "Active save journal already exists at '$JournalPath'. Recover before staging."
    }
    if (-not (Test-Path -LiteralPath (Join-Path $FixtureDir 'metadata.9.json'))) {
        throw "Save fixture missing metadata.9.json: '$FixtureDir'"
    }
    $normSaves = Normalize-DirPath $TargetSavedGamesDir
    $slotName = ''
    for ($n = 900; $n -le 999; $n++) {
        $cand = "ManualSave-$n"
        if (-not (Test-Path -LiteralPath (Join-Path $normSaves $cand))) {
            $slotName = $cand
            break
        }
    }
    if ([string]::IsNullOrEmpty($slotName)) {
        throw 'No free ManualSave-900..999 slot available.'
    }
    $slotDir = Join-Path $normSaves $slotName

    $volatileRegex = '^(AutoSave|QuickSave|PointOfNoReturnSave|EndGameSave)-\d+$'
    $volatileDirs = @(Get-ChildItem -LiteralPath $normSaves -Directory -ErrorAction SilentlyContinue | Where-Object { $_.Name -match $volatileRegex })
    $preExistingNames = @($volatileDirs | ForEach-Object { $_.Name })
    $backupZipPath = ''

    if ($volatileDirs.Count -gt 0) {
        if (-not (Test-Path -LiteralPath $BackupsDir)) {
            New-Item -ItemType Directory -Path $BackupsDir -Force | Out-Null
        }
        $backupZipPath = Join-Path $BackupsDir "$CurrentRunId.zip"
        $tmpStage = Join-Path $env:TEMP ("cb2078_bak_{0}_{1}" -f $PID, ([Guid]::NewGuid().ToString('N').Substring(0, 8)))
        New-Item -ItemType Directory -Path $tmpStage -Force | Out-Null
        try {
            foreach ($vd in $volatileDirs) {
                Copy-Item -LiteralPath $vd.FullName -Destination (Join-Path $tmpStage $vd.Name) -Recurse -Force
            }
            [System.IO.Compression.ZipFile]::CreateFromDirectory($tmpStage, $backupZipPath)
        } finally {
            Remove-Item -LiteralPath $tmpStage -Recurse -Force -ErrorAction SilentlyContinue
        }
    }

    $runStartTicks = [DateTime]::UtcNow.Ticks
    $effMaxRunSec = 900
    $envMaxSec = 0
    if (-not [string]::IsNullOrWhiteSpace($env:CP_LOCK_MAX_RUN_SECONDS) -and [int]::TryParse($env:CP_LOCK_MAX_RUN_SECONDS, [ref]$envMaxSec) -and $envMaxSec -gt 0) {
        $effMaxRunSec = $envMaxSec
    } elseif ($MaxRunSeconds -gt 0) {
        $effMaxRunSec = $MaxRunSeconds
    }
    $runMaxEndTicks = $runStartTicks + ([long]($effMaxRunSec + 120) * 10000000L)

    $journalObj = [ordered]@{
        schemaVersion            = 1
        runId                    = $CurrentRunId
        savedGamesDir            = $normSaves
        stagedSlotName           = $slotName
        stagedSlotDir            = $slotDir
        preExistingVolatileSaves = @($preExistingNames)
        backupZipPath            = $backupZipPath
        runStartUtcTicks         = $runStartTicks
        runMaxEndUtcTicks        = $runMaxEndTicks
    }
    Write-TextAtomic -Path $JournalPath -Content ($journalObj | ConvertTo-Json -Depth 6)

    New-Item -ItemType Directory -Path $slotDir -Force | Out-Null
    foreach ($fName in @('metadata.9.json', 'sav.dat', 'screenshot.png')) {
        $srcF = Join-Path $FixtureDir $fName
        if (Test-Path -LiteralPath $srcF) {
            Copy-Item -LiteralPath $srcF -Destination (Join-Path $slotDir $fName) -Force
        }
    }
    return $slotName
}

# ---------------------------------------------------------------------------
# Log Baseline-Diff (First-Line Hash + Truncation Reset) & Crash Forensics
# ---------------------------------------------------------------------------

function Get-LogBaseline {
    param([string[]]$LogPaths)
    $snap = @{}
    foreach ($p in $LogPaths) {
        if (Test-Path -LiteralPath $p) {
            $fi = Get-Item -LiteralPath $p
            $firstLine = ''
            $sr = [System.IO.StreamReader]::new($p, [System.Text.Encoding]::UTF8, $true)
            try {
                $fl = $sr.ReadLine()
                if ($null -ne $fl) { $firstLine = $fl }
            } finally {
                $sr.Dispose()
            }
            $snap[$p] = @{
                Length        = [long]$fi.Length
                FirstLineHash = (Get-StringSha256 $firstLine)
            }
        } else {
            $snap[$p] = @{
                Length        = [long]0
                FirstLineHash = ''
            }
        }
    }
    return $snap
}

function Get-LogNewLines {
    param([hashtable]$Baseline, [string[]]$LogPaths)
    $out = @{}
    foreach ($p in $LogPaths) {
        if (-not (Test-Path -LiteralPath $p)) {
            $out[$p] = @()
            continue
        }
        $fi = Get-Item -LiteralPath $p
        $prevLen = [long]0
        $prevHash = ''
        if ($Baseline.ContainsKey($p)) {
            $prevLen = [long]$Baseline[$p].Length
            $prevHash = [string]$Baseline[$p].FirstLineHash
        }
        $fs = [System.IO.File]::Open($p, [System.IO.FileMode]::Open, [System.IO.FileAccess]::Read, [System.IO.FileShare]::ReadWrite)
        try {
            $srCheck = New-Object System.IO.StreamReader($fs, [System.Text.Encoding]::UTF8, $true, 1024, $true)
            $curFirst = $srCheck.ReadLine()
            if ($null -eq $curFirst) { $curFirst = '' }
            $curHash = Get-StringSha256 $curFirst

            $startOffset = $prevLen
            if ($fi.Length -lt $prevLen -or ($prevHash -ne '' -and $curHash -ne $prevHash)) {
                $startOffset = [long]0
            }
            $fs.Seek($startOffset, [System.IO.SeekOrigin]::Begin) | Out-Null
            $sr = New-Object System.IO.StreamReader($fs, [System.Text.Encoding]::UTF8, $true)
            $delta = $sr.ReadToEnd()
            if ([string]::IsNullOrEmpty($delta)) {
                $out[$p] = @()
            } else {
                $out[$p] = @($delta -split "`r?`n" | Where-Object { $_ -ne '' })
            }
        } finally {
            $fs.Dispose()
        }
    }
    return $out
}

# ---------------------------------------------------------------------------
# Interior-Aware 12x12 Near-Black / Loading-Bar Detector & Process Hang Check
# ---------------------------------------------------------------------------

function Get-BitmapInteriorLitRatio {
    param([System.Drawing.Bitmap]$Bitmap)
    if ($null -eq $Bitmap -or $Bitmap.Width -le 0 -or $Bitmap.Height -le 0) {
        return 0.0
    }
    $xStart = [int][Math]::Floor($Bitmap.Width * 0.15)
    $xEnd = [int][Math]::Floor($Bitmap.Width * 0.80)
    $yStart = [int][Math]::Floor($Bitmap.Height * 0.15)
    $yEnd = [int][Math]::Floor($Bitmap.Height * 0.85)
    $spanX = [Math]::Max(1, $xEnd - $xStart)
    $spanY = [Math]::Max(1, $yEnd - $yStart)

    $grid = 12
    $lit = 0
    $total = $grid * $grid
    for ($gy = 0; $gy -lt $grid; $gy++) {
        $py = [Math]::Min($Bitmap.Height - 1, $yStart + [int]((($gy + 0.5) * $spanY) / $grid))
        for ($gx = 0; $gx -lt $grid; $gx++) {
            $px = [Math]::Min($Bitmap.Width - 1, $xStart + [int]((($gx + 0.5) * $spanX) / $grid))
            $c = $Bitmap.GetPixel($px, $py)
            if ($c.R -ge 12 -or $c.G -ge 12 -or $c.B -ge 12) {
                $lit += 1
            }
        }
    }
    return ([double]$lit / [double]$total)
}

function Test-BitmapIsNearBlack {
    param([System.Drawing.Bitmap]$Bitmap)
    if ($null -eq $Bitmap -or $Bitmap.Width -le 0 -or $Bitmap.Height -le 0) {
        return $true
    }
    $litRatio = Get-BitmapInteriorLitRatio -Bitmap $Bitmap
    return ($litRatio -lt 0.15)
}

function Capture-ScreenPng {
    param(
        [string]$OutPath,
        [IntPtr]$TargetHwnd = [IntPtr]::Zero
    )
    $null = [CpGitlNativeV1]::SetProcessDPIAware()
    if ($TargetHwnd -ne [IntPtr]::Zero) {
        $null = Invoke-CpForceForegroundWindow -Hwnd $TargetHwnd
    }

    $screenBounds = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds
    $capX = $screenBounds.X
    $capY = $screenBounds.Y
    $capW = $screenBounds.Width
    $capH = $screenBounds.Height

    if ($TargetHwnd -ne [IntPtr]::Zero) {
        $wx = 0; $wy = 0; $ww = 0; $wh = 0
        if ([CpGitlNativeV1]::TryGetWindowBounds($TargetHwnd, [ref]$wx, [ref]$wy, [ref]$ww, [ref]$wh)) {
            $virt = [System.Windows.Forms.SystemInformation]::VirtualScreen
            $left = [Math]::Max($virt.Left, $wx)
            $top = [Math]::Max($virt.Top, $wy)
            $right = [Math]::Min($virt.Right, $wx + $ww)
            $bottom = [Math]::Min($virt.Bottom, $wy + $wh)
            if (($right - $left) -ge 100 -and ($bottom - $top) -ge 100) {
                $capX = $left
                $capY = $top
                $capW = $right - $left
                $capH = $bottom - $top
            }
        }
    }

    $litRatio = 0.0
    $isBlack = $true
    for ($attempt = 1; $attempt -le 2; $attempt++) {
        $bmp = New-Object System.Drawing.Bitmap($capW, $capH)
        try {
            $g = [System.Drawing.Graphics]::FromImage($bmp)
            try {
                $g.CopyFromScreen($capX, $capY, 0, 0, (New-Object System.Drawing.Size($capW, $capH)))
            } finally {
                $g.Dispose()
            }
            $litRatio = Get-BitmapInteriorLitRatio -Bitmap $bmp
            $isBlack = ($litRatio -lt 0.15)
            $bmp.Save($OutPath, [System.Drawing.Imaging.ImageFormat]::Png)
            if (-not $isBlack -or $attempt -eq 2) {
                break
            }
        } finally {
            $bmp.Dispose()
        }
        Start-Sleep -Milliseconds 200
    }
    return [ordered]@{
        ok = (-not $isBlack)
        interiorLitPct = [Math]::Round($litRatio * 100.0, 1)
    }
}

function Test-RunDeadlineExceeded {
    param(
        [datetime]$StartUtc,
        [int]$MaxSec,
        [datetime]$NowUtc = [DateTime]::UtcNow
    )
    if ($MaxSec -le 0) { return $false }
    return (($NowUtc - $StartUtc).TotalSeconds -ge $MaxSec)
}

function Test-ProcessHangState {
    param(
        [bool]$ProcessResponding,
        [datetime]$ReadyFileLastWriteUtc,
        [datetime]$NowUtc,
        [int]$ThresholdSec
    )
    if ($ReadyFileLastWriteUtc.Year -lt 2020) {
        return $false
    }
    $ageSec = ($NowUtc - $ReadyFileLastWriteUtc).TotalSeconds
    if (-not $ProcessResponding -and $ageSec -ge $ThresholdSec) {
        return $true
    }
    if ($ageSec -ge ($ThresholdSec * 2)) {
        return $true
    }
    return $false
}

function Assert-DestructiveAllowed {
    param([string]$ScenarioName, [bool]$AllowFlag)
    $destructiveList = @('full_reset_wipe', 'destructive_state_fuzz')
    if (($destructiveList -contains $ScenarioName) -and -not $AllowFlag) {
        throw "Scenario '$ScenarioName' is destructive and requires -AllowDestructive."
    }
}

function Set-VoicePackModeInGameDir {
    param(
        [string]$TargetGameDir,
        [string]$SourceRepoRoot,
        [ValidateSet('FrenchVanilla', 'Chatterbox', 'None')]
        [string]$Mode
    )
    $dstArchiveDir = Join-Path $TargetGameDir 'archive\pc\mod'
    if (-not [System.IO.Directory]::Exists($dstArchiveDir)) {
        [System.IO.Directory]::CreateDirectory($dstArchiveDir) | Out-Null
    }
    # Strictly remove ONLY Edgerunners2078_Voices_*.archive (never touch 2076/2079)
    foreach ($vf in @(Get-ChildItem -LiteralPath $dstArchiveDir -Filter 'Edgerunners2078_Voices_*.archive' -File -ErrorAction SilentlyContinue)) {
        [System.IO.File]::Delete($vf.FullName)
    }
    if ($Mode -eq 'Chatterbox') {
        $srcPack = Join-Path $SourceRepoRoot 'optional_voice_packs\Edgerunners2078_Voices_Chatterbox.archive'
        if (-not [System.IO.File]::Exists($srcPack)) {
            throw "Chatterbox voice pack not found: '$srcPack'"
        }
        [System.IO.File]::Copy($srcPack, (Join-Path $dstArchiveDir 'Edgerunners2078_Voices_Chatterbox.archive'), $true)
    } elseif ($Mode -eq 'FrenchVanilla') {
        $srcPack = Join-Path $SourceRepoRoot 'archive\pc\mod\Edgerunners2078_Voices_FrenchVanilla.archive'
        if (-not [System.IO.File]::Exists($srcPack)) {
            throw "FrenchVanilla voice pack not found: '$srcPack'"
        }
        [System.IO.File]::Copy($srcPack, (Join-Path $dstArchiveDir 'Edgerunners2078_Voices_FrenchVanilla.archive'), $true)
    }
}

function Resolve-SuiteScenarios {
    param([string]$SuiteName)
    $voiceSc = @(
        'voice_pack_parity'
    )
    $freeroamSc = @(
        'freeroam_organic_kickoff'
    )
    $gameplaySc = @(
        'voice_pack_parity',
        'gp1_act1_warmups_and_lucy_wait1',
        'gp2_act2_sms_prep_attitudes_and_safezone',
        'gp3_act3_konpeki_heist_real_triggers',
        'gp4_act4_motel_combat_time_and_kiwi',
        'gp5_edge_cases_weakking_precombat_and_reload',
        'gp6_untested_branches_and_idle_tick',
        'gp7_real_lethal_flatline'
    )
    $allSc = @(
        's0_q204_gate_and_boot',
        'step1_lucy_wait1_vik_wakeup',
        'step2_prep_and_lucy_wait2',
        'step3_branch2_flathead_penthouse_murder',
        'step3_branch1_king_dead_metal_detector',
        'step3_branch3_no_flathead_loud',
        'step4_notell_motel_and_traps',
        'step4_kiwi_alive_verdict_revoke_and_burnout',
        'step4_kiwi_dead_branch_complete'
    )
    if ($SuiteName -eq 'smoke') {
        return @('s0_q204_gate_and_boot', 'step1_lucy_wait1_vik_wakeup', 'step2_prep_and_lucy_wait2')
    } elseif ($SuiteName -eq 'step3') {
        return @('step3_branch2_flathead_penthouse_murder', 'step3_branch1_king_dead_metal_detector', 'step3_branch3_no_flathead_loud')
    } elseif ($SuiteName -eq 'step4') {
        return @('step4_notell_motel_and_traps', 'step4_kiwi_alive_verdict_revoke_and_burnout', 'step4_kiwi_dead_branch_complete')
    } elseif ($SuiteName -eq 'voice') {
        return $voiceSc
    } elseif ($SuiteName -eq 'freeroam') {
        return $freeroamSc
    } elseif ($SuiteName -eq 'all') {
        return $allSc
    } elseif ($SuiteName -eq 'gameplay') {
        return $gameplaySc
    } elseif ($SuiteName -eq 'full') {
        return @($allSc + $gameplaySc)
    }
    throw "Unknown -Suite '$SuiteName'. Valid suites: smoke, step3, step4, voice, freeroam, all, gameplay, full."
}

# ---------------------------------------------------------------------------
# Offline -SelfTest Suite (100% Isolated in %TEMP%; Zero GameDir/SavedGames Touch)
# ---------------------------------------------------------------------------

if ($SelfTest) {
    $stRoot = Join-Path $env:TEMP ("cb2078_gitl_selftest_{0}_{1}" -f $PID, ([Guid]::NewGuid().ToString('N').Substring(0, 8)))
    $passed = 0
    $failed = 0

    function Run-UnitTest {
        param([string]$Name, [scriptblock]$Body)
        try {
            & $Body
            Write-Host "[PASS] $Name" -ForegroundColor Green
            $script:passed += 1
        } catch {
            Write-Host "[FAIL] $Name -> $($_.Exception.Message)" -ForegroundColor Red
            $script:failed += 1
        }
    }

    try {
        New-Item -ItemType Directory -Path $stRoot -Force | Out-Null

        Run-UnitTest 'Resolve-CetHarnessModDir (0, 1, 2 matches)' {
            $mods0 = Join-Path $stRoot 'mods0'; New-Item -ItemType Directory -Path $mods0 | Out-Null
            $threw0 = $false
            try { $null = Resolve-CetHarnessModDir -CetModsRoot $mods0 } catch { $threw0 = $true }
            if (-not $threw0) { throw 'Expected throw for 0 matches' }

            $mods1 = Join-Path $stRoot 'mods1'; $m1 = Join-Path $mods1 'Custom2078'
            New-Item -ItemType Directory -Path $m1 -Force | Out-Null
            Write-TextAtomic -Path (Join-Path $m1 'init.lua') -Content 'Edgerunners2078StateSystem'
            $r1 = Resolve-CetHarnessModDir -CetModsRoot $mods1
            if ($r1 -ne $m1) { throw "Unexpected path: $r1" }

            $m2 = Join-Path $mods1 'Other2078'
            New-Item -ItemType Directory -Path $m2 -Force | Out-Null
            Write-TextAtomic -Path (Join-Path $m2 'init.lua') -Content 'Edgerunners2078StateSystem'
            $threw2 = $false
            try { $null = Resolve-CetHarnessModDir -CetModsRoot $mods1 } catch { $threw2 = $true }
            if (-not $threw2) { throw 'Expected throw for 2 ambiguous matches' }
        }

        Run-UnitTest 'Log baseline-diff + truncation reset' {
            $logF = Join-Path $stRoot 'test.log'
            Write-TextAtomic -Path $logF -Content "line1`nline2`n"
            $base = Get-LogBaseline -LogPaths @($logF)
            [System.IO.File]::AppendAllText($logF, "line3`n")
            $d1 = Get-LogNewLines -Baseline $base -LogPaths @($logF)
            if ($d1[$logF].Count -ne 1 -or $d1[$logF][0] -ne 'line3') { throw 'Append diff failed' }
            Write-TextAtomic -Path $logF -Content "rotated1`nrotated2`n"
            $d2 = Get-LogNewLines -Baseline $base -LogPaths @($logF)
            if ($d2[$logF].Count -ne 2 -or $d2[$logF][0] -ne 'rotated1') { throw 'Truncation reset failed' }
        }

        Run-UnitTest 'active_save_journal.json schemaVersion=1 + replay + alive-game refusal' {
            $fakeSaves = Join-Path $stRoot 'saves'
            $fakeAuto = Join-Path $fakeSaves 'AutoSave-0'
            $fakeFixture = Join-Path $stRoot 'fixture'
            $fakeBak = Join-Path $stRoot 'backups'
            $fakeJournal = Join-Path $stRoot 'active_save_journal.json'
            New-Item -ItemType Directory -Path $fakeAuto, $fakeFixture -Force | Out-Null
            Write-TextAtomic -Path (Join-Path $fakeAuto 'sav.dat') -Content 'orig_auto'
            Write-TextAtomic -Path (Join-Path $fakeFixture 'metadata.9.json') -Content '{"v":1}'
            Write-TextAtomic -Path (Join-Path $fakeFixture 'sav.dat') -Content 'fixture_sav'

            $slot = Stage-DisposableSaveFixture -FixtureDir $fakeFixture -TargetSavedGamesDir $fakeSaves -JournalPath $fakeJournal -BackupsDir $fakeBak -CurrentRunId 'st_run1'
            if ($slot -ne 'ManualSave-900') { throw "Expected ManualSave-900, got $slot" }

            # Alive-game refusal
            $refusedAlive = $false
            try { $null = Invoke-SaveJournalRecovery -JournalPath $fakeJournal -ExpectedSavedGamesDir $fakeSaves -GameIsRunning $true } catch { $refusedAlive = $true }
            if (-not $refusedAlive) { throw 'Expected refusal while game running' }

            # Simulate overwritten AutoSave-0 + new AutoSave-1
            Write-TextAtomic -Path (Join-Path $fakeAuto 'sav.dat') -Content 'mutated'
            $fakeAuto1 = Join-Path $fakeSaves 'AutoSave-1'; New-Item -ItemType Directory -Path $fakeAuto1 | Out-Null
            Write-TextAtomic -Path (Join-Path $fakeAuto1 'sav.dat') -Content 'new_auto'

            $okRec = Invoke-SaveJournalRecovery -JournalPath $fakeJournal -ExpectedSavedGamesDir $fakeSaves -GameIsRunning $false -BackupsDir $fakeBak
            if (-not $okRec) { throw 'Recovery returned false' }
            if (Test-Path -LiteralPath (Join-Path $fakeSaves 'ManualSave-900')) { throw 'Staged slot not removed' }
            if (Test-Path -LiteralPath $fakeAuto1) { throw 'New AutoSave-1 not removed' }
            $restoredText = Get-Content -LiteralPath (Join-Path $fakeAuto 'sav.dat') -Raw
            if ($restoredText -ne 'orig_auto') { throw "AutoSave-0 not restored: $restoredText" }
        }

        Run-UnitTest 'Invoke-PruneSaveBackups rotation, active-journal protection & recovery hook' {
            # 1. Missing or blank dir is a non-fatal no-op
            $delMissing = Invoke-PruneSaveBackups -BackupsDir (Join-Path $stRoot 'does_not_exist') -KeepCount 3
            if ($delMissing -ne 0) { throw "Expected 0 deleted for missing dir, got $delMissing" }
            $delBlank = Invoke-PruneSaveBackups -BackupsDir '' -KeepCount 3
            if ($delBlank -ne 0) { throw "Expected 0 deleted for blank dir, got $delBlank" }

            # 2. Deterministic newest-N retention + non-recursive scope
            $bakDir = Join-Path $stRoot 'prune_baks'
            $nestedDir = Join-Path $bakDir 'nested'
            New-Item -ItemType Directory -Path $nestedDir -Force | Out-Null
            $nestedZip = Join-Path $nestedDir 'nested_keep.zip'
            Write-TextAtomic -Path $nestedZip -Content 'nested'

            $baseTime = [DateTime]::UtcNow.AddMinutes(-20)
            for ($idx = 1; $idx -le 6; $idx++) {
                $zp = Join-Path $bakDir ("bak_{0:D2}.zip" -f $idx)
                Write-TextAtomic -Path $zp -Content ("zip_$idx")
                [System.IO.File]::SetLastWriteTimeUtc($zp, $baseTime.AddMinutes($idx))
            }

            # 3. Active journal protects oldest zip even when older than KeepCount
            $protJournal = Join-Path $stRoot 'prune_active_journal.json'
            $oldestZip = Join-Path $bakDir 'bak_01.zip'
            Write-TextAtomic -Path $protJournal -Content (([ordered]@{ schemaVersion = 1; backupZipPath = $oldestZip }) | ConvertTo-Json)

            $delProt = Invoke-PruneSaveBackups -BackupsDir $bakDir -JournalPath $protJournal -KeepCount 2
            if ($delProt -ne 3) { throw "Expected 3 deleted (6 - 2 newest - 1 protected), got $delProt" }
            if (-not (Test-Path -LiteralPath $oldestZip)) { throw 'Protected active-journal zip was deleted' }
            if (-not (Test-Path -LiteralPath (Join-Path $bakDir 'bak_05.zip'))) { throw 'Newest-2 zip bak_05.zip missing' }
            if (-not (Test-Path -LiteralPath (Join-Path $bakDir 'bak_06.zip'))) { throw 'Newest-1 zip bak_06.zip missing' }
            if (Test-Path -LiteralPath (Join-Path $bakDir 'bak_02.zip')) { throw 'Stale zip bak_02.zip should have been pruned' }
            if (-not (Test-Path -LiteralPath $nestedZip)) { throw 'Non-recursive guard failed: nested zip was deleted' }

            # 4. Corrupt active journal fails safe (skips pruning)
            Write-TextAtomic -Path $protJournal -Content '{corrupt_json'
            $delCorrupt = Invoke-PruneSaveBackups -BackupsDir $bakDir -JournalPath $protJournal -KeepCount 1
            if ($delCorrupt -ne 0) { throw "Corrupt active journal must skip pruning, got $delCorrupt" }
            Remove-Item -LiteralPath $protJournal -Force

            # 5. Clean Invoke-SaveJournalRecovery automatically rotates backups dir
            $recSaves = Join-Path $stRoot 'rec_prune_saves'
            $recAuto = Join-Path $recSaves 'AutoSave-0'
            $recFixture = Join-Path $stRoot 'rec_prune_fixture'
            $recBak = Join-Path $stRoot 'rec_prune_baks'
            $recJournal = Join-Path $stRoot 'rec_prune_journal.json'
            New-Item -ItemType Directory -Path $recAuto, $recFixture, $recBak -Force | Out-Null
            Write-TextAtomic -Path (Join-Path $recAuto 'sav.dat') -Content 'orig'
            Write-TextAtomic -Path (Join-Path $recFixture 'metadata.9.json') -Content '{"v":1}'
            Write-TextAtomic -Path (Join-Path $recFixture 'sav.dat') -Content 'fix'
            for ($j = 1; $j -le 4; $j++) {
                $oldZ = Join-Path $recBak ("old_{0:D2}.zip" -f $j)
                Write-TextAtomic -Path $oldZ -Content 'old'
                [System.IO.File]::SetLastWriteTimeUtc($oldZ, $baseTime.AddMinutes($j))
            }
            $null = Stage-DisposableSaveFixture -FixtureDir $recFixture -TargetSavedGamesDir $recSaves -JournalPath $recJournal -BackupsDir $recBak -CurrentRunId 'st_rec_prune'
            $okRecPrune = Invoke-SaveJournalRecovery -JournalPath $recJournal -ExpectedSavedGamesDir $recSaves -GameIsRunning $false -BackupsDir $recBak -KeepCount 2
            if (-not $okRecPrune) { throw 'Recovery with prune returned false' }
            $remZips = @(Get-ChildItem -LiteralPath $recBak -Filter '*.zip' -File)
            if ($remZips.Count -ne 2) { throw "Expected 2 remaining backup zips after recovery rotation, got $($remZips.Count)" }
        }

        Run-UnitTest 'Zip-slip rejection in backup archive' {
            $evilZip = Join-Path $stRoot 'evil.zip'
            $za = [System.IO.Compression.ZipFile]::Open($evilZip, [System.IO.Compression.ZipArchiveMode]::Create)
            try {
                $e = $za.CreateEntry('..\escaped.txt')
                $sw = New-Object System.IO.StreamWriter($e.Open())
                $sw.Write('bad')
                $sw.Dispose()
            } finally {
                $za.Dispose()
            }
            $safe = Test-ZipSlipSafe -ZipPath $evilZip -ExtractRoot (Join-Path $stRoot 'extract_check')
            if ($safe) { throw 'Zip-slip check failed to reject traversal entry' }
        }

        Run-UnitTest 'managed_game.json Win32 FILETIME ticks + mismatch refusal' {
            $mgPath = Join-Path $stRoot 'managed_game.json'
            $selfProc = Get-Process -Id $PID
            $ftTicks = Get-ProcessFileTimeTicks -Process $selfProc
            if ($ftTicks -lt 130000000000000000) { throw "Unexpected FILETIME ticks: $ftTicks" }
            Write-ManagedGameRecord -RecordPath $mgPath -GamePid $PID -StartFileTimeTicks $ftTicks -ExePath 'powershell.exe' -CurrentRunId 'st_mg'
            $mgObj = Get-Content -LiteralPath $mgPath -Raw | ConvertFrom-Json
            if ([long]$mgObj.start_time_utc_ticks -ne $ftTicks) { throw 'Recorded FILETIME ticks mismatch' }
            $refusedMismatch = $false
            try { $null = Stop-ManagedCyberpunkProcess -ExpectedPid $PID -ExpectedFileTimeTicks ($ftTicks + 1) -RecordPath $mgPath } catch { $refusedMismatch = $true }
            if (-not $refusedMismatch) { throw 'Expected refusal on start_time_utc_ticks mismatch' }
        }

        Run-UnitTest 'Destructive scenario gate' {
            $refused = $false
            try { Assert-DestructiveAllowed -ScenarioName 'full_reset_wipe' -AllowFlag $false } catch { $refused = $true }
            if (-not $refused) { throw 'Expected destructive gate refusal' }
            Assert-DestructiveAllowed -ScenarioName 'full_reset_wipe' -AllowFlag $true
        }

        Run-UnitTest 'Interior-aware 12x12 near-black & loading-bar detector' {
            $bBlack = New-Object System.Drawing.Bitmap(200, 120)
            $bLoading = New-Object System.Drawing.Bitmap(200, 120)
            $bLit = New-Object System.Drawing.Bitmap(200, 120)
            try {
                # Simulate black loading frame with bright top-right loading bar + bottom-right OS toast
                $gLoad = [System.Drawing.Graphics]::FromImage($bLoading)
                $gLoad.Clear([System.Drawing.Color]::FromArgb(0, 0, 0))
                $redBrush = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(230, 40, 40))
                $toastBrush = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(210, 210, 210))
                $gLoad.FillRectangle($redBrush, 166, 4, 30, 10)
                $gLoad.FillRectangle($toastBrush, 166, 104, 30, 14)
                $redBrush.Dispose()
                $toastBrush.Dispose()
                $gLoad.Dispose()

                $g = [System.Drawing.Graphics]::FromImage($bLit)
                $g.Clear([System.Drawing.Color]::FromArgb(40, 80, 120))
                $g.Dispose()

                if (-not (Test-BitmapIsNearBlack -Bitmap $bBlack)) { throw 'Failed to detect pure black frame' }
                if (-not (Test-BitmapIsNearBlack -Bitmap $bLoading)) { throw 'Failed to reject black-interior loading-bar/toast frame' }
                if (Test-BitmapIsNearBlack -Bitmap $bLit) { throw 'False positive black frame on lit bitmap' }
            } finally {
                $bBlack.Dispose()
                $bLoading.Dispose()
                $bLit.Dispose()
            }
        }

        Run-UnitTest 'Process hang detector (Responding + ready heartbeat)' {
            $now = [DateTime]::UtcNow
            if (Test-ProcessHangState -ProcessResponding $true -ReadyFileLastWriteUtc $now.AddSeconds(-10) -NowUtc $now -ThresholdSec 45) {
                throw 'False positive hang on healthy process'
            }
            if (-not (Test-ProcessHangState -ProcessResponding $false -ReadyFileLastWriteUtc $now.AddSeconds(-50) -NowUtc $now -ThresholdSec 45)) {
                throw 'Failed to detect hung process'
            }
            if (-not (Test-ProcessHangState -ProcessResponding $true -ReadyFileLastWriteUtc $now.AddSeconds(-95) -NowUtc $now -ThresholdSec 45)) {
                throw 'Failed to detect stale heartbeat hang'
            }
            if (Test-ProcessHangState -ProcessResponding $true -ReadyFileLastWriteUtc ([DateTime]::FromFileTimeUtc(0)) -NowUtc $now -ThresholdSec 45) {
                throw 'False positive hang on NTFS 1601-01-01 atomic-write race sentinel'
            }
        }

        Run-UnitTest 'ForceForegroundWindow & TryGetWindowBounds([IntPtr]::Zero) + Test-RunDeadlineExceeded' {
            if ([CpGitlNativeV1]::ForceForegroundWindow([IntPtr]::Zero)) {
                throw 'Expected ForceForegroundWindow(IntPtr.Zero) to return false'
            }
            $bx = 0; $by = 0; $bw = 0; $bh = 0
            if ([CpGitlNativeV1]::TryGetWindowBounds([IntPtr]::Zero, [ref]$bx, [ref]$by, [ref]$bw, [ref]$bh)) {
                throw 'Expected TryGetWindowBounds(IntPtr.Zero) to return false'
            }
            $nowDl = [DateTime]::UtcNow
            if (Test-RunDeadlineExceeded -StartUtc $nowDl.AddSeconds(-30) -MaxSec 60 -NowUtc $nowDl) {
                throw 'False positive deadline expiry at 30s/60s'
            }
            if (-not (Test-RunDeadlineExceeded -StartUtc $nowDl.AddSeconds(-65) -MaxSec 60 -NowUtc $nowDl)) {
                throw 'Failed to detect expired MaxRunSeconds deadline at 65s/60s'
            }
            if (Test-RunDeadlineExceeded -StartUtc $nowDl.AddSeconds(-999) -MaxSec 0 -NowUtc $nowDl) {
                throw 'MaxSec=0 should disable deadline check'
            }
        }

        Run-UnitTest 'Resolve-SuiteScenarios (-Suite voice/freeroam/all/gameplay/full + unknown fail-closed)' {
            $voiceSc = @(Resolve-SuiteScenarios -SuiteName 'voice')
            if ($voiceSc.Count -ne 1 -or $voiceSc[0] -ne 'voice_pack_parity') {
                throw "Expected 1 scenario for -Suite voice, got $($voiceSc -join ', ')"
            }
            $frSc = @(Resolve-SuiteScenarios -SuiteName 'freeroam')
            if ($frSc.Count -ne 1 -or $frSc[0] -ne 'freeroam_organic_kickoff') {
                throw "Expected 1 scenario for -Suite freeroam, got $($frSc -join ', ')"
            }
            $allSc = @(Resolve-SuiteScenarios -SuiteName 'all')
            if ($allSc.Count -ne 9) { throw "Expected 9 scenarios for -Suite all, got $($allSc.Count)" }
            if ($allSc[0] -ne 's0_q204_gate_and_boot' -or $allSc[8] -ne 'step4_kiwi_dead_branch_complete') {
                throw "Unexpected scenario ordering: $($allSc -join ', ')"
            }
            $gpSc = @(Resolve-SuiteScenarios -SuiteName 'gameplay')
            if ($gpSc.Count -ne 8) { throw "Expected 8 scenarios for -Suite gameplay, got $($gpSc.Count)" }
            if ($gpSc[0] -ne 'voice_pack_parity' -or $gpSc[7] -ne 'gp7_real_lethal_flatline') {
                throw "Unexpected gameplay ordering: $($gpSc -join ', ')"
            }
            $fullSc = @(Resolve-SuiteScenarios -SuiteName 'full')
            if ($fullSc.Count -ne 17) { throw "Expected 17 scenarios for -Suite full, got $($fullSc.Count)" }
            $refusedUnknown = $false
            try { $null = Resolve-SuiteScenarios -SuiteName 'nonexistent_suite' } catch { $refusedUnknown = $true }
            if (-not $refusedUnknown) { throw 'Expected unknown suite to fail closed' }
        }

        Run-UnitTest 'Set-VoicePackModeInGameDir swaps 2078 packs only (preserves 2076/2079)' {
            $vpRepo = Join-Path $stRoot 'vp_repo'
            $vpGame = Join-Path $stRoot 'vp_game'
            $vpGameMod = Join-Path $vpGame 'archive\pc\mod'
            New-Item -ItemType Directory -Path (Join-Path $vpRepo 'archive\pc\mod'), (Join-Path $vpRepo 'optional_voice_packs'), $vpGameMod -Force | Out-Null
            Write-TextAtomic -Path (Join-Path $vpRepo 'archive\pc\mod\Edgerunners2078_Voices_FrenchVanilla.archive') -Content 'FV'
            Write-TextAtomic -Path (Join-Path $vpRepo 'optional_voice_packs\Edgerunners2078_Voices_Chatterbox.archive') -Content 'CB'
            Write-TextAtomic -Path (Join-Path $vpGameMod 'Edgerunners2078_Voices_FrenchVanilla.archive') -Content 'FV'
            Write-TextAtomic -Path (Join-Path $vpGameMod 'Edgerunners2076_Voices_FrenchVanilla.archive') -Content 'KEEP_2076'
            Write-TextAtomic -Path (Join-Path $vpGameMod 'Edgerunners2079_Voices_FrenchVanilla.archive') -Content 'KEEP_2079'

            Set-VoicePackModeInGameDir -TargetGameDir $vpGame -SourceRepoRoot $vpRepo -Mode 'Chatterbox'
            if (-not (Test-Path -LiteralPath (Join-Path $vpGameMod 'Edgerunners2078_Voices_Chatterbox.archive'))) { throw 'Chatterbox pack not installed' }
            if (Test-Path -LiteralPath (Join-Path $vpGameMod 'Edgerunners2078_Voices_FrenchVanilla.archive')) { throw 'FrenchVanilla should be removed in Chatterbox mode' }
            if (-not (Test-Path -LiteralPath (Join-Path $vpGameMod 'Edgerunners2076_Voices_FrenchVanilla.archive'))) { throw '2076 pack was touched' }
            if (-not (Test-Path -LiteralPath (Join-Path $vpGameMod 'Edgerunners2079_Voices_FrenchVanilla.archive'))) { throw '2079 pack was touched' }

            Set-VoicePackModeInGameDir -TargetGameDir $vpGame -SourceRepoRoot $vpRepo -Mode 'None'
            $rem2078 = @(Get-ChildItem -LiteralPath $vpGameMod -Filter 'Edgerunners2078_Voices_*.archive' -File)
            if ($rem2078.Count -ne 0) { throw 'None mode left 2078 voice archive behind' }

            Set-VoicePackModeInGameDir -TargetGameDir $vpGame -SourceRepoRoot $vpRepo -Mode 'FrenchVanilla'
            if (-not (Test-Path -LiteralPath (Join-Path $vpGameMod 'Edgerunners2078_Voices_FrenchVanilla.archive'))) { throw 'FrenchVanilla not restored' }
            if (Test-Path -LiteralPath (Join-Path $vpGameMod 'Edgerunners2078_Voices_Chatterbox.archive')) { throw 'Chatterbox not removed on restore' }
        }

        Run-UnitTest 'Human-Save Guard on orphaned active_save_journal.json' {
            $hsgSaves = Join-Path $stRoot 'hsg_saves'
            $hsgState = Join-Path $stRoot 'hsg_state'
            $hsgAuto0 = Join-Path $hsgSaves 'AutoSave-0'
            $hsgMan0  = Join-Path $hsgSaves 'ManualSave-0'
            $hsgMan901 = Join-Path $hsgSaves 'ManualSave-901'
            foreach ($d in @($hsgSaves, $hsgState, $hsgAuto0, $hsgMan0, $hsgMan901)) { New-Item -ItemType Directory -Path $d -Force | Out-Null }
            [System.IO.File]::WriteAllText((Join-Path $hsgAuto0 'sav.dat'), 'HUMAN_AUTOSAVE')
            [System.IO.File]::WriteAllText((Join-Path $hsgMan0 'sav.dat'), 'HUMAN_MANUAL')
            [System.IO.File]::WriteAllText((Join-Path $hsgMan901 'sav.dat'), 'STAGED')
            $tOld = [DateTime]::UtcNow.AddMinutes(-20)
            [System.IO.File]::SetLastWriteTimeUtc((Join-Path $hsgMan0 'sav.dat'), [DateTime]::UtcNow.AddMinutes(-5))
            $hsgJ = Join-Path $stRoot 'hsg_journal.json'
            $hsgObj = [ordered]@{
                schemaVersion = 1; runId = 'hsg1'; savedGamesDir = $hsgSaves; stagedSlotName = 'ManualSave-901'; stagedSlotDir = $hsgMan901;
                preExistingVolatileSaves = @(); backupZipPath = ''; runStartUtcTicks = $tOld.Ticks; runMaxEndUtcTicks = $tOld.AddMinutes(5).Ticks
            }
            Write-TextAtomic -Path $hsgJ -Content ($hsgObj | ConvertTo-Json -Depth 6)
            $threwHsg = $false
            try {
                $null = Invoke-SaveJournalRecovery -JournalPath $hsgJ -ExpectedSavedGamesDir $hsgSaves -GameIsRunning $false -WitnessedManagedCleanup $false -StateDir $hsgState
            } catch {
                if ($_.Exception.Message -match 'HUMAN_SAVE_GUARD') { $threwHsg = $true }
            }
            if (-not $threwHsg -or -not (Test-Path -LiteralPath (Join-Path $hsgAuto0 'sav.dat')) -or -not (Test-Path -LiteralPath $hsgJ)) {
                throw 'Human-Save Guard did not fail closed or mutated saves/journal'
            }
        }
        Run-UnitTest 'Lua loadfile hot-reload, exclusive *Dev staging/purge & test_results pruning' {
            $initLua2078 = Join-Path $RepoRoot 'tools\cet_dev_harness\init.lua'
            $txt2078 = Get-Content -LiteralPath $initLua2078 -Raw -Encoding UTF8
            if ($txt2078 -notmatch 'loadfile\("scenarios\.lua"\)') { throw 'init.lua must use loadfile("scenarios.lua")' }
            if ($txt2078 -match 'require\s*\(\s*"scenarios"\s*\)' -or $txt2078 -match 'package\.loaded') { throw 'init.lua must not use require("scenarios") or package.loaded' }

            $g12 = Join-Path $stRoot 'excl_game'
            $sib12 = Join-Path $g12 'bin\x64\plugins\cyber_engine_tweaks\mods\Edgerunners2076Dev'
            $arch12 = Join-Path $stRoot 'excl_arch'
            New-Item -ItemType Directory -Path $sib12 -Force | Out-Null
            [System.IO.File]::WriteAllText((Join-Path $sib12 'init.lua'), '-- 2076')
            $staged12 = Sync-CpExclusiveCetHarness -GameDir $g12 -SourceHarnessDir (Join-Path $RepoRoot 'tools\cet_dev_harness') -ActiveCetModName 'Edgerunners2078Dev'
            if (-not (Test-Path -LiteralPath (Join-Path $staged12 'init.lua')) -or (Test-Path -LiteralPath $sib12)) { throw 'Exclusive staging failed' }
            [System.IO.File]::WriteAllText((Join-Path $staged12 'Edgerunners2078Dev.log'), 'log2078')
            $null = Remove-CpAllDevCetHarnesses -GameDir $g12 -ArchiveLogsToDir $arch12 -BrokerRoot (Join-Path $stRoot 'excl_broker') -GameProcessName 'NoSuchProc_Cb2078'
            if ((Test-Path -LiteralPath $staged12) -or -not (Test-Path -LiteralPath (Join-Path $arch12 'Edgerunners2078Dev.log'))) { throw 'Exclusive purge or log archive failed' }

            $res12 = Join-Path $stRoot 'prune_res'
            New-Item -ItemType Directory -Path $res12 -Force | Out-Null
            $base12 = [DateTime]::UtcNow.AddHours(-5)
            for ($ri = 1; $ri -le 12; $ri++) {
                $rd = Join-Path $res12 ("20260417_12{0:D2}00_abcd1234" -f $ri)
                New-Item -ItemType Directory -Path $rd -Force | Out-Null
                [System.IO.Directory]::SetCreationTimeUtc($rd, $base12.AddMinutes($ri))
            }
            $pr12 = Invoke-CpPruneTestResults -ResultsRoot $res12 -KeepLatestRuns 10
            if (@($pr12.Deleted).Count -ne 2) { throw "Expected 2 pruned dirs, got $(@($pr12.Deleted).Count)" }
            $wsOut12 = (& powershell.exe -NoProfile -ExecutionPolicy Bypass -File $PSCommandPath -WarmStatus | Out-String).Trim()
            if ($LASTEXITCODE -ne 0 -or -not $wsOut12.StartsWith('{')) { throw "-WarmStatus must emit pure JSON starting with '{'" }
            $wsObj12 = $wsOut12 | ConvertFrom-Json
            if ($null -eq $wsObj12 -or $null -eq $wsObj12.PSObject.Properties['isLive']) { throw '-WarmStatus JSON missing isLive property' }
        }
    } finally {
        if (Test-Path -LiteralPath $stRoot) {
            Remove-Item -LiteralPath $stRoot -Recurse -Force -ErrorAction SilentlyContinue
        }
    }

    Write-Host "SELFTEST_SUMMARY: passed=$passed failed=$failed"
    if ($failed -gt 0) { exit 1 }
    exit 0
}

# ---------------------------------------------------------------------------
# Warm Client Modes (-WarmStatus / -StopWarm / -WarmSend) - Zero <GameDir>/<SavedGames> I/O
# ---------------------------------------------------------------------------
if ($WarmStatus) {
    $ws = Get-CpWarmSessionStatus -BrokerRoot $BrokerRoot -RepoName 'cb2078'
    Write-Output ($ws | ConvertTo-Json -Depth 8)
    exit 0
}

if ($StopWarm) {
    $stopRes = Send-CpWarmRequest -BrokerRoot $BrokerRoot -RepoName 'cb2078' -Action 'stop' -WaitTimeoutSec 120
    if ($stopRes.ExitCode -eq 0) {
        Write-Host '[PASS] Warm GITL session stopped cleanly.' -ForegroundColor Green
    } else {
        Write-Host "[FAIL] -StopWarm failed (exit=$($stopRes.ExitCode)): $($stopRes.Error)" -ForegroundColor Red
    }
    exit $stopRes.ExitCode
}

if ($WarmSend) {
    $sendList = @(if (@($Scenarios).Count -gt 0) { $Scenarios } else { Resolve-SuiteScenarios -SuiteName $Suite })
    $waitSec = [Math]::Max(300, (@($sendList).Count * ($TimeoutSec + 30)) + 120)
    $sendRes = Send-CpWarmRequest -BrokerRoot $BrokerRoot -RepoName 'cb2078' -Action 'run' -Payload @{
        scenarios        = @($sendList)
        saveFixture      = $SaveFixture
        reloadSave       = [bool]$ReloadSave
        allowDestructive = [bool]$AllowDestructive
        timeoutSec       = $TimeoutSec
        voicePackMode    = $VoicePackMode
    } -WaitTimeoutSec $waitSec
    if ($null -ne $sendRes.Response) {
        $resp = $sendRes.Response
        if ($null -ne $resp.PSObject.Properties['staleBinaryWarning'] -and -not [string]::IsNullOrWhiteSpace([string]$resp.staleBinaryWarning)) {
            Write-Host "[WARN] $($resp.staleBinaryWarning)" -ForegroundColor Yellow
        }
        if ($null -ne $resp.PSObject.Properties['summaryPath'] -and -not [string]::IsNullOrWhiteSpace([string]$resp.summaryPath)) {
            Write-Host "  Warm Summary: $($resp.summaryPath)"
        }
    }
    if ($sendRes.ExitCode -eq 0) {
        Write-Host '[PASS] Warm batch completed (mode=warm).' -ForegroundColor Green
    } else {
        Write-Host "[FAIL] Warm batch failed (exit=$($sendRes.ExitCode)): $($sendRes.Error)" -ForegroundColor Red
    }
    exit $sendRes.ExitCode
}

# ---------------------------------------------------------------------------
# Live GITL Execution Path (-LaunchGame, -Attach, or -WarmServe)
# ---------------------------------------------------------------------------

if (-not $Attach -and -not $LaunchGame -and -not $WarmServe) {
    throw 'Specify -LaunchGame, -Attach, -WarmServe, -WarmSend, -WarmStatus, -StopWarm, or -SelfTest.'
}

if ($WarmServe) {
    $null = Test-CpWarmLeaseHeld
    $LaunchGame = $true
    $ExitAfterRun = $true
}

$GameExe = Join-Path $GameDir 'bin\x64\Cyberpunk2077.exe'
$CetModsRoot = Join-Path $GameDir 'bin\x64\plugins\cyber_engine_tweaks\mods'

$effLeaseSec2078 = 900
$envLease2078 = 0
if (-not [string]::IsNullOrWhiteSpace($env:CP_LOCK_MAX_RUN_SECONDS) -and [int]::TryParse($env:CP_LOCK_MAX_RUN_SECONDS, [ref]$envLease2078) -and $envLease2078 -gt 0) {
    $effLeaseSec2078 = $envLease2078
}
if ($WarmServe) {
    $MaxRunSeconds = [Math]::Max(120, $effLeaseSec2078 - 75)
} elseif (-not $PSBoundParameters.ContainsKey('MaxRunSeconds')) {
    if ($Suite -eq 'all') {
        $MaxRunSeconds = 840
    } elseif ($Suite -eq 'gameplay') {
        $MaxRunSeconds = 900
    } elseif ($Suite -eq 'full') {
        $MaxRunSeconds = 1500
    }
}

if (-not $WarmServe) {
    if ($Scenarios.Count -eq 0) {
        $Scenarios = @(Resolve-SuiteScenarios -SuiteName $Suite)
    }
    foreach ($sc in $Scenarios) {
        Assert-DestructiveAllowed -ScenarioName $sc -AllowFlag ([bool]$AllowDestructive)
    }
}

$RunResultsDir = Join-Path $ResultsBaseDir $RunId
New-Item -ItemType Directory -Path $RunResultsDir -Force | Out-Null
$sessionOutDirs2078 = New-Object System.Collections.Generic.List[string]
$sessionOutDirs2078.Add($RunResultsDir) | Out-Null

$LogPaths = @(
    (Join-Path $GameDir 'red4ext\logs\red4ext.log'),
    (Join-Path $GameDir 'r6\logs\redscript_rCURRENT.log'),
    (Join-Path $GameDir 'red4ext\plugins\TweakXL\TweakXL.log'),
    (Join-Path $GameDir 'red4ext\plugins\ArchiveXL\ArchiveXL.log'),
    (Join-Path $GameDir 'bin\x64\plugins\cyber_engine_tweaks\cyber_engine_tweaks.log')
)
$ReportQueueDir = Join-Path $env:LOCALAPPDATA 'REDEngine\ReportQueue'

$stagedSlotName = ''
$currentFixture2078 = $SaveFixture
$managedProc = $null
$managedTicks = [long]0
$cetHarnessDir = ''
$voicePackSwapped = $false
$runStartUtc = [DateTime]::UtcNow
$exitCode2078 = 0
$finalScenarioResults = @()
$finalScenarioFailures = 0
$finalNewLogErrors = @()
$finalNewCrashes = @()
$logBaseline = $null
$crashesBefore = @()
$summaryWritten = $false

try {
    # 1. Recover any stale journal before staging if no game is running
    $existingGame = @(Get-Process -Name 'Cyberpunk2077' -ErrorAction SilentlyContinue)
    if ($LaunchGame -and $existingGame.Count -gt 0) {
        throw 'Cyberpunk2077.exe is already running; refusing -LaunchGame.'
    }
    if ($existingGame.Count -eq 0 -and [System.IO.File]::Exists($SaveJournalPath)) {
        Write-Host 'Recovering stale active_save_journal.json before run...'
        $null = Invoke-SaveJournalRecovery -JournalPath $SaveJournalPath -ExpectedSavedGamesDir $SavedGamesDir -GameIsRunning $false -BackupsDir $SaveBackupsDir -KeepCount $KeepBackupZips
    }

    # 2. Optional -DeployMod (only while game is stopped)
    if ($DeployMod) {
        if ($existingGame.Count -gt 0) {
            throw 'Cannot -DeployMod while Cyberpunk2077.exe is running.'
        }
        $deployScript = Join-Path $RepoRoot 'tools\deploy_to_gamedir.ps1'
        & powershell.exe -NoProfile -ExecutionPolicy Bypass -File $deployScript `
            -SourceDir $RepoRoot -GameDir $GameDir `
            -ModFolderName 'Edgerunners2078' -ArchivePrefix 'Edgerunners2078' -CetModName $CetModName
        if ($LASTEXITCODE -ne 0) {
            throw "deploy_to_gamedir.ps1 failed with exit $LASTEXITCODE"
        }
    }

    # 2a. Exclusive CET dev harness staging from worktree for -LaunchGame / -WarmServe
    if ($LaunchGame -or $WarmServe) {
        $cetHarnessDir = Sync-CpExclusiveCetHarness -GameDir $GameDir -SourceHarnessDir (Join-Path $RepoRoot 'tools\cet_dev_harness') -ActiveCetModName $CetModName
        Write-Host "Exclusively staged CET dev harness -> $cetHarnessDir"
    }

    # 2b. Optional -VoicePackMode swap (only while game is stopped; restored in finally)
    if ($VoicePackMode -ne 'FrenchVanilla') {
        if ($existingGame.Count -gt 0) {
            throw "Cannot swap -VoicePackMode '$VoicePackMode' while Cyberpunk2077.exe is running."
        }
        Set-VoicePackModeInGameDir -TargetGameDir $GameDir -SourceRepoRoot $RepoRoot -Mode $VoicePackMode
        $voicePackSwapped = $true
        Write-Host "Configured GameDir voice pack mode: $VoicePackMode"
    }

    $cetHarnessDir = Resolve-CetHarnessModDir -CetModsRoot $CetModsRoot -PreferredModName $CetModName
    if ($Attach -and -not $LaunchGame -and -not (Test-Path -LiteralPath (Join-Path $cetHarnessDir 'init.lua'))) {
        throw "-Attach failed: staged CET harness not found at '$cetHarnessDir\init.lua'. Start a warm session with -WarmServe or deploy with -IncludeCetDevHarness."
    }
    foreach ($staleRpc in @('gitl_cmd.json', 'gitl_result.json', 'gitl_screenshot_req.json', 'gitl_screenshot_ack.json', 'gitl_input_req.json', 'gitl_input_ack.json')) {
        $sp = Join-Path $cetHarnessDir $staleRpc
        if (Test-Path -LiteralPath $sp) { Remove-Item -LiteralPath $sp -Force -ErrorAction SilentlyContinue }
    }

    # 3. Stage disposable save fixture (ManualSave-9xx) with active_save_journal.json
    $prestagedFixtures2078 = [ordered]@{}
    if (-not [string]::IsNullOrWhiteSpace($SaveFixture)) {
        if (-not $ExitAfterRun) {
            $ExitAfterRun = $true
            Write-Host '-SaveFixture specified; forcing -ExitAfterRun so staged saves & backups recover cleanly after exit.'
        }
        $fixtureDir = if (Test-Path -LiteralPath $SaveFixture) { $SaveFixture } else { Join-Path (Join-Path $RepoRoot 'tools\test_saves') $SaveFixture }
        $stagedSlotName = Stage-DisposableSaveFixture -FixtureDir $fixtureDir -TargetSavedGamesDir $SavedGamesDir -JournalPath $SaveJournalPath -BackupsDir $SaveBackupsDir -CurrentRunId $RunId
        Write-Host "Staged fixture '$SaveFixture' -> $stagedSlotName"
        $prestagedFixtures2078[$SaveFixture] = $stagedSlotName
        if ($WarmServe) {
            $prestagedFixtures2078 = Add-CpWarmPrestagedFixtures -JournalPath $SaveJournalPath -SavedGamesDir $SavedGamesDir -FixturesRoot (Join-Path $RepoRoot 'tools\test_saves') -PrimaryFixtureName $SaveFixture -PrimarySlotName $stagedSlotName -MinSlotNum 900 -MaxSlotNum 999 -CopyFilesOnly @('metadata.9.json', 'sav.dat', 'screenshot.png')
            Write-Host ("Pre-staged {0} warm fixture slot(s) before boot: {1}" -f $prestagedFixtures2078.Count, (($prestagedFixtures2078.Keys | ForEach-Object { "$_=$($prestagedFixtures2078[$_])" }) -join ', '))
        }
    }

    # 4. Snapshot log & crash baselines
    $logBaseline = Get-LogBaseline -LogPaths $LogPaths
    if (Test-Path -LiteralPath $ReportQueueDir) {
        $crashesBefore = @(Get-ChildItem -LiteralPath $ReportQueueDir -Directory -ErrorAction SilentlyContinue | ForEach-Object { $_.Name })
    }

    # 5. Launch or attach to Cyberpunk2077.exe
    if ($LaunchGame) {
        if (-not (Test-Path -LiteralPath $GameExe)) {
            throw "Cyberpunk2077.exe not found at '$GameExe'."
        }
        $psi = New-Object System.Diagnostics.ProcessStartInfo
        $psi.FileName = $GameExe
        $psi.WorkingDirectory = Split-Path -Path $GameExe -Parent
        $psi.Arguments = '-skipStartScreen --launcher-skip'
        $psi.UseShellExecute = $false
        $managedProc = [System.Diagnostics.Process]::Start($psi)
        $managedTicks = Get-ProcessFileTimeTicks -Process $managedProc
        Write-ManagedGameRecord -RecordPath $ManagedGamePath -GamePid $managedProc.Id -StartFileTimeTicks $managedTicks -ExePath $GameExe -CurrentRunId $RunId
        $script:LastManagedHeartbeatUtc2078 = [DateTime]::UtcNow
        Write-Host "Launched Cyberpunk2077.exe (PID=$($managedProc.Id), FILETIME=$managedTicks)"
    } else {
        $attached = @(Get-Process -Name 'Cyberpunk2077' -ErrorAction SilentlyContinue)
        if ($attached.Count -lt 1) { throw 'No running Cyberpunk2077.exe found for -Attach.' }
        $managedProc = $attached[0]
        $managedTicks = Get-ProcessFileTimeTicks -Process $managedProc
    }

    $readyFile = Join-Path $cetHarnessDir 'gitl_ready.json'
    $cmdFile = Join-Path $cetHarnessDir 'gitl_cmd.json'
    $resultFile = Join-Path $cetHarnessDir 'gitl_result.json'
    $ssReqFile = Join-Path $cetHarnessDir 'gitl_screenshot_req.json'
    $ssAckFile = Join-Path $cetHarnessDir 'gitl_screenshot_ack.json'
    $inReqFile = Join-Path $cetHarnessDir 'gitl_input_req.json'
    $inAckFile = Join-Path $cetHarnessDir 'gitl_input_ack.json'

    function Invoke-GitlRpc {
        param(
            [hashtable]$Payload,
            [int]$RpcTimeoutSec,
            [string]$OutDirOverride = '',
            [bool]$CheckHumanPause = $false
        )
        $effOutDir = if (-not [string]::IsNullOrWhiteSpace($OutDirOverride)) { $OutDirOverride } else { $RunResultsDir }
        $cmdId = [Guid]::NewGuid().ToString('N').Substring(0, 10)
        $Payload['id'] = $cmdId
        if (Test-Path -LiteralPath $resultFile) { Remove-Item -LiteralPath $resultFile -Force -ErrorAction SilentlyContinue }
        Write-TextAtomic -Path $cmdFile -Content ($Payload | ConvertTo-Json -Depth 10)
        $deadline = [DateTime]::UtcNow.AddSeconds($RpcTimeoutSec)
        $isLoadCmd = ([string]$Payload['cmd'] -eq 'load_save' -or ($Payload.ContainsKey('scenario') -and ([string]$Payload['scenario'] -eq 'gp5_edge_cases_weakking_precombat_and_reload' -or [string]$Payload['scenario'] -eq 'gp7_real_lethal_flatline')))
        $effectiveHangThreshold = if ($isLoadCmd) { [Math]::Max($HangThresholdSec, 90) } else { $HangThresholdSec }
        while ([DateTime]::UtcNow -lt $deadline) {
            if ($LaunchGame -and $null -ne $managedProc) {
                Invoke-MaybeManagedGameHeartbeat2078 -GamePid $managedProc.Id -StartTicks $managedTicks -ExePath $GameExe -CurrentRunId $RunId
            }
            if ($CheckHumanPause -and [System.IO.File]::Exists($BrokerPaths.HumanPausePath)) {
                throw 'HUMAN_PAUSE_TRIGGERED'
            }
            if (Test-RunDeadlineExceeded -StartUtc $runStartUtc -MaxSec $MaxRunSeconds) {
                throw "Global -MaxRunSeconds ($MaxRunSeconds s) exceeded during RPC '$($Payload['cmd'])'."
            }
            if ($managedProc.HasExited) {
                throw "Cyberpunk2077.exe exited unexpectedly during RPC '$($Payload['cmd'])' (exit=$($managedProc.ExitCode))."
            }
            if (Test-Path -LiteralPath $inReqFile) {
                $inRaw = Get-Content -LiteralPath $inReqFile -Raw -Encoding UTF8 -ErrorAction SilentlyContinue
                Remove-Item -LiteralPath $inReqFile -Force -ErrorAction SilentlyContinue
                if (-not [string]::IsNullOrWhiteSpace($inRaw)) {
                    $inObj = $inRaw | ConvertFrom-Json
                    $keyName = [string]$inObj.key
                    $keyCount = 1
                    if ($null -ne $inObj.PSObject.Properties['count'] -and $null -ne $inObj.count) {
                        $keyCount = [int]$inObj.count
                    }
                    $procNow = Get-Process -Id $managedProc.Id -ErrorAction SilentlyContinue
                    $hWnd = if ($null -ne $procNow) { $procNow.MainWindowHandle } else { [IntPtr]::Zero }
                    $sentOk = Invoke-GitlKeyPulse -Hwnd $hWnd -KeyName $keyName -Count $keyCount
                    $inAck = [ordered]@{ id = [string]$inObj.id; key = $keyName; ok = $sentOk; detail = "key=$keyName count=$keyCount" }
                    Write-TextAtomic -Path $inAckFile -Content ($inAck | ConvertTo-Json -Depth 4)
                }
            }
            if (Test-Path -LiteralPath $ssReqFile) {
                $reqRaw = Get-Content -LiteralPath $ssReqFile -Raw -Encoding UTF8 -ErrorAction SilentlyContinue
                Remove-Item -LiteralPath $ssReqFile -Force -ErrorAction SilentlyContinue
                if (-not [string]::IsNullOrWhiteSpace($reqRaw)) {
                    $reqObj = $reqRaw | ConvertFrom-Json
                    $pngName = "{0}_{1}.png" -f [string]$reqObj.scenario, [string]$reqObj.phase
                    $pngPath = Join-Path $effOutDir $pngName
                    $ssProc = Get-Process -Id $managedProc.Id -ErrorAction SilentlyContinue
                    $ssHwnd = if ($null -ne $ssProc) { $ssProc.MainWindowHandle } else { [IntPtr]::Zero }
                    $capRes = Capture-ScreenPng -OutPath $pngPath -TargetHwnd $ssHwnd
                    $ack = [ordered]@{
                        id     = [string]$reqObj.id
                        phase  = [string]$reqObj.phase
                        ok     = [bool]$capRes.ok
                        detail = "$pngName (interiorLit=$($capRes.interiorLitPct)%)"
                    }
                    Write-TextAtomic -Path $ssAckFile -Content ($ack | ConvertTo-Json -Depth 4)
                }
            }
            Invoke-AutoSkipSpaceIfNeeded -ModDir $cetHarnessDir -TargetPid $managedProc.Id -AllowLoadingSkipPulse $isLoadCmd -BootStartUtc $runStartUtc
            try {
                $rItem = Get-Item -LiteralPath $readyFile -ErrorAction SilentlyContinue
                if ($null -ne $rItem) {
                    $lwUtc = $rItem.LastWriteTimeUtc
                    $managedProc.Refresh()
                    if ($lwUtc.Year -ge 2020 -and (Test-ProcessHangState -ProcessResponding $managedProc.Responding -ReadyFileLastWriteUtc $lwUtc -NowUtc ([DateTime]::UtcNow) -ThresholdSec $effectiveHangThreshold)) {
                        throw "Process hang detected during RPC '$($Payload['cmd'])'."
                    }
                }
            } catch [System.IO.IOException] {
                # Transient atomic-replace race on gitl_ready.json; retry next tick
            }
            if (Test-Path -LiteralPath $resultFile) {
                $resRaw = Get-Content -LiteralPath $resultFile -Raw -Encoding UTF8 -ErrorAction SilentlyContinue
                if (-not [string]::IsNullOrWhiteSpace($resRaw)) {
                    try {
                        $resObj = $resRaw | ConvertFrom-Json
                        if ([string]$resObj.id -eq $cmdId) {
                            Remove-Item -LiteralPath $resultFile -Force -ErrorAction SilentlyContinue
                            return $resObj
                        }
                    } catch {}
                }
            }
            Start-Sleep -Milliseconds 150
        }
        throw "RPC timeout ($RpcTimeoutSec s) waiting for '$($Payload['cmd'])'."
    }

    # 6. Wait for CET File-RPC v2 ready heartbeat
    Write-Host 'Waiting for Edgerunners2078Dev File-RPC v2 ready...'
    $bootDeadline = [DateTime]::UtcNow.AddSeconds($TimeoutSec)
    $booted = $false
    while ([DateTime]::UtcNow -lt $bootDeadline) {
        if ($LaunchGame -and $null -ne $managedProc) {
            Invoke-MaybeManagedGameHeartbeat2078 -GamePid $managedProc.Id -StartTicks $managedTicks -ExePath $GameExe -CurrentRunId $RunId
        }
        if ($WarmServe -and [System.IO.File]::Exists($BrokerPaths.HumanPausePath)) {
            $exitCode2078 = 20
            throw 'HUMAN_PAUSE_TRIGGERED'
        }
        if (Test-RunDeadlineExceeded -StartUtc $runStartUtc -MaxSec $MaxRunSeconds) {
            throw "Global -MaxRunSeconds ($MaxRunSeconds s) exceeded while waiting for CET File-RPC v2 boot."
        }
        if ($managedProc.HasExited) {
            throw "Cyberpunk2077.exe exited during boot (exit=$($managedProc.ExitCode))."
        }
        Invoke-AutoSkipSpaceIfNeeded -ModDir $cetHarnessDir -TargetPid $managedProc.Id -AllowLoadingSkipPulse $true -BootStartUtc $runStartUtc
        $fi = Get-Item -LiteralPath $readyFile -ErrorAction SilentlyContinue
        if ($null -ne $fi) {
            if ($fi.LastWriteTimeUtc -ge $runStartUtc.AddSeconds(-2)) {
                $rRaw = Get-Content -LiteralPath $readyFile -Raw -Encoding UTF8 -ErrorAction SilentlyContinue
                if (-not [string]::IsNullOrWhiteSpace($rRaw)) {
                    try {
                        $rObj = $rRaw | ConvertFrom-Json
                        if ($rObj.ready -and ($rObj.onMainMenu -or $rObj.simAdvancing)) {
                            $booted = $true
                            break
                        }
                    } catch {}
                }
            }
        }
        Start-Sleep -Milliseconds 250
    }
    if (-not $booted) {
        throw "Timed out waiting for CET File-RPC v2 boot readiness ($TimeoutSec s)."
    }

    $pingRes = Invoke-GitlRpc -Payload @{ cmd = 'ping' } -RpcTimeoutSec 15 -CheckHumanPause ([bool]$WarmServe)
    if (-not $pingRes.ok) { throw 'RPC ping failed.' }
    Write-Host "RPC ping OK (version=$($pingRes.checks[0].detail))."

    function Get-SafePropStr {
        param([object]$Obj, [string]$PropName)
        if ($null -eq $Obj) { return '' }
        $p = $Obj.PSObject.Properties[$PropName]
        if ($null -eq $p -or $null -eq $p.Value) { return '' }
        return [string]$p.Value
    }

    # 7. Load staged disposable save fixture if requested
    if (-not [string]::IsNullOrEmpty($stagedSlotName)) {
        Write-Host "Loading staged save '$stagedSlotName'..."
        $loadRes = Invoke-GitlRpc -Payload @{ cmd = 'load_save'; saveName = $stagedSlotName; timeoutSec = 90 } -RpcTimeoutSec 120 -CheckHumanPause ([bool]$WarmServe)
        if (-not $loadRes.ok) {
            $loadErr = Get-SafePropStr -Obj $loadRes -PropName 'error'
            throw "load_save '$stagedSlotName' failed: $loadErr"
        }
        Write-Host "Loaded '$stagedSlotName' cleanly."
    }

    if ($WarmServe) {
        Clear-CpWarmIpcDir -BrokerRoot $BrokerRoot
        $bootModStat = Get-CpWorktreeModStat -WorktreeRoot $RepoRoot -ModFolderName 'Edgerunners2078' -ArchivePrefix 'Edgerunners2078'
        $warmDeadlineUtc = $runStartUtc.AddSeconds($MaxRunSeconds)
        $myStartTicks = Get-CpProcessCreationTicks -TargetPid $PID
        $warmSessionData = @{
            sessionId             = $RunId
            repoName              = 'cb2078'
            cetModName            = $CetModName
            worktree              = $RepoRoot
            gameDir               = $GameDir
            savedGamesDir         = $SavedGamesDir
            serverPid             = $PID
            serverStartUtcTicks   = $myStartTicks
            gamePid               = $managedProc.Id
            gameStartUtcTicks     = $managedTicks
            currentFixture        = $currentFixture2078
            currentStagedSlot     = $stagedSlotName
            prestagedFixtures     = $prestagedFixtures2078
            leaseDeadlineUtcTicks = $warmDeadlineUtc.Ticks
            idleTimeoutSec        = $IdleTimeoutSec
            bootModStat           = $bootModStat
        }
        Write-CpWarmSessionRecord -BrokerRoot $BrokerRoot -SessionData $warmSessionData
        Write-Host "[WARM-SERVE] Ready (session=$RunId, fixture='$currentFixture2078', slot='$stagedSlotName', idleTTL=${IdleTimeoutSec}s)" -ForegroundColor Cyan

        $lastActivityUtc = [DateTime]::UtcNow
        $batchNum = 0
        $srcScenLua2078 = Join-Path $RepoRoot 'tools\cet_dev_harness\scenarios.lua'
        while ($true) {
            Invoke-MaybeManagedGameHeartbeat2078 -GamePid $managedProc.Id -StartTicks $managedTicks -ExePath $GameExe -CurrentRunId $RunId
            if ([System.IO.File]::Exists($BrokerPaths.HumanPausePath)) {
                Write-Host '[WARM-SERVE] HUMAN_PAUSE detected; tearing down cleanly (exit 20).' -ForegroundColor Yellow
                $exitCode2078 = 20
                break
            }
            if ($managedProc.HasExited) {
                Write-Host '[WARM-SERVE] Cyberpunk2077.exe exited unexpectedly.' -ForegroundColor Red
                $exitCode2078 = 1
                break
            }
            $nowUtc = [DateTime]::UtcNow
            if ($nowUtc -ge $warmDeadlineUtc) {
                Write-Host '[WARM-SERVE] Graceful teardown margin reached (75s before lease expiry).' -ForegroundColor Yellow
                break
            }
            if ($IdleTimeoutSec -gt 0 -and ($nowUtc - $lastActivityUtc).TotalSeconds -ge $IdleTimeoutSec) {
                Write-Host "[WARM-SERVE] Idle timeout (${IdleTimeoutSec}s) reached." -ForegroundColor Yellow
                break
            }

            $req = Read-CpNextWarmRequest -BrokerRoot $BrokerRoot
            if ($null -eq $req) {
                Start-Sleep -Milliseconds 200
                continue
            }
            $lastActivityUtc = [DateTime]::UtcNow
            $reqId = [string]$req.reqId
            $reqAction = [string]$req.action

            if ($reqAction -eq 'stop') {
                Write-CpWarmResponse -BrokerRoot $BrokerRoot -RequestId $reqId -ResponseObj @{ ok = $true; exitCode = 0; stopped = $true }
                break
            }

            if ($reqAction -eq 'run') {
                $batchNum++
                $batchId = "{0}_warm_{1:D3}" -f ([DateTime]::UtcNow.ToString('yyyyMMdd_HHmmss')), $batchNum
                $batchOutDir = Join-Path $ResultsBaseDir $batchId
                New-Item -ItemType Directory -Path $batchOutDir -Force | Out-Null
                $sessionOutDirs2078.Add($batchOutDir) | Out-Null
                $staleWarning = ''

                try {
                    if ([System.IO.File]::Exists($srcScenLua2078)) {
                        $dstScen = Join-Path $cetHarnessDir 'scenarios.lua'
                        $tmpScen = "{0}.tmp.{1}.{2}" -f $dstScen, $PID, ([Guid]::NewGuid().ToString('N').Substring(0, 8))
                        [System.IO.File]::Copy($srcScenLua2078, $tmpScen, $true)
                        if ([System.IO.File]::Exists($dstScen)) {
                            [System.IO.File]::Replace($tmpScen, $dstScen, [NullString]::Value)
                        } else {
                            [System.IO.File]::Move($tmpScen, $dstScen)
                        }
                    }

                    $curModStat = Get-CpWorktreeModStat -WorktreeRoot $RepoRoot -ModFolderName 'Edgerunners2078' -ArchivePrefix 'Edgerunners2078'
                    if (Test-CpWorktreeModStatChanged -BootStat $bootModStat -CurrentStat $curModStat) {
                        $staleWarning = 'Worktree .reds/.yaml/.archive files changed since warm boot; run -StopWarm, deploy_to_gamedir.ps1, then start a fresh -WarmServe or cold run.'
                    }

                    $pl = $req.payload
                    $reqScenarios = [string[]]@(if ($null -ne $pl -and $null -ne $pl.PSObject.Properties['scenarios']) { @($pl.scenarios) } else { @() })
                    $reqFixture = if ($null -ne $pl -and $null -ne $pl.PSObject.Properties['saveFixture']) { [string]$pl.saveFixture } else { '' }
                    $reqReload = if ($null -ne $pl -and $null -ne $pl.PSObject.Properties['reloadSave']) { [bool]$pl.reloadSave } else { $false }
                    $reqAllowDest = if ($null -ne $pl -and $null -ne $pl.PSObject.Properties['allowDestructive']) { [bool]$pl.allowDestructive } else { $false }
                    $reqTimeout = if ($null -ne $pl -and $null -ne $pl.PSObject.Properties['timeoutSec'] -and [int]$pl.timeoutSec -gt 0) { [int]$pl.timeoutSec } else { $TimeoutSec }
                    $reqVpMode = if ($null -ne $pl -and $null -ne $pl.PSObject.Properties['voicePackMode'] -and -not [string]::IsNullOrWhiteSpace([string]$pl.voicePackMode)) { [string]$pl.voicePackMode } else { $VoicePackMode }

                    foreach ($sc in $reqScenarios) {
                        Assert-DestructiveAllowed -ScenarioName $sc -AllowFlag $reqAllowDest
                    }

                    if (-not [string]::IsNullOrWhiteSpace($reqFixture) -and (-not $reqFixture.Equals($currentFixture2078, [StringComparison]::OrdinalIgnoreCase))) {
                        $matchedSlot = ''
                        foreach ($pk in $prestagedFixtures2078.Keys) {
                            if ($pk.Equals($reqFixture, [StringComparison]::OrdinalIgnoreCase)) {
                                $matchedSlot = [string]$prestagedFixtures2078[$pk]
                                break
                            }
                        }
                        if ([string]::IsNullOrWhiteSpace($matchedSlot)) {
                            throw ("Fixture '$reqFixture' was not pre-staged at -WarmServe boot (REDengine 2.51 caches save dirs at boot). Available: {0}." -f ($prestagedFixtures2078.Keys -join ', '))
                        }
                        $stagedSlotName = $matchedSlot
                        $currentFixture2078 = $reqFixture
                        $warmSessionData['currentFixture'] = $currentFixture2078
                        $warmSessionData['currentStagedSlot'] = $stagedSlotName
                        Write-CpWarmSessionRecord -BrokerRoot $BrokerRoot -SessionData $warmSessionData
                        $swLoad = Invoke-GitlRpc -Payload @{ cmd = 'load_save'; saveName = $stagedSlotName; timeoutSec = 90 } -RpcTimeoutSec 120 -OutDirOverride $batchOutDir -CheckHumanPause $true
                        if (-not $swLoad.ok) { throw "Warm fixture switch load_save failed: $(Get-SafePropStr -Obj $swLoad -PropName 'error')" }
                    } elseif ($reqReload -and -not [string]::IsNullOrEmpty($stagedSlotName)) {
                        $rlLoad = Invoke-GitlRpc -Payload @{ cmd = 'load_save'; saveName = $stagedSlotName; timeoutSec = 90 } -RpcTimeoutSec 120 -OutDirOverride $batchOutDir -CheckHumanPause $true
                        if (-not $rlLoad.ok) { throw "Warm -ReloadSave failed: $(Get-SafePropStr -Obj $rlLoad -PropName 'error')" }
                    }

                    $bLogBase = Get-LogBaseline -LogPaths $LogPaths
                    $bCrashBefore = @(if (Test-Path -LiteralPath $ReportQueueDir) { @(Get-ChildItem -LiteralPath $ReportQueueDir -Directory -ErrorAction SilentlyContinue | ForEach-Object { $_.Name }) } else { @() })
                    $bScResults = New-Object System.Collections.ArrayList
                    $bFailures = 0
                    foreach ($scName in $reqScenarios) {
                        $scTimeout = if ($scName -like 'gp*') { [Math]::Max($reqTimeout, 180) } else { $reqTimeout }
                        $rpcPayload = @{ cmd = 'run_scenario'; scenario = $scName }
                        if ($scName -eq 'voice_pack_parity') {
                            $expectedPackId = if ($reqVpMode -eq 'None') { '' } else { $reqVpMode }
                            $rpcPayload['params'] = @{ expectedPack = $expectedPackId }
                        } elseif ($scName -eq 'gp7_real_lethal_flatline') {
                            $reloadSlot = if (-not [string]::IsNullOrEmpty($stagedSlotName)) { $stagedSlotName } else { 'ManualSave-900' }
                            $rpcPayload['params'] = @{ reloadSaveName = $reloadSlot }
                        }
                        $scRes = Invoke-GitlRpc -Payload $rpcPayload -RpcTimeoutSec $scTimeout -OutDirOverride $batchOutDir -CheckHumanPause $true
                        $bScResults.Add($scRes) | Out-Null
                        if (-not $scRes.ok) { $bFailures += 1 }
                    }
                    $bLogDeltas = Get-LogNewLines -Baseline $bLogBase -LogPaths $LogPaths
                    $bLogErrors = New-Object System.Collections.Generic.List[string]
                    foreach ($lp in $LogPaths) {
                        foreach ($ln in $bLogDeltas[$lp]) {
                            if ($ln -match '(?i)Edgerunners2078' -and $ln -match '(?i)\b(ERROR|FATAL|EXCEPTION|CRASH)\b') {
                                $bLogErrors.Add("$(Split-Path $lp -Leaf): $ln") | Out-Null
                            }
                        }
                    }
                    $bCrashAfter = @(if (Test-Path -LiteralPath $ReportQueueDir) { @(Get-ChildItem -LiteralPath $ReportQueueDir -Directory -ErrorAction SilentlyContinue | ForEach-Object { $_.Name }) } else { @() })
                    $bNewCrashes = @($bCrashAfter | Where-Object { $bCrashBefore -notcontains $_ })
                    $bOk = ($bFailures -eq 0 -and $bLogErrors.Count -eq 0 -and @($bNewCrashes).Count -eq 0)
                    $bSummaryPath = Join-Path $batchOutDir 'summary.json'
                    $bSummaryObj = [ordered]@{
                        runId              = $batchId
                        mode               = 'warm'
                        fixture            = $currentFixture2078
                        stagedSlot         = $stagedSlotName
                        staleBinaryWarning = $staleWarning
                        scenarios          = @($bScResults)
                        scenarioFailures   = $bFailures
                        newLogErrors       = @($bLogErrors)
                        newCrashes         = @($bNewCrashes)
                    }
                    Write-TextAtomic -Path $bSummaryPath -Content ($bSummaryObj | ConvertTo-Json -Depth 10)
                    Write-CpWarmResponse -BrokerRoot $BrokerRoot -RequestId $reqId -ResponseObj @{
                        ok                 = $bOk
                        exitCode           = if ($bOk) { 0 } else { 1 }
                        mode               = 'warm'
                        summaryPath        = $bSummaryPath
                        staleBinaryWarning = $staleWarning
                        error              = if (-not $bOk) { "Warm batch failed (see $bSummaryPath)" } else { '' }
                    }
                } catch {
                    $bErr = $_.Exception.Message
                    if ($bErr -match 'HUMAN_PAUSE_TRIGGERED') {
                        try { $null = Invoke-GitlRpc -Payload @{ cmd = 'cancel' } -RpcTimeoutSec 5 } catch {}
                        Write-CpWarmResponse -BrokerRoot $BrokerRoot -RequestId $reqId -ResponseObj @{ ok = $false; exitCode = 20; mode = 'warm'; error = 'Blocked by HUMAN_PAUSE' }
                        $exitCode2078 = 20
                        break
                    }
                    Write-CpWarmResponse -BrokerRoot $BrokerRoot -RequestId $reqId -ResponseObj @{ ok = $false; exitCode = 1; mode = 'warm'; error = $bErr; staleBinaryWarning = $staleWarning }
                    if ($managedProc.HasExited) { $exitCode2078 = 1; break }
                    try { $null = Invoke-GitlRpc -Payload @{ cmd = 'cancel' } -RpcTimeoutSec 5 } catch {}
                }
            }
        }
    } else {
        # 8. Execute requested scenarios
        $scenarioResults = New-Object System.Collections.ArrayList
        $scenarioFailures = 0
        foreach ($scName in $Scenarios) {
            if (Test-RunDeadlineExceeded -StartUtc $runStartUtc -MaxSec $MaxRunSeconds) {
                throw "Global -MaxRunSeconds ($MaxRunSeconds s) exceeded before scenario '$scName'."
            }
            Write-Host "Running scenario: $scName ..."
            $scTimeout = if ($scName -like 'gp*') { [Math]::Max($TimeoutSec, 180) } else { $TimeoutSec }
            $rpcPayload = @{ cmd = 'run_scenario'; scenario = $scName }
            if ($scName -eq 'voice_pack_parity') {
                $expectedPackId = if ($VoicePackMode -eq 'None') { '' } else { $VoicePackMode }
                $rpcPayload['params'] = @{ expectedPack = $expectedPackId }
            } elseif ($scName -eq 'gp7_real_lethal_flatline') {
                $reloadSlot = if (-not [string]::IsNullOrEmpty($stagedSlotName)) { $stagedSlotName } else { 'ManualSave-900' }
                $rpcPayload['params'] = @{ reloadSaveName = $reloadSlot }
            }
            $scRes = Invoke-GitlRpc -Payload $rpcPayload -RpcTimeoutSec $scTimeout
            $scenarioResults.Add($scRes) | Out-Null
            if ($scRes.ok) {
                Write-Host "[PASS] $scName ($($scRes.checks.Count) checks)" -ForegroundColor Green
            } else {
                $scErr = Get-SafePropStr -Obj $scRes -PropName 'error'
                $failedChecks = @()
                if ($null -ne $scRes.PSObject.Properties['checks'] -and $null -ne $scRes.checks) {
                    foreach ($chk in @($scRes.checks)) {
                        if (-not $chk.ok) {
                            $failedChecks += "$($chk.name)=$($chk.detail)"
                        }
                    }
                }
                $detailMsg = if (-not [string]::IsNullOrWhiteSpace($scErr)) { $scErr } else { ($failedChecks -join '; ') }
                Write-Host "[FAIL] $scName : $detailMsg" -ForegroundColor Red
                $scenarioFailures += 1
            }
        }
        $finalScenarioResults = @($scenarioResults)
        $finalScenarioFailures = $scenarioFailures
    }

    # 9. Cleanly exit game if -ExitAfterRun or -WarmServe
    if ($ExitAfterRun -or $WarmServe) {
        Write-Host 'Requesting clean game exit via RPC...'
        try { $null = Invoke-GitlRpc -Payload @{ cmd = 'exit_game' } -RpcTimeoutSec 15 } catch {}
        if (-not $managedProc.WaitForExit(15000)) {
            $null = Stop-ManagedCyberpunkProcess -ExpectedPid $managedProc.Id -ExpectedFileTimeTicks $managedTicks -RecordPath $ManagedGamePath
        }
    }

    # 10. Diff logs & crash reports BEFORE *Dev removal
    $logDeltas = Get-LogNewLines -Baseline $logBaseline -LogPaths $LogPaths
    $newLogErrors = New-Object System.Collections.Generic.List[string]
    foreach ($lp in $LogPaths) {
        foreach ($ln in $logDeltas[$lp]) {
            if ($ln -match '(?i)Edgerunners2078' -and $ln -match '(?i)\b(ERROR|FATAL|EXCEPTION|CRASH)\b') {
                $newLogErrors.Add("$(Split-Path $lp -Leaf): $ln") | Out-Null
            }
        }
    }
    $newCrashes = @()
    if (Test-Path -LiteralPath $ReportQueueDir) {
        $crashesAfter = @(Get-ChildItem -LiteralPath $ReportQueueDir -Directory -ErrorAction SilentlyContinue | ForEach-Object { $_.Name })
        $newCrashes = @($crashesAfter | Where-Object { $crashesBefore -notcontains $_ })
    }
    $finalNewLogErrors = @($newLogErrors)
    $finalNewCrashes = @($newCrashes)

    $modeTag2078 = if ($WarmServe) { 'warm' } elseif ($LaunchGame) { 'LaunchGame' } else { 'Attach' }
    $summaryObj = [ordered]@{
        runId            = $RunId
        mode             = $modeTag2078
        suite            = $Suite
        scenarios        = @($finalScenarioResults)
        scenarioFailures = $finalScenarioFailures
        newLogErrors     = @($finalNewLogErrors)
        newCrashes       = @($finalNewCrashes)
    }
    Write-TextAtomic -Path (Join-Path $RunResultsDir 'summary.json') -Content ($summaryObj | ConvertTo-Json -Depth 10)
    $summaryWritten = $true
    Write-Host "LIVE_GITL_SUMMARY: mode=$modeTag2078 scenarios=$($Scenarios.Count) failures=$finalScenarioFailures logErrors=$($finalNewLogErrors.Count) crashes=$($finalNewCrashes.Count)"
    if ($exitCode2078 -eq 0 -and ($finalScenarioFailures -gt 0 -or $finalNewLogErrors.Count -gt 0 -or $finalNewCrashes.Count -gt 0)) {
        $exitCode2078 = 1
    }
} catch {
    if ($_.Exception.Message -notmatch 'HUMAN_PAUSE_TRIGGERED') {
        Write-Host "[ERROR] Runner aborted: $($_.Exception.Message)" -ForegroundColor Red
        if ($exitCode2078 -eq 0) { $exitCode2078 = 1 }
    }
} finally {
    if ($WarmServe) {
        Remove-CpWarmSessionRecord -BrokerRoot $BrokerRoot
        Clear-CpWarmIpcDir -BrokerRoot $BrokerRoot
    }
    if (($LaunchGame -or $WarmServe) -and $null -ne $managedProc) {
        if (-not $managedProc.HasExited) {
            try { $null = Stop-ManagedCyberpunkProcess -ExpectedPid $managedProc.Id -ExpectedFileTimeTicks $managedTicks -RecordPath $ManagedGamePath } catch {}
        }
        # Write last_managed_exit.json BEFORE deleting managed_game.json (race-free attribution)
        $nowExitTicks = [DateTime]::UtcNow.Ticks
        try {
            Write-LastManagedExitRecord -RecordPath $LastManagedExitPath -GamePid $managedProc.Id -StartFileTimeTicks $managedTicks -CurrentRunId $RunId -ExitUtcTicks $nowExitTicks -SavesSettledUtcTicks $nowExitTicks
        } catch {}
        if ([System.IO.File]::Exists($ManagedGamePath)) {
            Remove-Item -LiteralPath $ManagedGamePath -Force -ErrorAction SilentlyContinue
        }
    }
    if ($voicePackSwapped) {
        $stillRunningVp = (@(Get-Process -Name 'Cyberpunk2077' -ErrorAction SilentlyContinue).Count -gt 0)
        if (-not $stillRunningVp) {
            try {
                Set-VoicePackModeInGameDir -TargetGameDir $GameDir -SourceRepoRoot $RepoRoot -Mode 'FrenchVanilla'
                Write-Host 'Restored Edgerunners2078_Voices_FrenchVanilla.archive in GameDir.'
            } catch {
                Write-Warning "Failed to restore FrenchVanilla voice pack: $($_.Exception.Message)"
            }
        }
    }
    if (-not [string]::IsNullOrEmpty($stagedSlotName) -and [System.IO.File]::Exists($SaveJournalPath)) {
        $stillRunning = (@(Get-Process -Name 'Cyberpunk2077' -ErrorAction SilentlyContinue).Count -gt 0)
        if (-not $stillRunning) {
            try { $null = Invoke-SaveJournalRecovery -JournalPath $SaveJournalPath -ExpectedSavedGamesDir $SavedGamesDir -GameIsRunning $false -BackupsDir $SaveBackupsDir -KeepCount $KeepBackupZips -WitnessedManagedCleanup $true } catch {
                Write-Warning "Save-journal teardown failed: $($_.Exception.Message)"
            }
        }
    }
    if ($LaunchGame -or $ExitAfterRun -or $WarmServe) {
        try {
            $null = Remove-CpAllDevCetHarnesses -GameDir $GameDir -ArchiveLogsToDir $RunResultsDir -BrokerRoot $BrokerRoot -IgnoreServerPid $PID
        } catch {
            Write-Warning "Failed to purge Edgerunners207*Dev harnesses: $($_.Exception.Message)"
        }
    }
    try {
        $null = Invoke-CpPruneTestResults -ResultsRoot $ResultsBaseDir -KeepLatestRuns 10 -ProtectDirs @($sessionOutDirs2078.ToArray())
    } catch {}
}
exit $exitCode2078

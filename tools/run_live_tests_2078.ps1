<#
.SYNOPSIS
    cp_lock.ps1-integrated Live GITL Test Runner for Edgerunners 2078 (Patch 2.51).
    Implements global active_save_journal.json (schemaVersion 1), managed_game.json
    (Win32 FILETIME ticks), File-RPC v2.1, pinned Codeware/Audioware pre-flight,
    extended SendInput (holds/chords/mouse), fail-closed window capture + contact sheets
    + Compare-CpPng.ps1 delta pre-filtering, recursive warm scenarios/*.lua sync,
    synchronous -StopWarm teardown, and a 100% offline -SelfTest suite.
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
    [ValidateSet('smoke', 'step3', 'step4', 'voice', 'visual', 'q204', 'all', 'gameplay', 'full', 'freeroam')]
    [string]$Suite = 'smoke',
    [ValidateSet('FrenchVanilla', 'Chatterbox', 'None')]
    [string]$VoicePackMode = 'FrenchVanilla',
    [string[]]$Scenarios = @(),
    [string]$CetModName = 'Edgerunners2078Dev',
    [string]$GameDir = 'C:\Program Files (x86)\Steam\steamapps\common\Cyberpunk 2077',
    [string]$SavedGamesDir = '',
    [int]$TimeoutSec = 120,
    [int]$HangThresholdSec = 45,
    [int]$MaxRunSeconds = 540,
    [int]$KeepBackupZips = 8
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$RepoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$CpDevkitToolsDir = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..\..\cp-devkit\tools'))
$CpGitlCommonModule = Join-Path $CpDevkitToolsDir 'CpGitlCommon.psm1'
$ComparePngScript = Join-Path $CpDevkitToolsDir 'Compare-CpPng.ps1'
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
if ([string]::IsNullOrWhiteSpace($SavedGamesDir)) {
    $SavedGamesDir = Join-Path (Join-Path (Join-Path $env:USERPROFILE 'Saved Games') 'CD Projekt Red') 'Cyberpunk 2077'
}
$ResultsBaseDir = Join-Path $RepoRoot 'tools\test_results'
$RunId = "{0}_{1}" -f ([DateTime]::UtcNow.ToString('yyyyMMdd_HHmmss')), ([Guid]::NewGuid().ToString('N').Substring(0, 8))

# Split comma-separated -Scenarios entries cleanly
$ParsedScenarios = New-Object System.Collections.Generic.List[string]
foreach ($sEntry in @($Scenarios)) {
    if (-not [string]::IsNullOrWhiteSpace($sEntry)) {
        foreach ($tok in ($sEntry -split ',')) {
            $tr = $tok.Trim()
            if (-not [string]::IsNullOrWhiteSpace($tr)) {
                $ParsedScenarios.Add($tr) | Out-Null
            }
        }
    }
}
$Scenarios = [string[]]$ParsedScenarios.ToArray()

Add-Type -AssemblyName System.Windows.Forms -ErrorAction SilentlyContinue

# ---------------------------------------------------------------------------
# Extended Hardware SendInput (Single-Key Pulse/Hold, Multi-Key Chords, Mouse)
# ---------------------------------------------------------------------------

if (-not ('Cb2078SendInputV2' -as [type])) {
    Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
using System.Threading;

public static class Cb2078SendInputV2 {
    [StructLayout(LayoutKind.Sequential)]
    public struct INPUT {
        public uint type;
        public INPUTUNION u;
    }
    [StructLayout(LayoutKind.Explicit)]
    public struct INPUTUNION {
        [FieldOffset(0)] public MOUSEINPUT mi;
        [FieldOffset(0)] public KEYBDINPUT ki;
    }
    [StructLayout(LayoutKind.Sequential)]
    public struct MOUSEINPUT {
        public int dx;
        public int dy;
        public uint mouseData;
        public uint dwFlags;
        public uint time;
        public IntPtr dwExtraInfo;
    }
    [StructLayout(LayoutKind.Sequential)]
    public struct KEYBDINPUT {
        public ushort wVk;
        public ushort wScan;
        public uint dwFlags;
        public uint time;
        public IntPtr dwExtraInfo;
    }

    [DllImport("user32.dll")]
    public static extern IntPtr GetForegroundWindow();

    [DllImport("user32.dll", SetLastError = true)]
    public static extern uint SendInput(uint nInputs, INPUT[] pInputs, int cbSize);

    private static bool SendKeyScan(ushort scan, bool isExt, bool keyUp) {
        INPUT[] arr = new INPUT[1];
        arr[0].type = 1;
        arr[0].u.ki.wVk = 0;
        arr[0].u.ki.wScan = scan;
        uint flags = 0x0008u;
        if (isExt) flags |= 0x0001u;
        if (keyUp) flags |= 0x0002u;
        arr[0].u.ki.dwFlags = flags;
        return SendInput(1, arr, Marshal.SizeOf(typeof(INPUT))) == 1u;
    }

    public static bool HoldChord(IntPtr hwnd, ushort[] scans, bool[] isExts, int holdMs, int staggerMs) {
        if (hwnd == IntPtr.Zero || scans == null || scans.Length == 0) return false;
        if (GetForegroundWindow() != hwnd) return false;
        int clampedHold = Math.Max(40, Math.Min(holdMs, 8000));
        int clampedStagger = Math.Max(0, Math.Min(staggerMs, 2000));
        bool ok = true;
        for (int i = 0; i < scans.Length; i++) {
            bool ext = (isExts != null && i < isExts.Length) ? isExts[i] : false;
            if (!SendKeyScan(scans[i], ext, false)) ok = false;
            if (clampedStagger > 0 && i + 1 < scans.Length) {
                Thread.Sleep(clampedStagger);
            }
        }
        Thread.Sleep(clampedHold);
        for (int i = scans.Length - 1; i >= 0; i--) {
            bool ext = (isExts != null && i < isExts.Length) ? isExts[i] : false;
            if (!SendKeyScan(scans[i], ext, true)) ok = false;
        }
        return ok;
    }

    public static bool MouseAction(IntPtr hwnd, int dx, int dy, int steps, string button, int holdMs) {
        return MouseAction(hwnd, dx, dy, steps, button, holdMs, 1);
    }

    public static bool MouseAction(IntPtr hwnd, int dx, int dy, int steps, string button, int holdMs, int clicks) {
        if (hwnd == IntPtr.Zero) return false;
        if (GetForegroundWindow() != hwnd) return false;
        int nSteps = Math.Max(1, Math.Min(steps, 60));
        if (dx != 0 || dy != 0) {
            int stepDx = dx / nSteps;
            int stepDy = dy / nSteps;
            int remDx = dx - (stepDx * nSteps);
            int remDy = dy - (stepDy * nSteps);
            for (int i = 0; i < nSteps; i++) {
                INPUT[] mv = new INPUT[1];
                mv[0].type = 0;
                mv[0].u.mi.dx = stepDx + (i == nSteps - 1 ? remDx : 0);
                mv[0].u.mi.dy = stepDy + (i == nSteps - 1 ? remDy : 0);
                mv[0].u.mi.dwFlags = 0x0001u;
                SendInput(1, mv, Marshal.SizeOf(typeof(INPUT)));
                if (nSteps > 1) Thread.Sleep(16);
            }
        }
        if (!string.IsNullOrEmpty(button)) {
            string b = button.ToUpperInvariant();
            uint downFlag = 0u;
            uint upFlag = 0u;
            if (b == "RIGHT") {
                downFlag = 0x0008u; upFlag = 0x0010u;
            } else if (b == "MIDDLE") {
                downFlag = 0x0020u; upFlag = 0x0040u;
            } else if (b == "LEFT") {
                downFlag = 0x0002u; upFlag = 0x0004u;
            } else {
                return false;
            }
            int nClicks = Math.Max(1, Math.Min(clicks, 8));
            int clickHold = Math.Max(40, Math.Min(holdMs > 0 ? holdMs : 80, 6000));
            for (int c = 0; c < nClicks; c++) {
                INPUT[] dn = new INPUT[1];
                dn[0].type = 0;
                dn[0].u.mi.dwFlags = downFlag;
                if (SendInput(1, dn, Marshal.SizeOf(typeof(INPUT))) != 1u) return false;
                Thread.Sleep(clickHold);
                INPUT[] up = new INPUT[1];
                up[0].type = 0;
                up[0].u.mi.dwFlags = upFlag;
                if (SendInput(1, up, Marshal.SizeOf(typeof(INPUT))) != 1u) return false;
                if (c + 1 < nClicks) Thread.Sleep(85);
            }
        }
        return true;
    }
}
"@
}

function Resolve-GitlKeySpec {
    param([string]$KeyName)
    if ([string]::IsNullOrWhiteSpace($KeyName)) { return $null }
    switch ($KeyName.Trim().ToLowerInvariant()) {
        'space'  { return @{ vk = [uint16]0x20; scan = [uint16]0x39; ext = $false } }
        'f'      { return @{ vk = [uint16]0x46; scan = [uint16]0x21; ext = $false } }
        'down'   { return @{ vk = [uint16]0x28; scan = [uint16]0x50; ext = $true  } }
        'up'     { return @{ vk = [uint16]0x26; scan = [uint16]0x48; ext = $true  } }
        'left'   { return @{ vk = [uint16]0x25; scan = [uint16]0x4B; ext = $true  } }
        'right'  { return @{ vk = [uint16]0x27; scan = [uint16]0x4D; ext = $true  } }
        'enter'  { return @{ vk = [uint16]0x0D; scan = [uint16]0x1C; ext = $false } }
        'escape' { return @{ vk = [uint16]0x1B; scan = [uint16]0x01; ext = $false } }
        'esc'    { return @{ vk = [uint16]0x1B; scan = [uint16]0x01; ext = $false } }
        'e'      { return @{ vk = [uint16]0x45; scan = [uint16]0x12; ext = $false } }
        'r'      { return @{ vk = [uint16]0x52; scan = [uint16]0x13; ext = $false } }
        't'      { return @{ vk = [uint16]0x54; scan = [uint16]0x14; ext = $false } }
        'w'      { return @{ vk = [uint16]0x57; scan = [uint16]0x11; ext = $false } }
        'a'      { return @{ vk = [uint16]0x41; scan = [uint16]0x1E; ext = $false } }
        's'      { return @{ vk = [uint16]0x53; scan = [uint16]0x1F; ext = $false } }
        'd'      { return @{ vk = [uint16]0x44; scan = [uint16]0x20; ext = $false } }
        'q'      { return @{ vk = [uint16]0x51; scan = [uint16]0x10; ext = $false } }
        'z'      { return @{ vk = [uint16]0x5A; scan = [uint16]0x2C; ext = $false } }
        'c'      { return @{ vk = [uint16]0x43; scan = [uint16]0x2E; ext = $false } }
        'x'      { return @{ vk = [uint16]0x58; scan = [uint16]0x2D; ext = $false } }
        'tab'    { return @{ vk = [uint16]0x09; scan = [uint16]0x0F; ext = $false } }
        'alt'    { return @{ vk = [uint16]0xA4; scan = [uint16]0x38; ext = $false } }
        'lshift' { return @{ vk = [uint16]0xA0; scan = [uint16]0x2A; ext = $false } }
        'shift'  { return @{ vk = [uint16]0xA0; scan = [uint16]0x2A; ext = $false } }
        'lctrl'  { return @{ vk = [uint16]0xA2; scan = [uint16]0x1D; ext = $false } }
        'ctrl'   { return @{ vk = [uint16]0xA2; scan = [uint16]0x1D; ext = $false } }
        '1'      { return @{ vk = [uint16]0x31; scan = [uint16]0x02; ext = $false } }
        '2'      { return @{ vk = [uint16]0x32; scan = [uint16]0x03; ext = $false } }
        '3'      { return @{ vk = [uint16]0x33; scan = [uint16]0x04; ext = $false } }
        '4'      { return @{ vk = [uint16]0x34; scan = [uint16]0x05; ext = $false } }
        'f5'     { return @{ vk = [uint16]0x74; scan = [uint16]0x3F; ext = $false } }
        default  { return $null }
    }
}

function Invoke-GitlKeyPulse {
    param(
        [IntPtr]$Hwnd,
        [string]$KeyName,
        [int]$Count = 1
    )
    if ($Hwnd -eq [IntPtr]::Zero) { return $false }
    $spec = Resolve-GitlKeySpec -KeyName $KeyName
    if ($null -eq $spec) { return $false }
    $n = [Math]::Max(1, [Math]::Min(10, $Count))
    for ($i = 0; $i -lt $n; $i++) {
        $ok = [CpGitlNativeV1]::SendKeyPulse($Hwnd, $spec.vk, $spec.scan, $spec.ext, $true)
        if (-not $ok) { return $false }
        if ($i -lt ($n - 1)) {
            Start-Sleep -Milliseconds 90
        }
    }
    return $true
}

function Get-GitlJsonProp {
    param([object]$Obj, [string]$Name, [object]$Default = $null)
    if ($null -eq $Obj) { return $Default }
    if ($Obj -is [System.Collections.IDictionary]) {
        if ($Obj.Contains($Name)) { return $Obj[$Name] }
        return $Default
    }
    $p = $Obj.PSObject.Properties[$Name]
    if ($null -eq $p) { return $Default }
    return $p.Value
}

function Invoke-GitlForceForegroundWithRetry {
    param(
        [IntPtr]$Hwnd,
        [int]$MaxAttempts = 5,
        [int]$RetryDelayMs = 150
    )
    if ($Hwnd -eq [IntPtr]::Zero) { return $false }
    $attempts = [Math]::Max(1, $MaxAttempts)
    for ($i = 0; $i -lt $attempts; $i++) {
        if (Invoke-CpForceForegroundWindow -Hwnd $Hwnd) {
            return $true
        }
        if ($i -lt ($attempts - 1)) {
            Start-Sleep -Milliseconds $RetryDelayMs
        }
    }
    return $false
}

function Invoke-GitlInputAction {
    param(
        [IntPtr]$Hwnd,
        [object]$InputReq
    )
    if ($Hwnd -eq [IntPtr]::Zero -or $null -eq $InputReq) {
        return [ordered]@{ ok = $false; detail = 'invalid_hwnd_or_req' }
    }

    $keyName = [string](Get-GitlJsonProp $InputReq 'key' '')
    $count = [int](Get-GitlJsonProp $InputReq 'count' 1)
    $holdMs = [int](Get-GitlJsonProp $InputReq 'holdMs' 0)
    $staggerMs = [int](Get-GitlJsonProp $InputReq 'staggerMs' 0)
    $keysArr = Get-GitlJsonProp $InputReq 'keys' $null

    $dx = [int](Get-GitlJsonProp $InputReq 'dx' (Get-GitlJsonProp $InputReq 'mouseDx' 0))
    $dy = [int](Get-GitlJsonProp $InputReq 'dy' (Get-GitlJsonProp $InputReq 'mouseDy' 0))
    $steps = [int](Get-GitlJsonProp $InputReq 'steps' (Get-GitlJsonProp $InputReq 'mouseSteps' 1))
    $button = [string](Get-GitlJsonProp $InputReq 'button' (Get-GitlJsonProp $InputReq 'mouseButton' ''))
    $clicks = [int](Get-GitlJsonProp $InputReq 'clicks' 1)

    if ($dx -ne 0 -or $dy -ne 0 -or (-not [string]::IsNullOrWhiteSpace($button))) {
        if (-not (Invoke-GitlForceForegroundWithRetry -Hwnd $Hwnd)) {
            return [ordered]@{ ok = $false; detail = 'foreground_failed_mouse' }
        }
        $okM = [Cb2078SendInputV2]::MouseAction($Hwnd, $dx, $dy, $steps, $button, $holdMs, $clicks)
        return [ordered]@{ ok = $okM; detail = "mouse dx=$dx dy=$dy steps=$steps btn=$button holdMs=$holdMs clicks=$clicks" }
    }

    if ($null -ne $keysArr -and @($keysArr).Count -gt 0) {
        $scanList = New-Object 'System.Collections.Generic.List[uint16]'
        $extList = New-Object 'System.Collections.Generic.List[bool]'
        foreach ($kItem in @($keysArr)) {
            $sp = Resolve-GitlKeySpec -KeyName ([string]$kItem)
            if ($null -eq $sp) {
                return [ordered]@{ ok = $false; detail = "unknown_chord_key=$kItem" }
            }
            $scanList.Add([uint16]$sp.scan) | Out-Null
            $extList.Add([bool]$sp.ext) | Out-Null
        }
        if (-not (Invoke-GitlForceForegroundWithRetry -Hwnd $Hwnd)) {
            return [ordered]@{ ok = $false; detail = 'foreground_failed_chord' }
        }
        $effHold = if ($holdMs -gt 0) { $holdMs } else { 150 }
        $okC = [Cb2078SendInputV2]::HoldChord($Hwnd, $scanList.ToArray(), $extList.ToArray(), $effHold, $staggerMs)
        return [ordered]@{ ok = $okC; detail = "chord=$($keysArr -join '+') holdMs=$effHold staggerMs=$staggerMs" }
    }

    $spec = Resolve-GitlKeySpec -KeyName $keyName
    if ($null -eq $spec) {
        return [ordered]@{ ok = $false; detail = "unknown_key=$keyName" }
    }
    if ($holdMs -gt 0) {
        if (-not (Invoke-GitlForceForegroundWithRetry -Hwnd $Hwnd)) {
            $fgFail = ([Cb2078SendInputV2]::GetForegroundWindow() -eq $Hwnd)
            return [ordered]@{ ok = $false; detail = "foreground_failed_hold fg=$fgFail" }
        }
        $okH = [Cb2078SendInputV2]::HoldChord($Hwnd, [uint16[]]@($spec.scan), [bool[]]@($spec.ext), $holdMs, 0)
        $fgHold = ([Cb2078SendInputV2]::GetForegroundWindow() -eq $Hwnd)
        return [ordered]@{ ok = $okH; detail = "hold key=$keyName holdMs=$holdMs fg=$fgHold" }
    }

    if (-not (Invoke-GitlForceForegroundWithRetry -Hwnd $Hwnd)) {
        $fgFail = ([Cb2078SendInputV2]::GetForegroundWindow() -eq $Hwnd)
        return [ordered]@{ ok = $false; detail = "foreground_failed_pulse fg=$fgFail" }
    }
    $okP = Invoke-GitlKeyPulse -Hwnd $Hwnd -KeyName $keyName -Count $count
    $fgPulse = ([Cb2078SendInputV2]::GetForegroundWindow() -eq $Hwnd)
    return [ordered]@{ ok = $okP; detail = "key=$keyName count=$count fg=$fgPulse" }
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
# Atomic File, Path & Warm Scenario Sync Helpers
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

function Sync-WarmScenarioFiles {
    param(
        [Parameter(Mandatory = $true)][string]$SourceHarnessDir,
        [Parameter(Mandatory = $true)][string]$DestHarnessDir
    )
    $srcRoot = Normalize-DirPath $SourceHarnessDir
    $dstRoot = Normalize-DirPath $DestHarnessDir
    $synced = New-Object 'System.Collections.Generic.List[string]'
    $pruned = New-Object 'System.Collections.Generic.List[string]'

    $srcRouter = Join-Path $srcRoot 'scenarios.lua'
    if ([System.IO.File]::Exists($srcRouter)) {
        $dstRouter = Join-Path $dstRoot 'scenarios.lua'
        $tmpRouter = "{0}.tmp.{1}.{2}" -f $dstRouter, $PID, ([Guid]::NewGuid().ToString('N').Substring(0, 8))
        [System.IO.File]::Copy($srcRouter, $tmpRouter, $true)
        try {
            if ([System.IO.File]::Exists($dstRouter)) {
                [System.IO.File]::Replace($tmpRouter, $dstRouter, [NullString]::Value)
            } else {
                [System.IO.File]::Move($tmpRouter, $dstRouter)
            }
        } finally {
            if ([System.IO.File]::Exists($tmpRouter)) {
                try { [System.IO.File]::Delete($tmpRouter) } catch {}
            }
        }
        $synced.Add('scenarios.lua') | Out-Null
    }

    $srcSubDir = Join-Path $srcRoot 'scenarios'
    $dstSubDir = Join-Path $dstRoot 'scenarios'
    $expectedSet = New-Object 'System.Collections.Generic.HashSet[string]' ([System.StringComparer]::OrdinalIgnoreCase)

    if ([System.IO.Directory]::Exists($srcSubDir)) {
        if (-not [System.IO.Directory]::Exists($dstSubDir)) {
            [System.IO.Directory]::CreateDirectory($dstSubDir) | Out-Null
        }
        $srcSubLuas = @(Get-ChildItem -LiteralPath $srcSubDir -Filter '*.lua' -File -Recurse -ErrorAction SilentlyContinue | Sort-Object FullName)
        foreach ($sf in $srcSubLuas) {
            $rel = $sf.FullName.Substring($srcSubDir.Length + 1)
            $dstFile = Join-Path $dstSubDir $rel
            $dstParent = [System.IO.Path]::GetDirectoryName($dstFile)
            if (-not [System.IO.Directory]::Exists($dstParent)) {
                [System.IO.Directory]::CreateDirectory($dstParent) | Out-Null
            }
            $tmpFile = "{0}.tmp.{1}.{2}" -f $dstFile, $PID, ([Guid]::NewGuid().ToString('N').Substring(0, 8))
            [System.IO.File]::Copy($sf.FullName, $tmpFile, $true)
            try {
                if ([System.IO.File]::Exists($dstFile)) {
                    [System.IO.File]::Replace($tmpFile, $dstFile, [NullString]::Value)
                } else {
                    [System.IO.File]::Move($tmpFile, $dstFile)
                }
            } finally {
                if ([System.IO.File]::Exists($tmpFile)) {
                    try { [System.IO.File]::Delete($tmpFile) } catch {}
                }
            }
            $dstFull = [System.IO.Path]::GetFullPath($dstFile)
            [void]$expectedSet.Add($dstFull)
            $synced.Add(("scenarios\" + $rel)) | Out-Null
        }
    }

    if ([System.IO.Directory]::Exists($dstSubDir)) {
        foreach ($df in @(Get-ChildItem -LiteralPath $dstSubDir -Filter '*.lua' -File -Recurse -ErrorAction SilentlyContinue)) {
            $dfFull = [System.IO.Path]::GetFullPath($df.FullName)
            if (-not $expectedSet.Contains($dfFull)) {
                try {
                    [System.IO.File]::Delete($dfFull)
                    $pruned.Add($df.Name) | Out-Null
                } catch {}
            }
        }
        $subDirs = @(Get-ChildItem -LiteralPath $dstSubDir -Directory -Recurse -ErrorAction SilentlyContinue | Sort-Object { $_.FullName.Length } -Descending)
        foreach ($sd in $subDirs) {
            try {
                $entries = @(Get-ChildItem -LiteralPath $sd.FullName -Force -ErrorAction SilentlyContinue)
                if ($entries.Count -eq 0) {
                    [System.IO.Directory]::Delete($sd.FullName, $false)
                }
            } catch {}
        }
    }

    return [ordered]@{
        Synced = $synced.ToArray()
        Pruned = $pruned.ToArray()
    }
}

# ---------------------------------------------------------------------------
# Pinned Codeware 1.23.1 + Audioware 1.12.3 + Stale-Archive Pre-Flight
# ---------------------------------------------------------------------------

function Assert-Cb2078AudioPluginPreFlight {
    param(
        [Parameter(Mandatory = $true)][string]$TargetGameDir,
        [string]$ExpectedCodewareSha256 = '2B50B6F33F8F302C25CDFBBACF16C08C906B81B8E972312EBD0ADAE52AB9993F',
        [string]$ExpectedAudiowareSha256 = '547846096CAA5F6B4287BA48BF7FF67663882307187CC5696C117D9525A2C755'
    )
    $gd = Normalize-DirPath $TargetGameDir
    $cwDllPath = Join-Path $gd 'red4ext\plugins\Codeware\Codeware.dll'
    $awDllPath = Join-Path $gd 'red4ext\plugins\audioware\audioware.dll'
    $cwGlobalPath = Join-Path $gd 'red4ext\plugins\Codeware\Scripts\Codeware.Global.reds'
    $awNativesPath = Join-Path $gd 'r6\scripts\Audioware\Natives.reds'
    $awCallbackPath = Join-Path $gd 'r6\scripts\Audioware\Callback.reds'
    $awCodewarePath = Join-Path $gd 'r6\scripts\Audioware\Codeware.reds'
    $awDynPath = Join-Path $gd 'r6\scripts\Audioware\Event\Dynamic.reds'
    $awEvCbPath = Join-Path $gd 'r6\scripts\Audioware\Event\Callback.reds'
    $audiosYmlPath = Join-Path $gd 'r6\audioware\Edgerunners2078\audios.yml'

    foreach ($fp in @($cwDllPath, $awDllPath, $cwGlobalPath, $awNativesPath, $awCallbackPath, $awCodewarePath, $awDynPath, $awEvCbPath, $audiosYmlPath)) {
        if (-not [System.IO.File]::Exists($fp)) {
            throw "PRE_FLIGHT_DEP_FAIL missing required file: $fp"
        }
    }

    $cwHash = (Get-FileHash -LiteralPath $cwDllPath -Algorithm SHA256).Hash
    $awHash = (Get-FileHash -LiteralPath $awDllPath -Algorithm SHA256).Hash
    if (-not $cwHash.Equals($ExpectedCodewareSha256, [StringComparison]::OrdinalIgnoreCase)) {
        throw "PRE_FLIGHT_DEP_FAIL Codeware.dll SHA-256 mismatch (expected $ExpectedCodewareSha256, got $cwHash)"
    }
    if (-not $awHash.Equals($ExpectedAudiowareSha256, [StringComparison]::OrdinalIgnoreCase)) {
        throw "PRE_FLIGHT_DEP_FAIL audioware.dll SHA-256 mismatch (expected $ExpectedAudiowareSha256, got $awHash)"
    }

    # Verify REDscript 1.0.5 normalized .reds shims (exact sync_dep_scripts.ps1 contracts)
    $cwOldSig = 'public native func GetInnerNode(index: Int32) -> script_ref<worldCookedGenericProxyMeshInnerNode>'
    $cwNewSig = 'public native func GetInnerNode(index: Int32) -> script_ref<worldCookedMeshInnerNode>'
    $cwGlobalTxt = [System.IO.File]::ReadAllText($cwGlobalPath)
    if ($cwGlobalTxt.Contains($cwOldSig) -or (-not $cwGlobalTxt.Contains($cwNewSig))) {
        throw 'PRE_FLIGHT_DEP_FAIL Codeware.Global.reds missing REDscript 1.0.5 GetInnerNode normalization (run tools/install_audio_deps.ps1).'
    }
    $awCbOldSig = 'board.SetVariant(GetAllBlackboardDefs().UIGameData.HideDialogLine, [this.line.id], true);'
    $awCbTxt = [System.IO.File]::ReadAllText($awCallbackPath)
    if ($awCbTxt.Contains($awCbOldSig) -or (-not $awCbTxt.Contains('let cbLineIds: array<CRUID> = [this.line.id];'))) {
        throw 'PRE_FLIGHT_DEP_FAIL Audioware/Callback.reds missing REDscript 1.0.5 array-literal normalization.'
    }
    $awCodOldSig = 'board.SetVariant(GetAllBlackboardDefs().UIGameData.ShowDialogLine, ToVariant([line]), true);'
    $awCodTxt = [System.IO.File]::ReadAllText($awCodewarePath)
    if ($awCodTxt.Contains($awCodOldSig) -or (-not $awCodTxt.Contains('let cbLines: array<scnDialogLineData> = [line];'))) {
        throw 'PRE_FLIGHT_DEP_FAIL Audioware/Codeware.reds missing REDscript 1.0.5 array-literal normalization.'
    }

    if ((New-Object System.IO.FileInfo($audiosYmlPath)).Length -le 0) {
        throw "PRE_FLIGHT_DEP_FAIL empty Audioware manifest: $audiosYmlPath"
    }

    # Fail closed if retired .bnk/.wem archives remain in <GameDir>\archive\pc\mod
    $modArchDir = Join-Path $gd 'archive\pc\mod'
    if ([System.IO.Directory]::Exists($modArchDir)) {
        $staleArchives = @(
            Get-ChildItem -LiteralPath $modArchDir -Filter 'Edgerunners2078_Audio.archive' -File -ErrorAction SilentlyContinue
            Get-ChildItem -LiteralPath $modArchDir -Filter 'Edgerunners2078_Voices_*.archive' -File -ErrorAction SilentlyContinue
        )
        if ($staleArchives.Count -gt 0) {
            throw ("PRE_FLIGHT_DEP_FAIL retired Wwise audio/voice archives still present in GameDir (run deploy_to_gamedir.ps1 -Force): {0}" -f ($staleArchives.Name -join ', '))
        }
    }

    return $true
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
    return [bool](Stop-CpManagedCyberpunkProcess -ExpectedPid $ExpectedPid -ExpectedFileTimeTicks $ExpectedFileTimeTicks -RecordPath $RecordPath)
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
            $fs = [System.IO.File]::Open($p, [System.IO.FileMode]::Open, [System.IO.FileAccess]::Read, [System.IO.FileShare]::ReadWrite)
            try {
                $sr = New-Object System.IO.StreamReader($fs, [System.Text.Encoding]::UTF8, $true)
                try {
                    $fl = $sr.ReadLine()
                    if ($null -ne $fl) { $firstLine = $fl }
                } finally {
                    $sr.Dispose()
                }
            } finally {
                $fs.Dispose()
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
# Fail-Closed Window Capture, Contact Sheets & Compare-CpPng.ps1 Pre-Filter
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
    if ($TargetHwnd -eq [IntPtr]::Zero) {
        return [ordered]@{
            ok             = $false
            interiorLitPct = 0.0
            reason         = 'zero_hwnd_fail_closed'
        }
    }

    $capOk = Capture-CpGameWindowPng -Hwnd $TargetHwnd -OutPath $OutPath -MaxAttempts 12 -SleepMs 250
    if (-not $capOk -or (-not [System.IO.File]::Exists($OutPath))) {
        return [ordered]@{
            ok             = $false
            interiorLitPct = 0.0
            reason         = 'Capture-CpGameWindowPng_failed'
        }
    }

    # File-lock-free interior lit check (reject black-interior loading-bar/toast frames)
    $litRatio = 0.0
    $ms = $null
    $bmp = $null
    try {
        $bytes = [System.IO.File]::ReadAllBytes($OutPath)
        $ms = New-Object System.IO.MemoryStream(,$bytes)
        $bmp = New-Object System.Drawing.Bitmap($ms)
        $litRatio = Get-BitmapInteriorLitRatio -Bitmap $bmp
    } finally {
        if ($null -ne $bmp) { $bmp.Dispose() }
        if ($null -ne $ms) { $ms.Dispose() }
    }

    $isBlack = ($litRatio -lt 0.15)
    if ($isBlack) {
        try { [System.IO.File]::Delete($OutPath) } catch {}
    }

    return [ordered]@{
        ok             = (-not $isBlack)
        interiorLitPct = [Math]::Round($litRatio * 100.0, 1)
        reason         = if ($isBlack) { 'interior_near_black' } else { 'ok' }
    }
}

function Get-PngDimensionsSafe {
    param([Parameter(Mandatory = $true)][string]$Path)
    $res = [ordered]@{ Ok = $false; Width = 0; Height = 0 }
    if (-not [System.IO.File]::Exists($Path)) { return $res }
    try {
        $fs = New-Object System.IO.FileStream($Path, [System.IO.FileMode]::Open, [System.IO.FileAccess]::Read, [System.IO.FileShare]::ReadWrite)
        try {
            $hdr = New-Object byte[] 24
            $read = $fs.Read($hdr, 0, 24)
            if ($read -eq 24 -and
                $hdr[0] -eq 0x89 -and $hdr[1] -eq 0x50 -and $hdr[2] -eq 0x4E -and $hdr[3] -eq 0x47 -and
                $hdr[12] -eq 0x49 -and $hdr[13] -eq 0x48 -and $hdr[14] -eq 0x44 -and $hdr[15] -eq 0x52) {
                $w = ([int]$hdr[16] -shl 24) -bor ([int]$hdr[17] -shl 16) -bor ([int]$hdr[18] -shl 8) -bor [int]$hdr[19]
                $h = ([int]$hdr[20] -shl 24) -bor ([int]$hdr[21] -shl 16) -bor ([int]$hdr[22] -shl 8) -bor [int]$hdr[23]
                if ($w -gt 0 -and $h -gt 0) {
                    $res.Ok = $true
                    $res.Width = $w
                    $res.Height = $h
                }
            }
        } finally {
            $fs.Dispose()
        }
    } catch {}
    return $res
}

function Invoke-Cb2078ComparePngDeltas {
    param(
        [Parameter(Mandatory = $true)][string]$ImageDir,
        [double]$BlackMaxLitRatio = 0.15
    )
    $deltas = New-Object 'System.Collections.Generic.List[object]'
    $anomalies = New-Object 'System.Collections.Generic.List[string]'

    if ([string]::IsNullOrWhiteSpace($ImageDir) -or (-not [System.IO.Directory]::Exists($ImageDir)) -or (-not [System.IO.File]::Exists($ComparePngScript))) {
        return [ordered]@{
            Deltas    = @()
            Anomalies = @()
        }
    }

    $rawPngs = @(Get-ChildItem -LiteralPath $ImageDir -Filter '*.png' -File -ErrorAction SilentlyContinue |
        Where-Object { $_.Name -notmatch '^contact_sheet_.*\.png$' -and $_.Name -notmatch '^diff_.*\.png$' } |
        Sort-Object Name)

    if ($rawPngs.Count -eq 1) {
        $single = $rawPngs[0]
        try {
            $cmp = & $ComparePngScript -ReferencePath $single.FullName -CandidatePath $single.FullName -BlackMaxLitRatio $BlackMaxLitRatio
            $deltas.Add([ordered]@{
                reference         = $single.Name
                candidate         = $single.Name
                litPixelRatio     = [Math]::Round([double]$cmp.LitPixelRatio, 4)
                isBlack           = [bool]$cmp.IsBlack
                isIdentical       = $false
                resolutionChanged = $false
                mean              = 0.0
                p99               = 0.0
                max               = 0
            }) | Out-Null
            if ([bool]$cmp.IsBlack) {
                $anomalies.Add("BLACK_FRAME: $($single.Name) (litRatio=$([Math]::Round([double]$cmp.LitPixelRatio, 4)))") | Out-Null
            }
        } catch {
            $anomalies.Add("COMPARE_ERROR: $($single.Name): $($_.Exception.Message)") | Out-Null
        }
    } elseif ($rawPngs.Count -ge 2) {
        for ($i = 1; $i -lt $rawPngs.Count; $i++) {
            $prevF = $rawPngs[$i - 1]
            $currF = $rawPngs[$i]
            try {
                $prevDim = Get-PngDimensionsSafe -Path $prevF.FullName
                $currDim = Get-PngDimensionsSafe -Path $currF.FullName
                if ($prevDim.Ok -and $currDim.Ok -and ($prevDim.Width -ne $currDim.Width -or $prevDim.Height -ne $currDim.Height)) {
                    $refLitRatio = -1.0
                    $refIsBlack = $false
                    if ($i -eq 1) {
                        $cmpPrev = & $ComparePngScript -ReferencePath $prevF.FullName -CandidatePath $prevF.FullName -BlackMaxLitRatio $BlackMaxLitRatio
                        $refLitRatio = [Math]::Round([double]$cmpPrev.LitPixelRatio, 4)
                        $refIsBlack = [bool]$cmpPrev.IsBlack
                        if ($refIsBlack) {
                            $anomalies.Add("BLACK_FRAME: $($prevF.Name) (litRatio=$refLitRatio)") | Out-Null
                        }
                    }
                    $cmpCurr = & $ComparePngScript -ReferencePath $currF.FullName -CandidatePath $currF.FullName -BlackMaxLitRatio $BlackMaxLitRatio
                    $deltas.Add([ordered]@{
                        reference         = $prevF.Name
                        candidate         = $currF.Name
                        litPixelRatio     = [Math]::Round([double]$cmpCurr.LitPixelRatio, 4)
                        refLitPixelRatio  = $refLitRatio
                        isBlack           = [bool]$cmpCurr.IsBlack
                        referenceIsBlack  = $refIsBlack
                        isIdentical       = $false
                        resolutionChanged = $true
                        prevDimensions    = "$($prevDim.Width)x$($prevDim.Height)"
                        currDimensions    = "$($currDim.Width)x$($currDim.Height)"
                        mean              = 0.0
                        p99               = 0.0
                        max               = 0
                    }) | Out-Null
                    if ([bool]$cmpCurr.IsBlack) {
                        $anomalies.Add("BLACK_FRAME: $($currF.Name) (litRatio=$([Math]::Round([double]$cmpCurr.LitPixelRatio, 4)))") | Out-Null
                    }
                } else {
                    $cmp = & $ComparePngScript -ReferencePath $prevF.FullName -CandidatePath $currF.FullName -BlackMaxLitRatio $BlackMaxLitRatio
                    $deltas.Add([ordered]@{
                        reference          = $prevF.Name
                        candidate          = $currF.Name
                        litPixelRatio      = [Math]::Round([double]$cmp.LitPixelRatio, 4)
                        refLitPixelRatio   = [Math]::Round([double]$cmp.ReferenceLitPixelRatio, 4)
                        isBlack            = [bool]$cmp.IsBlack
                        referenceIsBlack   = [bool]$cmp.ReferenceIsBlack
                        isIdentical        = [bool]$cmp.IsIdentical
                        resolutionChanged  = $false
                        mean               = [Math]::Round([double]$cmp.Mean, 3)
                        p99                = [Math]::Round([double]$cmp.P99, 3)
                        max                = [int]$cmp.Max
                    }) | Out-Null
                    if ($i -eq 1 -and [bool]$cmp.ReferenceIsBlack) {
                        $anomalies.Add("BLACK_FRAME: $($prevF.Name) (litRatio=$([Math]::Round([double]$cmp.ReferenceLitPixelRatio, 4)))") | Out-Null
                    }
                    if ([bool]$cmp.IsBlack) {
                        $anomalies.Add("BLACK_FRAME: $($currF.Name) (litRatio=$([Math]::Round([double]$cmp.LitPixelRatio, 4)))") | Out-Null
                    }
                    if ([bool]$cmp.IsIdentical) {
                        $anomalies.Add("IDENTICAL_FRAMES: $($prevF.Name) == $($currF.Name)") | Out-Null
                    }
                }
            } catch {
                $anomalies.Add("COMPARE_ERROR: $($prevF.Name) vs $($currF.Name): $($_.Exception.Message)") | Out-Null
            }
        }
    }

    return [ordered]@{
        Deltas    = $deltas.ToArray()
        Anomalies = $anomalies.ToArray()
    }
}

function Invoke-Cb2078PostCaptureQa {
    param([Parameter(Mandatory = $true)][string]$ImageDir)
    $rawShots = @(Get-ChildItem -LiteralPath $ImageDir -Filter '*.png' -File -ErrorAction SilentlyContinue |
        Where-Object { $_.Name -notmatch '^contact_sheet_.*\.png$' -and $_.Name -notmatch '^diff_.*\.png$' } |
        Sort-Object Name | ForEach-Object { $_.Name })

    $contactSheets = @()
    if ($rawShots.Count -ge 4) {
        try {
            $contactSheets = @(New-CpContactSheetPng -ImageDir $ImageDir -MinScreenshots 4 -MaxTilesPerSheet 9 -MaxBytes 2000000)
        } catch {
            Write-Warning ("Contact sheet stitch failed in {0}: {1}" -f $ImageDir, $_.Exception.Message)
        }
    }

    $cmpRes = Invoke-Cb2078ComparePngDeltas -ImageDir $ImageDir
    return [ordered]@{
        screenshots    = @($rawShots)
        contactSheets  = @($contactSheets)
        frameDeltas    = @($cmpRes.Deltas)
        frameAnomalies = @($cmpRes.Anomalies)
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

function Resolve-AutoMaxRunSeconds {
    param(
        [int]$ScenarioCount,
        [string]$SuiteName = '',
        [int]$EnvMaxRunSeconds = 0
    )
    $eff = 540
    if ($ScenarioCount -gt 1) {
        $eff = [Math]::Max(540, 180 + ($ScenarioCount * 95))
    }
    if ($SuiteName -eq 'all') {
        $eff = [Math]::Max($eff, 840)
    } elseif ($SuiteName -eq 'gameplay') {
        $eff = [Math]::Max($eff, 1200)
    } elseif ($SuiteName -eq 'full') {
        $eff = [Math]::Max($eff, 1800)
    }
    if ($EnvMaxRunSeconds -gt 0) {
        $clamp = [Math]::Max(120, $EnvMaxRunSeconds - 30)
        if ($eff -gt $clamp) {
            $eff = $clamp
        }
    }
    return $eff
}

function Test-ShouldReloadBeforeColdScenario {
    param(
        [int]$ScenarioIndex,
        [string]$NextScenario,
        [string]$PrevScenario = '',
        [bool]$PrevFailed = $false,
        [string]$StagedSlotName = ''
    )
    if ($ScenarioIndex -le 0 -or [string]::IsNullOrWhiteSpace($StagedSlotName)) {
        return $false
    }
    if ($PrevFailed) {
        return $true
    }
    if ($NextScenario -match '^(gp_|vqa_)' -or $NextScenario -in @('full_reset_wipe', 'destructive_state_fuzz')) {
        return $true
    }
    if ($PrevScenario -match '^(gp_|vqa_|step3_|step4_)' -or $PrevScenario -in @('full_reset_wipe', 'destructive_state_fuzz')) {
        return $true
    }
    return $false
}

function Resolve-SuiteScenarios {
    param([string]$SuiteName)
    $smokeSc = @(
        's0_q204_gate_and_boot',
        'step1_lucy_wait1_vik_wakeup',
        'step2_prep_and_lucy_wait2'
    )
    $step3Sc = @(
        'step3_branch2_flathead_penthouse_murder',
        'step3_branch1_king_dead_metal_detector',
        'step3_branch3_no_flathead_loud'
    )
    $step4Sc = @(
        'step4_notell_motel_and_traps',
        'step4_kiwi_alive_verdict_revoke_and_burnout',
        'step4_kiwi_dead_branch_complete'
    )
    $voiceSc = @(
        'vo_manifest_43_durations_and_packs',
        'vo_playback_cutoff_pause_and_gender',
        'vo_hud_subtitle_lifecycle'
    )
    $freeroamSc = @(
        'freeroam_organic_kickoff'
    )
    $q204Sc = @(
        'gp_q204_and_cb2076_coinstall_gates'
    )
    $gameplaySc = @(
        'gp_act1_warmups_real_combat',
        'gp_act1_lucy_wait1_time_and_hub',
        'gp_act2_sms_ui_and_spatial_ignores',
        'gp_act2_allfoods_and_meredith_escape',
        'gp_act2_judy_safezone_and_retreat',
        'gp_act3_konpeki_doors_branch2_and_escape',
        'gp_act3_konpeki_branch1_and_branch3',
        'gp_act4_notell_door_bosses_and_corridor',
        'gp_act4_real_lethal_flatline',
        'gp_act4_kiwi_verdict_and_kiwi_dead',
        'gp_onrestored_save_reload_matrix'
    )
    $visualSc = @(
        'vqa_act1_act2_cast_and_encounters',
        'vqa_act3_act4_konpeki_notell_and_subtitles'
    )
    $allSc = @($smokeSc + $step3Sc + $step4Sc)

    if ($SuiteName -eq 'smoke') {
        return $smokeSc
    } elseif ($SuiteName -eq 'step3') {
        return $step3Sc
    } elseif ($SuiteName -eq 'step4') {
        return $step4Sc
    } elseif ($SuiteName -eq 'voice') {
        return $voiceSc
    } elseif ($SuiteName -eq 'q204') {
        return $q204Sc
    } elseif ($SuiteName -eq 'freeroam') {
        return $freeroamSc
    } elseif ($SuiteName -eq 'gameplay') {
        return $gameplaySc
    } elseif ($SuiteName -eq 'visual') {
        return $visualSc
    } elseif ($SuiteName -eq 'all') {
        return $allSc
    } elseif ($SuiteName -eq 'full') {
        return @($allSc + $voiceSc + $q204Sc + $gameplaySc + $visualSc)
    }
    throw "Unknown -Suite '$SuiteName'. Valid suites: smoke, step3, step4, voice, visual, q204, freeroam, all, gameplay, full."
}

function Resolve-DefaultSaveFixture {
    param(
        [string]$SuiteName = 'smoke',
        [string[]]$ScenarioList = @()
    )
    if (@($ScenarioList).Count -gt 0) {
        $allFreeRoam = $true
        foreach ($sc in @($ScenarioList)) {
            $n = [string]$sc
            if ($n -ne 'freeroam_organic_kickoff' -and $n -notmatch '^gp_(act[1-4]|onrestored)' -and $n -notmatch '^vqa_') {
                $allFreeRoam = $false
                break
            }
        }
        if ($allFreeRoam) { return 'S1_FreeRoam_Base' }
        return 'S0_PostEnding_Base'
    }
    if ($SuiteName -eq 'gameplay' -or $SuiteName -eq 'freeroam' -or $SuiteName -eq 'visual') {
        return 'S1_FreeRoam_Base'
    }
    return 'S0_PostEnding_Base'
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
            Write-Host "[FAIL] $Name -> $($_.Exception.Message) | $($_.ScriptStackTrace)" -ForegroundColor Red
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

        Run-UnitTest 'Log baseline-diff + truncation reset + FileShare.ReadWrite lock safety' {
            $logF = Join-Path $stRoot 'test.log'
            Write-TextAtomic -Path $logF -Content "line1`nline2`n"
            $lockWriter = [System.IO.File]::Open($logF, [System.IO.FileMode]::Open, [System.IO.FileAccess]::Write, [System.IO.FileShare]::ReadWrite)
            try {
                $base = Get-LogBaseline -LogPaths @($logF)
            } finally {
                $lockWriter.Dispose()
            }
            [System.IO.File]::AppendAllText($logF, "line3`n")
            $d1 = Get-LogNewLines -Baseline $base -LogPaths @($logF)
            if ($d1[$logF].Count -ne 1 -or $d1[$logF][0] -ne 'line3') { throw 'Append diff failed' }
            Write-TextAtomic -Path $logF -Content "rotated1`nrotated2`n"
            $d2 = Get-LogNewLines -Baseline $base -LogPaths @($logF)
            if ($d2[$logF].Count -ne 2 -or $d2[$logF][0] -ne 'rotated1') { throw 'Truncation reset failed' }
        }

        Run-UnitTest 'active_save_journal.json schemaVersion=1 + replay + alive-game refusal' {
            $fakeSaves = Join-Path $stRoot 'saves'
            $fakeState = Join-Path $stRoot 'broker_state'
            $fakeAuto = Join-Path $fakeSaves 'AutoSave-0'
            $fakeFixture = Join-Path $stRoot 'fixture'
            $fakeBak = Join-Path $stRoot 'backups'
            $fakeJournal = Join-Path $stRoot 'active_save_journal.json'
            New-Item -ItemType Directory -Path $fakeState, $fakeAuto, $fakeFixture -Force | Out-Null
            Write-TextAtomic -Path (Join-Path $fakeAuto 'sav.dat') -Content 'orig_auto'
            Write-TextAtomic -Path (Join-Path $fakeFixture 'metadata.9.json') -Content '{"v":1}'
            Write-TextAtomic -Path (Join-Path $fakeFixture 'sav.dat') -Content 'fixture_sav'

            $slot = Stage-DisposableSaveFixture -FixtureDir $fakeFixture -TargetSavedGamesDir $fakeSaves -JournalPath $fakeJournal -BackupsDir $fakeBak -CurrentRunId 'st_run1'
            if ($slot -ne 'ManualSave-900') { throw "Expected ManualSave-900, got $slot" }

            $refusedAlive = $false
            try { $null = Invoke-SaveJournalRecovery -JournalPath $fakeJournal -ExpectedSavedGamesDir $fakeSaves -GameIsRunning $true -StateDir $fakeState } catch { $refusedAlive = $true }
            if (-not $refusedAlive) { throw 'Expected refusal while game running' }

            Write-TextAtomic -Path (Join-Path $fakeAuto 'sav.dat') -Content 'mutated'
            $fakeAuto1 = Join-Path $fakeSaves 'AutoSave-1'; New-Item -ItemType Directory -Path $fakeAuto1 | Out-Null
            Write-TextAtomic -Path (Join-Path $fakeAuto1 'sav.dat') -Content 'new_auto'

            $okRec = Invoke-SaveJournalRecovery -JournalPath $fakeJournal -ExpectedSavedGamesDir $fakeSaves -GameIsRunning $false -BackupsDir $fakeBak -StateDir $fakeState
            if (-not $okRec) { throw 'Recovery returned false' }
            if (Test-Path -LiteralPath (Join-Path $fakeSaves 'ManualSave-900')) { throw 'Staged slot not removed' }
            if (Test-Path -LiteralPath $fakeAuto1) { throw 'New AutoSave-1 not removed' }
            $restoredText = Get-Content -LiteralPath (Join-Path $fakeAuto 'sav.dat') -Raw
            if ($restoredText -ne 'orig_auto') { throw "AutoSave-0 not restored: $restoredText" }
        }

        Run-UnitTest 'Invoke-PruneSaveBackups rotation, active-journal protection & recovery hook' {
            $delMissing = Invoke-PruneSaveBackups -BackupsDir (Join-Path $stRoot 'does_not_exist') -KeepCount 3
            if ($delMissing -ne 0) { throw "Expected 0 deleted for missing dir, got $delMissing" }
            $delBlank = Invoke-PruneSaveBackups -BackupsDir '' -KeepCount 3
            if ($delBlank -ne 0) { throw "Expected 0 deleted for blank dir, got $delBlank" }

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

            Write-TextAtomic -Path $protJournal -Content '{corrupt_json'
            $delCorrupt = Invoke-PruneSaveBackups -BackupsDir $bakDir -JournalPath $protJournal -KeepCount 1
            if ($delCorrupt -ne 0) { throw "Corrupt active journal must skip pruning, got $delCorrupt" }
            Remove-Item -LiteralPath $protJournal -Force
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

        Run-UnitTest 'Interior-aware near-black detector & fail-closed Capture-ScreenPng(Zero)' {
            $bBlack = New-Object System.Drawing.Bitmap(200, 120)
            $bLoading = New-Object System.Drawing.Bitmap(200, 120)
            $bLit = New-Object System.Drawing.Bitmap(200, 120)
            try {
                $gLoad = [System.Drawing.Graphics]::FromImage($bLoading)
                $gLoad.Clear([System.Drawing.Color]::FromArgb(0, 0, 0))
                $redBrush = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(230, 40, 40))
                $gLoad.FillRectangle($redBrush, 166, 4, 30, 10)
                $redBrush.Dispose()
                $gLoad.Dispose()

                $g = [System.Drawing.Graphics]::FromImage($bLit)
                $g.Clear([System.Drawing.Color]::FromArgb(40, 80, 120))
                $g.Dispose()

                if (-not (Test-BitmapIsNearBlack -Bitmap $bBlack)) { throw 'Failed to detect pure black frame' }
                if (-not (Test-BitmapIsNearBlack -Bitmap $bLoading)) { throw 'Failed to reject loading-bar frame' }
                if (Test-BitmapIsNearBlack -Bitmap $bLit) { throw 'False positive black frame on lit bitmap' }
            } finally {
                $bBlack.Dispose()
                $bLoading.Dispose()
                $bLit.Dispose()
            }
            $zeroCap = Capture-ScreenPng -OutPath (Join-Path $stRoot 'zero.png') -TargetHwnd ([IntPtr]::Zero)
            if ($zeroCap.ok -ne $false -or (Test-Path -LiteralPath (Join-Path $stRoot 'zero.png'))) {
                throw 'Capture-ScreenPng must fail closed on IntPtr.Zero without writing PNG'
            }
        }

        Run-UnitTest 'Extended SendInput key map & zero-HWND fail-closed (hold/chord/mouse)' {
            foreach ($k in @('w', 'a', 's', 'd', 'f', 'r', '1', 'escape', 'space', 'lctrl', 'f5')) {
                if ($null -eq (Resolve-GitlKeySpec -KeyName $k)) { throw "Missing key spec for '$k'" }
            }
            if ($null -ne (Resolve-GitlKeySpec -KeyName 'nonexistent_key_xyz')) { throw 'Expected null for unknown key' }
            $rHold = Invoke-GitlInputAction -Hwnd ([IntPtr]::Zero) -InputReq ([PSCustomObject]@{ key = 'w'; holdMs = 300 })
            $rChord = Invoke-GitlInputAction -Hwnd ([IntPtr]::Zero) -InputReq ([PSCustomObject]@{ keys = @('w', 'lshift'); holdMs = 200; staggerMs = 25 })
            $rMouse = Invoke-GitlInputAction -Hwnd ([IntPtr]::Zero) -InputReq ([PSCustomObject]@{ dx = 20; dy = 0; steps = 2; button = 'left'; holdMs = 80 })
            if ($rHold.ok -or $rChord.ok -or $rMouse.ok) {
                throw 'Invoke-GitlInputAction must fail closed on IntPtr.Zero'
            }
            $rUnk = Invoke-GitlInputAction -Hwnd ([IntPtr]1) -InputReq ([PSCustomObject]@{ id = 'st1'; key = 'nonexistent_key_xyz'; count = 1 })
            if ($rUnk.ok -or $rUnk.detail -ne 'unknown_key=nonexistent_key_xyz') {
                throw "Invoke-GitlInputAction non-zero HWND property parsing failed: $($rUnk.detail)"
            }
            if (Invoke-GitlForceForegroundWithRetry -Hwnd ([IntPtr]::Zero) -MaxAttempts 2 -RetryDelayMs 1) {
                throw 'Invoke-GitlForceForegroundWithRetry must fail closed on IntPtr.Zero'
            }
            if (Invoke-GitlForceForegroundWithRetry -Hwnd ([IntPtr]1) -MaxAttempts 2 -RetryDelayMs 1) {
                throw 'Invoke-GitlForceForegroundWithRetry must fail closed on invalid HWND'
            }
        }

        Run-UnitTest 'Process hang detector & Test-RunDeadlineExceeded' {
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
                throw 'False positive hang on 1601-01-01 sentinel'
            }
            if (Test-RunDeadlineExceeded -StartUtc $now.AddSeconds(-30) -MaxSec 60 -NowUtc $now) { throw 'False deadline at 30/60' }
            if (-not (Test-RunDeadlineExceeded -StartUtc $now.AddSeconds(-65) -MaxSec 60 -NowUtc $now)) { throw 'Missed deadline at 65/60' }
        }

        Run-UnitTest 'Resolve-SuiteScenarios & Resolve-DefaultSaveFixture routing' {
            if (@(Resolve-SuiteScenarios -SuiteName 'smoke').Count -ne 3) { throw 'Expected 3 scenarios for smoke' }
            if (@(Resolve-SuiteScenarios -SuiteName 'voice').Count -ne 3) { throw 'Expected 3 scenarios for voice' }
            if (@(Resolve-SuiteScenarios -SuiteName 'visual').Count -ne 2) { throw 'Expected 2 scenarios for visual' }
            if (@(Resolve-SuiteScenarios -SuiteName 'q204').Count -ne 1) { throw 'Expected 1 scenario for q204' }
            if (@(Resolve-SuiteScenarios -SuiteName 'freeroam').Count -ne 1) { throw 'Expected 1 scenario for freeroam' }
            if (@(Resolve-SuiteScenarios -SuiteName 'all').Count -ne 9) { throw 'Expected 9 scenarios for all' }
            if (@(Resolve-SuiteScenarios -SuiteName 'gameplay').Count -ne 11) { throw 'Expected 11 scenarios for gameplay' }
            if (@(Resolve-SuiteScenarios -SuiteName 'full').Count -ne 26) { throw 'Expected 26 scenarios for full' }
            $refusedUnknown = $false
            try { $null = Resolve-SuiteScenarios -SuiteName 'nonexistent_suite' } catch { $refusedUnknown = $true }
            if (-not $refusedUnknown) { throw 'Expected unknown suite to fail closed' }
            if ((Resolve-DefaultSaveFixture -SuiteName 'gameplay') -ne 'S1_FreeRoam_Base') { throw 'gameplay suite must default to S1_FreeRoam_Base' }
            if ((Resolve-DefaultSaveFixture -SuiteName 'freeroam') -ne 'S1_FreeRoam_Base') { throw 'freeroam suite must default to S1_FreeRoam_Base' }
            if ((Resolve-DefaultSaveFixture -SuiteName 'visual') -ne 'S1_FreeRoam_Base') { throw 'visual suite must default to S1_FreeRoam_Base' }
            if ((Resolve-DefaultSaveFixture -SuiteName 'smoke') -ne 'S0_PostEnding_Base') { throw 'smoke suite must default to S0_PostEnding_Base' }
            if ((Resolve-DefaultSaveFixture -SuiteName 'voice') -ne 'S0_PostEnding_Base') { throw 'voice suite must default to S0_PostEnding_Base' }
            if ((Resolve-DefaultSaveFixture -SuiteName 'q204') -ne 'S0_PostEnding_Base') { throw 'q204 suite must default to S0_PostEnding_Base' }
            if ((Resolve-DefaultSaveFixture -ScenarioList @('gp_act1_warmups_real_combat', 'gp_act2_allfoods_and_meredith_escape')) -ne 'S1_FreeRoam_Base') { throw 'Act 1-4 combat probes must default to S1_FreeRoam_Base' }
            if ((Resolve-DefaultSaveFixture -ScenarioList @('vqa_act1_act2_cast_and_encounters', 'vqa_act3_act4_konpeki_notell_and_subtitles')) -ne 'S1_FreeRoam_Base') { throw 'vqa_* probes must default to S1_FreeRoam_Base' }
            if ((Resolve-DefaultSaveFixture -ScenarioList @('gp_q204_and_cb2076_coinstall_gates')) -ne 'S0_PostEnding_Base') { throw 'gp_q204_and_cb2076_coinstall_gates must default to S0_PostEnding_Base' }
        }

        Run-UnitTest 'Assert-Cb2078AudioPluginPreFlight (DLL hashes, 1.0.5 shims, audios.yml, stale archive ban)' {
            $pfGd = Join-Path $stRoot 'pf_gd'
            $cwDll = Join-Path $pfGd 'red4ext\plugins\Codeware\Codeware.dll'
            $awDll = Join-Path $pfGd 'red4ext\plugins\audioware\audioware.dll'
            $cwGlob = Join-Path $pfGd 'red4ext\plugins\Codeware\Scripts\Codeware.Global.reds'
            $awNat = Join-Path $pfGd 'r6\scripts\Audioware\Natives.reds'
            $awCb = Join-Path $pfGd 'r6\scripts\Audioware\Callback.reds'
            $awCod = Join-Path $pfGd 'r6\scripts\Audioware\Codeware.reds'
            $awDyn = Join-Path $pfGd 'r6\scripts\Audioware\Event\Dynamic.reds'
            $awEvCb = Join-Path $pfGd 'r6\scripts\Audioware\Event\Callback.reds'
            $awYml = Join-Path $pfGd 'r6\audioware\Edgerunners2078\audios.yml'
            $modDir = Join-Path $pfGd 'archive\pc\mod'
            foreach ($p in @($cwDll, $awDll, $cwGlob, $awNat, $awCb, $awCod, $awDyn, $awEvCb, $awYml)) {
                New-Item -ItemType Directory -Path (Split-Path $p -Parent) -Force | Out-Null
            }
            New-Item -ItemType Directory -Path $modDir -Force | Out-Null
            Write-TextAtomic -Path $cwDll -Content 'CW_TEST_BYTES'
            Write-TextAtomic -Path $awDll -Content 'AW_TEST_BYTES'
            Write-TextAtomic -Path $cwGlob -Content "public native struct worldCookedGenericProxyMeshInnerNode { }`npublic native func GetInnerNode(index: Int32) -> script_ref<worldCookedMeshInnerNode>"
            Write-TextAtomic -Path $awNat -Content '// natives'
            Write-TextAtomic -Path $awCb -Content 'let cbLineIds: array<CRUID> = [this.line.id];'
            Write-TextAtomic -Path $awCod -Content 'let cbLines: array<scnDialogLineData> = [line];'
            Write-TextAtomic -Path $awDyn -Content '// dynamic'
            Write-TextAtomic -Path $awEvCb -Content '// evcb'
            Write-TextAtomic -Path $awYml -Content "version: 1.0.0`nsfx:`n  fv_rebecca_001: french_vanilla/rebecca_001.ogg`n"
            $hCw = (Get-FileHash -LiteralPath $cwDll -Algorithm SHA256).Hash
            $hAw = (Get-FileHash -LiteralPath $awDll -Algorithm SHA256).Hash

            if (-not (Assert-Cb2078AudioPluginPreFlight -TargetGameDir $pfGd -ExpectedCodewareSha256 $hCw -ExpectedAudiowareSha256 $hAw)) {
                throw 'Valid sandbox preflight rejected'
            }

            # Wrong Codeware hash must fail closed
            $threwBadCw = $false
            try { $null = Assert-Cb2078AudioPluginPreFlight -TargetGameDir $pfGd -ExpectedCodewareSha256 ('0' * 64) -ExpectedAudiowareSha256 $hAw } catch { $threwBadCw = $true }
            if (-not $threwBadCw) { throw 'Wrong Codeware SHA-256 did not fail closed' }

            # Unpatched Codeware.Global.reds must fail closed
            Write-TextAtomic -Path $cwGlob -Content 'public native func GetInnerNode(index: Int32) -> script_ref<worldCookedGenericProxyMeshInnerNode>'
            $threwShim = $false
            try { $null = Assert-Cb2078AudioPluginPreFlight -TargetGameDir $pfGd -ExpectedCodewareSha256 $hCw -ExpectedAudiowareSha256 $hAw } catch { $threwShim = $true }
            if (-not $threwShim) { throw 'Unpatched Codeware.Global.reds did not fail closed' }
            Write-TextAtomic -Path $cwGlob -Content "public native struct worldCookedGenericProxyMeshInnerNode { }`npublic native func GetInnerNode(index: Int32) -> script_ref<worldCookedMeshInnerNode>"

            # Stale retired archive must fail closed
            $staleArc = Join-Path $modDir 'Edgerunners2078_Audio.archive'
            Write-TextAtomic -Path $staleArc -Content 'STALE'
            $threwStale = $false
            try { $null = Assert-Cb2078AudioPluginPreFlight -TargetGameDir $pfGd -ExpectedCodewareSha256 $hCw -ExpectedAudiowareSha256 $hAw } catch { $threwStale = $true }
            if (-not $threwStale) { throw 'Stale Edgerunners2078_Audio.archive did not fail closed' }
            Remove-Item -LiteralPath $staleArc -Force
        }

        Run-UnitTest 'Contact sheets (New-CpContactSheetPng) + Compare-CpPng.ps1 delta pre-filtering' {
            $qaDir = Join-Path $stRoot 'qa_shots'
            New-Item -ItemType Directory -Path $qaDir -Force | Out-Null
            $colors = @(
                [System.Drawing.Color]::FromArgb(200, 60, 60),
                [System.Drawing.Color]::FromArgb(60, 180, 90),
                [System.Drawing.Color]::FromArgb(70, 120, 220),
                [System.Drawing.Color]::FromArgb(220, 170, 50)
            )
            for ($ci = 0; $ci -lt 4; $ci++) {
                $pPng = Join-Path $qaDir ("shot_{0:D2}.png" -f ($ci + 1))
                $bmp = New-Object System.Drawing.Bitmap(320, 180)
                $g = [System.Drawing.Graphics]::FromImage($bmp)
                $g.Clear($colors[$ci])
                $g.Dispose()
                $bmp.Save($pPng, [System.Drawing.Imaging.ImageFormat]::Png)
                $bmp.Dispose()
            }
            $qa = Invoke-Cb2078PostCaptureQa -ImageDir $qaDir
            if (@($qa.screenshots).Count -ne 4) { throw "Expected 4 raw screenshots (excluding contact_sheet), got $(@($qa.screenshots).Count)" }
            if (@($qa.contactSheets).Count -ne 1 -or $qa.contactSheets[0] -ne 'contact_sheet_01.png') { throw "Expected contact_sheet_01.png, got $($qa.contactSheets -join ',')" }
            if (@($qa.frameAnomalies).Count -ne 0) { throw "Unexpected anomalies on 4 distinct lit shots: $($qa.frameAnomalies -join '; ')" }

            # Duplicate consecutive shot must flag IDENTICAL_FRAMES anomaly
            Copy-Item -LiteralPath (Join-Path $qaDir 'shot_04.png') -Destination (Join-Path $qaDir 'shot_05.png') -Force
            $qaDup = Invoke-Cb2078PostCaptureQa -ImageDir $qaDir
            if (($qaDup.frameAnomalies -join '; ') -notmatch 'IDENTICAL_FRAMES') {
                throw "Compare-CpPng.ps1 delta pre-filter did not flag consecutive identical frames (got: $($qaDup.frameAnomalies -join '; '))"
            }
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

        Run-UnitTest 'Sharded scenarios/*.lua loadfile contract, warm sync/prune, exclusive *Dev & -WarmStatus' {
            $hRoot = Join-Path $RepoRoot 'tools\cet_dev_harness'
            $allLua = @(Get-ChildItem -LiteralPath $hRoot -Filter '*.lua' -File -Recurse -ErrorAction Stop)
            if ($allLua.Count -lt 3) { throw "Expected >= 3 Lua harness files (init + router + scenarios/*), got $($allLua.Count)" }
            foreach ($lf in $allLua) {
                $lLines = Get-Content -LiteralPath $lf.FullName -Encoding UTF8
                foreach ($lLine in $lLines) {
                    $codeOnly = ($lLine -replace '--.*$', '')
                    if ($codeOnly -match '\brequire\s*\(' -or $codeOnly -match 'package\.loaded' -or $codeOnly -match '\b_G\b') {
                        throw "$($lf.Name) uses forbidden require(), package.loaded, or _G"
                    }
                }
            }
            $initTxt = Get-Content -LiteralPath (Join-Path $hRoot 'init.lua') -Raw -Encoding UTF8
            $routerTxt = Get-Content -LiteralPath (Join-Path $hRoot 'scenarios.lua') -Raw -Encoding UTF8
            if ($initTxt -notmatch 'loadfile\("scenarios\.lua"\)') { throw 'init.lua must use loadfile("scenarios.lua")' }
            if ($routerTxt -notmatch 'loadfile\s*\(') { throw 'scenarios.lua must use loadfile(...)' }

            # Warm scenario sync + stale prune test
            $warmDst = Join-Path $stRoot 'warm_dst'
            $warmDstSub = Join-Path $warmDst 'scenarios'
            New-Item -ItemType Directory -Path $warmDstSub -Force | Out-Null
            Write-TextAtomic -Path (Join-Path $warmDstSub 'stale_old_probe.lua') -Content '-- stale'
            $syncRes = Sync-WarmScenarioFiles -SourceHarnessDir $hRoot -DestHarnessDir $warmDst
            if (-not (Test-Path -LiteralPath (Join-Path $warmDst 'scenarios.lua'))) { throw 'Warm sync missed scenarios.lua' }
            if (-not (Test-Path -LiteralPath (Join-Path $warmDstSub 'fast_smoke.lua'))) { throw 'Warm sync missed scenarios/fast_smoke.lua' }
            if (Test-Path -LiteralPath (Join-Path $warmDstSub 'stale_old_probe.lua')) { throw 'Warm sync failed to prune stale_old_probe.lua' }
            if (@($syncRes.Pruned).Count -ne 1) { throw "Expected 1 pruned file, got $(@($syncRes.Pruned).Count)" }

            # Exclusive *Dev staging + purge + test_results prune
            $g12 = Join-Path $stRoot 'excl_game'
            $sib12 = Join-Path $g12 'bin\x64\plugins\cyber_engine_tweaks\mods\Edgerunners2076Dev'
            $arch12 = Join-Path $stRoot 'excl_arch'
            New-Item -ItemType Directory -Path $sib12 -Force | Out-Null
            [System.IO.File]::WriteAllText((Join-Path $sib12 'init.lua'), '-- 2076')
            $staged12 = Sync-CpExclusiveCetHarness -GameDir $g12 -SourceHarnessDir $hRoot -ActiveCetModName 'Edgerunners2078Dev'
            if (-not (Test-Path -LiteralPath (Join-Path $staged12 'scenarios\fast_smoke.lua')) -or (Test-Path -LiteralPath $sib12)) { throw 'Exclusive staging failed' }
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

        Run-UnitTest 'Auto-scaled -MaxRunSeconds & cold inter-scenario reload policy' {
            if ((Resolve-AutoMaxRunSeconds -ScenarioCount 1 -SuiteName 'freeroam' -EnvMaxRunSeconds 0) -ne 540) {
                throw 'Expected 540s for 1 scenario'
            }
            if ((Resolve-AutoMaxRunSeconds -ScenarioCount 14 -SuiteName 'smoke' -EnvMaxRunSeconds 0) -ne 1510) {
                throw "Expected 1510s (180 + 14*95) for 14 scenarios, got $(Resolve-AutoMaxRunSeconds -ScenarioCount 14 -SuiteName 'smoke' -EnvMaxRunSeconds 0)"
            }
            if ((Resolve-AutoMaxRunSeconds -ScenarioCount 14 -SuiteName 'smoke' -EnvMaxRunSeconds 1200) -ne 1170) {
                throw 'Expected clamp to CP_LOCK_MAX_RUN_SECONDS - 30 (1170s)'
            }
            if ((Resolve-AutoMaxRunSeconds -ScenarioCount 26 -SuiteName 'full' -EnvMaxRunSeconds 1800) -ne 1770) {
                throw 'Expected full suite clamp to 1770s when env=1800'
            }
            if (Test-ShouldReloadBeforeColdScenario -ScenarioIndex 0 -NextScenario 'gp_act1_warmups_real_combat' -StagedSlotName 'ManualSave-900') {
                throw 'Index 0 should not trigger inter-scenario reload'
            }
            if (Test-ShouldReloadBeforeColdScenario -ScenarioIndex 1 -NextScenario 'vo_hud_subtitle_lifecycle' -PrevScenario 'vo_manifest_43_durations_and_packs' -PrevFailed $false -StagedSlotName 'ManualSave-900') {
                throw 'Passing read-only voice scenarios should not force reload'
            }
            if (-not (Test-ShouldReloadBeforeColdScenario -ScenarioIndex 1 -NextScenario 'vo_hud_subtitle_lifecycle' -PrevScenario 'vo_manifest_43_durations_and_packs' -PrevFailed $true -StagedSlotName 'ManualSave-900')) {
                throw 'Prior scenario failure must trigger inter-scenario reload'
            }
            if (-not (Test-ShouldReloadBeforeColdScenario -ScenarioIndex 1 -NextScenario 'gp_q204_and_cb2076_coinstall_gates' -PrevScenario 'step4_kiwi_dead_branch_complete' -PrevFailed $false -StagedSlotName 'ManualSave-900')) {
                throw 'gp_* scenario at index > 0 must trigger inter-scenario reload'
            }
            if (-not (Test-ShouldReloadBeforeColdScenario -ScenarioIndex 1 -NextScenario 'vqa_act1_act2_cast_and_encounters' -PrevScenario 's0_q204_gate_and_boot' -PrevFailed $false -StagedSlotName 'ManualSave-900')) {
                throw 'vqa_* scenario at index > 0 must trigger inter-scenario reload'
            }
            if (Test-ShouldReloadBeforeColdScenario -ScenarioIndex 1 -NextScenario 'gp_act1_warmups_real_combat' -PrevFailed $true -StagedSlotName '') {
                throw 'Empty stagedSlotName must not trigger reload'
            }
        }

        Run-UnitTest 'Invoke-Cb2078ComparePngDeltas resolution-change resilience & fail-closed black check' {
            $resDir = Join-Path $stRoot 'res_change_shots'
            New-Item -ItemType Directory -Path $resDir -Force | Out-Null
            $bA = New-Object System.Drawing.Bitmap(320, 180)
            $gA = [System.Drawing.Graphics]::FromImage($bA); $gA.Clear([System.Drawing.Color]::FromArgb(70, 140, 210)); $gA.Dispose()
            $bA.Save((Join-Path $resDir '01_hi.png'), [System.Drawing.Imaging.ImageFormat]::Png); $bA.Dispose()

            $bB = New-Object System.Drawing.Bitmap(240, 160)
            $gB = [System.Drawing.Graphics]::FromImage($bB); $gB.Clear([System.Drawing.Color]::FromArgb(190, 110, 60)); $gB.Dispose()
            $bB.Save((Join-Path $resDir '02_lo.png'), [System.Drawing.Imaging.ImageFormat]::Png); $bB.Dispose()

            $resLit = Invoke-Cb2078ComparePngDeltas -ImageDir $resDir
            if (@($resLit.Anomalies).Count -ne 0) {
                throw "Expected 0 anomalies on lit resolution switch, got: $($resLit.Anomalies -join '; ')"
            }
            if (@($resLit.Deltas).Count -ne 1 -or (-not [bool]$resLit.Deltas[0].resolutionChanged)) {
                throw 'Expected resolutionChanged=true in frameDeltas'
            }
            if ($resLit.Deltas[0].prevDimensions -ne '320x180' -or $resLit.Deltas[0].currDimensions -ne '240x160') {
                throw "Unexpected dimensions recorded: $($resLit.Deltas[0].prevDimensions) -> $($resLit.Deltas[0].currDimensions)"
            }

            # Black frame after resolution switch must STILL fail closed with BLACK_FRAME anomaly
            $bBlk = New-Object System.Drawing.Bitmap(160, 120)
            $gBlk = [System.Drawing.Graphics]::FromImage($bBlk); $gBlk.Clear([System.Drawing.Color]::Black); $gBlk.Dispose()
            $bBlk.Save((Join-Path $resDir '03_black.png'), [System.Drawing.Imaging.ImageFormat]::Png); $bBlk.Dispose()

            $resBlk = Invoke-Cb2078ComparePngDeltas -ImageDir $resDir
            if (($resBlk.Anomalies -join '; ') -notmatch 'BLACK_FRAME: 03_black\.png') {
                throw "Black frame after resolution switch did not fail closed (anomalies: $($resBlk.Anomalies -join '; '))"
            }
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
    $effWarmFixture = if (-not [string]::IsNullOrWhiteSpace($SaveFixture)) { $SaveFixture } else { Resolve-DefaultSaveFixture -SuiteName $Suite -ScenarioList $sendList }
    $waitSec = [Math]::Max(300, (@($sendList).Count * ($TimeoutSec + 30)) + 120)
    $sendRes = Send-CpWarmRequest -BrokerRoot $BrokerRoot -RepoName 'cb2078' -Action 'run' -Payload @{
        scenarios        = @($sendList)
        saveFixture      = $effWarmFixture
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
        if ($null -ne $resp.PSObject.Properties['contactSheets']) {
            $wCsList = @($resp.contactSheets | Where-Object { -not [string]::IsNullOrWhiteSpace([string]$_) })
            if ($wCsList.Count -gt 0) {
                Write-Output ("WARM_CONTACT_SHEETS={0}" -f ($wCsList -join ','))
            }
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

if (-not $WarmServe) {
    if ($Scenarios.Count -eq 0) {
        $Scenarios = @(Resolve-SuiteScenarios -SuiteName $Suite)
    }
    foreach ($sc in $Scenarios) {
        Assert-DestructiveAllowed -ScenarioName $sc -AllowFlag ([bool]$AllowDestructive)
    }
}

$effLeaseSec2078 = 900
$envLease2078 = 0
if (-not [string]::IsNullOrWhiteSpace($env:CP_LOCK_MAX_RUN_SECONDS) -and [int]::TryParse($env:CP_LOCK_MAX_RUN_SECONDS, [ref]$envLease2078) -and $envLease2078 -gt 0) {
    $effLeaseSec2078 = $envLease2078
}
if ($WarmServe) {
    $MaxRunSeconds = [Math]::Max(120, $effLeaseSec2078 - 75)
} elseif (-not $PSBoundParameters.ContainsKey('MaxRunSeconds')) {
    $MaxRunSeconds = Resolve-AutoMaxRunSeconds -ScenarioCount @($Scenarios).Count -SuiteName $Suite -EnvMaxRunSeconds $envLease2078
}
if (($LaunchGame -or $WarmServe) -and [string]::IsNullOrWhiteSpace($SaveFixture)) {
    $SaveFixture = Resolve-DefaultSaveFixture -SuiteName $Suite -ScenarioList $Scenarios
    Write-Host "Defaulting -SaveFixture -> '$SaveFixture' for suite='$Suite'."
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

    # 2a. Pinned Codeware 1.23.1 + Audioware 1.12.3 + audios.yml + zero stale .bnk/.wem archives pre-flight
    if ($LaunchGame -or $WarmServe) {
        $null = Assert-Cb2078AudioPluginPreFlight -TargetGameDir $GameDir
        Write-Host 'PRE_FLIGHT_DEPS_OK codeware=1.23.1 audioware=1.12.3 audios_yml=ok stale_archives=0' -ForegroundColor Green
    }

    # 2b. Exclusive CET dev harness staging from worktree for -LaunchGame / -WarmServe
    if ($LaunchGame -or $WarmServe) {
        $cetHarnessDir = Sync-CpExclusiveCetHarness -GameDir $GameDir -SourceHarnessDir (Join-Path $RepoRoot 'tools\cet_dev_harness') -ActiveCetModName $CetModName
        Write-Host "Exclusively staged CET dev harness -> $cetHarnessDir"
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
        $scNameCheck = if ($Payload.ContainsKey('scenario')) { [string]$Payload['scenario'] } else { '' }
        $isLoadCmd = ([string]$Payload['cmd'] -eq 'load_save' -or $scNameCheck -match 'reload|flatline')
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
                    $procNow = Get-Process -Id $managedProc.Id -ErrorAction SilentlyContinue
                    $hWnd = if ($null -ne $procNow) { $procNow.MainWindowHandle } else { [IntPtr]::Zero }
                    $inRes = Invoke-GitlInputAction -Hwnd $hWnd -InputReq $inObj
                    $inAck = [ordered]@{
                        id     = [string](Get-GitlJsonProp $inObj 'id' '')
                        key    = [string](Get-GitlJsonProp $inObj 'key' '')
                        ok     = [bool]$inRes.ok
                        detail = [string]$inRes.detail
                    }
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
                        detail = "$pngName (interiorLit=$($capRes.interiorLitPct)% reason=$($capRes.reason))"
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

    # 6. Wait for CET File-RPC v2.1 ready heartbeat
    Write-Host 'Waiting for Edgerunners2078Dev File-RPC ready...'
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
            throw "Global -MaxRunSeconds ($MaxRunSeconds s) exceeded while waiting for CET File-RPC boot."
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
        throw "Timed out waiting for CET File-RPC boot readiness ($TimeoutSec s)."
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
            journalRunId          = if (-not [string]::IsNullOrEmpty($stagedSlotName)) { $RunId } else { '' }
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
        $srcHarnessDir = Join-Path $RepoRoot 'tools\cet_dev_harness'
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
                    $null = Sync-WarmScenarioFiles -SourceHarnessDir $srcHarnessDir -DestHarnessDir $cetHarnessDir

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
                    $reloadSlot = if (-not [string]::IsNullOrEmpty($stagedSlotName)) { $stagedSlotName } else { 'ManualSave-900' }
                    $expectedPackId = if ($reqVpMode -eq 'None') { '' } else { $reqVpMode }
                    foreach ($scName in $reqScenarios) {
                        $scTimeout = if ($scName -like 'gp*' -or $scName -like 'vqa*') { [Math]::Max($reqTimeout, 180) } else { $reqTimeout }
                        $rpcPayload = @{
                            cmd      = 'run_scenario'
                            scenario = $scName
                            params   = @{
                                voicePackMode  = $reqVpMode
                                expectedPack   = $expectedPackId
                                reloadSaveName = $reloadSlot
                            }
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
                    $bQa = Invoke-Cb2078PostCaptureQa -ImageDir $batchOutDir
                    $bOk = ($bFailures -eq 0 -and $bLogErrors.Count -eq 0 -and @($bNewCrashes).Count -eq 0)
                    $bSummaryPath = Join-Path $batchOutDir 'summary.json'
                    $bSummaryObj = [ordered]@{
                        runId              = $batchId
                        mode               = 'warm'
                        fixture            = $currentFixture2078
                        stagedSlot         = $stagedSlotName
                        voicePackMode      = $reqVpMode
                        staleBinaryWarning = $staleWarning
                        scenarios          = @($bScResults)
                        scenarioFailures   = $bFailures
                        screenshots        = @($bQa.screenshots)
                        contactSheets      = @($bQa.contactSheets)
                        frameDeltas        = @($bQa.frameDeltas)
                        frameAnomalies     = @($bQa.frameAnomalies)
                        newLogErrors       = @($bLogErrors)
                        newCrashes         = @($bNewCrashes)
                    }
                    Write-TextAtomic -Path $bSummaryPath -Content ($bSummaryObj | ConvertTo-Json -Depth 10)
                    Write-CpWarmResponse -BrokerRoot $BrokerRoot -RequestId $reqId -ResponseObj @{
                        ok                 = $bOk
                        exitCode           = if ($bOk) { 0 } else { 1 }
                        mode               = 'warm'
                        summaryPath        = $bSummaryPath
                        screenshots        = @($bQa.screenshots)
                        contactSheets      = @($bQa.contactSheets)
                        frameAnomalies     = @($bQa.frameAnomalies)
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
        # 8. Execute requested scenarios (cold or attach)
        $scenarioResults = New-Object System.Collections.ArrayList
        $scenarioFailures = 0
        $reloadSlot = if (-not [string]::IsNullOrEmpty($stagedSlotName)) { $stagedSlotName } else { 'ManualSave-900' }
        $expectedPackId = if ($VoicePackMode -eq 'None') { '' } else { $VoicePackMode }
        $scIdx = 0
        $prevScName = ''
        $prevScFailed = $false
        foreach ($scName in $Scenarios) {
            if (Test-RunDeadlineExceeded -StartUtc $runStartUtc -MaxSec $MaxRunSeconds) {
                throw "Global -MaxRunSeconds ($MaxRunSeconds s) exceeded before scenario '$scName'."
            }
            if (Test-ShouldReloadBeforeColdScenario -ScenarioIndex $scIdx -NextScenario $scName -PrevScenario $prevScName -PrevFailed $prevScFailed -StagedSlotName $stagedSlotName) {
                Write-Host "Reloading staged save '$reloadSlot' before '$scName' for clean fixture isolation..."
                $rlRes = Invoke-GitlRpc -Payload @{ cmd = 'load_save'; saveName = $reloadSlot; timeoutSec = 90 } -RpcTimeoutSec 120
                if (-not $rlRes.ok) {
                    $rlErr = Get-SafePropStr -Obj $rlRes -PropName 'error'
                    throw "Inter-scenario load_save '$reloadSlot' before '$scName' failed: $rlErr"
                }
            }
            Write-Host "Running scenario: $scName ..."
            $scTimeout = if ($scName -like 'gp*' -or $scName -like 'vqa*') { [Math]::Max($TimeoutSec, 180) } else { $TimeoutSec }
            $rpcPayload = @{
                cmd      = 'run_scenario'
                scenario = $scName
                params   = @{
                    voicePackMode  = $VoicePackMode
                    expectedPack   = $expectedPackId
                    reloadSaveName = $reloadSlot
                }
            }
            $scRes = Invoke-GitlRpc -Payload $rpcPayload -RpcTimeoutSec $scTimeout
            $scenarioResults.Add($scRes) | Out-Null
            if ($scRes.ok) {
                Write-Host "[PASS] $scName ($($scRes.checks.Count) checks)" -ForegroundColor Green
                $prevScFailed = $false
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
                $prevScFailed = $true
            }
            $prevScName = $scName
            $scIdx += 1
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

    # 10. Diff logs, crash reports & post-capture visual QA BEFORE *Dev removal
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

    $finalQa = Invoke-Cb2078PostCaptureQa -ImageDir $RunResultsDir
    $modeTag2078 = if ($WarmServe) { 'warm' } elseif ($LaunchGame) { 'LaunchGame' } else { 'Attach' }
    $summaryObj = [ordered]@{
        runId            = $RunId
        mode             = $modeTag2078
        suite            = $Suite
        voicePackMode    = $VoicePackMode
        scenarios        = @($finalScenarioResults)
        scenarioFailures = $finalScenarioFailures
        screenshots      = @($finalQa.screenshots)
        contactSheets    = @($finalQa.contactSheets)
        frameDeltas      = @($finalQa.frameDeltas)
        frameAnomalies   = @($finalQa.frameAnomalies)
        newLogErrors     = @($finalNewLogErrors)
        newCrashes       = @($finalNewCrashes)
    }
    Write-TextAtomic -Path (Join-Path $RunResultsDir 'summary.json') -Content ($summaryObj | ConvertTo-Json -Depth 10)
    $summaryWritten = $true
    if (@($finalQa.contactSheets).Count -gt 0) {
        Write-Output ("GITL_CONTACT_SHEETS={0}" -f (@($finalQa.contactSheets) -join ','))
    }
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
    # Strict teardown order per TIMESHARE_ARCHITECTURE.md sec 8:
    # 1) Stop managed game process -> 2) last_managed_exit.json before managed_game.json deletion ->
    # 3) save-journal recovery -> 4) *Dev purge + test_results prune -> 5) LAST: Clear-CpWarmIpcDir + Remove-CpWarmSessionRecord.
    if (($LaunchGame -or $WarmServe) -and $null -ne $managedProc) {
        if (-not $managedProc.HasExited) {
            try { $null = Stop-ManagedCyberpunkProcess -ExpectedPid $managedProc.Id -ExpectedFileTimeTicks $managedTicks -RecordPath $ManagedGamePath } catch {}
        }
        $procStillAlive = (-not $managedProc.HasExited) -or (@(Get-Process -Name 'Cyberpunk2077' -ErrorAction SilentlyContinue).Count -gt 0)
        if (-not $procStillAlive) {
            $nowExitTicks = [DateTime]::UtcNow.Ticks
            try {
                Write-LastManagedExitRecord -RecordPath $LastManagedExitPath -GamePid $managedProc.Id -StartFileTimeTicks $managedTicks -CurrentRunId $RunId -ExitUtcTicks $nowExitTicks -SavesSettledUtcTicks $nowExitTicks
            } catch {}
            if ([System.IO.File]::Exists($ManagedGamePath)) {
                Remove-Item -LiteralPath $ManagedGamePath -Force -ErrorAction SilentlyContinue
            }
        }
    }
    if (-not [string]::IsNullOrEmpty($stagedSlotName) -and [System.IO.File]::Exists($SaveJournalPath)) {
        $stillRunning = (@(Get-Process -Name 'Cyberpunk2077' -ErrorAction SilentlyContinue).Count -gt 0)
        if (-not $stillRunning) {
            try {
                $null = Invoke-SaveJournalRecovery -JournalPath $SaveJournalPath -ExpectedSavedGamesDir $SavedGamesDir -GameIsRunning $false -BackupsDir $SaveBackupsDir -KeepCount $KeepBackupZips -WitnessedManagedCleanup $true
            } catch {
                Write-Warning "Save-journal teardown failed: $($_.Exception.Message)"
                $exitCode2078 = 23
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
    if ($WarmServe) {
        try { Clear-CpWarmIpcDir -BrokerRoot $BrokerRoot } catch {}
        try { Remove-CpWarmSessionRecord -BrokerRoot $BrokerRoot } catch {}
    }
}
exit $exitCode2078

<#
.SYNOPSIS
    Builds and round-trip verifies ArchiveXL packs for Edgerunners 2078:
    Edgerunners2078_Loc.archive and Edgerunners2078_Journal.archive.
#>

[CmdletBinding()]
param(
    [string]$OutArchiveDir = '',
    [string]$WkitCli = ''
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$RepoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$SourceOnscreens = Join-Path $RepoRoot 'source\archive\edgerunners2078\localization\en-us\onscreens.json'
$SourceJournal = Join-Path $RepoRoot 'source\archive\edgerunners2078\journal\edgerunners2078.journal.json'
$XlManifest = Join-Path $RepoRoot 'archive\pc\mod\edgerunners2078.xl'

if ([string]::IsNullOrWhiteSpace($OutArchiveDir)) {
    $OutArchiveDir = Join-Path $RepoRoot 'archive\pc\mod'
}
$OutLocArchive = Join-Path $OutArchiveDir 'Edgerunners2078_Loc.archive'
$OutJournalArchive = Join-Path $OutArchiveDir 'Edgerunners2078_Journal.archive'
$WorkDir = Join-Path $env:TEMP ("cb2078_build_{0}_{1}" -f $PID, [guid]::NewGuid().ToString('N').Substring(0, 8))

function Resolve-WkitCliPath {
    param([string]$ExplicitPath, [string]$RepoDir)
    if (-not [string]::IsNullOrWhiteSpace($ExplicitPath)) {
        if (-not (Test-Path -LiteralPath $ExplicitPath)) {
            throw "Explicit -WkitCli not found: '$ExplicitPath'."
        }
        return (Resolve-Path -LiteralPath $ExplicitPath).Path
    }
    if (-not [string]::IsNullOrWhiteSpace($env:WOLVENKIT_CLI)) {
        if (-not (Test-Path -LiteralPath $env:WOLVENKIT_CLI)) {
            throw "WOLVENKIT_CLI env path not found: '$($env:WOLVENKIT_CLI)'."
        }
        return (Resolve-Path -LiteralPath $env:WOLVENKIT_CLI).Path
    }
    $localCli = Join-Path $RepoDir 'tools\WolvenKit.Console\WolvenKit.CLI.exe'
    if (Test-Path -LiteralPath $localCli) {
        return (Resolve-Path -LiteralPath $localCli).Path
    }
    $parentDir = Split-Path -Path $RepoDir -Parent
    if (-not [string]::IsNullOrWhiteSpace($parentDir)) {
        $siblingCli = Join-Path $parentDir 'cb2076\tools\WolvenKit.Console\WolvenKit.CLI.exe'
        if (Test-Path -LiteralPath $siblingCli) {
            return (Resolve-Path -LiteralPath $siblingCli).Path
        }
    }
    $cmd = Get-Command 'WolvenKit.CLI.exe' -ErrorAction SilentlyContinue
    if ($null -ne $cmd -and -not [string]::IsNullOrWhiteSpace($cmd.Source)) {
        return $cmd.Source
    }
    throw 'WolvenKit.CLI.exe not found. Pass -WkitCli, set WOLVENKIT_CLI, or place it under tools\WolvenKit.Console\.'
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

function Install-ArchiveAtomically {
    param([string]$SrcArchive, [string]$DstArchive)
    $dstDir = [System.IO.Path]::GetDirectoryName($DstArchive)
    if (-not [System.IO.Directory]::Exists($dstDir)) {
        [System.IO.Directory]::CreateDirectory($dstDir) | Out-Null
    }
    $tmpDst = "{0}.tmp.{1}.{2}" -f $DstArchive, $PID, ([Guid]::NewGuid().ToString('N').Substring(0, 8))
    [System.IO.File]::Copy($SrcArchive, $tmpDst, $true)
    try {
        if ([System.IO.File]::Exists($DstArchive)) {
            [System.IO.File]::Replace($tmpDst, $DstArchive, [NullString]::Value)
        } else {
            [System.IO.File]::Move($tmpDst, $DstArchive)
        }
    } finally {
        if ([System.IO.File]::Exists($tmpDst)) {
            try { [System.IO.File]::Delete($tmpDst) } catch {}
        }
    }
}

foreach ($reqFile in @($SourceOnscreens, $SourceJournal, $XlManifest)) {
    if (-not (Test-Path -LiteralPath $reqFile)) {
        throw "Missing required source file: '$reqFile'."
    }
}

$ResolvedWkit = Resolve-WkitCliPath -ExplicitPath $WkitCli -RepoDir $RepoRoot

$localDotnet = Join-Path $env:LOCALAPPDATA 'Microsoft\dotnet'
$prevDotnetRoot = $env:DOTNET_ROOT
if ([string]::IsNullOrWhiteSpace($env:DOTNET_ROOT) -and (Test-Path -LiteralPath $localDotnet)) {
    $env:DOTNET_ROOT = $localDotnet
}

try {
    Write-Host '=== Building Edgerunners 2078 ArchiveXL Packs ==='
    $verOut = (Invoke-Wkit -CliPath $ResolvedWkit -Arguments @('--version')).Trim()
    Write-Host "WolvenKit CLI: $verOut"

    if (Test-Path -LiteralPath $WorkDir) {
        Remove-Item -LiteralPath $WorkDir -Recurse -Force
    }
    $InDir = Join-Path $WorkDir 'in'
    $LocStageRoot = Join-Path $WorkDir 'Edgerunners2078_Loc'
    $LocStageSub = Join-Path $LocStageRoot 'edgerunners2078\localization\en-us'
    $JournalStageRoot = Join-Path $WorkDir 'Edgerunners2078_Journal'
    $JournalStageSub = Join-Path $JournalStageRoot 'edgerunners2078\journal'
    $PackOutDir = Join-Path $WorkDir 'packed'
    $VerifyDir = Join-Path $WorkDir 'verify'
    New-Item -ItemType Directory -Path $InDir, $LocStageSub, $JournalStageSub, $PackOutDir, $VerifyDir -Force | Out-Null

    $utf8NoBom = New-Object System.Text.UTF8Encoding($false)

    # -------------------------------------------------------------------------
    # 1. Localization Pack: Edgerunners2078_Loc.archive
    # -------------------------------------------------------------------------
    $locObj = Get-Content -LiteralPath $SourceOnscreens -Raw -Encoding UTF8 | ConvertFrom-Json
    $srcEntries = @()
    if ($null -ne $locObj.Data.RootChunk.root.PSObject.Properties['Data'] -and $null -ne $locObj.Data.RootChunk.root.Data) {
        $srcEntries = @($locObj.Data.RootChunk.root.Data.entries)
    } else {
        $srcEntries = @($locObj.Data.RootChunk.root.entries)
    }
    if ($srcEntries.Count -lt 1) {
        throw 'Source onscreens.json has zero localization entries.'
    }

    $wkitEntries = New-Object System.Collections.ArrayList
    foreach ($e in $srcEntries) {
        $wkitEntries.Add([ordered]@{
            '$type' = 'localizationPersistenceOnScreenEntry'
            femaleVariant = [string]$e.femaleVariant
            maleVariant = [string]$e.maleVariant
            primaryKey = [string]$e.primaryKey
            secondaryKey = [string]$e.secondaryKey
        }) | Out-Null
    }
    $wkitDto = [ordered]@{
        Header = [ordered]@{
            WKitJsonVersion = '0.0.9'
            GameVersion = 2500
            DataType = 'CR2W'
        }
        Data = [ordered]@{
            Version = 195
            BuildVersion = 0
            RootChunk = [ordered]@{
                '$type' = 'JsonResource'
                cookingPlatform = 'PLATFORM_PC'
                root = [ordered]@{
                    HandleId = '0'
                    Data = [ordered]@{
                        '$type' = 'localizationPersistenceOnScreenEntries'
                        entries = @($wkitEntries)
                    }
                }
            }
        }
    }

    $inLocJsonJson = Join-Path $InDir 'onscreens.json.json'
    [System.IO.File]::WriteAllText($inLocJsonJson, ($wkitDto | ConvertTo-Json -Depth 20), $utf8NoBom)

    Write-Host "[1/4] Cooking onscreens.json ($($srcEntries.Count) entries)..."
    Invoke-Wkit -CliPath $ResolvedWkit -Arguments @('convert', 'deserialize', $inLocJsonJson, '-o', $LocStageSub) | Out-Null
    $cookedLoc = Join-Path $LocStageSub 'onscreens.json'
    if (-not (Test-Path -LiteralPath $cookedLoc)) {
        throw "Cooked localization CR2W missing at '$cookedLoc'."
    }
    Invoke-Wkit -CliPath $ResolvedWkit -Arguments @('pack', $LocStageRoot, '-o', $PackOutDir) | Out-Null
    $packedLoc = Join-Path $PackOutDir 'Edgerunners2078_Loc.archive'
    if (-not (Test-Path -LiteralPath $packedLoc)) {
        throw "Packed archive missing at '$packedLoc'."
    }

    # -------------------------------------------------------------------------
    # 2. Journal Pack: Edgerunners2078_Journal.archive
    # -------------------------------------------------------------------------
    $journalRaw = Get-Content -LiteralPath $SourceJournal -Raw -Encoding UTF8
    if ($journalRaw -match 'LocKey#') {
        throw 'Source edgerunners2078.journal.json contains forbidden LocKey# prefix.'
    }
    $null = $journalRaw | ConvertFrom-Json

    $inJournalJson = Join-Path $InDir 'edgerunners2078.journal.json'
    [System.IO.File]::WriteAllText($inJournalJson, $journalRaw, $utf8NoBom)

    Write-Host '[2/4] Cooking edgerunners2078.journal...'
    Invoke-Wkit -CliPath $ResolvedWkit -Arguments @('convert', 'deserialize', $inJournalJson, '-o', $JournalStageSub) | Out-Null
    $cookedJournal = Join-Path $JournalStageSub 'edgerunners2078.journal'
    if (-not (Test-Path -LiteralPath $cookedJournal)) {
        throw "Cooked journal CR2W missing at '$cookedJournal'."
    }
    Invoke-Wkit -CliPath $ResolvedWkit -Arguments @('pack', $JournalStageRoot, '-o', $PackOutDir) | Out-Null
    $packedJournal = Join-Path $PackOutDir 'Edgerunners2078_Journal.archive'
    if (-not (Test-Path -LiteralPath $packedJournal)) {
        throw "Packed archive missing at '$packedJournal'."
    }

    # -------------------------------------------------------------------------
    # 3. Atomic Install & Loose JSON Hygiene Check
    # -------------------------------------------------------------------------
    Write-Host '[3/4] Installing archives atomically...'
    Install-ArchiveAtomically -SrcArchive $packedLoc -DstArchive $OutLocArchive
    Install-ArchiveAtomically -SrcArchive $packedJournal -DstArchive $OutJournalArchive

    $looseJsons = @(Get-ChildItem -LiteralPath $OutArchiveDir -Filter '*.json' -File -ErrorAction SilentlyContinue)
    if ($looseJsons.Count -gt 0) {
        throw "Unexpected loose .json file(s) in '$OutArchiveDir': $($looseJsons.Name -join ', ')"
    }

    # -------------------------------------------------------------------------
    # 4. Immediate Archiveinfo + Unbundle + Serialize Round-Trip Verification
    # -------------------------------------------------------------------------
    Write-Host '[4/4] Running archiveinfo + unbundle + serialize round-trip verification...'
    $locDepot = 'edgerunners2078\localization\en-us\onscreens.json'
    $journalDepot = 'edgerunners2078\journal\edgerunners2078.journal'

    $locInfo = Invoke-Wkit -CliPath $ResolvedWkit -Arguments @('archiveinfo', '-l', $OutLocArchive)
    if ($locInfo -notmatch [regex]::Escape($locDepot)) {
        throw "Edgerunners2078_Loc.archive missing depot path '$locDepot'."
    }
    $journalInfo = Invoke-Wkit -CliPath $ResolvedWkit -Arguments @('archiveinfo', '-l', $OutJournalArchive)
    if ($journalInfo -notmatch [regex]::Escape($journalDepot)) {
        throw "Edgerunners2078_Journal.archive missing depot path '$journalDepot'."
    }

    $unbundleDir = Join-Path $VerifyDir 'unbundled'
    $rtDir = Join-Path $VerifyDir 'roundtrip'
    New-Item -ItemType Directory -Path $unbundleDir, $rtDir -Force | Out-Null

    Invoke-Wkit -CliPath $ResolvedWkit -Arguments @('unbundle', $OutLocArchive, '-o', $unbundleDir) | Out-Null
    Invoke-Wkit -CliPath $ResolvedWkit -Arguments @('convert', 'serialize', (Join-Path $unbundleDir $locDepot), '-o', $rtDir) | Out-Null
    $rtLocObj = Get-Content -LiteralPath (Join-Path $rtDir 'onscreens.json.json') -Raw -Encoding UTF8 | ConvertFrom-Json
    $rtLocEntries = @($rtLocObj.Data.RootChunk.root.Data.entries)
    if ($rtLocEntries.Count -ne $srcEntries.Count) {
        throw "Round-trip localization count mismatch ($($rtLocEntries.Count) vs $($srcEntries.Count))."
    }

    Invoke-Wkit -CliPath $ResolvedWkit -Arguments @('unbundle', $OutJournalArchive, '-o', $unbundleDir) | Out-Null
    Invoke-Wkit -CliPath $ResolvedWkit -Arguments @('convert', 'serialize', (Join-Path $unbundleDir $journalDepot), '-o', $rtDir) | Out-Null
    $rtJournalRaw = Get-Content -LiteralPath (Join-Path $rtDir 'edgerunners2078.journal.json') -Raw -Encoding UTF8
    if ($rtJournalRaw -match 'LocKey#') {
        throw 'Round-trip journal unexpectedly contains LocKey#.'
    }
    $null = $rtJournalRaw | ConvertFrom-Json

    $locBytes = (Get-Item -LiteralPath $OutLocArchive).Length
    $jBytes = (Get-Item -LiteralPath $OutJournalArchive).Length
    Write-Host "SUCCESS: Built & verified Edgerunners2078_Loc.archive ($locBytes bytes, $($rtLocEntries.Count) entries) and Edgerunners2078_Journal.archive ($jBytes bytes)." -ForegroundColor Green
} finally {
    if (Test-Path -LiteralPath $WorkDir) {
        Remove-Item -LiteralPath $WorkDir -Recurse -Force -ErrorAction SilentlyContinue
    }
    $env:DOTNET_ROOT = $prevDotnetRoot
}

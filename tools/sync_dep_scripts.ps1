<#
.SYNOPSIS
    Seeds or verifies the pinned Codeware/Audioware offline scc_lib dependency script cache.
.DESCRIPTION
    Copies pinned Codeware 1.23.1 and Audioware 1.12.3 .reds from local or sibling release
    extracts into %LOCALAPPDATA%\cp_broker\vanilla_251_cache\dep_scripts\{Codeware,Audioware}
    (or -CacheDir), applying documented REDscript 1.0.5 normalizations on the staged copies
    only. Source extracts are never modified. With -VerifyOnly, validates the existing
    dep_scripts cache, pinned DLL hashes in dep_scripts_manifest.json, and all 3 offline
    normalizations without writing any files.
#>
[CmdletBinding()]
param(
    [string]$CacheDir = '',
    [string]$ReleasesDir = '',
    [switch]$VerifyOnly
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$RepoRoot = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
if ([string]::IsNullOrWhiteSpace($CacheDir)) {
    $CacheDir = Join-Path (Join-Path $env:LOCALAPPDATA 'cp_broker') 'vanilla_251_cache'
}
$CacheFull = [System.IO.Path]::GetFullPath($CacheDir).TrimEnd('\', '/')

$expectedCwVersion = '1.23.1'
$expectedAwVersion = '1.12.3'
$expectedCwDllHash = '2B50B6F33F8F302C25CDFBBACF16C08C906B81B8E972312EBD0ADAE52AB9993F'
$expectedAwDllHash = '547846096CAA5F6B4287BA48BF7FF67663882307187CC5696C117D9525A2C755'

$cwOld = 'public native func GetInnerNode(index: Int32) -> script_ref<worldCookedGenericProxyMeshInnerNode>'
$cwNew = 'public native func GetInnerNode(index: Int32) -> script_ref<worldCookedMeshInnerNode>'
$awCbOld = 'board.SetVariant(GetAllBlackboardDefs().UIGameData.HideDialogLine, [this.line.id], true);'
$awCbNew = "let cbLineIds: array<CRUID> = [this.line.id];`r`n        board.SetVariant(GetAllBlackboardDefs().UIGameData.HideDialogLine, cbLineIds, true);"
$awCodOld = 'board.SetVariant(GetAllBlackboardDefs().UIGameData.ShowDialogLine, ToVariant([line]), true);'
$awCodNew = "let cbLines: array<scnDialogLineData> = [line];`r`n        board.SetVariant(GetAllBlackboardDefs().UIGameData.ShowDialogLine, cbLines, true);"

function Test-DepScriptsCache {
    param([string]$DepRootDir)

    $manifestPath = Join-Path $DepRootDir 'dep_scripts_manifest.json'
    if (-not [System.IO.File]::Exists($manifestPath)) {
        throw "Missing dep_scripts_manifest.json under '$DepRootDir'."
    }
    $meta = [System.IO.File]::ReadAllText($manifestPath) | ConvertFrom-Json
    if ([string]$meta.codewareVersion -ne $expectedCwVersion) {
        throw "dep_scripts_manifest.json codewareVersion mismatch: '$($meta.codewareVersion)' != '$expectedCwVersion'."
    }
    if ([string]$meta.audiowareVersion -ne $expectedAwVersion) {
        throw "dep_scripts_manifest.json audiowareVersion mismatch: '$($meta.audiowareVersion)' != '$expectedAwVersion'."
    }
    if ([string]$meta.codewareDllSha256 -ne $expectedCwDllHash) {
        throw "dep_scripts_manifest.json codewareDllSha256 mismatch: '$($meta.codewareDllSha256)' != '$expectedCwDllHash'."
    }
    if ([string]$meta.audiowareDllSha256 -ne $expectedAwDllHash) {
        throw "dep_scripts_manifest.json audiowareDllSha256 mismatch: '$($meta.audiowareDllSha256)' != '$expectedAwDllHash'."
    }

    $cwDir = Join-Path $DepRootDir 'Codeware'
    $awDir = Join-Path $DepRootDir 'Audioware'
    $reqFiles = @(
        (Join-Path $cwDir 'Codeware.Global.reds'),
        (Join-Path $cwDir 'Codeware.Localization.reds'),
        (Join-Path $cwDir 'Codeware.reds'),
        (Join-Path $cwDir 'Codeware.UI.reds'),
        (Join-Path $awDir 'Natives.reds'),
        (Join-Path $awDir 'Ext.reds'),
        (Join-Path $awDir 'Callback.reds'),
        (Join-Path $awDir 'Codeware.reds'),
        (Join-Path $awDir 'Event\Callback.reds'),
        (Join-Path $awDir 'Event\Dynamic.reds')
    )
    foreach ($rf in $reqFiles) {
        if (-not [System.IO.File]::Exists($rf)) {
            throw "Required dependency script missing from dep_scripts cache: '$rf'."
        }
    }

    $cwGlobalText = [System.IO.File]::ReadAllText((Join-Path $cwDir 'Codeware.Global.reds'))
    if ($cwGlobalText.Contains($cwOld) -or (-not $cwGlobalText.Contains($cwNew))) {
        throw 'Cached Codeware.Global.reds is missing the REDscript 1.0.5 GetInnerNode normalization.'
    }
    $awCbText = [System.IO.File]::ReadAllText((Join-Path $awDir 'Callback.reds'))
    if ($awCbText.Contains($awCbOld) -or (-not $awCbText.Contains('let cbLineIds: array<CRUID> = [this.line.id];'))) {
        throw 'Cached Audioware/Callback.reds is missing the REDscript 1.0.5 HideDialogLine array-literal normalization.'
    }
    $awCodText = [System.IO.File]::ReadAllText((Join-Path $awDir 'Codeware.reds'))
    if ($awCodText.Contains($awCodOld) -or (-not $awCodText.Contains('let cbLines: array<scnDialogLineData> = [line];'))) {
        throw 'Cached Audioware/Codeware.reds is missing the REDscript 1.0.5 ShowDialogLine array-literal normalization.'
    }
}

if ($VerifyOnly) {
    $depTarget = Join-Path $CacheFull 'dep_scripts'
    Test-DepScriptsCache -DepRootDir $depTarget
    Write-Output "DEP_SYNC_VERIFY_OK codeware=$expectedCwVersion audioware=$expectedAwVersion"
    exit 0
}

if ([string]::IsNullOrWhiteSpace($ReleasesDir)) {
    $localRel = Join-Path (Join-Path $RepoRoot 'tools\refs') 'releases'
    $siblingRel = [System.IO.Path]::GetFullPath((Join-Path $RepoRoot '..\cb2079\tools\refs\releases'))
    if ([System.IO.Directory]::Exists($localRel)) {
        $ReleasesDir = $localRel
    } elseif ([System.IO.Directory]::Exists($siblingRel)) {
        $ReleasesDir = $siblingRel
    } else {
        throw "Pinned release extracts not found at '$localRel' or '$siblingRel'. Provide -ReleasesDir or use -VerifyOnly."
    }
}

$cwSrc = Join-Path $ReleasesDir 'codeware-1.23.1'
$awSrc = Join-Path $ReleasesDir 'audioware-1.12.3'
$cwDll = Join-Path (Join-Path $cwSrc 'red4ext\plugins\Codeware') 'Codeware.dll'
$awDll = Join-Path (Join-Path $awSrc 'red4ext\plugins\audioware') 'audioware.dll'
$cwScripts = Join-Path $cwSrc 'red4ext\plugins\Codeware\Scripts'
$awScripts = Join-Path $awSrc 'r6\scripts\Audioware'

foreach ($p in @($cwDll, $awDll)) {
    if (-not [System.IO.File]::Exists($p)) {
        throw "Pinned release DLL missing: $p (expected pinned extracts under '$ReleasesDir')."
    }
}
if ((Get-FileHash -LiteralPath $cwDll -Algorithm SHA256).Hash -ne $expectedCwDllHash) {
    throw "Codeware.dll SHA-256 mismatch under $cwSrc; expected Codeware $expectedCwVersion pinned build."
}
if ((Get-FileHash -LiteralPath $awDll -Algorithm SHA256).Hash -ne $expectedAwDllHash) {
    throw "audioware.dll SHA-256 mismatch under $awSrc; expected Audioware $expectedAwVersion pinned build."
}
if (-not [System.IO.File]::Exists((Join-Path $cwScripts 'Codeware.Global.reds')) -or -not [System.IO.File]::Exists((Join-Path $awScripts 'Natives.reds'))) {
    throw 'Dependency .reds missing in pinned release extracts.'
}

if (-not [System.IO.Directory]::Exists($CacheFull)) {
    throw "Vanilla cache dir does not exist: $CacheFull (run init_vanilla_cache.ps1 first)."
}

$workStage = Join-Path $CacheFull ("dep_scripts_stage_{0}_{1}" -f $PID, ([Guid]::NewGuid().ToString('N').Substring(0, 8)))
$cwStage = Join-Path $workStage 'Codeware'
$awStage = Join-Path $workStage 'Audioware'
New-Item -ItemType Directory -Force -Path $cwStage, $awStage | Out-Null

$utf8NoBom = New-Object System.Text.UTF8Encoding($false)
try {
    Get-ChildItem -LiteralPath $cwScripts -Filter '*.reds' -File | ForEach-Object {
        Copy-Item -LiteralPath $_.FullName -Destination (Join-Path $cwStage $_.Name) -Force
    }
    foreach ($item in @(Get-ChildItem -LiteralPath $awScripts -Force)) {
        Copy-Item -LiteralPath $item.FullName -Destination $awStage -Recurse -Force
    }
    if (-not [System.IO.File]::Exists((Join-Path $awStage 'Natives.reds'))) {
        throw 'Audioware copy failed (Natives.reds missing in stage).'
    }

    $cwGlobalStage = Join-Path $cwStage 'Codeware.Global.reds'
    $cwText = [System.IO.File]::ReadAllText($cwGlobalStage)
    $cwHits = [regex]::Matches($cwText, [regex]::Escape($cwOld)).Count
    if ($cwHits -ne 1) {
        throw "Expected exactly 1 Codeware GetInnerNode signature line for offline shim, found $cwHits."
    }
    $cwText = $cwText.Replace($cwOld, $cwNew)
    $cwText = "// Offline scc staging copy (sync_dep_scripts.ps1): GetInnerNode return normalized to vanilla .bk signature.`r`n" + $cwText
    [System.IO.File]::WriteAllText($cwGlobalStage, $cwText, $utf8NoBom)

    $awCbStage = Join-Path $awStage 'Callback.reds'
    $awCbText = [System.IO.File]::ReadAllText($awCbStage)
    if ([regex]::Matches($awCbText, [regex]::Escape($awCbOld)).Count -ne 1) {
        throw 'Expected Audioware Callback.reds inline array literal not found exactly once.'
    }
    $awCbText = $awCbText.Replace($awCbOld, $awCbNew)
    [System.IO.File]::WriteAllText($awCbStage, $awCbText, $utf8NoBom)

    $awCodStage = Join-Path $awStage 'Codeware.reds'
    $awCodText = [System.IO.File]::ReadAllText($awCodStage)
    if ([regex]::Matches($awCodText, [regex]::Escape($awCodOld)).Count -ne 1) {
        throw 'Expected Audioware Codeware.reds inline array literal not found exactly once.'
    }
    $awCodText = $awCodText.Replace($awCodOld, $awCodNew)
    [System.IO.File]::WriteAllText($awCodStage, $awCodText, $utf8NoBom)

    $meta = [ordered]@{
        codewareVersion    = $expectedCwVersion
        audiowareVersion   = $expectedAwVersion
        codewareDllSha256  = $expectedCwDllHash
        audiowareDllSha256 = $expectedAwDllHash
        offlineShims       = @(
            'Codeware.Global.reds GetInnerNode return type',
            'Callback.reds HideDialogLine array literal local',
            'Codeware.reds ShowDialogLine array literal local'
        )
    }
    [System.IO.File]::WriteAllText((Join-Path $workStage 'dep_scripts_manifest.json'), ($meta | ConvertTo-Json -Depth 4), $utf8NoBom)
    Test-DepScriptsCache -DepRootDir $workStage

    $target = Join-Path $CacheFull 'dep_scripts'
    $oldBak = Join-Path $CacheFull ("dep_scripts_old_{0}_{1}" -f $PID, ([Guid]::NewGuid().ToString('N').Substring(0, 8)))
    $movedOld = $false
    try {
        if ([System.IO.Directory]::Exists($target)) {
            Move-Item -LiteralPath $target -Destination $oldBak
            $movedOld = $true
        }
        Move-Item -LiteralPath $workStage -Destination $target
    } catch {
        if ($movedOld -and (-not [System.IO.Directory]::Exists($target)) -and [System.IO.Directory]::Exists($oldBak)) {
            Move-Item -LiteralPath $oldBak -Destination $target
        }
        throw
    }
    if ([System.IO.Directory]::Exists($oldBak)) {
        Remove-Item -LiteralPath $oldBak -Recurse -Force -ErrorAction SilentlyContinue
    }
} finally {
    if ([System.IO.Directory]::Exists($workStage)) {
        Remove-Item -LiteralPath $workStage -Recurse -Force -ErrorAction SilentlyContinue
    }
}

Write-Output "DEP_SYNC_OK codeware=$expectedCwVersion audioware=$expectedAwVersion"

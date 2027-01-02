<#
.SYNOPSIS
    Idempotently stages/transcodes all 86 Edgerunners 2078 Audioware voice assets.
.DESCRIPTION
    Transcodes the 43 FrenchVanilla clips (french-vanilla/*.mp3) into
    r6/audioware/Edgerunners2078/french_vanilla/<clipId>.ogg and the 43 Chatterbox
    clips (voice_mp3/*.mp3) into r6/audioware/Edgerunners2078/chatterbox/<clipId>.ogg
    at 48 kHz mono Ogg Vorbis (-q:a 5) using ffmpeg.exe, verifies OggS headers and
    non-zero lengths, prunes stale files, and validates r6/audioware/Edgerunners2078/audios.yml.
#>
[CmdletBinding()]
param(
    [string]$FrenchVanillaDir = '',
    [string]$ChatterboxDir = '',
    [string]$OutAudiowareDir = '',
    [string]$FfmpegExe = '',
    [switch]$Force
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$RepoRoot = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
if ([string]::IsNullOrWhiteSpace($FrenchVanillaDir)) {
    $FrenchVanillaDir = Join-Path $RepoRoot 'french-vanilla'
}
if ([string]::IsNullOrWhiteSpace($ChatterboxDir)) {
    $ChatterboxDir = Join-Path $RepoRoot 'voice_mp3'
}
if ([string]::IsNullOrWhiteSpace($OutAudiowareDir)) {
    $OutAudiowareDir = Join-Path $RepoRoot 'r6\audioware\Edgerunners2078'
}

$CanonicalClips = @(
    'rebecca_001', 'rebecca_002', 'rebecca_003', 'rebecca_004', 'rebecca_005',
    'rebecca_006', 'rebecca_007', 'rebecca_008', 'rebecca_009', 'rebecca_010',
    'rebecca_011', 'rebecca_012', 'rebecca_013', 'rebecca_014', 'rebecca_015',
    'lucy_001', 'lucy_002', 'lucy_003', 'lucy_004', 'lucy_005', 'lucy_006',
    'kiwi_001', 'kiwi_002',
    'king_001', 'king_002',
    'netrunner_001',
    'viktor_001',
    'royce_001',
    'meredith_001',
    'judy_001', 'judy_002', 'judy_003', 'judy_004',
    'yorinobu_001',
    'hanako_001',
    'takemura_001', 'takemura_002',
    'v_f_001', 'v_m_001',
    'v_f_002', 'v_m_002',
    'v_f_003', 'v_m_003'
)

function Resolve-FfmpegPath {
    param([string]$ExplicitPath, [string]$RepoDir)
    if (-not [string]::IsNullOrWhiteSpace($ExplicitPath)) {
        if ([System.IO.File]::Exists($ExplicitPath)) {
            return [System.IO.Path]::GetFullPath($ExplicitPath)
        }
        throw "Specified ffmpeg.exe not found: $ExplicitPath"
    }
    $siblingFfmpeg = [System.IO.Path]::GetFullPath((Join-Path $RepoDir '..\2076-voices\tools\ffmpeg\ffmpeg.exe'))
    if ([System.IO.File]::Exists($siblingFfmpeg)) {
        return $siblingFfmpeg
    }
    $cmd = Get-Command 'ffmpeg.exe' -ErrorAction SilentlyContinue
    if ($null -ne $cmd -and -not [string]::IsNullOrWhiteSpace($cmd.Source)) {
        return $cmd.Source
    }
    throw "ffmpeg.exe not found at '$siblingFfmpeg' or on PATH."
}

function Test-ValidOggFile {
    param([string]$Path)
    if (-not [System.IO.File]::Exists($Path)) { return $false }
    $fi = New-Object System.IO.FileInfo($Path)
    if ($fi.Length -lt 64) { return $false }
    $fs = [System.IO.File]::OpenRead($Path)
    try {
        $hdr = New-Object byte[] 4
        $read = $fs.Read($hdr, 0, 4)
        if ($read -ne 4) { return $false }
        return ([System.Text.Encoding]::ASCII.GetString($hdr) -eq 'OggS')
    } finally {
        $fs.Dispose()
    }
}

$resolvedFfmpeg = Resolve-FfmpegPath -ExplicitPath $FfmpegExe -RepoDir $RepoRoot

$packs = @(
    @{ Name = 'FrenchVanilla'; SrcDir = $FrenchVanillaDir; SubDir = 'french_vanilla'; Prefix = 'fv_' },
    @{ Name = 'Chatterbox';    SrcDir = $ChatterboxDir;    SubDir = 'chatterbox';     Prefix = 'cb_' }
)

if (-not [System.IO.Directory]::Exists($OutAudiowareDir)) {
    [System.IO.Directory]::CreateDirectory($OutAudiowareDir) | Out-Null
}

$expectedNames = New-Object 'System.Collections.Generic.HashSet[string]' ([System.StringComparer]::OrdinalIgnoreCase)
foreach ($cid in $CanonicalClips) {
    [void]$expectedNames.Add("$cid.ogg")
}

$transcoded = 0
$skipped = 0
$totalBytes = [int64]0

foreach ($pack in $packs) {
    if (-not [System.IO.Directory]::Exists($pack.SrcDir)) {
        throw "Source voice directory missing for $($pack.Name): $($pack.SrcDir)"
    }
    $dstDir = Join-Path $OutAudiowareDir $pack.SubDir
    if (-not [System.IO.Directory]::Exists($dstDir)) {
        [System.IO.Directory]::CreateDirectory($dstDir) | Out-Null
    }

    # Prune any stale files not in canonical 43 clip list
    foreach ($existing in @(Get-ChildItem -LiteralPath $dstDir -File -ErrorAction SilentlyContinue)) {
        if (-not $expectedNames.Contains($existing.Name)) {
            Remove-Item -LiteralPath $existing.FullName -Force
        }
    }

    foreach ($cid in $CanonicalClips) {
        $srcFile = Join-Path $pack.SrcDir "$cid.mp3"
        if (-not [System.IO.File]::Exists($srcFile)) {
            throw "Missing source MP3 for $($pack.Name): $srcFile"
        }
        $dstFile = Join-Path $dstDir "$cid.ogg"
        $srcInfo = New-Object System.IO.FileInfo($srcFile)
        $needsEncode = $true
        if (-not $Force -and (Test-ValidOggFile -Path $dstFile)) {
            $dstInfo = New-Object System.IO.FileInfo($dstFile)
            if ($dstInfo.LastWriteTimeUtc -ge $srcInfo.LastWriteTimeUtc) {
                $needsEncode = $false
            }
        }

        if ($needsEncode) {
            $tmpFile = Join-Path $dstDir ("$cid.tmp_{0}.ogg" -f $PID)
            if ([System.IO.File]::Exists($tmpFile)) {
                Remove-Item -LiteralPath $tmpFile -Force
            }
            $prevEap = $ErrorActionPreference
            try {
                $ErrorActionPreference = 'Continue'
                $ffOut = & $resolvedFfmpeg -y -v error -i $srcFile -vn -ac 1 -ar 48000 -c:a libvorbis -q:a 5 $tmpFile 2>&1 | Out-String
                $ffCode = $LASTEXITCODE
            } finally {
                $ErrorActionPreference = $prevEap
            }
            if ($ffCode -ne 0 -or (-not (Test-ValidOggFile -Path $tmpFile))) {
                if ([System.IO.File]::Exists($tmpFile)) {
                    Remove-Item -LiteralPath $tmpFile -Force -ErrorAction SilentlyContinue
                }
                throw "ffmpeg transcode failed for $($pack.Name)/$cid (exit=$ffCode): $ffOut"
            }
            if ([System.IO.File]::Exists($dstFile)) {
                Remove-Item -LiteralPath $dstFile -Force
            }
            [System.IO.File]::Move($tmpFile, $dstFile)
            $transcoded += 1
        } else {
            $skipped += 1
        }

        if (-not (Test-ValidOggFile -Path $dstFile)) {
            throw "Staged OGG validation failed: $dstFile"
        }
        $totalBytes += (New-Object System.IO.FileInfo($dstFile)).Length
    }
}

$manifestPath = Join-Path $OutAudiowareDir 'audios.yml'
if (-not [System.IO.File]::Exists($manifestPath)) {
    throw "Audioware manifest missing: $manifestPath"
}

$totalCount = $CanonicalClips.Count * $packs.Count
Write-Output ("AUDIOWARE_VOICES_STAGED_OK total={0} transcoded={1} skipped={2} bytes={3}" -f $totalCount, $transcoded, $skipped, $totalBytes)

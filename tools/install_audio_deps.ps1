<#
.SYNOPSIS
    Installs or verifies pinned Codeware 1.23.1 + Audioware 1.12.3 host runtime in <GameDir>.
.DESCRIPTION
    Copies pinned RED4ext plugin DLLs/data from local or sibling release extracts and installs
    the redscript-1.0.5-normalized .reds from %LOCALAPPDATA%\cp_broker\vanilla_251_cache\dep_scripts
    so the game's REDscript 1.0.5 compiler and offline Check 1 compile byte-identical vendor
    scripts. Never touches mods/ or sibling .bnk/.archive files. Refuses if Cyberpunk2077 is
    running or HUMAN_PAUSE is active. With -VerifyOnly, checks installed DLL and .reds SHA-256
    parity without writing any files.
#>
[CmdletBinding()]
param(
    [string]$GameDir = '',
    [string]$CacheDir = '',
    [string]$ReleasesDir = '',
    [switch]$VerifyOnly
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$RepoRoot = [System.IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
$BrokerRoot = if (-not [string]::IsNullOrWhiteSpace($env:CP_LOCK_BROKER_ROOT)) {
    $env:CP_LOCK_BROKER_ROOT
} else {
    Join-Path $env:LOCALAPPDATA 'cp_broker'
}
if ([string]::IsNullOrWhiteSpace($CacheDir)) {
    $CacheDir = Join-Path $BrokerRoot 'vanilla_251_cache'
}

if ([string]::IsNullOrWhiteSpace($GameDir)) {
    if (-not [string]::IsNullOrWhiteSpace($env:CP2077_DIR)) {
        $GameDir = $env:CP2077_DIR
    } else {
        $defaultSteam = Join-Path ${env:ProgramFiles(x86)} 'Steam\steamapps\common\Cyberpunk 2077'
        if ([System.IO.Directory]::Exists($defaultSteam)) {
            $GameDir = $defaultSteam
        } else {
            throw 'GameDir not provided and default Steam Cyberpunk 2077 directory not found.'
        }
    }
}

$GameFull = [System.IO.Path]::GetFullPath($GameDir).TrimEnd('\', '/')
if (-not [System.IO.Directory]::Exists((Join-Path $GameFull 'red4ext'))) {
    throw "Target is not a RED4ext game directory: $GameFull"
}

$expectedCwHash = '2B50B6F33F8F302C25CDFBBACF16C08C906B81B8E972312EBD0ADAE52AB9993F'
$expectedAwHash = '547846096CAA5F6B4287BA48BF7FF67663882307187CC5696C117D9525A2C755'

$dstCwPlugin = Join-Path $GameFull 'red4ext\plugins\Codeware'
$dstAwPlugin = Join-Path $GameFull 'red4ext\plugins\audioware'
$dstCwScripts = Join-Path $dstCwPlugin 'Scripts'
$dstAwScripts = Join-Path $GameFull 'r6\scripts\Audioware'

$depCache = Join-Path $CacheDir 'dep_scripts'
$cacheCw = Join-Path $depCache 'Codeware'
$cacheAw = Join-Path $depCache 'Audioware'

function Assert-InstalledDepsParity {
    $cwDllPath = Join-Path $dstCwPlugin 'Codeware.dll'
    $awDllPath = Join-Path $dstAwPlugin 'audioware.dll'
    if (-not [System.IO.File]::Exists($cwDllPath)) {
        throw "Installed Codeware.dll missing: $cwDllPath"
    }
    if (-not [System.IO.File]::Exists($awDllPath)) {
        throw "Installed audioware.dll missing: $awDllPath"
    }
    if ((Get-FileHash -LiteralPath $cwDllPath -Algorithm SHA256).Hash -ne $expectedCwHash) {
        throw 'Installed Codeware.dll SHA-256 verification failed (expected Codeware 1.23.1).'
    }
    if ((Get-FileHash -LiteralPath $awDllPath -Algorithm SHA256).Hash -ne $expectedAwHash) {
        throw 'Installed audioware.dll SHA-256 verification failed (expected Audioware 1.12.3).'
    }

    foreach ($f in @(Get-ChildItem -LiteralPath $cacheCw -Filter '*.reds' -File)) {
        $dstF = Join-Path $dstCwScripts $f.Name
        if (-not [System.IO.File]::Exists($dstF)) {
            throw "Installed Codeware script missing: $dstF"
        }
        if ((Get-FileHash -LiteralPath $dstF -Algorithm SHA256).Hash -ne (Get-FileHash -LiteralPath $f.FullName -Algorithm SHA256).Hash) {
            throw "Installed Codeware script hash mismatch vs dep cache: $($f.Name)"
        }
    }
    foreach ($f in @(Get-ChildItem -LiteralPath $cacheAw -Recurse -Filter '*.reds' -File)) {
        $rel = $f.FullName.Substring($cacheAw.Length + 1)
        $dstF = Join-Path $dstAwScripts $rel
        if (-not [System.IO.File]::Exists($dstF)) {
            throw "Installed Audioware script missing: $dstF"
        }
        if ((Get-FileHash -LiteralPath $dstF -Algorithm SHA256).Hash -ne (Get-FileHash -LiteralPath $f.FullName -Algorithm SHA256).Hash) {
            throw "Installed Audioware script hash mismatch vs dep cache: $rel"
        }
    }
}

$syncScript = Join-Path $PSScriptRoot 'sync_dep_scripts.ps1'

if ($VerifyOnly) {
    & $syncScript -CacheDir $CacheDir -VerifyOnly | Out-Null
    Assert-InstalledDepsParity
    Write-Output 'AUDIO_DEPS_VERIFY_OK codeware=1.23.1 audioware=1.12.3 scripts_match_dep_cache=true'
    exit 0
}

if ([System.IO.File]::Exists((Join-Path $BrokerRoot 'HUMAN_PAUSE'))) {
    [Console]::Error.WriteLine('HUMAN_PAUSE sentinel is active; refusing dependency install.')
    exit 20
}
if (@(Get-Process -Name 'Cyberpunk2077' -ErrorAction SilentlyContinue).Count -gt 0) {
    [Console]::Error.WriteLine('Cyberpunk2077.exe is running; refusing dependency install.')
    exit 21
}

if ([string]::IsNullOrWhiteSpace($ReleasesDir)) {
    $localRel = Join-Path (Join-Path $RepoRoot 'tools\refs') 'releases'
    $siblingRel = [System.IO.Path]::GetFullPath((Join-Path $RepoRoot '..\cb2079\tools\refs\releases'))
    if ([System.IO.Directory]::Exists($localRel)) {
        $ReleasesDir = $localRel
    } elseif ([System.IO.Directory]::Exists($siblingRel)) {
        $ReleasesDir = $siblingRel
    } else {
        throw "Pinned release extracts not found at '$localRel' or '$siblingRel'."
    }
}

& $syncScript -CacheDir $CacheDir -ReleasesDir $ReleasesDir | Out-Null

$srcCwPlugin = Join-Path $ReleasesDir 'codeware-1.23.1\red4ext\plugins\Codeware'
$srcAwPlugin = Join-Path $ReleasesDir 'audioware-1.12.3\red4ext\plugins\audioware'
$srcAwScripts = Join-Path $ReleasesDir 'audioware-1.12.3\r6\scripts\Audioware'

foreach ($pair in @(
    @($srcCwPlugin, $dstCwPlugin),
    @($srcAwPlugin, $dstAwPlugin),
    @($srcAwScripts, $dstAwScripts)
)) {
    & robocopy.exe $pair[0] $pair[1] /E /NFL /NDL /NJH /NJS /NC /NS /NP | Out-Null
    if ($LASTEXITCODE -ge 8) {
        throw "robocopy failed ($LASTEXITCODE) for $($pair[0])"
    }
}

foreach ($f in @(Get-ChildItem -LiteralPath $cacheCw -Filter '*.reds' -File)) {
    Copy-Item -LiteralPath $f.FullName -Destination (Join-Path $dstCwScripts $f.Name) -Force
}
foreach ($f in @(Get-ChildItem -LiteralPath $cacheAw -Recurse -Filter '*.reds' -File)) {
    $rel = $f.FullName.Substring($cacheAw.Length + 1)
    $dstPath = Join-Path $dstAwScripts $rel
    $dstParent = Split-Path -Path $dstPath -Parent
    if (-not [System.IO.Directory]::Exists($dstParent)) {
        [System.IO.Directory]::CreateDirectory($dstParent) | Out-Null
    }
    Copy-Item -LiteralPath $f.FullName -Destination $dstPath -Force
}

Assert-InstalledDepsParity
Write-Output 'AUDIO_DEPS_INSTALL_OK codeware=1.23.1 audioware=1.12.3 scripts_match_dep_cache=true'

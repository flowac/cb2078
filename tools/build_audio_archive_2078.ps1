<#
.SYNOPSIS
    Co-install-safe Pure-Wwise soundbank builder for Edgerunners 2078 (Patch 2.51).

.DESCRIPTION
    Extracts vanilla base\sound\soundbanks\sfx_container.bnk read-only from
    <GameDir>\archive\pc\content\audio_2_soundbanks.archive into %TEMP%,
    retargets 43 verified dead 1-action Play-only CAkEvents in sfx_container.bnk
    to tail-appended 54-byte pure-2D AkPCM CAkSound objects (207800001..207800043)
    on root `vo` bus (0x5B770C24), runs deterministic Pass-2 byte verification
    (15,140,444 + 43 * 54 = 15,142,766 B), and packs atomically to
    archive/pc/mod/Edgerunners2078_Audio.archive.

    Strict multi-mod co-install ownership:
    - Exclusive .bnk override: base\sound\soundbanks\sfx_container.bnk
    - NEVER touches cp_music.bnk (cb2076) or radio.bnk (cb2079)
    - Exclusive CAkSound/.wem IDs: 207800001..207800043 (sentinel 207899999)
    - Zero Audioware, zero Codeware, zero eventsmetadata.json edits
#>

[CmdletBinding()]
param(
    [string]$GameDir = '',
    [string]$OutArchiveDir = '',
    [string]$WkitCli = ''
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$RepoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
if ([string]::IsNullOrWhiteSpace($OutArchiveDir)) {
    $OutArchiveDir = Join-Path $RepoRoot 'archive\pc\mod'
} elseif (-not [System.IO.Path]::IsPathRooted($OutArchiveDir)) {
    $OutArchiveDir = Join-Path $RepoRoot $OutArchiveDir
}
$OutArchivePath = Join-Path $OutArchiveDir 'Edgerunners2078_Audio.archive'
$WorkDir = Join-Path $env:TEMP ("cb2078_audio_build_{0}_{1}" -f $PID, [guid]::NewGuid().ToString('N').Substring(0, 8))

function Resolve-WkitCli {
    param([string]$ExplicitPath, [string]$RepoDir)
    if (-not [string]::IsNullOrWhiteSpace($ExplicitPath)) {
        if (Test-Path -LiteralPath $ExplicitPath -PathType Leaf) {
            return (Resolve-Path -LiteralPath $ExplicitPath).Path
        }
        throw "Provided -WkitCli not found: '$ExplicitPath'."
    }
    if (-not [string]::IsNullOrWhiteSpace($env:WOLVENKIT_CLI)) {
        if (Test-Path -LiteralPath $env:WOLVENKIT_CLI -PathType Leaf) {
            return (Resolve-Path -LiteralPath $env:WOLVENKIT_CLI).Path
        }
    }
    $localCli = Join-Path $RepoDir 'tools\WolvenKit.Console\WolvenKit.CLI.exe'
    if (Test-Path -LiteralPath $localCli -PathType Leaf) {
        return (Resolve-Path -LiteralPath $localCli).Path
    }
    $parentDir = Split-Path -Path $RepoDir -Parent
    if (-not [string]::IsNullOrWhiteSpace($parentDir)) {
        $siblingCli = Join-Path $parentDir 'cb2076\tools\WolvenKit.Console\WolvenKit.CLI.exe'
        if (Test-Path -LiteralPath $siblingCli -PathType Leaf) {
            return (Resolve-Path -LiteralPath $siblingCli).Path
        }
    }
    $cmd = Get-Command 'WolvenKit.CLI.exe' -ErrorAction SilentlyContinue
    if ($null -ne $cmd -and -not [string]::IsNullOrWhiteSpace($cmd.Source)) {
        return $cmd.Source
    }
    throw 'Unable to locate WolvenKit.CLI.exe. Pass -WkitCli or set WOLVENKIT_CLI.'
}

function Test-ValidGameDir {
    param([string]$Candidate)
    if ([string]::IsNullOrWhiteSpace($Candidate)) { return $false }
    if (-not (Test-Path -LiteralPath $Candidate -PathType Container)) { return $false }
    $soundbanksArch = Join-Path $Candidate 'archive\pc\content\audio_2_soundbanks.archive'
    return (Test-Path -LiteralPath $soundbanksArch -PathType Leaf)
}

function Resolve-Cp2077GameDir {
    param([string]$ExplicitDir)
    $candidates = New-Object System.Collections.Generic.List[string]
    if (-not [string]::IsNullOrWhiteSpace($ExplicitDir)) {
        if (Test-ValidGameDir $ExplicitDir) {
            return (Resolve-Path -LiteralPath $ExplicitDir).Path
        }
        throw "Provided -GameDir does not contain archive\pc\content\audio_2_soundbanks.archive: '$ExplicitDir'."
    }
    foreach ($envVal in @($env:CP2077_DIR, $env:CYBERPUNK2077_DIR)) {
        if (-not [string]::IsNullOrWhiteSpace($envVal)) {
            $candidates.Add($envVal)
        }
    }
    $regChecks = @(
        @{ Path = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\Steam App 1091500'; Name = 'InstallLocation' },
        @{ Path = 'HKLM:\SOFTWARE\WOW6432Node\GOG.com\Games\1423049311'; Name = 'path' }
    )
    foreach ($rc in $regChecks) {
        try {
            if (Test-Path -LiteralPath $rc.Path) {
                $props = Get-ItemProperty -LiteralPath $rc.Path -ErrorAction SilentlyContinue
                if ($null -ne $props -and $null -ne $props.PSObject.Properties[$rc.Name]) {
                    $val = [string]$props.($rc.Name)
                    if (-not [string]::IsNullOrWhiteSpace($val)) { $candidates.Add($val) }
                }
            }
        } catch {}
    }
    $pf86 = ${env:ProgramFiles(x86)}
    $pf64 = $env:ProgramFiles
    if (-not [string]::IsNullOrWhiteSpace($pf86)) {
        $candidates.Add((Join-Path $pf86 'Steam\steamapps\common\Cyberpunk 2077'))
        $candidates.Add((Join-Path $pf86 'GOG Galaxy\Games\Cyberpunk 2077'))
    }
    if (-not [string]::IsNullOrWhiteSpace($pf64)) {
        $candidates.Add((Join-Path $pf64 'Steam\steamapps\common\Cyberpunk 2077'))
        $candidates.Add((Join-Path $pf64 'GOG Galaxy\Games\Cyberpunk 2077'))
        $candidates.Add((Join-Path $pf64 'Epic Games\Cyberpunk2077'))
    }
    foreach ($cand in ($candidates | Select-Object -Unique)) {
        if (Test-ValidGameDir $cand) {
            return (Resolve-Path -LiteralPath $cand).Path
        }
    }
    throw 'Unable to locate Cyberpunk 2077 with archive\pc\content\audio_2_soundbanks.archive. Pass -GameDir or set CP2077_DIR.'
}

$ResolvedWkit = Resolve-WkitCli -ExplicitPath $WkitCli -RepoDir $RepoRoot
$ResolvedGameDir = Resolve-Cp2077GameDir -ExplicitDir $GameDir
$SoundbanksArchive = Join-Path $ResolvedGameDir 'archive\pc\content\audio_2_soundbanks.archive'

$localDotnet = Join-Path $env:LOCALAPPDATA 'Microsoft\dotnet'
$prevDotnetRoot = $env:DOTNET_ROOT
if ([string]::IsNullOrWhiteSpace($env:DOTNET_ROOT) -and (Test-Path -LiteralPath $localDotnet)) {
    $env:DOTNET_ROOT = $localDotnet
}

function Invoke-Wkit {
    param([string[]]$Arguments)
    $prevEap = $ErrorActionPreference
    try {
        $ErrorActionPreference = 'Continue'
        $out = & $ResolvedWkit @Arguments 2>&1 | Out-String
        $code = $LASTEXITCODE
        if ($code -ne 0) {
            throw "WolvenKit.CLI.exe ($($Arguments -join ' ')) failed with exit ${code}:`n$out"
        }
        if ($out -match '\[\s*\d+:\s*Error') {
            throw "WolvenKit.CLI.exe ($($Arguments -join ' ')) reported error:`n$out"
        }
        return $out
    } finally {
        $ErrorActionPreference = $prevEap
    }
}

$csharpSource = @"
using System;
using System.Collections.Generic;
using System.IO;
using System.Text;

public sealed class Cb2078BnkPatchResult
{
    public long VanillaSize;
    public long PatchedSize;
    public int PatchedPlayActionCount;
    public int AppendedSoundCount;
    public uint OrigHircCount;
    public uint PatchedHircCount;
}

public static class Cb2078SfxBankBuilder
{
    public const long ExpectedVanillaBnkSize = 15140444L;
    public const int VoiceSlotCount = 43;
    public const long ExpectedPatchedBnkSize = 15140444L + (43L * 54L); // 15,142,766 B
    private const uint TemplateSoundId = 665719532u;  // Verified 45B pure-2D AkPCM CAkSound in sfx_container.bnk
    private const uint VoBusId = 0x5B770C24u;         // Root `vo` bus
    private const uint VoiceSlotBaseId = 207800001u;  // 207800001..207800043
    private const uint NeuterSentinelId = 207899999u; // Exclusive cb2078 sentinel

    public static Cb2078BnkPatchResult PatchSfxContainerBnk(string bnkPath)
    {
        long origSize = new FileInfo(bnkPath).Length;
        if (origSize != ExpectedVanillaBnkSize)
        {
            throw new InvalidDataException("Unexpected vanilla sfx_container.bnk size: " + origSize + " (expected " + ExpectedVanillaBnkSize + ").");
        }

        // 43 verified 100%-dead, unshared, 1-action, 0-prop Play-only CAkActions in sfx_container.bnk
        var voicePlayActions = new Dictionary<uint, uint>
        {
            { 985532305u, 207800001u }, // rebecca_001   -> vo_test_ui_01
            { 591058721u, 207800002u }, // rebecca_002   -> vo_test_ui_02
            { 548903179u, 207800003u }, // rebecca_003   -> vo_test_ui_03
            { 970894892u, 207800004u }, // rebecca_004   -> vo_test_ui_04
            { 423377182u, 207800005u }, // rebecca_005   -> vo_test_ui_05
            { 232582244u, 207800006u }, // rebecca_006   -> vo_test_ui_06
            { 247249627u, 207800007u }, // rebecca_007   -> vo_test_ui_07
            { 212976309u, 207800008u }, // rebecca_008   -> vo_test_ui_08
            { 604764378u, 207800009u }, // rebecca_009   -> vo_test_ui_09
            { 297933119u, 207800010u }, // rebecca_010   -> vo_test_ui_10
            { 894155206u, 207800011u }, // rebecca_011   -> vo_test_ui_11
            { 876563012u, 207800012u }, // rebecca_012   -> vo_test_ui_12
            { 760548757u, 207800013u }, // rebecca_013   -> vo_test_ui_13
            { 738328022u, 207800014u }, // rebecca_014   -> vo_test_ui_14
            { 659133499u, 207800015u }, // rebecca_015   -> w_test_aim_enter
            { 818433954u, 207800016u }, // lucy_001      -> w_test_aim_exit
            { 485802249u, 207800017u }, // lucy_002      -> w_test_auto_fire_start
            { 593512358u, 207800018u }, // lucy_003      -> w_test_auto_fire_stop
            { 246063808u, 207800019u }, // lucy_004      -> w_test_charge_ready
            { 892212825u, 207800020u }, // lucy_005      -> w_test_charge_start
            { 714545244u, 207800021u }, // lucy_006      -> w_test_discharge
            { 413067299u, 207800022u }, // kiwi_001      -> w_test_dry_fire
            {    998572u, 207800023u }, // kiwi_002      -> w_test_equip
            { 912664445u, 207800024u }, // king_001      -> w_test_fire
            { 459321073u, 207800025u }, // king_002      -> w_test_first_equip
            { 653547512u, 207800026u }, // netrunner_001 -> w_test_hit
            { 233583042u, 207800027u }, // viktor_001    -> w_test_init_event
            { 577724387u, 207800028u }, // royce_001     -> w_test_overcharge
            { 615667387u, 207800029u }, // meredith_001  -> w_test_pre_fire
            { 547070430u, 207800030u }, // judy_001      -> w_test_shutdown
            { 149924987u, 207800031u }, // judy_002      -> w_test_unequip_start
            { 747084182u, 207800032u }, // judy_003      -> w_test_unequipped
            { 649240347u, 207800033u }, // judy_004      -> test_beep_01
            { 197912146u, 207800034u }, // yorinobu_001  -> test_beep_02
            { 779031349u, 207800035u }, // hanako_001    -> test_beep_03
            { 928343439u, 207800036u }, // takemura_001  -> test_env_sheep
            { 226176205u, 207800037u }, // takemura_002  -> test_env_vo
            { 621086892u, 207800038u }, // v_f_001       -> test_foliage_loop
            { 534495687u, 207800039u }, // v_m_001       -> test_grouping_loop_01
            { 865510973u, 207800040u }, // v_f_002       -> test_occlusion_debug_loop_Play
            { 479117539u, 207800041u }, // v_m_002       -> test_palmtree
            { 804647782u, 207800042u }, // v_f_003       -> test_sound_3d_loop_start
            { 333371014u, 207800043u }  // v_m_003       -> test_sound_3d_quad_1_loop_start
        };

        long hircChunkSizeOff = -1;
        long hircCountOff = -1;
        uint origHircChunkSize = 0;
        uint origHircCount = 0;
        long hircEndPos = -1;
        byte[] pure2DSoundTemplate = null;
        var voicePlayOffsets = new Dictionary<uint, long>();

        // Pass 1: Walk top-level chunks and HIRC, assert vanilla invariants, patch Play actions, tail-append 43 CAkSounds
        using (var fs = new FileStream(bnkPath, FileMode.Open, FileAccess.ReadWrite, FileShare.None))
        using (var br = new BinaryReader(fs, Encoding.ASCII, true))
        using (var bw = new BinaryWriter(fs, Encoding.ASCII, true))
        {
            bool foundHirc = false;
            while (fs.Position + 8 <= fs.Length)
            {
                string tag = Encoding.ASCII.GetString(br.ReadBytes(4));
                uint chunkSize = br.ReadUInt32();
                long chunkStart = fs.Position;

                if (tag == "HIRC")
                {
                    foundHirc = true;
                    hircChunkSizeOff = chunkStart - 4;
                    hircCountOff = chunkStart;
                    origHircChunkSize = chunkSize;
                    hircEndPos = chunkStart + chunkSize;
                    if (hircEndPos != fs.Length)
                    {
                        throw new InvalidDataException("Expected HIRC chunk at EOF in sfx_container.bnk.");
                    }
                    uint hircCount = br.ReadUInt32();
                    origHircCount = hircCount;

                    for (uint i = 0; i < hircCount; i++)
                    {
                        long objStart = fs.Position;
                        byte objType = br.ReadByte();
                        uint objSize = br.ReadUInt32();
                        uint objId = br.ReadUInt32();
                        long payloadStart = fs.Position;
                        int payloadLen = (int)(objSize - 4);

                        if ((objId >= VoiceSlotBaseId && objId < VoiceSlotBaseId + (uint)VoiceSlotCount) || objId == NeuterSentinelId)
                        {
                            throw new InvalidDataException("Collision in sfx_container.bnk HIRC: reserved ID " + objId + " already exists.");
                        }

                        if (objType == 2 && objId == TemplateSoundId)
                        {
                            byte[] p = br.ReadBytes(payloadLen);
                            if (p.Length != 45)
                            {
                                throw new InvalidDataException("Template Sound " + TemplateSoundId + " payload len=" + p.Length + " (expected 45).");
                            }
                            uint pluginId = BitConverter.ToUInt32(p, 0);
                            byte streamType = p[4];
                            byte srcBits = p[13];
                            byte numFx = p[15];
                            if (pluginId != 0x00010001u || streamType != 2 || srcBits != 0x00 || numFx != 0)
                            {
                                throw new InvalidDataException("Template Sound " + TemplateSoundId + " failed pure-2D AkPCM assertion.");
                            }
                            pure2DSoundTemplate = (byte[])p.Clone();
                        }
                        else if (objType == 3 && voicePlayActions.ContainsKey(objId))
                        {
                            uint targetSoundId = voicePlayActions[objId];
                            byte[] p = br.ReadBytes(payloadLen);
                            if (p.Length < 8 || p[0] != 0x03 || p[1] != 0x04 || p[7] != 0)
                            {
                                throw new InvalidDataException(string.Format(
                                    "Voice Play Action {0} failed vanilla assertion (len={1}, sc=0x{2:X2}, at=0x{3:X2}, props={4}).",
                                    objId, p.Length, p.Length > 0 ? p[0] : 0, p.Length > 1 ? p[1] : 0, p.Length > 7 ? p[7] : 0));
                            }
                            fs.Position = payloadStart + 2;
                            bw.Write(targetSoundId);
                            voicePlayOffsets[objId] = objStart;
                        }

                        fs.Position = payloadStart + payloadLen;
                    }

                    if (pure2DSoundTemplate == null)
                    {
                        throw new InvalidDataException("Failed to locate pure-2D template CAkSound " + TemplateSoundId + " in sfx_container.bnk.");
                    }
                    if (voicePlayOffsets.Count != VoiceSlotCount)
                    {
                        throw new InvalidDataException("Found " + voicePlayOffsets.Count + " / " + VoiceSlotCount + " target Play actions in sfx_container.bnk.");
                    }

                    uint addedBytes = (uint)(VoiceSlotCount * 54);
                    fs.Position = hircChunkSizeOff;
                    bw.Write(origHircChunkSize + addedBytes);
                    fs.Position = hircCountOff;
                    bw.Write(origHircCount + (uint)VoiceSlotCount);

                    fs.Position = hircEndPos;
                    for (uint v = 0; v < (uint)VoiceSlotCount; v++)
                    {
                        uint vId = VoiceSlotBaseId + v;
                        byte[] vPl = (byte[])pure2DSoundTemplate.Clone();
                        Array.Copy(BitConverter.GetBytes(0x00010001u), 0, vPl, 0, 4); // AkPCM
                        vPl[4] = 2;                                                    // streaming external .wem
                        Array.Copy(BitConverter.GetBytes(vId), 0, vPl, 5, 4);          // sourceId = 207800001..207800043
                        Array.Copy(BitConverter.GetBytes(38496u), 0, vPl, 9, 4);       // frame-aligned inMemMediaSize
                        vPl[13] = 0x00;                                                // srcBits
                        vPl[15] = 0;                                                   // numFx
                        Array.Copy(BitConverter.GetBytes(VoBusId), 0, vPl, 18, 4);     // overrideBusId = `vo` (0x5B770C24)
                        Array.Copy(BitConverter.GetBytes(0u), 0, vPl, 22, 4);          // directParentId = 0

                        bw.Write((byte)2);  // HIRC type = CAkSound
                        bw.Write(49u);      // objSize = 4 (objId) + 45 (payload)
                        bw.Write(vId);      // objId = 207800001..207800043
                        bw.Write(vPl);
                    }
                    break;
                }

                fs.Position = chunkStart + chunkSize;
            }

            if (!foundHirc)
            {
                throw new InvalidDataException("Missing HIRC chunk in sfx_container.bnk.");
            }
        }

        // Pass 2: Deterministic byte-size and pointer re-read verification
        long newSize = new FileInfo(bnkPath).Length;
        if (newSize != ExpectedPatchedBnkSize)
        {
            throw new InvalidDataException("Post-patch sfx_container.bnk size mismatch: " + newSize + " != " + ExpectedPatchedBnkSize);
        }

        using (var fs = File.OpenRead(bnkPath))
        using (var br = new BinaryReader(fs))
        {
            fs.Position = hircChunkSizeOff;
            if (br.ReadUInt32() != origHircChunkSize + (uint)(VoiceSlotCount * 54) ||
                br.ReadUInt32() != origHircCount + (uint)VoiceSlotCount)
            {
                throw new InvalidDataException("Post-patch HIRC header size/count mismatch.");
            }

            foreach (var kvp in voicePlayOffsets)
            {
                fs.Position = kvp.Value + 9 + 2;
                uint actualTarget = br.ReadUInt32();
                if (actualTarget != voicePlayActions[kvp.Key])
                {
                    throw new InvalidDataException("Post-patch Play action " + kvp.Key + " target mismatch: " + actualTarget);
                }
            }

            fs.Position = hircEndPos;
            for (uint v = 0; v < (uint)VoiceSlotCount; v++)
            {
                uint expectedId = VoiceSlotBaseId + v;
                byte t = br.ReadByte();
                uint osz = br.ReadUInt32();
                uint oid = br.ReadUInt32();
                byte[] pl = br.ReadBytes(45);
                if (t != 2 || osz != 49u || oid != expectedId ||
                    BitConverter.ToUInt32(pl, 0) != 0x00010001u || pl[4] != 2 ||
                    BitConverter.ToUInt32(pl, 5) != expectedId ||
                    BitConverter.ToUInt32(pl, 9) != 38496u ||
                    BitConverter.ToUInt32(pl, 18) != VoBusId ||
                    BitConverter.ToUInt32(pl, 22) != 0u)
                {
                    throw new InvalidDataException("Post-patch appended CAkSound " + expectedId + " verification failed.");
                }
            }
            if (fs.Position != fs.Length)
            {
                throw new InvalidDataException("Unexpected trailing bytes after appended CAkSounds.");
            }
        }

        return new Cb2078BnkPatchResult
        {
            VanillaSize = origSize,
            PatchedSize = newSize,
            PatchedPlayActionCount = voicePlayOffsets.Count,
            AppendedSoundCount = VoiceSlotCount,
            OrigHircCount = origHircCount,
            PatchedHircCount = origHircCount + (uint)VoiceSlotCount
        };
    }
}
"@

if (-not ('Cb2078SfxBankBuilder' -as [type])) {
    Add-Type -TypeDefinition $csharpSource -Language CSharp
}

try {
    Write-Host '=== Building Edgerunners2078_Audio.archive (Pure-Wwise sfx_container.bnk) ==='
    Write-Host "[1/4] Extracting vanilla sfx_container.bnk read-only from '$SoundbanksArchive'..."

    if (Test-Path -LiteralPath $WorkDir) {
        Remove-Item -LiteralPath $WorkDir -Recurse -Force
    }
    $StageRoot = Join-Path $WorkDir 'Edgerunners2078_Audio'
    $OutTempDir = Join-Path $WorkDir 'out_pack'
    $VerifyDir = Join-Path $WorkDir 'verify'
    New-Item -ItemType Directory -Path $StageRoot, $OutTempDir, $VerifyDir -Force | Out-Null

    Invoke-Wkit -Arguments @('unbundle', $SoundbanksArchive, '-r', 'sfx_container\.bnk$', '-o', $StageRoot) | Out-Null
    $BnkPath = Join-Path $StageRoot 'base\sound\soundbanks\sfx_container.bnk'
    if (-not (Test-Path -LiteralPath $BnkPath -PathType Leaf)) {
        throw "Extracted sfx_container.bnk not found at '$BnkPath'."
    }

    Write-Host '[2/4] Patching sfx_container.bnk (43 dead Play actions + 43 tail-appended pure-2D AkPCM CAkSounds on vo bus)...'
    $patchRes = [Cb2078SfxBankBuilder]::PatchSfxContainerBnk($BnkPath)
    Write-Host ("      Patched sfx_container.bnk: {0} B -> {1} B (+{2} B), {3} Play actions, {4} CAkSounds (HIRC {5} -> {6})." -f `
        $patchRes.VanillaSize, $patchRes.PatchedSize, ($patchRes.PatchedSize - $patchRes.VanillaSize), `
        $patchRes.PatchedPlayActionCount, $patchRes.AppendedSoundCount, $patchRes.OrigHircCount, $patchRes.PatchedHircCount)

    Write-Host '[3/4] Packing archive atomically via WolvenKit.CLI...'
    Invoke-Wkit -Arguments @('pack', $StageRoot, '-o', $OutTempDir) | Out-Null
    $TempArchive = Join-Path $OutTempDir 'Edgerunners2078_Audio.archive'
    if (-not (Test-Path -LiteralPath $TempArchive -PathType Leaf)) {
        throw "Packed archive not found at '$TempArchive'."
    }

    Write-Host '[4/4] Running WolvenKit archiveinfo + unbundle round-trip verification...'
    $infoOut = Invoke-Wkit -Arguments @('archiveinfo', '-l', $TempArchive)
    if ($infoOut -notmatch [regex]::Escape('base\sound\soundbanks\sfx_container.bnk')) {
        throw "archiveinfo -l missing sfx_container.bnk:`n$infoOut"
    }
    if ($infoOut -match '(?i)cp_music\.bnk|radio\.bnk') {
        throw "Co-install violation: Edgerunners2078_Audio.archive must NOT contain cp_music.bnk or radio.bnk!`n$infoOut"
    }
    Invoke-Wkit -Arguments @('unbundle', $TempArchive, '-o', $VerifyDir) | Out-Null
    $rtBnk = Join-Path $VerifyDir 'base\sound\soundbanks\sfx_container.bnk'
    if (-not (Test-Path -LiteralPath $rtBnk -PathType Leaf)) {
        throw "Round-trip missing extracted sfx_container.bnk at '$rtBnk'."
    }
    $rtLen = (Get-Item -LiteralPath $rtBnk).Length
    if ($rtLen -ne [Cb2078SfxBankBuilder]::ExpectedPatchedBnkSize) {
        throw "Round-trip sfx_container.bnk size mismatch: $rtLen != $([Cb2078SfxBankBuilder]::ExpectedPatchedBnkSize)."
    }

    if (-not (Test-Path -LiteralPath $OutArchiveDir)) {
        New-Item -ItemType Directory -Path $OutArchiveDir -Force | Out-Null
    }
    $stagingDst = "{0}.tmp.{1}" -f $OutArchivePath, $PID
    Copy-Item -LiteralPath $TempArchive -Destination $stagingDst -Force
    if (Test-Path -LiteralPath $OutArchivePath) {
        [System.IO.File]::Replace($stagingDst, $OutArchivePath, [NullString]::Value)
    } else {
        [System.IO.File]::Move($stagingDst, $OutArchivePath)
    }

    $archSize = (Get-Item -LiteralPath $OutArchivePath).Length
    Write-Host ("SUCCESS: Built & verified '{0}' ({1} B, sfx_container.bnk={2} B, 43 voice slots)." -f `
        $OutArchivePath, $archSize, $rtLen) -ForegroundColor Green
} finally {
    if (Test-Path -LiteralPath $WorkDir) {
        Remove-Item -LiteralPath $WorkDir -Recurse -Force -ErrorAction SilentlyContinue
    }
    $env:DOTNET_ROOT = $prevDotnetRoot
}

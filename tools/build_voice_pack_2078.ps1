<#
.SYNOPSIS
    Drop-in Voice Pack builder for Edgerunners 2078 (Patch 2.51).

.DESCRIPTION
    Converts 43 MP3 voice clips into 0x60-aligned 48 kHz stereo 16-bit AkPCM
    .wem files (base\sound\soundbanks\media\207800001.wem..207800043.wem),
    cooks CR2W edgerunners2078\localization\en-us\onscreens_voice.json with
    44 entries (43 Edgerunners2078_VO_<clipId> + Edgerunners2078_VO_pack_id),
    packs atomically to Edgerunners2078_Voices_<PackName>.archive, and runs
    WolvenKit round-trip verification.
#>

[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [string]$VoiceDir,

    [Parameter(Mandatory = $true)]
    [string]$PackName,

    [ValidateSet('FrenchVanilla', 'ManifestJson', 'CustomJson')]
    [string]$SubtitleMode = 'FrenchVanilla',

    [string]$SubtitleManifest = '',
    [string]$OutArchiveDir = '',
    [string]$ArchivePrefix = '',
    [string]$WkitCli = ''
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$RepoRoot = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path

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

$ResolvedWkit = Resolve-WkitCli -ExplicitPath $WkitCli -RepoDir $RepoRoot

$ResolvedVoiceDir = if ([System.IO.Path]::IsPathRooted($VoiceDir)) {
    $VoiceDir
} else {
    Join-Path $RepoRoot $VoiceDir
}
if (-not (Test-Path -LiteralPath $ResolvedVoiceDir -PathType Container)) {
    throw "Voice directory not found: '$ResolvedVoiceDir'."
}
$ResolvedVoiceDir = (Resolve-Path -LiteralPath $ResolvedVoiceDir).Path

if ([string]::IsNullOrWhiteSpace($OutArchiveDir)) {
    $OutArchiveDir = Join-Path $RepoRoot 'archive\pc\mod'
} elseif (-not [System.IO.Path]::IsPathRooted($OutArchiveDir)) {
    $OutArchiveDir = Join-Path $RepoRoot $OutArchiveDir
}

$ArchiveStem = "${ArchivePrefix}Edgerunners2078_Voices_${PackName}"
$OutArchivePath = Join-Path $OutArchiveDir "${ArchiveStem}.archive"
$WorkDir = Join-Path $env:TEMP ("cb2078_voice_pack_{0}_{1}_{2}" -f $PackName, $PID, [guid]::NewGuid().ToString('N').Substring(0, 8))

# Authoritative 43-slot mapping (matches sfx_container.bnk HIRC tail-append CAkSound IDs 207800001..207800043)
$VoiceSlots = @(
    @{ ClipId = 'rebecca_001';   SourceId = 207800001; EventName = 'vo_test_ui_01' },
    @{ ClipId = 'rebecca_002';   SourceId = 207800002; EventName = 'vo_test_ui_02' },
    @{ ClipId = 'rebecca_003';   SourceId = 207800003; EventName = 'vo_test_ui_03' },
    @{ ClipId = 'rebecca_004';   SourceId = 207800004; EventName = 'vo_test_ui_04' },
    @{ ClipId = 'rebecca_005';   SourceId = 207800005; EventName = 'vo_test_ui_05' },
    @{ ClipId = 'rebecca_006';   SourceId = 207800006; EventName = 'vo_test_ui_06' },
    @{ ClipId = 'rebecca_007';   SourceId = 207800007; EventName = 'vo_test_ui_07' },
    @{ ClipId = 'rebecca_008';   SourceId = 207800008; EventName = 'vo_test_ui_08' },
    @{ ClipId = 'rebecca_009';   SourceId = 207800009; EventName = 'vo_test_ui_09' },
    @{ ClipId = 'rebecca_010';   SourceId = 207800010; EventName = 'vo_test_ui_10' },
    @{ ClipId = 'rebecca_011';   SourceId = 207800011; EventName = 'vo_test_ui_11' },
    @{ ClipId = 'rebecca_012';   SourceId = 207800012; EventName = 'vo_test_ui_12' },
    @{ ClipId = 'rebecca_013';   SourceId = 207800013; EventName = 'vo_test_ui_13' },
    @{ ClipId = 'rebecca_014';   SourceId = 207800014; EventName = 'vo_test_ui_14' },
    @{ ClipId = 'rebecca_015';   SourceId = 207800015; EventName = 'w_test_aim_enter' },
    @{ ClipId = 'lucy_001';      SourceId = 207800016; EventName = 'w_test_aim_exit' },
    @{ ClipId = 'lucy_002';      SourceId = 207800017; EventName = 'w_test_auto_fire_start' },
    @{ ClipId = 'lucy_003';      SourceId = 207800018; EventName = 'w_test_auto_fire_stop' },
    @{ ClipId = 'lucy_004';      SourceId = 207800019; EventName = 'w_test_charge_ready' },
    @{ ClipId = 'lucy_005';      SourceId = 207800020; EventName = 'w_test_charge_start' },
    @{ ClipId = 'lucy_006';      SourceId = 207800021; EventName = 'w_test_discharge' },
    @{ ClipId = 'kiwi_001';      SourceId = 207800022; EventName = 'w_test_dry_fire' },
    @{ ClipId = 'kiwi_002';      SourceId = 207800023; EventName = 'w_test_equip' },
    @{ ClipId = 'king_001';      SourceId = 207800024; EventName = 'w_test_fire' },
    @{ ClipId = 'king_002';      SourceId = 207800025; EventName = 'w_test_first_equip' },
    @{ ClipId = 'netrunner_001'; SourceId = 207800026; EventName = 'w_test_hit' },
    @{ ClipId = 'viktor_001';    SourceId = 207800027; EventName = 'w_test_init_event' },
    @{ ClipId = 'royce_001';     SourceId = 207800028; EventName = 'w_test_overcharge' },
    @{ ClipId = 'meredith_001';  SourceId = 207800029; EventName = 'w_test_pre_fire' },
    @{ ClipId = 'judy_001';      SourceId = 207800030; EventName = 'w_test_shutdown' },
    @{ ClipId = 'judy_002';      SourceId = 207800031; EventName = 'w_test_unequip_start' },
    @{ ClipId = 'judy_003';      SourceId = 207800032; EventName = 'w_test_unequipped' },
    @{ ClipId = 'judy_004';      SourceId = 207800033; EventName = 'test_beep_01' },
    @{ ClipId = 'yorinobu_001';  SourceId = 207800034; EventName = 'test_beep_02' },
    @{ ClipId = 'hanako_001';    SourceId = 207800035; EventName = 'test_beep_03' },
    @{ ClipId = 'takemura_001';  SourceId = 207800036; EventName = 'test_env_sheep' },
    @{ ClipId = 'takemura_002';  SourceId = 207800037; EventName = 'test_env_vo' },
    @{ ClipId = 'v_f_001';       SourceId = 207800038; EventName = 'test_foliage_loop' },
    @{ ClipId = 'v_m_001';       SourceId = 207800039; EventName = 'test_grouping_loop_01' },
    @{ ClipId = 'v_f_002';       SourceId = 207800040; EventName = 'test_occlusion_debug_loop_Play' },
    @{ ClipId = 'v_m_002';       SourceId = 207800041; EventName = 'test_palmtree' },
    @{ ClipId = 'v_f_003';       SourceId = 207800042; EventName = 'test_sound_3d_loop_start' },
    @{ ClipId = 'v_m_003';       SourceId = 207800043; EventName = 'test_sound_3d_quad_1_loop_start' }
)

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

function Resolve-AudioDecoder {
    $ffCmd = Get-Command ffmpeg -ErrorAction SilentlyContinue
    if ($null -ne $ffCmd -and (Test-Path -LiteralPath $ffCmd.Source -PathType Leaf)) {
        return @{ Kind = 'ffmpeg'; Exe = $ffCmd.Source }
    }
    $parentDir = Split-Path -Parent $RepoRoot
    if (-not [string]::IsNullOrWhiteSpace($parentDir)) {
        $ffLocal = Join-Path $parentDir '2076-voices\tools\ffmpeg\ffmpeg.exe'
        if (Test-Path -LiteralPath $ffLocal -PathType Leaf) {
            return @{ Kind = 'ffmpeg'; Exe = $ffLocal }
        }
    }
    $vlcCandidates = @(
        'C:\Program Files\VideoLAN\VLC\vlc.exe',
        (Join-Path $env:ProgramFiles 'VideoLAN\VLC\vlc.exe'),
        (Join-Path ${env:ProgramFiles(x86)} 'VideoLAN\VLC\vlc.exe')
    ) | Where-Object { -not [string]::IsNullOrWhiteSpace($_) } | Select-Object -Unique
    foreach ($c in $vlcCandidates) {
        if (Test-Path -LiteralPath $c -PathType Leaf) {
            return @{ Kind = 'vlc'; Exe = $c }
        }
    }
    $vlcCmd = Get-Command vlc -ErrorAction SilentlyContinue
    if ($null -ne $vlcCmd -and (Test-Path -LiteralPath $vlcCmd.Source -PathType Leaf)) {
        return @{ Kind = 'vlc'; Exe = $vlcCmd.Source }
    }
    throw 'Unable to locate ffmpeg or VLC for MP3->WAV decoding.'
}

function Decode-Mp3ToStereoWav {
    param(
        [hashtable]$Decoder,
        [string]$InMp3,
        [string]$OutWav
    )
    $prevEap = $ErrorActionPreference
    try {
        $ErrorActionPreference = 'Continue'
        if ($Decoder.Kind -eq 'ffmpeg') {
            $out = & $Decoder.Exe -y -hide_banner -loglevel error -i $InMp3 -ac 2 -ar 48000 -c:a pcm_s16le $OutWav 2>&1 | Out-String
            $code = $LASTEXITCODE
        } else {
            $soutDst = if ($OutWav -match '\s') { "`"$OutWav`"" } else { $OutWav }
            $vArgs = @(
                '-I', 'dummy',
                '--no-video',
                "--sout=#transcode{acodec=s16l,channels=2,samplerate=48000}:std{access=file,mux=wav,dst=$soutDst}",
                $InMp3,
                'vlc://quit'
            )
            $out = & $Decoder.Exe @vArgs 2>&1 | Out-String
            $code = $LASTEXITCODE
        }
    } finally {
        $ErrorActionPreference = $prevEap
    }
    if ($code -ne 0 -or -not (Test-Path -LiteralPath $OutWav -PathType Leaf)) {
        throw "Audio decode ($($Decoder.Kind)) failed for '$InMp3' (exit=$code):`n$out"
    }
}

function Normalize-SubtitleText {
    param([string]$Text)
    if ($null -eq $Text) { return '' }
    $s = $Text.Trim()
    $s = $s.Replace([string][char]0x2018, "'").Replace([string][char]0x2019, "'")
    $s = $s.Replace([string][char]0x201C, '"').Replace([string][char]0x201D, '"')
    $s = $s.Replace([string][char]0x2026, '...')
    $s = $s.Replace([string][char]0x00A0, ' ')
    return $s
}

function Parse-FrenchVanillaManifest {
    param([string]$ManifestPath)
    if (-not (Test-Path -LiteralPath $ManifestPath -PathType Leaf)) {
        throw "French-Vanilla manifest not found at '$ManifestPath'."
    }
    $raw = [System.IO.File]::ReadAllText($ManifestPath, [System.Text.Encoding]::UTF8)
    $lines = $raw -split "`r?`n"
    $map = @{}
    $currentClip = $null
    foreach ($ln in $lines) {
        if ($ln -match '^\s*([a-z0-9_]+)\.mp3\s*\|') {
            $currentClip = $Matches[1].Trim()
        } elseif ($null -ne $currentClip -and $ln -match '^\s*Spoken Line:\s*(.+?)\s*$') {
            $map[$currentClip] = Normalize-SubtitleText $Matches[1]
            $currentClip = $null
        }
    }
    return $map
}

function Parse-ManifestJson {
    param([string]$ManifestPath)
    if (-not (Test-Path -LiteralPath $ManifestPath -PathType Leaf)) {
        throw "Voice manifest JSON not found at '$ManifestPath'."
    }
    $raw = [System.IO.File]::ReadAllText($ManifestPath, [System.Text.Encoding]::UTF8)
    $obj = $raw | ConvertFrom-Json
    $map = @{}
    $arr = @($obj.lines)
    foreach ($item in $arr) {
        $cid = [string]$item.clipId
        $txt = [string]$item.subtitleText
        if (-not [string]::IsNullOrWhiteSpace($cid) -and -not [string]::IsNullOrWhiteSpace($txt)) {
            $map[$cid] = Normalize-SubtitleText $txt
        }
    }
    return $map
}

function Parse-CustomJson {
    param([string]$ManifestPath)
    if ([string]::IsNullOrWhiteSpace($ManifestPath)) {
        throw '-SubtitleManifest is required when -SubtitleMode is CustomJson.'
    }
    $resolved = if ([System.IO.Path]::IsPathRooted($ManifestPath)) { $ManifestPath } else { Join-Path $RepoRoot $ManifestPath }
    if (-not (Test-Path -LiteralPath $resolved -PathType Leaf)) {
        throw "Custom subtitle JSON not found at '$resolved'."
    }
    $raw = [System.IO.File]::ReadAllText($resolved, [System.Text.Encoding]::UTF8)
    $obj = $raw | ConvertFrom-Json
    $map = @{}
    foreach ($prop in $obj.PSObject.Properties) {
        $k = $prop.Name
        if ($k.StartsWith('Edgerunners2078_VO_')) {
            $k = $k.Substring('Edgerunners2078_VO_'.Length)
        }
        $map[$k] = Normalize-SubtitleText ([string]$prop.Value)
    }
    return $map
}

$csharpSource = @"
using System;
using System.IO;
using System.Security.Cryptography;
using System.Text;

public sealed class Cb2078VoiceWemResult
{
    public double DurationSec;
    public int Frames;
    public int PcmBytes;
    public long WemBytes;
    public double PeakDbfs;
    public double AppliedTrimDb;
    public string Md5Hex;
}

public static class Cb2078VoiceWemBuilder
{
    private const int ExpectedSampleRate = 48000;
    private const int ExpectedChannels = 2;
    private const int ExpectedBitsPerSample = 16;
    private const int ExpectedBlockAlign = 4;

    public static Cb2078VoiceWemResult BuildPassThroughWem(string wavPath, string outWemPath, double edgeFadeMs)
    {
        byte[] rawPcm = null;
        ushort fmtTag = 0;
        ushort channels = 0;
        uint sampleRate = 0;
        ushort bitsPerSample = 0;

        using (var fs = File.OpenRead(wavPath))
        using (var br = new BinaryReader(fs, Encoding.ASCII))
        {
            string riff = Encoding.ASCII.GetString(br.ReadBytes(4));
            br.ReadUInt32();
            string wave = Encoding.ASCII.GetString(br.ReadBytes(4));
            if (riff != "RIFF" || wave != "WAVE")
            {
                throw new InvalidDataException("Decoded file is not a valid RIFF/WAVE file: " + wavPath);
            }

            while (fs.Position + 8 <= fs.Length)
            {
                string cid = Encoding.ASCII.GetString(br.ReadBytes(4));
                uint csize = br.ReadUInt32();
                long cstart = fs.Position;
                if (cid == "fmt ")
                {
                    fmtTag = br.ReadUInt16();
                    channels = br.ReadUInt16();
                    sampleRate = br.ReadUInt32();
                    br.ReadUInt32();
                    br.ReadUInt16();
                    bitsPerSample = br.ReadUInt16();
                }
                else if (cid == "data")
                {
                    rawPcm = br.ReadBytes((int)csize);
                }
                fs.Position = cstart + csize + (csize & 1u);
            }
        }

        if (rawPcm == null || rawPcm.Length == 0)
        {
            throw new InvalidDataException("Missing PCM data chunk in WAV: " + wavPath);
        }
        if ((fmtTag != 1 && fmtTag != 0xFFFE) || channels != ExpectedChannels ||
            sampleRate != ExpectedSampleRate || bitsPerSample != ExpectedBitsPerSample)
        {
            throw new InvalidDataException(string.Format(
                "Unexpected WAV format in {0}: tag=0x{1:X}, ch={2}, sr={3}, bps={4}.",
                wavPath, fmtTag, channels, sampleRate, bitsPerSample));
        }

        int totalFrames = rawPcm.Length / ExpectedBlockAlign;
        int pcmBytes = totalFrames * ExpectedBlockAlign;
        double durationSec = (double)totalFrames / (double)ExpectedSampleRate;
        if (durationSec < 0.20)
        {
            throw new InvalidDataException(string.Format("Voice clip too short ({0:F3}s < 0.20s): {1}", durationSec, wavPath));
        }

        byte[] outPcm = new byte[pcmBytes];
        Buffer.BlockCopy(rawPcm, 0, outPcm, 0, pcmBytes);

        // Apply 5ms linear edge fades ONLY (anti-click)
        int fadeFrames = (int)Math.Round((edgeFadeMs / 1000.0) * ExpectedSampleRate);
        int maxFade = totalFrames / 4;
        if (fadeFrames > maxFade) fadeFrames = maxFade;
        if (fadeFrames > 0)
        {
            for (int i = 0; i < fadeFrames; i++)
            {
                double gIn = (double)i / (double)fadeFrames;
                ScaleStereoFrame(outPcm, i * ExpectedBlockAlign, gIn);

                int tailIdx = totalFrames - 1 - i;
                double gOut = (double)i / (double)fadeFrames;
                ScaleStereoFrame(outPcm, tailIdx * ExpectedBlockAlign, gOut);
            }
        }

        double peak = ComputePeak(outPcm, pcmBytes);
        double peakDbfs = peak <= 1e-12 ? -120.0 : 20.0 * Math.Log10(peak);
        double appliedTrimDb = 0.0;
        if (peakDbfs > -0.50)
        {
            // Clean uniform peak-trim to -0.75 dBFS if MP3 decode overshoot slightly exceeds -0.50 dBFS
            double targetPeak = Math.Pow(10.0, -0.75 / 20.0);
            double trimGain = targetPeak / peak;
            appliedTrimDb = 20.0 * Math.Log10(trimGain);
            for (int f = 0; f < totalFrames; f++)
            {
                ScaleStereoFrame(outPcm, f * ExpectedBlockAlign, trimGain);
            }
            peak = ComputePeak(outPcm, pcmBytes);
            peakDbfs = peak <= 1e-12 ? -120.0 : 20.0 * Math.Log10(peak);
        }

        byte[] md5Bytes;
        using (var md5 = MD5.Create())
        {
            md5Bytes = md5.ComputeHash(outPcm);
        }

        string outDir = Path.GetDirectoryName(outWemPath);
        if (!string.IsNullOrEmpty(outDir))
        {
            Directory.CreateDirectory(outDir);
        }

        uint riffSize = (uint)(88 + pcmBytes);
        byte[] fmtExtTail = new byte[] { 0x00, 0x00, 0x02, 0x31, 0x00, 0x00 };
        byte[] junkZeros = new byte[12];

        using (var fs = new FileStream(outWemPath, FileMode.Create, FileAccess.Write, FileShare.None))
        using (var bw = new BinaryWriter(fs))
        {
            bw.Write(Encoding.ASCII.GetBytes("RIFF"));
            bw.Write(riffSize);
            bw.Write(Encoding.ASCII.GetBytes("WAVE"));

            bw.Write(Encoding.ASCII.GetBytes("fmt "));
            bw.Write((uint)24);
            bw.Write((ushort)0xFFFE);
            bw.Write((ushort)ExpectedChannels);
            bw.Write((uint)ExpectedSampleRate);
            bw.Write((uint)192000);
            bw.Write((ushort)ExpectedBlockAlign);
            bw.Write((ushort)ExpectedBitsPerSample);
            bw.Write((ushort)6);
            bw.Write(fmtExtTail);

            bw.Write(Encoding.ASCII.GetBytes("hash"));
            bw.Write((uint)16);
            bw.Write(md5Bytes);

            bw.Write(Encoding.ASCII.GetBytes("junk"));
            bw.Write((uint)12);
            bw.Write(junkZeros);

            bw.Write(Encoding.ASCII.GetBytes("data"));
            bw.Write((uint)pcmBytes);
            if (fs.Position != 0x60L)
            {
                throw new InvalidDataException("WEM data offset mismatch: 0x" + fs.Position.ToString("X") + " (expected 0x60).");
            }
            bw.Write(outPcm);
        }

        return new Cb2078VoiceWemResult
        {
            DurationSec = durationSec,
            Frames = totalFrames,
            PcmBytes = pcmBytes,
            WemBytes = new FileInfo(outWemPath).Length,
            PeakDbfs = peakDbfs,
            AppliedTrimDb = appliedTrimDb,
            Md5Hex = BitConverter.ToString(md5Bytes).Replace("-", "")
        };
    }

    private static double ComputePeak(byte[] pcm, int pcmBytes)
    {
        double peak = 0.0;
        for (int pos = 0; pos < pcmBytes; pos += 2)
        {
            short sample = (short)(pcm[pos] | (pcm[pos + 1] << 8));
            double a = Math.Abs((double)sample / 32768.0);
            if (a > peak) peak = a;
        }
        return peak;
    }

    private static void ScaleStereoFrame(byte[] pcm, int byteOffset, double gain)
    {
        for (int ch = 0; ch < 2; ch++)
        {
            int pos = byteOffset + ch * 2;
            short sample = (short)(pcm[pos] | (pcm[pos + 1] << 8));
            int scaled = (int)Math.Round((double)sample * gain);
            if (scaled > 32767) scaled = 32767;
            if (scaled < -32768) scaled = -32768;
            pcm[pos] = (byte)(scaled & 0xFF);
            pcm[pos + 1] = (byte)((scaled >> 8) & 0xFF);
        }
    }

    public static void VerifyWemHeader(string wemPath)
    {
        using (var fs = File.OpenRead(wemPath))
        using (var br = new BinaryReader(fs, Encoding.ASCII))
        {
            if (fs.Length < 0x64)
            {
                throw new InvalidDataException("WEM too small: " + wemPath);
            }
            string riff = Encoding.ASCII.GetString(br.ReadBytes(4));
            uint riffSize = br.ReadUInt32();
            string wave = Encoding.ASCII.GetString(br.ReadBytes(4));
            if (riff != "RIFF" || wave != "WAVE" || riffSize != (uint)(fs.Length - 8))
            {
                throw new InvalidDataException("Invalid RIFF/WAVE header in WEM: " + wemPath);
            }
            fs.Position = 0x58;
            string dataTag = Encoding.ASCII.GetString(br.ReadBytes(4));
            uint dataSize = br.ReadUInt32();
            if (dataTag != "data" || dataSize == 0 || (dataSize % 4u) != 0u || (0x60L + dataSize) != fs.Length)
            {
                throw new InvalidDataException("Invalid 0x60-aligned data chunk in WEM: " + wemPath);
            }
        }
    }
}
"@

if (-not ('Cb2078VoiceWemBuilder' -as [type])) {
    Add-Type -TypeDefinition $csharpSource -Language CSharp
}

try {
    Write-Host "=== Building Voice Pack: $ArchiveStem.archive (Mode=$SubtitleMode, Dir='$ResolvedVoiceDir') ==="
    $Decoder = Resolve-AudioDecoder
    Write-Host "[1/5] Using audio decoder: $($Decoder.Kind) ('$($Decoder.Exe)')."

    $subMap = $null
    if ($SubtitleMode -eq 'FrenchVanilla') {
        $mPath = if (-not [string]::IsNullOrWhiteSpace($SubtitleManifest)) {
            if ([System.IO.Path]::IsPathRooted($SubtitleManifest)) { $SubtitleManifest } else { Join-Path $RepoRoot $SubtitleManifest }
        } else {
            Join-Path $ResolvedVoiceDir 'manifest.txt'
        }
        $subMap = Parse-FrenchVanillaManifest -ManifestPath $mPath
    } elseif ($SubtitleMode -eq 'ManifestJson') {
        $mPath = if (-not [string]::IsNullOrWhiteSpace($SubtitleManifest)) {
            if ([System.IO.Path]::IsPathRooted($SubtitleManifest)) { $SubtitleManifest } else { Join-Path $RepoRoot $SubtitleManifest }
        } else {
            Join-Path $RepoRoot 'voice_txt\manifest.json'
        }
        $subMap = Parse-ManifestJson -ManifestPath $mPath
    } else {
        $subMap = Parse-CustomJson -ManifestPath $SubtitleManifest
    }

    # Fail closed if any of the 43 clips or subtitle texts are missing
    $missingMp3 = New-Object System.Collections.Generic.List[string]
    foreach ($slot in $VoiceSlots) {
        $cid = $slot.ClipId
        $mp3Path = Join-Path $ResolvedVoiceDir "${cid}.mp3"
        if (-not (Test-Path -LiteralPath $mp3Path -PathType Leaf)) {
            $missingMp3.Add($cid)
        }
        if (-not $subMap.ContainsKey($cid) -or [string]::IsNullOrWhiteSpace($subMap[$cid])) {
            throw "Missing subtitle text for clip '$cid' under SubtitleMode='$SubtitleMode'."
        }
    }
    if ($missingMp3.Count -gt 0) {
        throw "Fail-closed: missing $($missingMp3.Count) / 43 required MP3 clips in '$ResolvedVoiceDir': $($missingMp3 -join ', ')"
    }
    Write-Host "[2/5] Validated all 43 MP3 clips and 44 subtitle entries (pack_id='$PackName')."

    if (Test-Path -LiteralPath $WorkDir) {
        Remove-Item -LiteralPath $WorkDir -Recurse -Force
    }
    $WavDir = Join-Path $WorkDir 'wav'
    $InJsonDir = Join-Path $WorkDir 'in_json'
    $StageRoot = Join-Path $WorkDir $ArchiveStem
    $StageMediaDir = Join-Path $StageRoot 'base\sound\soundbanks\media'
    $StageLocDir = Join-Path $StageRoot 'edgerunners2078\localization\en-us'
    $OutTempDir = Join-Path $WorkDir 'out_pack'
    $VerifyDir = Join-Path $WorkDir 'verify'
    New-Item -ItemType Directory -Path $WavDir, $InJsonDir, $StageMediaDir, $StageLocDir, $OutTempDir, $VerifyDir -Force | Out-Null

    Write-Host '[3/5] Decoding 43 MP3s -> 48kHz stereo S16LE WAV -> 0x60-aligned AkPCM .wem...'
    $totalWemBytes = 0L
    $trimmedCount = 0
    foreach ($slot in $VoiceSlots) {
        $cid = $slot.ClipId
        $sid = $slot.SourceId
        $mp3Path = Join-Path $ResolvedVoiceDir "${cid}.mp3"
        $wavPath = Join-Path $WavDir "${cid}.wav"
        $wemPath = Join-Path $StageMediaDir "${sid}.wem"

        Decode-Mp3ToStereoWav -Decoder $Decoder -InMp3 $mp3Path -OutWav $wavPath
        $res = [Cb2078VoiceWemBuilder]::BuildPassThroughWem($wavPath, $wemPath, 5.0)
        $totalWemBytes += $res.WemBytes
        $trimTag = ''
        if ($res.AppliedTrimDb -lt -0.001) {
            $trimmedCount += 1
            $trimTag = (" [trimmed {0:F2} dB]" -f $res.AppliedTrimDb)
        }
        Write-Host ("      {0,-14} -> {1}.wem | {2:F2}s | Peak {3:F2} dBFS | {4,9} B{5}" -f $cid, $sid, $res.DurationSec, $res.PeakDbfs, $res.WemBytes, $trimTag)
    }

    Write-Host '[4/5] Cooking CR2W onscreens_voice.json (44 Edgerunners2078_VO_* entries)...'
    $wkitEntries = New-Object System.Collections.ArrayList
    foreach ($slot in $VoiceSlots) {
        $cid = $slot.ClipId
        $txt = [string]$subMap[$cid]
        $wkitEntries.Add([ordered]@{
            '$type'       = 'localizationPersistenceOnScreenEntry'
            femaleVariant = $txt
            maleVariant   = ''
            primaryKey    = '0'
            secondaryKey  = "Edgerunners2078_VO_${cid}"
        }) | Out-Null
    }
    $wkitEntries.Add([ordered]@{
        '$type'       = 'localizationPersistenceOnScreenEntry'
        femaleVariant = [string]$PackName
        maleVariant   = ''
        primaryKey    = '0'
        secondaryKey  = 'Edgerunners2078_VO_pack_id'
    }) | Out-Null

    $wkitDto = [ordered]@{
        Header = [ordered]@{
            WKitJsonVersion = '0.0.9'
            GameVersion     = 2500
            DataType        = 'CR2W'
        }
        Data = [ordered]@{
            Version      = 195
            BuildVersion = 0
            RootChunk    = [ordered]@{
                '$type'         = 'JsonResource'
                cookingPlatform = 'PLATFORM_PC'
                root            = [ordered]@{
                    HandleId = '0'
                    Data     = [ordered]@{
                        '$type' = 'localizationPersistenceOnScreenEntries'
                        entries = @($wkitEntries)
                    }
                }
            }
        }
    }

    $inJsonJson = Join-Path $InJsonDir 'onscreens_voice.json.json'
    $dtoText = $wkitDto | ConvertTo-Json -Depth 20
    [System.IO.File]::WriteAllText($inJsonJson, $dtoText, (New-Object System.Text.UTF8Encoding($false)))

    Invoke-Wkit -Arguments @('convert', 'deserialize', $inJsonJson, '-o', $StageLocDir) | Out-Null
    $cookedLocPath = Join-Path $StageLocDir 'onscreens_voice.json'
    if (-not (Test-Path -LiteralPath $cookedLocPath -PathType Leaf)) {
        throw "Cooked CR2W file not found at '$cookedLocPath'."
    }

    Write-Host "[5/5] Packing '$OutArchivePath' & running WolvenKit round-trip verification..."
    Invoke-Wkit -Arguments @('pack', $StageRoot, '-o', $OutTempDir) | Out-Null
    $TempArchive = Join-Path $OutTempDir "${ArchiveStem}.archive"
    if (-not (Test-Path -LiteralPath $TempArchive -PathType Leaf)) {
        throw "Packed archive not found at '$TempArchive'."
    }

    $infoOut = Invoke-Wkit -Arguments @('archiveinfo', '-l', $TempArchive)
    $expectedLocDepot = 'edgerunners2078\localization\en-us\onscreens_voice.json'
    if ($infoOut -notmatch [regex]::Escape($expectedLocDepot)) {
        throw "archiveinfo -l missing '$expectedLocDepot':`n$infoOut"
    }
    foreach ($slot in $VoiceSlots) {
        $wemDepot = "base\sound\soundbanks\media\$($slot.SourceId).wem"
        if ($infoOut -notmatch [regex]::Escape($wemDepot)) {
            throw "archiveinfo -l missing '$wemDepot':`n$infoOut"
        }
    }

    $unbundleDir = Join-Path $VerifyDir 'unbundled'
    $rtDir = Join-Path $VerifyDir 'roundtrip'
    New-Item -ItemType Directory -Path $unbundleDir, $rtDir -Force | Out-Null
    Invoke-Wkit -Arguments @('unbundle', $TempArchive, '-o', $unbundleDir) | Out-Null

    foreach ($slot in $VoiceSlots) {
        $extWem = Join-Path $unbundleDir "base\sound\soundbanks\media\$($slot.SourceId).wem"
        if (-not (Test-Path -LiteralPath $extWem -PathType Leaf)) {
            throw "Round-trip missing extracted WEM: '$extWem'."
        }
        [Cb2078VoiceWemBuilder]::VerifyWemHeader($extWem)
    }

    $extLoc = Join-Path $unbundleDir $expectedLocDepot
    Invoke-Wkit -Arguments @('convert', 'serialize', $extLoc, '-o', $rtDir) | Out-Null
    $rtJsonPath = Join-Path $rtDir 'onscreens_voice.json.json'
    $rtObj = Get-Content -LiteralPath $rtJsonPath -Raw -Encoding UTF8 | ConvertFrom-Json
    $rtEntries = @($rtObj.Data.RootChunk.root.Data.entries)
    if ($rtEntries.Count -ne 44) {
        throw "Round-trip onscreens_voice.json entry count mismatch: $($rtEntries.Count) != 44."
    }
    $packIdEntry = $rtEntries | Where-Object { $_.secondaryKey -eq 'Edgerunners2078_VO_pack_id' } | Select-Object -First 1
    if ($null -eq $packIdEntry -or $packIdEntry.femaleVariant -ne $PackName) {
        throw "Round-trip Edgerunners2078_VO_pack_id mismatch (expected '$PackName')."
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
    Write-Host ("SUCCESS: Built & verified '{0}' ({1} B, 43 WEMs [{2} B raw, {3} peak-trimmed], 44 LocKeys, pack_id='{4}')." -f `
        $OutArchivePath, $archSize, $totalWemBytes, $trimmedCount, $PackName) -ForegroundColor Green
} finally {
    if (Test-Path -LiteralPath $WorkDir) {
        Remove-Item -LiteralPath $WorkDir -Recurse -Force -ErrorAction SilentlyContinue
    }
    $env:DOTNET_ROOT = $prevDotnetRoot
}

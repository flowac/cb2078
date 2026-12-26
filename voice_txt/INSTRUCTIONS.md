# Edgerunners 2078 (`cb2078`) — Voice Agent Handoff Instructions

This directory (`voice_txt/`) contains the complete spoken-dialogue inventory, machine-readable manifest, flat manifest, and per-character cue sheets for **Edgerunners 2078: One More Score** (`cb2078`, Cyberpunk 2077 Patch 2.51).

- **Total spoken subtitle lines:** `40` unique lines (`43` audio clips once V's `3` lines are split into `v_f_*` / `v_m_*`).
- **Source of truth:** `source/archive/edgerunners2078/localization/en-us/onscreens.json` and `ShowSubtitle(...)` calls in `r6/scripts/Edgerunners2078/Edgerunners2078EncounterSystem.reds` and `Edgerunners2078FeedbackSystem.reds`.

---

## 1. Directory Contents

| File / Folder | Purpose |
| --- | --- |
| `voice_txt/INSTRUCTIONS.md` | This handoff guide (toolchain, profiles, phonetics, EQ, mastering, QA, delivery). |
| `voice_txt/manifest.json` | Machine-readable manifest (`schemaVersion: 1`) listing all `43` clips, `locKey`s, exact subtitle text, phonetic TTS input text, target durations, scene context, and acoustic channel tags. |
| `voice_txt/manifest.txt` | Flat human-readable manifest matching the `cb2076/french-vanilla/manifest.txt` layout; update durations, seeds, and filters in place once clips are locked. |
| `voice_txt/lines_by_character/*.txt` | Per-speaker cue sheets (`13` files) for generating and auditioning one character at a time. |

---

## 2. Audio & Mastering Specification (Non-Negotiable)

Match the proven `tts2076` / `2076-voices` Cyberpunk 2077 Patch 2.51 Wwise pipeline:

- **Model (Offline Only):** `Qwen/Qwen3-TTS-12Hz-1.7B-VoiceDesign` (`bfloat16`, `attn_implementation="sdpa"`). Zero cloud APIs or external paid services.
- **Output Format:** `48,000 Hz`, **Mono**, **`320 kbps` CBR MP3** (`-b:a 320k -compression_level 0`, never `-q:a 0`).
- **Loudness Normalization:** Two-pass linear FFmpeg `loudnorm` (`I=-17:TP=-1.0:LRA=9`).
- **Silence Trimming:** Conservative trim (`-54 dB` start / `-56 dB` tail) so crisp initial consonants and trailing breaths are not clipped.
- **No Destructive DSP:** Never use `rubberband` pitch/tempo stretching or aggressive scooped EQ.
- **Speaker Consistency (Multi-Line Characters):** Because `VoiceDesign` has no speaker embedding, use **in-context prefix anchoring** — prepend a locked anchor line using the exact same `instruct` + `seed`, then slice with `atrim=start=...`. For short endings that lift into upspeak (especially lines ending on `"V"` / `"Vee"`), append a trailing dummy sentence (e.g., `... Stay back.`) and slice with `atrim=...:end=...`.
- **Mandatory Ear-Check:** Audition every clip by ear before marking `status: "locked"` in `manifest.json` and updating `manifest.txt`.

---

## 3. Phonetic & Pronunciation Guardrails

Use `ttsInputText` from `manifest.json` (never alter `subtitleText` in `onscreens.json` unless fixing a real typo):

| Written in Subtitle | TTS Input Spelling | Reason |
| --- | --- | --- |
| `V` | `Vee` | Prevents TTS reading Roman numeral `"fifth"` |
| `lead` (bullets) | `led` | Prevents reading verb `"leed"` |
| `2.0` | `two point oh` | Natural spoken cadence |
| `EMP'd` | `E-M-P'd` | Avoids pronouncing as one syllable `"empt"` |
| `Room 204` | `Room two-oh-four` | Natural room number cadence |
| `Konpeki` | `Kon-peh-kee` *(if misread)* | Crisp Japanese vowels |
| `Arasaka` | `Ah-rah-sah-kah` *(if misread)* | Even syllable stress |
| `Yorinobu` | `Yoh-ree-noh-boo` *(if misread)* | Crisp Japanese pronunciation |
| `Hanako` | `Hah-nah-koh` *(if misread)* | Crisp Japanese pronunciation |
| `Takemura` | `Tah-keh-moo-rah` *(if misread)* | Crisp Japanese pronunciation |

> **Subtitle/Fallback Note (`v_f_002` / `v_m_002`):** In `onscreens.json`, `Edgerunners2078_Journal_Reply_LucyWait2_Wait` resolves to `"Fine. I'll wait here 30 minutes."` (which overrides the REDscript fallback `"Alright, alright -- holding outside Konpeki for 30 minutes."`). Record the authoritative `onscreens.json` string (`"Fine. I'll wait here thirty minutes."`).

---

## 4. Cast Split, Locked Profiles & Mastering Filters

### Group A — Returning Edgerunners Cast (Reuse Locked `tts2076` Profiles!)

| Character | Clips | VoiceDesign Base Profile (`tts2076`) | Mastering Filter (before 2-pass `loudnorm`) |
| --- | --- | --- | --- |
| **Rebecca** | `rebecca_001..015` (15) | Fierce, vibrant 26-year-old American woman, sharp clearly feminine adult mezzo-soprano, bright crisp articulation, zero male huskiness (match `tts2076` `rebecca_001..003`). | `highpass=f=110,equalizer=f=300:t=q:w=1.1:g=-2.0,highshelf=f=3200:g=3.0` |
| **Lucy** | `lucy_001..006` (6) | Early-20s American woman, smooth deeper low alto-leaning register, calm slightly husky close-mic breathiness, crisp s/t consonants, guarded and curt (match `tts2076` `lucy_001..004`, anchor to `lucy_003` seed `1522`). | `highpass=f=85` |
| **Kiwi** | `kiwi_001..002` (2) | Jaded, cold-hearted 40-year-old American woman, low dry gravelly-smooth contralto, chilly clinical detachment, zero warmth (match `tts2076` `kiwi_001..002`). | `highpass=f=95,equalizer=f=1100:t=q:w=1.8:g=1.8,highshelf=f=3600:g=-5.5,lowpass=f=5500` *(respirator mask)* |

### Group B — New `cb2078` Original Roles (`Qwen3-TTS-12Hz-1.7B-VoiceDesign`)

| Character | Clips | Recommended VoiceDesign Profile | Mastering Filter (before 2-pass `loudnorm`) |
| --- | --- | --- | --- |
| **King** (`WeakKing`) | `king_001..002` (2) | Scrappy, anxious mid-20s American male street merc, tenor-baritone, slightly breathless under pressure, urgent whispered intensity on `king_002`. | `highpass=f=90` |
| **Netrunner** (Holo) | `netrunner_001` (1) | Panicked late-20s American netrunner shouting over a crackling holo link while ICE burns their deck — rapid, strained, frantic. | `highpass=f=320,equalizer=f=1800:t=q:w=1.2:g=3.5,lowpass=f=3400` *(holo/radio bandpass)* |

### Group C — Vanilla Cyberpunk 2077 Characters (Exact Custom Lines via `VoiceDesign`, or Hybrid Vanilla-WEM Splice)

Because `cb2078` has custom story-specific dialogue (e.g. Konpeki 2.0, Lucy dropping V at Vik's, Hanako confrontation), **Qwen3-TTS VoiceDesign** is recommended as the primary path for exact subtitle fidelity. If you prefer vanilla basegame `lang_en_voice.archive` clips for selected short lines (such as `judy_004` `"And stay out!"` or `v_*_001/002`), document the `Source WEM` path in `manifest.txt` and `manifest.json` so subtitles can be synced if wording differs.

| Character | Clips | Recommended VoiceDesign Profile | Mastering Filter (before 2-pass `loudnorm`) |
| --- | --- | --- | --- |
| **Viktor Vektor** | `viktor_001` (1) | Warm, gruff, fatherly mid-50s American man, deep weathered baritone, calm gravelly ripperdoc reassurance. | `highpass=f=80` |
| **Royce** | `royce_001` (1) | Unhinged, aggressive late-30s American male gang boss, raspy snarling mid-baritone with manic cocky venom. | `highpass=f=95,equalizer=f=1400:t=q:w=1.4:g=2.0,lowpass=f=6000` *(subtle cyber-jaw grit)* |
| **Meredith Stout** | `meredith_001` (1) | Hard-edged, ice-cold late-30s American corporate exec woman, clipped authoritative alto, sharp contemptuous bark. | `highpass=f=90` |
| **Judy Alvarez** | `judy_001..004` (4) | Exhausted, guarded mid-20s American woman, warm-textured mezzo-alto turned sharp and defensive, tense clipped pacing. | `highpass=f=85` |
| **Yorinobu Arasaka** | `yorinobu_001` (1) | Refined, bitter late-40s Japanese-accented English male aristocrat, controlled silky baritone dripping with quiet malice. | `highpass=f=85` |
| **Hanako Arasaka** | `hanako_001` (1) | Poised, aristocratic Japanese-accented English woman suddenly breaking into terrified disbelief — clear, urgent, pleading. | `highpass=f=95` |
| **Goro Takemura** | `takemura_001..002` (2) | Stoic, disciplined 50s Japanese-accented English male ex-bodyguard, deep stern commanding baritone. On `takemura_001` (knocking outside Room 204), add subtle closed-door muffling. | `takemura_001`: `highpass=f=95,lowpass=f=2200` *(through motel door)*; `takemura_002`: `highpass=f=85` |
| **Female V** | `v_f_001..003` (3) | Gritty, dry late-20s American woman merc, husky confident mezzo-alto, deadpan weary delivery. | `highpass=f=90` |
| **Male V** | `v_m_001..003` (3) | Gritty, dry late-20s American male merc, raspy grounded baritone, weary streetwise delivery. | `highpass=f=85` |

---

## 5. Priority Order (If Delivering in Batches)

1. **Tier 1 (Core Edgerunners Cast — 23 clips):** `rebecca_001..015`, `lucy_001..006`, `kiwi_001..002` — highest screen time and already have locked `tts2076` voice recipes.
2. **Tier 2 (Konpeki Setpiece & Motel Climax — 8 clips):** `king_001..002`, `yorinobu_001`, `hanako_001`, `netrunner_001`, `takemura_001..002`, `viktor_001`.
3. **Tier 3 (Optional Prep Beats & Player Lines — 12 clips):** `royce_001`, `meredith_001`, `judy_001..004`, `v_f_001..003`, `v_m_001..003`.

---

## 6. Delivery, Zero-Dependency Pure-Wwise Packing & `cb2076` Co-Installation Contract

When the voice agent finishes generating and ear-checking clips:

1. Place mastered `.mp3` files (`48 kHz`, mono, `320 kbps` CBR, `-17 LUFS / <= -1.0 dBTP`) into a single staging folder (e.g. `voice_out/` or the voice workspace's export directory), using the exact `filename` values from `voice_txt/manifest.json` (`rebecca_001.mp3`, etc.).
2. Update `voice_txt/manifest.json` (fill in `actualDurationSec`, `seed`, `instruct`, `filter`, `trim`, `status: "locked"`) and `voice_txt/manifest.txt` with measured durations and final recipes.
3. Delete any temporary `scratch/` auditions before handoff.
4. Keep all committed manifests and docs free of local usernames, absolute local user-home paths (use `<Worktree>` / `<GameDir>` placeholders), or personal emails.

### Pure-Wwise HIRC Tail-Append Architecture (Zero Audioware / Zero Codeware)
- **Zero extra runtime deps:** `cb2078` does **not** require Audioware or Codeware and does **not** edit `eventsmetadata.json`.
- **Bank patching:** Tail-append `54`-byte pure-2D `AkPCM` `CAkSound` objects (cloned from a verified pure-2D template, `sourceType = 2` streaming external `.wem`, `overrideBusId = 0x5B770C24` root `vo` bus, `directParentId = 0`) to a loaded Wwise `.bnk`'s `HIRC` chunk.
- **Drop-in voice pack archive:** Pair `0x60`-aligned RIFF/WAVE `AkPCM` `.wem` files with `onscreens_voice.json` in separate drop-in `Edgerunners2078_Voices_<Pack>.archive` bundles. Because RED4 archive priority gives the win to ASCII-earlier filenames, **never** put `Edgerunners2078_VO_*` LocKeys inside `Edgerunners2078_Loc.archive` (`'L' < 'V'` would shadow voice packs).
- **Subtitle discipline:** All character dialogue routes through bottom-center `Edgerunners2078FeedbackSystem.ShowSubtitle(...)` (mounted on the full-screen HUD layer root captured via `BaseSubtitlesGameController.OnPlayerAttach(playerPuppet)`), never toasts/banners — using `actualDurationSec + 0.4s` display timing and routing `v_f_*` vs `v_m_*` via `PlayerPuppet.GetResolvedGenderName()`.

### Scaling All 43 Clips Without Audioware
- **Option A — Single-Event `CAkSwitchCntr` / RTPC Multiplexer (Unlimited Slots, Recommended):** Repoint **1** verified dead vanilla `CAkEvent` to a tail-appended `CAkSwitchCntr` (HIRC type `6`) switched via a vanilla `GameParameter` (RTPC) or `SwitchGroup` (`AudioSystem.Parameter(...)` / `AudioSystem.Switch(...)`) right before firing — scales to hundreds/thousands of `.wem` IDs at `+54 B` per `CAkSound` (validate with a 2-slot live GITL probe first).
- **Option B — Dead Vanilla `CAkEvent` Pool Expansion (Zero-Risk Proven Fallback):** Harvest 43 verified dead E3/temp/dev/cut `CAkEvent`s in the target bank, neutering any unshared extra actions on multi-action events to sentinel `207899999u` (`+54 B` per `CAkSound` slot).

### CRITICAL Co-Installation Rule (`cb2076` + `cb2078` Installed Together)
- `cb2076` (`Edgerunners2076_Audio.archive`) already overrides **`cp_music.bnk`** and owns `CAkSound`/`.wem` IDs **`207600001..207600061`** plus sentinel **`207699999u`**.
- **NEVER override `cp_music.bnk` in `cb2078`** (it would clobber `cb2076`'s Mikoshi/N54/voice bank patches!).
- `cb2078` MUST:
  1. Patch a **different always-loaded vanilla `.bnk`** (e.g., `sfx_01.bnk` or another verified non-colliding bank).
  2. Reserve a **disjoint `.wem`/`CAkSound` ID range**: **`207800001..207800043`** (expandable through `207899998`, with neuter sentinel **`207899999u`**).
  3. Target **disjoint dead vanilla `CAkEvent` names** not used by `cb2076`.

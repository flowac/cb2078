# Cyberpunk 2077 - Edgerunners 2078 (`cb2078`)

Sequel mod repository and multi-agent Windows timeshare tooling for **Cyberpunk 2077 (Patch 2.51)**.

## Target Mod Stack (Patch 2.51)

- **Required Pinned Runtime Dependencies (Zero REDmod / No `-modded`):**
  - `RED4ext 1.32.0+`, `REDscript 1.0.5+`, `TweakXL 1.13.0+`, `ArchiveXL 1.29.0+`.
  - **Codeware `1.23.1`** (`Codeware.dll` SHA-256 `2B50B6F33F8F302C25CDFBBACF16C08C906B81B8E972312EBD0ADAE52AB9993F`) — provides `ModLocalizationProvider` and `InkSystem` (`inkHUDLayer`) mounting.
  - **Audioware `1.12.3`** (`audioware.dll` SHA-256 `547846096CAA5F6B4287BA48BF7FF67663882307187CC5696C117D9525A2C755`) — provides spatial cast VO (`DynamicEmitterEvent`) and 2D holo/V VO (`DynamicSoundEvent`) from `r6/audioware/Edgerunners2078/audios.yml` with zero `.bnk` overrides.
  - Apply the 3 REDscript `1.0.5` vendor normalizations via `tools/sync_dep_scripts.ps1` and `tools/install_audio_deps.ps1` (raw Codeware `1.23.1` unzips fail REDscript `1.0.5` `GetInnerNode`).
- **3-Mod Co-Install:** `cb2076` (`cp_music.bnk`), `cb2078` (pure Audioware, zero `.bnk`), and `cb2079` (`radio.bnk` + Audioware) co-install cleanly with zero soundbank conflicts.
- **Dev-Only:** `Cyber Engine Tweaks (CET) 1.39` (strictly for automated Game-in-the-Loop testing; never a player runtime requirement).

## Repository Layout

| Path | Purpose |
| --- | --- |
| `AGENTS.md` | Agent playbook, Patch 2.51 guardrails, multi-agent timeshare workflow, and commit hygiene rules. |
| `docs/ARCHITECTURE.md` | Authoritative `edgerunners2078_*` fact registry, 9-module dependency graph, dialog hub IDs, `q204_reborn` contract, and `Proves vs. Does Not Prove` verification matrix. |
| `../cp-devkit/docs/REDENGINE_251_QUIRKS.md` | Reusable Cyberpunk 2077 Patch 2.51 REDscript, ArchiveXL, WolvenKit, rigging, audio, and CET engineering reference (canonical in `../cp-devkit`). |
| `../cp-devkit/docs/TIMESHARE_ARCHITECTURE.md` | OS-kernel multi-agent timeshare & resource-broker architecture (`%LOCALAPPDATA%\cp_broker`, canonical in `../cp-devkit`). |
| `r6/scripts/Edgerunners2078/` | Nine Patch 2.51 REDscript 1.0.5 modules (`Config`, global-namespace `Requests`, `StateSystem`, `Localization`, `CastSystem`, `FeedbackSystem`, `DialogHub`, `SafeZone`, `EncounterSystem`). |
| `r6/audioware/Edgerunners2078/` | Audioware `1.12.3` SemVer manifest (`audios.yml`, 86 assets: 43 `fv_*` + 43 `cb_*`); local `.ogg` media is gitignored and staged via `stage_audioware_voices_2078.ps1`. |
| `r6/tweaks/Edgerunners2078/` | Standalone TweakXL NPC records (`edgerunners2078_npcs.yaml`). |
| `source/archive/edgerunners2078/` | CR2W 0.0.9 localization (`onscreens.json`, zero `*_VO_*` keys) and journal (`edgerunners2078.journal.json`) sources. |
| `archive/pc/mod/` | ArchiveXL manifest (`edgerunners2078.xl`) and built packs (`Edgerunners2078_Loc.archive`, `Edgerunners2078_Journal.archive`). |
| `tools/sync_dep_scripts.ps1` | Seeds/verifies pinned Codeware `1.23.1` + Audioware `1.12.3` normalized `.reds` in `%LOCALAPPDATA%\cp_broker\vanilla_251_cache\dep_scripts\`. |
| `tools/install_audio_deps.ps1` | Installs/verifies pinned Codeware `1.23.1` + Audioware `1.12.3` DLLs and normalized `.reds` in `<GameDir>` (refuses if game is running or `HUMAN_PAUSE` is active). |
| `tools/stage_audioware_voices_2078.ps1` | Idempotently transcodes/stages all 86 `.ogg` voice assets (43 `french_vanilla/*.ogg` + 43 `chatterbox/*.ogg`) and validates `r6/audioware/Edgerunners2078/audios.yml`. |
| `tools/build_2078_archives.ps1` | Cooks, packs, atomically installs, and round-trip verifies `Edgerunners2078_Loc.archive` and `Edgerunners2078_Journal.archive`. |
| `tools/verify_2078.ps1` | Offline 4-gate verifier (Check 0 static/PS5.1/privacy/hygiene + Check 0.4 `audios.yml`/86-`.ogg`, Check 1 vanilla-cache + `dep_scripts` `scc_lib.dll` compile + negative test, Check 2 parity + retired `.bnk`/`.wem` ban + sharded CET check, Check 3 WolvenKit round-trip on Loc & Journal). |
| `tools/cet_dev_harness/` | Dev-only CET 1.39 File-RPC v2.1 harness (`init.lua`, `scenarios.lua` `loadfile` router, and 8 sharded submodules under `scenarios/` covering 27 catalog scenarios). |
| `tools/run_live_tests_2078.ps1` | `cp_lock.ps1`-integrated live GITL runner (cold `-LaunchGame -ExitAfterRun` sign-off, warm `-WarmServe`/`-WarmSend`/`-WarmStatus`/`-StopWarm` inner loop with recursive `scenarios/*.lua` hot-reload, pinned Codeware/Audioware pre-flight, extended `SendInput`, `New-CpContactSheetPng` + `Compare-CpPng.ps1`, exclusive `Edgerunners2078Dev` staging + purge, `active_save_journal.json`, `managed_game.json`, offline `-SelfTest`). |
| `tools/cp_lock.ps1` | Thin typed forwarding shim -> `../cp-devkit/tools/cp_lock.ps1` (OS-kernel FIFO lock broker, pre-acquire reconciler, and lease runner). |
| `tools/deploy_to_gamedir.ps1` | Thin typed forwarding shim -> `../cp-devkit/tools/deploy_to_gamedir.ps1` (`Edgerunners2078` defaults, `IncompatibleModNames = @()` for 3-mod co-install, mirrors `r6/audioware/Edgerunners2078/`). |
| `tools/init_vanilla_cache.ps1` | Thin typed forwarding shim -> `../cp-devkit/tools/init_vanilla_cache.ps1` (immutable `%LOCALAPPDATA%\cp_broker\vanilla_251_cache`). |
| `../cp-devkit/tools/test_cp_lock.ps1` | Self-contained, sandboxed offline test suite for `cp_lock.ps1`, `deploy_to_gamedir.ps1`, `init_vanilla_cache.ps1`, and repo shims. |

## Quick Start: `tools/cp_lock.ps1`

`cp_lock.ps1` serializes exclusive Windows host resources (worktree, desktop UI, Blender MCP, Cyberpunk 2077 runtime, GPU VRAM, WolvenKit export, and backup mirror) using OS-kernel file locks, hierarchical deadlock-free acquisition, FIFO queues, and Win32 Job Objects (`KILL_ON_JOB_CLOSE`).

### Common Commands

```powershell
# Inspect current broker state (holders, queue depth, pause state, managed game, save journal)
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\tools\cp_lock.ps1 status -Json

# Run an exclusive GPU job with a 120s acquire timeout and 600s hard runtime cap
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\tools\cp_lock.ps1 run `
  -LockProfile tts_gpu_gen -Worktree . -AcquireTimeoutSeconds 120 -MaxRunSeconds 600 `
  -Command @('powershell.exe', '-NoProfile', '-Command', 'Write-Host "Running GPU job"')

# Hold a lease for an interactive/MCP session (prints LEASE_ACQUIRED when ready; releases on exit/kill)
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\tools\cp_lock.ps1 hold `
  -LockProfile blender_mcp_session -Worktree . -AcquireTimeoutSeconds 120

# Pause / resume all automated acquisitions (human-priority P0 gate)
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\tools\cp_lock.ps1 pause -Reason "Human gameplay session"
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\tools\cp_lock.ps1 resume
```

### Exit-Code Contract (`cp_lock.ps1`)

| Exit Code | Meaning |
| --- | --- |
| `0` | Success (or wrapped payload exited `0`). |
| `2` | CLI usage error, invalid parameter, or disallowed nested lock-upgrade attempt. |
| `20` | Blocked by `HUMAN_PAUSE` sentinel (`%LOCALAPPDATA%\cp_broker\HUMAN_PAUSE`). |
| `21` | Human-owned / unmanaged game process (`Cyberpunk2077`) is running or post-exit 30s human cooldown (`human_activity.json`) is active (never killed; enforced pre-queue, in FIFO spin-loop, in `Invoke-PreAcquireReconcile` for `gitl_live_test`/`blender_mcp_session`/`tts_gpu_gen`, and in `deploy_to_gamedir.ps1`). |
| `22` | Lock acquisition timed out (`-AcquireTimeoutSeconds` exceeded). |
| `23` | Pre-acquire safety gate failed (Desktop probe, VRAM threshold, Patch 2.51 version mismatch, Steam conflict/update dialog, or fail-closed save-journal / `HUMAN_SAVE_GUARD` validation error). |
| `124` | Wrapped payload exceeded `-MaxRunSeconds` and was terminated via Win32 Job Object (`TerminateJobObject`). |
| *Other* | Exact Win32 exit code passed through from the wrapped payload process (`GetExitCodeProcess`). |

## Deployment, Vanilla Cache & Offline Self-Tests

```powershell
# 1. Initialize the immutable Patch 2.51 vanilla cache + pinned Codeware/Audioware dep_scripts cache
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\tools\init_vanilla_cache.ps1 `
  -GameDir "<GameDir>"
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\tools\sync_dep_scripts.ps1

# Verify existing caches without modifying them
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\tools\init_vanilla_cache.ps1 -VerifyOnly
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\tools\sync_dep_scripts.ps1 -VerifyOnly

# 2. Install/verify pinned Codeware 1.23.1 + Audioware 1.12.3 in <GameDir> and deploy worktree (inside game_runtime lease, game stopped)
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\tools\install_audio_deps.ps1 -GameDir "<GameDir>"
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\tools\deploy_to_gamedir.ps1 `
  -SourceDir "<Worktree>" -GameDir "<GameDir>" -ModFolderName Edgerunners2078

# 3. Stage all 86 Audioware .ogg voice assets & build ArchiveXL localization/journal packs (offline)
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\tools\stage_audioware_voices_2078.ps1
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\tools\cp_lock.ps1 run `
  -LockProfile archive_build -Worktree . -AcquireTimeoutSeconds 120 -MaxRunSeconds 300 `
  -Command @('powershell.exe', '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', '.\tools\build_2078_archives.ps1')

# 4. Run full offline verification (static guards, Check 0.4 audios.yml, vanilla-cache + dep_scripts compile + negative test, parity, WolvenKit round-trip)
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\tools\cp_lock.ps1 run `
  -LockProfile offline_verify -Worktree . -AcquireTimeoutSeconds 120 -MaxRunSeconds 300 `
  -Command @('powershell.exe', '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', '.\tools\verify_2078.ps1', '-RunNegativeCompileTest', '-WolvenKitCheck')

# 5. Run the offline GITL runner self-test and timeshare broker self-test (zero GameDir/SavedGames touch)
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\tools\run_live_tests_2078.ps1 -SelfTest
powershell.exe -NoProfile -ExecutionPolicy Bypass -File ..\cp-devkit\tools\test_cp_lock.ps1

# 6. Run live GITL suites strictly under cp_lock.ps1 gitl_live_test (27 total catalog scenarios; Option A fixture routing):
#    Default S0_PostEnding_Base suites:
#      -Suite smoke (3), step3 (3), step4 (3), all (9 fast director scenarios; default 840s)
#      -Suite voice (3 Audioware 43-clip / spatial / cutoff / pause / subtitle probes)
#      -Suite q204 (1: gp_q204_and_cb2076_coinstall_gates)
#      -Suite full (26 = all 9 + voice 3 + q204 1 + gameplay 11 + visual 2; default 1800s)
#    Default S1_FreeRoam_Base suites (and explicit gp_act* / gp_onrestored* / vqa_* -Scenarios):
#      -Suite freeroam (1: freeroam_organic_kickoff)
#      -Suite gameplay (11 real-player Acts 1-4 combat, SMS UI, doorway, lethal flatline & OnRestored reload probes; default 1200s)
#      -Suite visual (2 HUD-hidden & subtitle visual QA contact-sheet probes: 12 framed captures)
#    Cold one-shot -LaunchGame -ExitAfterRun is required for final sign-off:
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\tools\cp_lock.ps1 run `
  -LockProfile gitl_live_test -Worktree . -GameDir "<GameDir>" -SavedGamesDir "<SavedGames>" -AcquireTimeoutSeconds 600 -MaxRunSeconds 1260 `
  -Command @('powershell.exe', '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', '.\tools\run_live_tests_2078.ps1', '-LaunchGame', '-DeployMod', '-SaveFixture', 'S1_FreeRoam_Base', '-Suite', 'gameplay', '-ExitAfterRun')

# 7. Fast inner-loop warm GITL session (~2-8s per scenario batch; stop + redeploy after .reds/.yaml/.archive changes)
#    Start one warm server inside a single outer gitl_live_test lease:
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\tools\cp_lock.ps1 run `
  -LockProfile gitl_live_test -Worktree . -GameDir "<GameDir>" -SavedGamesDir "<SavedGames>" -AcquireTimeoutSeconds 600 -MaxRunSeconds 900 `
  -Command @('powershell.exe', '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', '.\tools\run_live_tests_2078.ps1', '-WarmServe', '-IdleTimeoutSec', '600', '-SaveFixture', 'S1_FreeRoam_Base')
#    From another shell, check status, dispatch batches (auto-hot-reloads scenarios.lua + scenarios/*.lua), and stop cleanly:
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\tools\run_live_tests_2078.ps1 -WarmStatus
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\tools\run_live_tests_2078.ps1 -WarmSend -Suite visual -ReloadSave
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\tools\run_live_tests_2078.ps1 -StopWarm
```

## Documentation

- [AGENTS.md](AGENTS.md) - Agent workflow rules, guardrails, and producer contracts.
- [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) - Authoritative `edgerunners2078_*` fact registry, 9-module map, dialog hub IDs, `q204_reborn` contract, and `Proves vs. Does Not Prove` matrix.
- [../cp-devkit/docs/REDENGINE_251_QUIRKS.md](../cp-devkit/docs/REDENGINE_251_QUIRKS.md) - Reusable Patch 2.51 engine & modding reference.
- [../cp-devkit/docs/TIMESHARE_ARCHITECTURE.md](../cp-devkit/docs/TIMESHARE_ARCHITECTURE.md) - Multi-agent timeshare & resource-broker specification.

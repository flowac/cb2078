# Cyberpunk 2077 - Edgerunners 2078 (`cb2078`)

Sequel mod repository and multi-agent Windows timeshare tooling for **Cyberpunk 2077 (Patch 2.51)**.

## Target Mod Stack (Patch 2.51)

- **Core Runtime Dependencies:** `RED4ext 1.32.0+`, `REDscript 1.0.5+`, `TweakXL 1.13.0+`, `ArchiveXL 1.29.0+`.
- **Optional / Gated:** `Codeware 2.51` (optional/gated; not a required runtime dependency unless explicitly opted in for `InkUI` / `ScriptableService` features).
- **Dev-Only:** `Cyber Engine Tweaks (CET) 1.39` (strictly for automated Game-in-the-Loop testing; never a player runtime requirement).

## Repository Layout

| Path | Purpose |
| --- | --- |
| `AGENTS.md` | Agent playbook, Patch 2.51 guardrails, multi-agent timeshare workflow, and commit hygiene rules. |
| `docs/ARCHITECTURE.md` | Authoritative `edgerunners2078_*` fact registry, module dependency graph, dialog hub IDs, and `q204_reborn` compatibility contract. |
| `../cp-devkit/docs/REDENGINE_251_QUIRKS.md` | Reusable Cyberpunk 2077 Patch 2.51 REDscript, ArchiveXL, WolvenKit, rigging, audio, and CET engineering reference (canonical in `../cp-devkit`). |
| `../cp-devkit/docs/TIMESHARE_ARCHITECTURE.md` | OS-kernel multi-agent timeshare & resource-broker architecture (`%LOCALAPPDATA%\cp_broker`, canonical in `../cp-devkit`). |
| `r6/scripts/Edgerunners2078/` | Six Patch 2.51 REDscript 1.0.5 modules (`Config`, global-namespace `Requests`, `StateSystem`, `CastSystem`, `FeedbackSystem`, `EncounterSystem`). |
| `r6/tweaks/Edgerunners2078/` | Standalone TweakXL NPC records (`edgerunners2078_npcs.yaml`). |
| `source/archive/edgerunners2078/` | CR2W 0.0.9 localization (`onscreens.json`) and journal (`edgerunners2078.journal.json`) sources. |
| `archive/pc/mod/` | ArchiveXL manifest (`edgerunners2078.xl`) and built packs (`Edgerunners2078_Loc.archive`, `Edgerunners2078_Journal.archive`). |
| `tools/build_2078_archives.ps1` | Cooks, packs, atomically installs, and round-trip verifies `Edgerunners2078_Loc.archive` and `Edgerunners2078_Journal.archive`. |
| `tools/build_audio_archive_2078.ps1` | Pure-Wwise `sfx_container.bnk` HIRC tail-append builder (43 voice slots `207800001..207800043` on root `vo` bus, strictly disjoint from `cb2076`/`cb2079`). |
| `tools/build_voice_pack_2078.ps1` | Drop-in voice pack builder (`MP3 -> 0x60`-aligned `AkPCM` `.wem` + `onscreens_voice.json` for FrenchVanilla / Chatterbox packs). |
| `tools/verify_2078.ps1` | Offline 4-gate verifier (Check 0 static/PS5.1/privacy, Check 1 vanilla-cache `scc_lib.dll` compile + negative test, Check 2 parity + VO leak guard + CET check, Check 3 WolvenKit round-trip including Check 3C audio/voice archives). |
| `tools/cet_dev_harness/` | Dev-only CET 1.39 File-RPC v2 harness (`init.lua`, `scenarios.lua`) for automated GITL smoke testing. |
| `tools/run_live_tests_2078.ps1` | `cp_lock.ps1`-integrated live GITL runner (cold `-LaunchGame -ExitAfterRun` sign-off, warm `-WarmServe`/`-WarmSend`/`-WarmStatus`/`-StopWarm` inner loop with live `scenarios.lua` hot-reload, exclusive worktree `Edgerunners2078Dev` staging + teardown purge, `active_save_journal.json`, `managed_game.json`, log/crash diff, screenshots, `test_results` pruning to 10, offline `-SelfTest`). |
| `tools/cp_lock.ps1` | Thin typed forwarding shim -> `../cp-devkit/tools/cp_lock.ps1` (OS-kernel FIFO lock broker, pre-acquire reconciler, and lease runner). |
| `tools/deploy_to_gamedir.ps1` | Thin typed forwarding shim -> `../cp-devkit/tools/deploy_to_gamedir.ps1` (`Edgerunners2078` defaults + `Edgerunners2079` incompatibility guard). |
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
# 1. Initialize the immutable Patch 2.51 vanilla cache (read-only against <GameDir>)
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\tools\init_vanilla_cache.ps1 `
  -GameDir "<GameDir>"

# Verify an existing cache without modifying it
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\tools\init_vanilla_cache.ps1 -VerifyOnly

# 2. Deploy a worktree into <GameDir> (run inside a cp_lock game_runtime lease, never while game runs)
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\tools\deploy_to_gamedir.ps1 `
  -SourceDir "<Worktree>" -GameDir "<GameDir>" -ModFolderName Edgerunners2078

# 3. Build ArchiveXL localization, journal, pure-Wwise soundbank & drop-in voice packs (offline)
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\tools\cp_lock.ps1 run `
  -LockProfile archive_build -Worktree . -AcquireTimeoutSeconds 120 -MaxRunSeconds 300 `
  -Command @('powershell.exe', '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', '.\tools\build_2078_archives.ps1')
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\tools\cp_lock.ps1 run `
  -LockProfile archive_build -Worktree . -AcquireTimeoutSeconds 120 -MaxRunSeconds 300 `
  -Command @('powershell.exe', '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', '.\tools\build_audio_archive_2078.ps1')
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\tools\cp_lock.ps1 run `
  -LockProfile archive_build -Worktree . -AcquireTimeoutSeconds 120 -MaxRunSeconds 300 `
  -Command @('powershell.exe', '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', '.\tools\build_voice_pack_2078.ps1', '-VoiceDir', 'french-vanilla', '-PackName', 'FrenchVanilla', '-SubtitleMode', 'FrenchVanilla')

# 4. Run full offline verification (static guards, vanilla-cache compile + negative test, parity, WolvenKit round-trip)
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\tools\cp_lock.ps1 run `
  -LockProfile offline_verify -Worktree . -AcquireTimeoutSeconds 120 -MaxRunSeconds 300 `
  -Command @('powershell.exe', '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', '.\tools\verify_2078.ps1', '-RunNegativeCompileTest', '-WolvenKitCheck')

# 5. Run the offline GITL runner self-test and timeshare broker self-test (zero GameDir/SavedGames touch)
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\tools\run_live_tests_2078.ps1 -SelfTest
powershell.exe -NoProfile -ExecutionPolicy Bypass -File ..\cp-devkit\tools\test_cp_lock.ps1

# 6. Run live GITL suites strictly under cp_lock.ps1 gitl_live_test (-Suite smoke | step3 | step4 | voice | all | gameplay | full)
#    -Suite voice executes voice_pack_parity (FrenchVanilla pack ID, subtitle parity, gender-routed V, co-install with cb2076)
#    -Suite all executes the 9-scenario Act 0-4 regression (auto-defaults runner timeout to 840s)
#    -Suite gameplay executes voice_pack_parity + the 5 real-player gameplay-faithful scenarios (6 total; default 900s)
#    -Suite full executes all 15 scenarios (all + gameplay; default 1500s)
#    Cold one-shot -LaunchGame -ExitAfterRun is required for final sign-off:
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\tools\cp_lock.ps1 run `
  -LockProfile gitl_live_test -Worktree . -GameDir "<GameDir>" -SavedGamesDir "<SavedGames>" -AcquireTimeoutSeconds 600 -MaxRunSeconds 960 `
  -Command @('powershell.exe', '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', '.\tools\run_live_tests_2078.ps1', '-LaunchGame', '-DeployMod', '-SaveFixture', 'S0_PostEnding_Base', '-Suite', 'gameplay', '-ExitAfterRun')

# 7. Fast inner-loop warm GITL session (~2-8s per scenario batch; stop + redeploy after .reds/.yaml/.archive changes)
#    Start one warm server inside a single outer gitl_live_test lease:
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\tools\cp_lock.ps1 run `
  -LockProfile gitl_live_test -Worktree . -GameDir "<GameDir>" -SavedGamesDir "<SavedGames>" -AcquireTimeoutSeconds 600 -MaxRunSeconds 900 `
  -Command @('powershell.exe', '-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', '.\tools\run_live_tests_2078.ps1', '-WarmServe', '-IdleTimeoutSec', '600', '-SaveFixture', 'S0_PostEnding_Base')
#    From another shell, check status, dispatch batches (auto-hot-reloads scenarios.lua), and stop cleanly:
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\tools\run_live_tests_2078.ps1 -WarmStatus
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\tools\run_live_tests_2078.ps1 -WarmSend -Suite smoke -ReloadSave
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\tools\run_live_tests_2078.ps1 -StopWarm
```

## Documentation

- [AGENTS.md](AGENTS.md) - Agent workflow rules, guardrails, and producer contracts.
- [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) - Authoritative `edgerunners2078_*` fact registry, 6-module map, dialog hub IDs, and `q204_reborn` contract.
- [../cp-devkit/docs/REDENGINE_251_QUIRKS.md](../cp-devkit/docs/REDENGINE_251_QUIRKS.md) - Reusable Patch 2.51 engine & modding reference.
- [../cp-devkit/docs/TIMESHARE_ARCHITECTURE.md](../cp-devkit/docs/TIMESHARE_ARCHITECTURE.md) - Multi-agent timeshare & resource-broker specification.

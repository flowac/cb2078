# cb2078 - Cyberpunk 2077 (Patch 2.51) Agent Playbook

Read only the doc(s) relevant to your task before planning, auditing, or editing:
- `docs/ARCHITECTURE.md` - Authoritative `edgerunners2078_*` fact registry, 6-module map, dialog hub IDs (`207801..207899`), and `q204_reborn` compatibility contract.
- `README.md` - Repository layout, `cp_lock.ps1` exit-code contract, offline build/verify commands, and live/warm GITL runner usage.
- `../cp-devkit/docs/REDENGINE_251_QUIRKS.md` - Reusable Patch 2.51 REDscript, UI, thread-safety, ArchiveXL, WolvenKit, rigging, audio, and CET guardrails.
- `../cp-devkit/docs/TIMESHARE_ARCHITECTURE.md` - Multi-agent host timeshare architecture (`%LOCALAPPDATA%\cp_broker`), global lock order, and pre-acquire reconciler contract.
- `../cp-devkit/AGENTS.md` - Shared `cp-devkit` playbook, PowerShell 5.1/ASCII tool guardrails, and config/parity rules.
- `../cp-devkit/.kimi/README.md` - Parallel Kimi Code domain skills and runtime coexistence guide.
- **`/pi` Swarm Brief & Warm GITL Workflow**: Fresh Stage 1 (`ingest`), Stage 2 (`plan`), and Stage 4 (`author`) workers do not inherit previously read docs — explicitly list `AGENTS.md`, `docs/ARCHITECTURE.md`, `../cp-devkit/docs/REDENGINE_251_QUIRKS.md`, and `../cp-devkit/docs/TIMESHARE_ARCHITECTURE.md` in every brief. For fast inner-loop scenario/Lua iteration (`~2-8s` per batch), start `tools/run_live_tests_2078.ps1 -WarmServe` inside one outer `cp_lock.ps1 run -LockProfile gitl_live_test` lease and iterate with `-WarmSend [-ReloadSave]`, `-WarmStatus`, and `-StopWarm` (always `-StopWarm` -> `deploy_to_gamedir.ps1` -> restart after `.reds`/`.yaml`/`.archive` edits); final sign-off always requires a cold one-shot `-LaunchGame -ExitAfterRun` run.

## 1. Non-Negotiable Patch 2.51 Guardrails

- **Runtime Dependency Stance**: Core stack is pure zero-extra-dep (`RED4ext 1.32.0+`, `REDscript 1.0.5+`, `TweakXL 1.13.0+`, `ArchiveXL 1.29.0+`). **`Codeware 2.51` is explicitly optional/gated** and must NOT be added as a required dependency unless explicitly opted in for `InkUI` / `ScriptableService` features. CET `1.39` is strictly dev-only.
- **Runtime Coexistence (Antigravity vs Kimi)**: Antigravity uses `~/.gemini/config` + `../cp-devkit/{skills,agents,rules}`; Kimi Code uses `~/.kimi-code` + `../cp-devkit/.kimi`. Use only the paths belonging to your current runtime and never modify the other runtime's config. In Kimi `/skill:pi` runs, each fresh `pi-author` self-tests atomic probes and self-checks contact sheets first via `Read`, while `pi-verify` runs the final sign-off gate; keep `cb2078`'s zero-extra-dep runtime stance intact across both runtimes.
- **REDscript 1.0.5 Static Rules**:
  - Zero `persistent let` on `ScriptableSystem` (persist state via `QuestsSystem` facts).
  - Zero `new` on RED4 structs (`Vector2/3/4`, `inkMargin`, `HDRColor`, `MappinData`, `WorldTransform`, etc.), zero `new inkBorder()` (abstract), zero non-public enums, and zero mixed `wref<T>`/`ref<T>` ternaries.
  - Never call bare `GetGameInstance()` inside `MenuScenario_*`, `CreditsGameController`, `inkHUDGameController.OnInitialize()`, or `inkLogicController` (use `GetPlayerControlledObject().GetGame()` or `OnPlayerAttach(playerPuppet)`).
  - Use tight indoor raycasts (`+1.5m..-3.0m` / `+2.0m..-3.0m`) inside buildings and multi-tier streets — never `+40m` outdoor sky-ray fallbacks.
- **Thread Safety & Teardown**:
  - Never mutate `ScriptableSystem` fields/arrays or call `DelaySystem` inside `NPCPuppet` worker-thread hooks (`OnGameAttached`, `OnPostInitialize`, `OnAppearanceChangeFinishEvent`, `OnGodModeChanged`); marshal onto the main thread via **global-namespace** `ScriptableSystemRequest` classes (no `module` header).
  - Never call `TransactionSystem` synchronously inside `PreventionSpawnSystem.OnSpawnFinished` (defer `~0.35s`).
  - Never call `PreventionSpawnSystem.RequestDespawn*`, `VehicleSystem.ResetChaseManager`, or cast despawners inside `ScriptableSystem.OnDetach()` (causes `NULL+0x60` spinlock AV).
- **Archives, Audio & Tooling**:
  - Non-variant ArchiveXL `worldStreamingSector`s MUST use `variantIndices = @(0)` (never `@(0, 0)`) and assert `persistentNodes.Count == N && variantNodes.Count == 0`.
  - Author ArchiveXL 1.29.0 quest pins as `gameJournalQuestMultiMapPin` with a registered `GlobalNodeIDPathRegistry` reference and direct world coordinates in `offset` (working around `Extension.cpp:247`).
  - **Zero-Dependency Custom Voices & Multi-Mod Co-Install Allocation**: Use pure-Wwise HIRC tail-append (`54 B` pure-2D `AkPCM` `CAkSound` on root `vo` bus `0x5B770C24`, separate `Edgerunners2078_Voices_<Pack>.archive` with zero `*_VO_*` keys in `*_Loc.archive`, bottom-center `ShowSubtitle(...)` only, zero Audioware/Codeware). **Strict bank/ID ownership:** `cb2078` owns **`sfx_container.bnk`**, `CAkSound`/`.wem` IDs **`207800001u..207899998u`**, and neuter sentinel **`207899999u`** — NEVER touch `cp_music.bnk` / `2076*` (`cb2076`) or `radio.bnk` / `2079*` (`cb2079`) (see `../cp-devkit/docs/REDENGINE_251_QUIRKS.md` §7.6).
  - All `tools/*.ps1` scripts MUST be strictly 7-bit ASCII (zero bytes `> 0x7F`) and Windows PowerShell 5.1-compatible (`Set-StrictMode -Version Latest`, no PS 7+ syntax).

## 2. Multi-Agent Timeshare Rules (`tools/cp_lock.ps1` -> `../cp-devkit/tools/cp_lock.ps1`)

- **Isolated Worktrees**: Parallel agents working on the same repo MUST use separate `git worktree add` directories so per-worktree lock `workspace:<hash>` does not serialize independent edits.
- **Always Use `cp_lock.ps1` with Finite Timeouts**: Every agent invocation of `cp_lock.ps1 run` or `cp_lock.ps1 hold` MUST pass a finite `-AcquireTimeoutSeconds` (e.g. `120`–`600`) and `-MaxRunSeconds` for `run` jobs.
- **No Nested Lock-Upgrade / Self-Deadlock**: Never invoke `cp_lock.ps1 run` targeting the same worktree or overlapping locks while already holding a daemon `cp_lock.ps1 hold` lease in an ancestor or peer process. Nested `cp_lock.ps1 run` calls inside an active `run` lease automatically skip already-held resources via `CP_LOCK_HELD_RESOURCES` and exit `2` if they attempt to acquire any lock outside the parent lease.
- **Immutable Vanilla Cache for Offline Verify**: Offline REDscript verification MUST compile against `%LOCALAPPDATA%\cp_broker\vanilla_251_cache\` (initialized via `tools/init_vanilla_cache.ps1`), never mutating or writing into `<GameDir>`.
- **Human Priority & Option 1 Autodetect**: Respect `HUMAN_PAUSE` (exit `20`) and Option 1 zero-daemon unmanaged `Cyberpunk2077.exe` detection + 30s post-exit cooldown (`%LOCALAPPDATA%\cp_broker\state\human_activity.json`, exit `21`, enforced pre-queue, in FIFO spin-loop, in `Invoke-PreAcquireReconcile` for `gitl_live_test`/`blender_mcp_session`/`tts_gpu_gen`, and in `deploy_to_gamedir.ps1`). CPU-only profiles (`offline_verify`, `archive_build`, `blender_headless_cpu`, `wkit_export_import`, `git_backup`) run unimpeded. Never kill a game process that is not recorded in `%LOCALAPPDATA%\cp_broker\state\managed_game.json` with matching `(pid, start_time_utc_ticks)`.

## 3. Global Save-Journal Producer Contract (`active_save_journal.json`)

`tools/run_live_tests_2078.ps1` coordinates live GITL crash recovery and exclusive dev-harness isolation with `cp_lock.ps1` by staging `Edgerunners2078Dev` exclusively from the active worktree (purging sibling `Edgerunners207*Dev` dirs on start and removing all `Edgerunners207*Dev` dirs on teardown after archiving logs and pruning `test_results` to the newest `10` runs) and atomically writing `%LOCALAPPDATA%\cp_broker\saves\active_save_journal.json` **before** staging any disposable `ManualSave-9xx` fixture into `<SavedGames>` (removing it only after normal teardown completes):

```json
{
  "schemaVersion": 1,
  "runId": "20261225_120000_abcd1234",
  "savedGamesDir": "<SavedGames>",
  "stagedSlotName": "ManualSave-901",
  "stagedSlotDir": "<SavedGames>\\ManualSave-901",
  "stagedSlotDirs": ["<SavedGames>\\ManualSave-901"],
  "preExistingVolatileSaves": ["AutoSave-0"],
  "backupZipPath": "%LOCALAPPDATA%\\cp_broker\\saves\\backups\\20261225_120000_abcd1234.zip",
  "runStartUtcTicks": 639000000000000000,
  "runMaxEndUtcTicks": 639000010200000000
}
```

- **Write Atomicity**: Write to a sibling temp file in `%LOCALAPPDATA%\cp_broker\saves\` and replace via `[IO.File]::Replace` / `[IO.File]::Move`.
- **Optional Additive `stagedSlotDirs` (Warm Pre-Staging)**: Because Patch 2.51 caches `<SavedGames>` at boot, `-WarmServe` pre-stages repo fixtures into distinct `^ManualSave-9\d\d$` slots before launching `Cyberpunk2077.exe` and records all of them in `"stagedSlotDirs"` so teardown and crash recovery clean every pre-staged slot.
- **Fail-Closed Replay & Human-Save Guard**: On the next `game_runtime` acquisition (when 0 game processes are running), `cp_lock.ps1` validates `schemaVersion == 1`, exact normalized `savedGamesDir` match, `stagedSlotDir` (and every `stagedSlotDirs` entry) direct-child `^ManualSave-9\d\d$` match, the `HUMAN_SAVE_GUARD` (refusing replay if `human_activity.json`, post-run `ManualSave-0..899`, or post-`runMaxEndUtcTicks` volatile saves indicate intervening human play), and zip-slip-free backup extraction to temp **before** deleting any file in `<SavedGames>`. Any mismatch or guard trigger exits `23` without mutating saves.

## 4. Git Identity & Privacy Hygiene

- **Commit Identity**: Always commit as `Alan <6239170+flowac@users.noreply.github.com>`. Audit both author and committer (`git log -n 5 --format="%H | %an <%ae> | %cn <%ce> | %s"`) before every push.
- **No Force Push**: Push with plain `git push origin master` (fetch + rebase if remote moved). Preserve the repository's `sha256` Git object format.
- **Zero Private Leaks**: Never commit local usernames, `C:\Users\<name>\` paths, real Steam userdata numeric IDs (`Steam\userdata\<id>\1091500`), or personal emails. Use placeholders (`<GameDir>`, `<SavedGames>`, `<Worktree>`, `%LOCALAPPDATA%\cp_broker`) in all docs, comments, and scripts.
- **Pre-Commit & Offline Hygiene Gate**: Run `.\tools\check_repo_hygiene.ps1` alongside `.\tools\verify_2078.ps1 -RunNegativeCompileTest -WolvenKitCheck` before committing or pushing (also enforced automatically inside Check 0 and by the managed `.git/hooks/pre-commit` hook via `-Staged`).

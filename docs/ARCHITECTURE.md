# Edgerunners 2078 - Architecture & Fact Registry

## 1. Runtime Stack & Isolation Contract

- **Core Runtime Dependencies:** `RED4ext 1.32.0+`, `REDscript 1.0.5+`, `TweakXL 1.13.0+`, `ArchiveXL 1.29.0+`.
- **Optional / Gated:** `Codeware 2.51` is **not** required or referenced by Step 1.
- **Dev-Only:** `Cyber Engine Tweaks (CET) 1.39` is strictly for automated testing and never a runtime requirement.
- **Standalone Mod Boundary:** `cb2078` has zero hard dependency on `cb2076` archives or custom `.ent` files. All Step 1 NPCs clone verified vanilla Patch 2.51 TweakDB records.

## 2. Module Dependency Diagram

```mermaid
flowchart TD
    Config["Edgerunners2078Config.reds\n(coords, tunables, dialog IDs)"]
    Requests["Edgerunners2078Requests.reds\n(GLOBAL namespace ScriptableSystemRequests)"]
    State["Edgerunners2078StateSystem.reds\n(QuestsSystem facts, overflow-safe clock, cb2076 bridge)"]
    Cast["Edgerunners2078CastSystem.reds\n(PSS spawn/despawn, attitude isolation, indoor-safe TP)"]
    Feedback["Edgerunners2078FeedbackSystem.reds\n(HUD root, subtitles, banners, Journal/SMS, System Collapse)"]
    Encounter["Edgerunners2078EncounterSystem.reds\n(Step 1 tick director, Warm-Ups 1-2, Lucy Wait #1, DialogChoiceHubs)"]

    Requests --> Cast
    Requests --> Encounter
    Config --> State
    Config --> Cast
    Config --> Feedback
    Config --> Encounter
    State --> Cast
    State --> Feedback
    State --> Encounter
    Cast --> Feedback
    Cast --> Encounter
    Feedback --> Encounter
```

## 3. Authoritative `edgerunners2078_*` QuestsSystem Fact Registry

Every `edgerunners2078_*` fact referenced in `r6/scripts/Edgerunners2078/*.reds` MUST be listed here. `tools/verify_2078.ps1` Check 2 enforces 100% parity against this table.

### Progression Facts

| Fact Name | Values | Description |
| --- | --- | --- |
| `edgerunners2078_stage` | `0` idle, `1` warmup1, `2` warmup2, `3` lucy_wait1, `4` step2_prep_ready, `5` lucy_wait2, `6` konpeki_ready, `7` konpeki_lobby, `8` konpeki_penthouse, `9` konpeki_escape, `10` heist_called_off_end, `11` notell_ready | Primary progression stage across Steps 1-3 (Step 4 hands off at `11`). |
| `edgerunners2078_warmup_count` | `0..2` | Number of completed warm-up heists (Little China + Northside Crane Dockyard). |
| `edgerunners2078_heist_called_off` | `0` active, `1` called_off_wait1, `2` called_off_wait2 | Latched when Lucy calls off Konpeki 2.0 (either by agreement or System Collapse). |
| `edgerunners2078_lucy_wait1_ignored` | `0` / `1` | Latched when V ignores Lucy's first 30-minute wait (spatially at All Foods or via SMS reply). |
| `edgerunners2078_lucy_wait2_ignored` | `0` / `1` | Latched when V ignores Lucy's second angry text before Konpeki Plaza. |
| `edgerunners2078_knockout_pending` | `0` / `1` | Reload-safe guard set before System Collapse knockout effects and cleared after Vik's Clinic wakeup. |

### Cast, Prep & Branch State Facts

| Fact Name | Values | Description |
| --- | --- | --- |
| `edgerunners2078_king_dead` | `0` / `1` | Latched if Weak King dies in genuine combat during Warm-Up 1 or Warm-Up 2. |
| `edgerunners2078_lucy_wait1_disagreed` | `0` / `1` | Latched if V disagrees with Lucy during the Wait #1 confrontation (triggers System Collapse -> Vik's Clinic). |
| `edgerunners2078_has_flathead` | `0` / `1` | Latched when V grabs a replacement Flathead from Royce at All Foods. |
| `edgerunners2078_allfoods_resolved` | `0` pending, `1` grabbed, `2` skipped | Resolution state of the All Foods Royce/Flathead prep beat. |
| `edgerunners2078_meredith_ambushed` | `0` pending, `1` triggered, `2` resolved | State of the optional Meredith Stout convoy ambush encounter. |
| `edgerunners2078_judy_warned` | `0` pending, `1` left peacefully, `2` refused & shot, `3` retreated & de-aggroed | State of the optional Judy Alvarez intel visit in Kabuki. |
| `edgerunners2078_konpeki_branch` | `0` unset, `1` king_dead_metal_detector, `2` king_flathead_alarm_push, `3` no_flathead_loud_push | Active Konpeki Plaza 2.0 infiltration branch determined by King/Flathead state. |
| `edgerunners2078_konpeki_alarm` | `0` quiet, `1` alarm active | Latched when metal detector, fried Flathead, or loud push triggers Konpeki lockdown. |
| `edgerunners2078_flathead_fried` | `0` / `1` | Latched when Konpeki security stops & EMP-fries the Flathead proxy in Branch 2. |
| `edgerunners2078_hanako_murder_seen` | `0` none, `1` watched live (Branch 2), `2` discovered already dead (Branches 1/3) | Resolution state of the `Z=308` penthouse confrontation setpiece. |
| `edgerunners2078_netrunner_bailed` | `0` / `1` | Latched when V's netrunner cuts comms before the hard escape from Konpeki. |
| `edgerunners2078_konpeki_escaped` | `0` / `1` | Latched on completing Konpeki Hard Escape -> `NoTellReady (11)`. |

### Overflow-Safe In-Game Clock Facts

| Fact Name | Values | Description |
| --- | --- | --- |
| `edgerunners2078_wait_active` | `0` none, `1` lucy_wait1, `2` lucy_wait2 | Indicates an active in-game wait countdown. |
| `edgerunners2078_wait_target_day` | `Int32` day | Target `GameTime.Days(now)` expiration day (avoids `Int32` seconds overflow). |
| `edgerunners2078_wait_target_sec` | `0..86399` | Target seconds-of-day expiration (`Hours*3600 + Minutes*60 + Seconds`). |

### Read-Only `cb2076` Fact Bridge

`Edgerunners2078StateSystem` reads these facts strictly read-only with graceful `0` defaults when absent (never mutated in Step 1):

| Fact Name | Values | Meaning |
| --- | --- | --- |
| `edgerunners_kiwi_dead` | `0` alive/absent, `>= 1` dead | Determines Kiwi's survival carry-over from `cb2076`. |
| `edgerunners_kiwi_tracker_accepted` | `0` absent, `>= 1` unlocked | Determines Mysterious Stranger perk carry-over from `cb2076`. |

## 4. `DialogChoiceHubs` ID Reservation

Reserved range: **`207801..207820`** (disjoint from `cb2076`'s `207601..` IDs and vanilla hubs).

| Hub ID | Purpose |
| --- | --- |
| `207801` | Lucy Wait #1 Confrontation (`[Accept] Call off Konpeki 2.0` / `[Disagree] We're doing the heist anyway`). |
| `207802` | Reserved for optional interactive Ignore-Wait #1 prompt. |
| `207803` | All Foods Royce/Flathead prompt (`[Grab Flathead]` / `[Skip Flathead]`). |
| `207804` | Meredith Convoy Meet (`[Ask about the lost convoy]` -> instant ambush). |
| `207805` | Judy Intel Visit (`[Leave peacefully]` / `[Refuse to leave]`). |
| `207806` | Lucy Wait #2 Confrontation (`[Back down - call off heist]` / `[Refuse - push anyway]` -> System Collapse -> Vik's Clinic). |
| `207807` | Pre-Konpeki Ignore-Wait #2 / Push-In prompt (`[Ignore Lucy - head to Konpeki]`). |
| `207808` | Reserved for optional Step 2 prep routing prompt. |
| `207809` | Konpeki Entrance Launch (`[Enter Konpeki Plaza]`). |
| `207810` | Lobby Lift Override (`[Take Lift to Yorinobu's Penthouse (Z=308)]`). |
| `207811` | Penthouse Safe & Setpiece (`[Check Safe & Hide Behind Screen]` / `[Check Safe & Inspect Body]`). |
| `207812` | Penthouse Escape Lift (`[Take Lift Down to Lobby - Hard Escape]`). |
| `207813` | Lobby Exit Door Override (`[Breach Exit to Waterfront]`). |

## 5. `q204_reborn` Post-Ending Compatibility Contract

The frozen post-ending test save fixture (`tools/test_saves/S0_PostEnding_Base/`, gitignored local copy of `ManualSave-36`) starts inside the Pacifica West Wind Estate apartment (`(-2477.21, -2440.08, 17.59)`, `q204_reborn/01_apartment/leave_apartment`, `gameVersion = 2510`, EP1, `isModded = true`).

To guarantee zero interference with `q204_reborn` or any other epilogue/scene:
1. `Edgerunners2078EncounterSystem` MUST NOT advance `stage 0 -> 1`, auto-teleport V, spawn actors, or send SMS while:
   - `player.IsReplacer()` is `true` (Johnny / epilogue replacer active),
   - `PlayerPuppet.GetSceneTier(player) > 1`,
   - `UI_System.IsInMenu` is `true`, or
   - V is within `120.0m` of the `q204` Pacifica apartment anchor `(-2477.21, -2440.08, 17.59)`.
2. Once V enters free-roam outside the `q204` exclusion bubble, Step 1 activates cleanly (`stage 0 -> 1`), registers the ArchiveXL quest and Warm-Up 1 map pin in Watson / Little China, and only spawns encounter NPCs within `<= 55m` of the street anchor (safely inside `PreventionSpawnSystem`'s `~65m` non-combat despawn envelope).

## 6. Verified World Anchors (Patch 2.51)

| Anchor | Coordinates `(X, Y, Z)` | Notes |
| --- | --- | --- |
| Warm-Up 1 (Watson / Little China) | `(-1542.1, 993.0, 23.8)` | 311.4m from nearest `ma_*`, 95.1m from nearest POI. |
| Warm-Up 2 (Northside / Crane Dockyard) | `(-1115.0, 2666.0, 7.16)` | Approach `(-1134.0, 2662.0, 7.16)`, yaw `-78.0`; 120.6m from nearest `ma_*`. |
| All Foods Exterior Apron (Step 2 Prep / Ignore-Wait) | `(-754.0, 2168.0, 52.85)` | Approach `(-735.5, 2160.0, 53.05)`, yaw `67.0`; 232.8m from nearest `ma_*`. |
| Meredith Stout Convoy Meet (Northside Lot) | `(-920.0, 2180.0, 53.0)` | 92.1m from nearest POI, 152.4m from nearest `ma_*`. |
| Judy's Apartment (Kabuki) | `(-895.13, 1859.91, 43.12)` | Vanilla `points_of_interest/safehouses/judys_apartment`; indoor-safe probes + scoped safe-zone bypass (`< 28m`, retreat `> 18m` de-aggro). |
| Konpeki Plaza Waterfront Approach | `(-2106.88, 1771.07, 22.0)` | Vanilla `mq033_the_emperor` approach; 258.3m from nearest `ma_*`. |
| Konpeki Entrance / Metal Detector / Lobby Lift | `(-2264.84, 1703.43, 18.64)` / `(-2249.72, 1708.18, 18.43)` / `(-2228.35, 1769.23, 20.00)` | Verified `q005` lobby checkpoints; indoor-safe `+2.0m..-3.0m` probes only. |
| Konpeki Yorinobu Penthouse (`Z=308.0`) | Lift `(-2228.48, 1768.08, 308.00)`, Safe `(-2202.11, 1756.98, 308.00)`, Alcove `(-2212.38, 1756.80, 307.64)`, Murder `(-2214.47, 1757.85, 307.61)` | Distinct from `Z=267` upper shaft; despawn lobby cast BEFORE lift and spawn penthouse cast AFTER arrival. |
| Konpeki Escape Lobby / Waterfront Exit | `(-2222.89, 1727.86, 20.00)` -> `(-2287.89, 1690.35, 18.34)` | Hard escape gauntlet back to Waterfront -> `NoTellReady (11)`. |
| Vik's Clinic Basement Wakeup | `(-1544.5, 1231.0, 11.65)` | Yaw `45.0`; strictly indoor-safe `+2.0m..-3.0m` raycast, zero `+40m` sky ray. |
| `q204` Pacifica Apartment Exclusion | `(-2477.21, -2440.08, 17.59)` | `120.0m` exclusion radius for `stage 0 -> 1` kickoff. |

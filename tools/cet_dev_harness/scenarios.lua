-- Edgerunners 2078 - Automated GITL Smoke Scenarios (Dev-Only CET 1.39)
-- Strictly uses Edgerunners2078 instance methods (zero module-scoped enums).

local M = {}

local function buildS0Q204GateAndBoot(h)
  return {
    {
      name = "assert_systems_and_q204_gate",
      timeout = 10.0,
      abortOnTimeout = true,
      run = function(ctx)
        local sys = h.getSystems()
        local allPresent = (sys.state ~= nil and sys.cast ~= nil and sys.feedback ~= nil and sys.encounter ~= nil)
        h.addCheck(ctx, "all_4_systems_resolved", allPresent, tostring(allPresent))
        if not allPresent then return "fail", "missing_2078_systems" end

        sys.encounter:DebugSetTestKickoffBypass(false)
        sys.encounter:DebugResetRuntimeState()
        sys.state:Reset2078StoryFacts()
        local blocked = (sys.encounter:IsFreeRoamKickoffBlocked() == true)
        local stage0 = sys.state:GetStageInt()
        local castCnt = sys.cast:GetActiveCastCount()
        h.addCheck(ctx, "q204_gate_blocks_kickoff", blocked, "blocked=" .. tostring(blocked))
        h.addCheck(ctx, "stage_stays_0_in_q204", stage0 == 0, "stage=" .. tostring(stage0))
        h.addCheck(ctx, "zero_cast_in_q204", castCnt == 0, "cast=" .. tostring(castCnt))
        return "done"
      end
    },
    {
      name = "transition_to_watson_freeroam",
      timeout = 12.0,
      abortOnTimeout = true,
      run = function(ctx, elapsed)
        local sys = h.getSystems()
        if not ctx.data.moved then
          ctx.data.moved = true
          sys.encounter:DebugSetTestKickoffBypass(true)
          sys.cast:TeleportPlayerTo(-1542.1, 993.0, 23.8, 0.0, false)
          return "wait", "teleporting_to_watson"
        end
        if elapsed < 2.5 then return "wait", "streaming_watson_geometry" end
        local stageNow = sys.state:GetStageInt()
        if stageNow >= 1 then
          h.addCheck(ctx, "freeroam_kickoff_stage_1", true, "stage=" .. tostring(stageNow))
          return "done"
        end
        return "wait", "waiting_stage_1"
      end
    },
    h.makeScreenshotStep("s0_kickoff")
  }
end

local function buildStep1LucyWait1VikWakeup(h)
  return {
    {
      name = "warmup1_spawn_and_lucy_wait1",
      timeout = 15.0,
      abortOnTimeout = true,
      run = function(ctx, elapsed)
        local sys = h.getSystems()
        if not ctx.data.started then
          ctx.data.started = true
          sys.encounter:DebugSetTestKickoffBypass(true)
          sys.encounter:DebugResetRuntimeState()
          sys.state:Reset2078StoryFacts()
          sys.state:SetStageInt(1)
          sys.cast:TeleportPlayerTo(-1542.1, 993.0, 23.8, 0.0, false)
          return "wait", "spawning_warmup1"
        end
        local castCnt = sys.cast:GetActiveCastCount()
        if castCnt < 1 and elapsed < 8.0 then
          return "wait", "waiting_warmup1_cast"
        end
        h.addCheck(ctx, "warmup1_actors_spawned", castCnt >= 1, "castCount=" .. tostring(castCnt))

        -- Advance to LucyWait1 (3) and expire 30m in-game wait clock
        sys.state:SetWarmupCount(2)
        sys.state:SetStageInt(3)
        sys.state:StartWaitClock(1, 1800)
        local expired = sys.encounter:DebugExpireActiveWaitClock()
        h.addCheck(ctx, "wait1_clock_expired", expired == true, tostring(expired))
        return "done"
      end
    },
    {
      name = "lucy_wait1_disagree_system_collapse",
      timeout = 12.0,
      abortOnTimeout = true,
      run = function(ctx)
        local sys = h.getSystems()
        local hubId = sys.encounter:GetActiveDialogHubId()
        if hubId ~= 207801 then
          return "wait", "waiting_hub_207801_got_" .. tostring(hubId)
        end
        h.addCheck(ctx, "lucy_wait1_hub_opened", true, "hub=207801")
        local picked = sys.encounter:DebugSelectDialogChoice(207801, 1)
        h.addCheck(ctx, "lucy_wait1_disagree_selected", picked == true, tostring(picked))
        return "done"
      end
    },
    {
      name = "verify_vik_clinic_indoor_wakeup",
      timeout = 15.0,
      abortOnTimeout = true,
      run = function(ctx, elapsed)
        local sys = h.getSystems()
        if elapsed < 3.5 then return "wait", "waiting_system_collapse_tp" end
        if sys.state:IsKnockoutPending() then
          return "wait", "knockout_still_pending"
        end
        if sys.cast:IsIndoorTeleportSettling() then
          return "wait", "indoor_tp_settling"
        end
        local p = Game.GetPlayer()
        local pos = p and p:GetWorldPosition() or nil
        local zDelta = pos and math.abs(pos.z - 11.65) or 999.0
        local calledOff = sys.state:GetFactValue(CName.new("edgerunners2078_heist_called_off"))
        local stageEnd = sys.state:GetStageInt()
        h.addCheck(ctx, "vik_basement_z_indoor_safe", zDelta < 2.0, string.format("z=%.2f delta=%.2f", pos and pos.z or -1, zDelta))
        h.addCheck(ctx, "knockout_pending_cleared", not sys.state:IsKnockoutPending(), "pending=false")
        h.addCheck(ctx, "heist_called_off_wait1", calledOff == 1 and stageEnd == 10, string.format("calledOff=%d stage=%d", calledOff, stageEnd))
        return "done"
      end
    },
    {
      name = "settle_vik_visual_fade",
      timeout = 6.0,
      abortOnTimeout = false,
      run = function(ctx, elapsed)
        local sys = h.getSystems()
        if sys.encounter and sys.encounter:IsGroundSnapActive() then
          return "wait", "ground_snap_active"
        end
        if elapsed < 2.5 then return "wait", "clearing_knockout_fade" end
        return "done"
      end
    },
    h.makeScreenshotStep("vik_wakeup")
  }
end

local function buildStep2PrepAndLucyWait2(h)
  return {
    {
      name = "allfoods_flathead_and_meredith",
      timeout = 15.0,
      abortOnTimeout = true,
      run = function(ctx, elapsed)
        local sys = h.getSystems()
        if not ctx.data.init then
          ctx.data.init = true
          sys.encounter:DebugSetTestKickoffBypass(true)
          sys.encounter:DebugResetRuntimeState()
          sys.state:Reset2078StoryFacts()
          sys.state:SetStageInt(4)
          sys.cast:TeleportPlayerTo(-754.0, 2168.0, 52.85, 67.0, false)
          return "wait", "teleporting_to_allfoods"
        end
        if not ctx.data.triggeredAf then
          if elapsed < 0.75 then return "wait", "settling_allfoods_tp" end
          ctx.data.triggeredAf = true
          if sys.encounter:GetActiveDialogHubId() ~= 207803 then
            sys.encounter:DebugTriggerStep2Beat(1)
          end
          return "wait", "opening_allfoods_hub"
        end
        if not ctx.data.afDone then
          if sys.encounter:GetActiveDialogHubId() == 207803 then
            sys.encounter:DebugSelectDialogChoice(207803, 0)
            -- Ensure Royce/Maelstrom resolved for smoke determinism
            sys.cast:DespawnAllActiveCast()
            ctx.data.afDone = true
          end
          return "wait", "resolving_allfoods"
        end
        if not sys.state:HasFlathead() then
          return "wait", "waiting_flathead_fact"
        end
        h.addCheck(ctx, "allfoods_flathead_acquired", sys.state:HasFlathead(), "af=" .. tostring(sys.state:GetAllFoodsResolved()))

        -- Trigger Meredith ambush beat
        sys.encounter:DebugTriggerStep2Beat(2)
        local mer = sys.state:GetMeredithAmbushed()
        h.addCheck(ctx, "meredith_ambush_triggered", mer >= 1, "meredith_ambushed=" .. tostring(mer))
        return "done"
      end
    },
    {
      name = "judy_visit_and_retreat_deaggro",
      timeout = 15.0,
      abortOnTimeout = true,
      run = function(ctx, elapsed)
        local sys = h.getSystems()
        if not ctx.data.atJudy then
          ctx.data.atJudy = true
          sys.cast:TeleportPlayerTo(-895.13, 1859.91, 43.12, 90.0, true)
          sys.encounter:DebugTriggerStep2Beat(3)
          return "wait", "at_judy_apartment"
        end
        if not ctx.data.refused then
          if sys.encounter:GetActiveDialogHubId() == 207805 then
            sys.encounter:DebugSelectDialogChoice(207805, 1)
            ctx.data.refused = true
          end
          return "wait", "refusing_judy"
        end
        if not ctx.data.retreated then
          ctx.data.retreated = true
          -- Retreat > 18m from Judy's Apartment (-895.13, 1859.91, 43.12)
          sys.cast:TeleportPlayerTo(-860.0, 1859.91, 43.12, 0.0, false)
          return "wait", "retreating_from_judy"
        end
        if sys.state:GetJudyWarned() == 3 and not sys.encounter:IsSafeZoneBypassActive() then
          h.addCheck(ctx, "judy_retreat_deaggro_clean", true, "judy_warned=3 szBypass=false")
          return "done"
        end
        return "wait", "waiting_judy_deaggro"
      end
    },
    {
      name = "lucy_wait2_ignore_to_konpeki_ready",
      timeout = 12.0,
      abortOnTimeout = true,
      run = function(ctx, elapsed)
        local sys = h.getSystems()
        if not ctx.data.konpekiDone then
          ctx.data.konpekiDone = true
          sys.cast:TeleportPlayerTo(-2278.0, 1696.0, 18.4, -62.0, false)
          sys.encounter:DebugTriggerStep2Beat(4)
          sys.encounter:DebugTriggerStep2Beat(5)
          return "wait", "settling_konpeki_waterfront"
        end
        if sys.encounter and sys.encounter:IsGroundSnapActive() then
          return "wait", "ground_snap_active"
        end
        if elapsed < 2.0 then
          return "wait", "settling_konpeki_visual"
        end
        local stageNow = sys.state:GetStageInt()
        local ignored2 = sys.state:IsLucyWait2Ignored()
        h.addCheck(ctx, "lucy_wait2_ignored_to_konpeki_ready", stageNow == 6 and ignored2, string.format("stage=%d wait2Ignored=%s", stageNow, tostring(ignored2)))
        return "done"
      end
    },
    h.makeScreenshotStep("step2_konpeki_ready")
  }
end

-- ---------------------------------------------------------------------------
-- Step 3: Konpeki Plaza 2.0 (All 3 Branches, Z=308 Penthouse, Hard Escape)
-- ---------------------------------------------------------------------------

local function buildStep3Branch2FlatheadPenthouseMurder(h)
  return {
    {
      name = "branch2_enter_lobby",
      timeout = 18.0,
      abortOnTimeout = true,
      run = function(ctx, elapsed)
        local sys = h.getSystems()
        if not ctx.data.started then
          ctx.data.started = true
          sys.encounter:DebugSetTestKickoffBypass(true)
          sys.encounter:DebugResetRuntimeState()
          sys.state:Reset2078StoryFacts()
          sys.state:SetKingDead(false)
          sys.state:SetHasFlathead(true)
          sys.state:SetStageInt(6)
          sys.encounter:DebugTriggerStep3Beat(1)
          return "wait", "entering_konpeki_lobby"
        end
        if sys.cast:IsIndoorTeleportSettling() then
          return "wait", "lobby_tp_settling"
        end
        local enemies = sys.cast:GetActiveEnemyCount()
        if enemies < 1 and elapsed < 8.0 then
          return "wait", "waiting_lobby_enemies"
        end
        if elapsed < 2.0 then
          return "wait", "settling_lobby_visual"
        end
        local branch = sys.state:GetKonpekiBranch()
        local fried = sys.state:IsFlatheadFried()
        local alarm = sys.state:IsKonpekiAlarmActive()
        h.addCheck(ctx, "branch2_selected", branch == 2, "branch=" .. tostring(branch))
        h.addCheck(ctx, "flathead_fried_and_alarm", fried and alarm, string.format("fried=%s alarm=%s", tostring(fried), tostring(alarm)))
        h.addCheck(ctx, "lobby_enemies_active", enemies >= 1, "enemies=" .. tostring(enemies))
        return "done"
      end
    },
    h.makeScreenshotStep("konpeki_lobby"),
    {
      name = "branch2_penthouse_z308_and_murder",
      timeout = 32.0,
      abortOnTimeout = true,
      run = function(ctx, elapsed)
        local sys = h.getSystems()
        if not ctx.data.lifted then
          ctx.data.lifted = true
          sys.encounter:DebugTriggerStep3Beat(2)
          return "wait", "lifting_to_z308"
        end
        if sys.cast:IsIndoorTeleportSettling() then
          return "wait", "penthouse_tp_settling"
        end
        if not ctx.data.floorChecked then
          if elapsed < 1.5 then return "wait", "streaming_z308_floor" end
          local p = Game.GetPlayer()
          local pos = p and p:GetWorldPosition() or nil
          local zDelta = pos and math.abs(pos.z - 308.0) or 999.0
          local floorDelta = sys.cast:ProbeIndoorFloorDelta(-2214.47, 1757.85, 307.61)
          h.addCheck(ctx, "penthouse_z308_pos", zDelta < 2.0, string.format("z=%.2f delta=%.2f", pos and pos.z or -1, zDelta))
          h.addCheck(ctx, "penthouse_z308_floor_collision", floorDelta >= 0.0 and floorDelta < 1.5, string.format("floorDelta=%.3f", floorDelta))
          ctx.data.floorChecked = true
          sys.encounter:DebugTriggerStep3Beat(3)
          return "wait", "running_murder_setpiece"
        end
        if sys.state:GetHanakoMurderSeen() == 1 and sys.state:HasNetrunnerBailed() then
          h.addCheck(ctx, "hanako_murder_seen_live", true, "hanako_murder_seen=1 netrunner_bailed=true")
          return "done"
        end
        return "wait", "waiting_murder_beats"
      end
    },
    h.makeScreenshotStep("konpeki_penthouse"),
    {
      name = "branch2_hard_escape_to_notell",
      timeout = 18.0,
      abortOnTimeout = true,
      run = function(ctx, elapsed)
        local sys = h.getSystems()
        if not ctx.data.escStarted then
          ctx.data.escStarted = true
          sys.encounter:DebugTriggerStep3Beat(4)
          return "wait", "entering_escape_lobby"
        end
        if sys.cast:IsIndoorTeleportSettling() then
          return "wait", "escape_lobby_settling"
        end
        if not ctx.data.escaped then
          ctx.data.escaped = true
          sys.encounter:DebugTriggerStep3Beat(5)
          ctx.data.escDoneAt = elapsed
          return "wait", "settling_waterfront_exit"
        end
        if (elapsed - (ctx.data.escDoneAt or 0.0)) < 2.0 then
          return "wait", "settling_escape_visual"
        end
        local stageNow = sys.state:GetStageInt()
        local escFlag = sys.state:HasKonpekiEscaped()
        local remEnemies = sys.cast:GetActiveEnemyCount()
        h.addCheck(ctx, "konpeki_escaped_to_notell", escFlag and stageNow == 11 and remEnemies == 0, string.format("escaped=%s stage=%d enemies=%d", tostring(escFlag), stageNow, remEnemies))
        return "done"
      end
    },
    h.makeScreenshotStep("konpeki_escape")
  }
end

local function buildStep3NonFlatheadBranch(h, isKingDead, expectedBranch)
  return {
    {
      name = "nonflathead_enter_lobby",
      timeout = 18.0,
      abortOnTimeout = true,
      run = function(ctx)
        local sys = h.getSystems()
        if not ctx.data.started then
          ctx.data.started = true
          sys.encounter:DebugSetTestKickoffBypass(true)
          sys.encounter:DebugResetRuntimeState()
          sys.state:Reset2078StoryFacts()
          sys.state:SetKingDead(isKingDead)
          sys.state:SetHasFlathead(false)
          sys.state:SetStageInt(6)
          sys.encounter:DebugTriggerStep3Beat(1)
          return "wait", "entering_lobby"
        end
        if sys.cast:IsIndoorTeleportSettling() then
          return "wait", "lobby_settling"
        end
        local branch = sys.state:GetKonpekiBranch()
        local alarm = sys.state:IsKonpekiAlarmActive()
        local fried = sys.state:IsFlatheadFried()
        h.addCheck(ctx, "branch_and_alarm_correct", branch == expectedBranch and alarm and not fried, string.format("branch=%d alarm=%s fried=%s", branch, tostring(alarm), tostring(fried)))
        return "done"
      end
    },
    {
      name = "nonflathead_penthouse_and_escape",
      timeout = 18.0,
      abortOnTimeout = true,
      run = function(ctx)
        local sys = h.getSystems()
        if not ctx.data.lifted then
          ctx.data.lifted = true
          sys.encounter:DebugTriggerStep3Beat(2)
          return "wait", "lifting_to_z308"
        end
        if sys.cast:IsIndoorTeleportSettling() then
          return "wait", "penthouse_settling"
        end
        if not ctx.data.inspected then
          ctx.data.inspected = true
          sys.encounter:DebugTriggerStep3Beat(3)
          return "wait", "inspecting_penthouse"
        end
        local seen = sys.state:GetHanakoMurderSeen()
        local bailed = sys.state:HasNetrunnerBailed()
        h.addCheck(ctx, "hanako_already_dead_and_bailed", seen == 2 and bailed, string.format("seen=%d bailed=%s", seen, tostring(bailed)))

        sys.encounter:DebugTriggerStep3Beat(4)
        sys.encounter:DebugTriggerStep3Beat(5)
        local stageNow = sys.state:GetStageInt()
        local escFlag = sys.state:HasKonpekiEscaped()
        h.addCheck(ctx, "escaped_to_notell_11", escFlag and stageNow == 11, string.format("escaped=%s stage=%d", tostring(escFlag), stageNow))
        return "done"
      end
    }
  }
end

-- ---------------------------------------------------------------------------
-- Step 4: No-Tell Motel Fallout & Kiwi Finale
-- ---------------------------------------------------------------------------

local function buildStep4NoTellMotelAndTraps(h)
  return {
    {
      name = "room204_floor_bypass_and_rebecca",
      timeout = 18.0,
      abortOnTimeout = true,
      run = function(ctx, elapsed)
        local sys = h.getSystems()
        if not ctx.data.init then
          ctx.data.init = true
          sys.encounter:DebugSetTestKickoffBypass(true)
          sys.encounter:DebugResetRuntimeState()
          sys.state:Reset2078StoryFacts()
          sys.feedback:DebugSetSuppressLethalKillForTest(true)
          sys.state:SetStageInt(11)
          sys.cast:TeleportPlayerTo(-1129.58, 1327.25, 28.0, 0.0, true)
          return "wait", "entering_room204"
        end
        if sys.cast:IsIndoorTeleportSettling() then
          return "wait", "room204_tp_settling"
        end
        if not ctx.data.entered then
          if elapsed < 1.5 then return "wait", "streaming_room204" end
          local floorDelta = sys.cast:ProbeIndoorFloorDelta(-1129.58, 1327.25, 28.0)
          h.addCheck(ctx, "room204_floor_collision", floorDelta >= 0.0 and floorDelta < 1.5, string.format("floorDelta=%.3f", floorDelta))
          ctx.data.entered = true
          if sys.state:GetStageInt() ~= 12 then
            sys.encounter:DebugTriggerStep4Beat(1)
          end
          return "wait", "waiting_motel_bypass"
        end
        if not ctx.data.rebeccaChecked then
          if not sys.encounter:IsSafeZoneBypassActive() and elapsed < 6.0 then
            return "wait", "waiting_room204_sz_bypass"
          end
          h.addCheck(ctx, "room204_safezone_bypass_active", sys.encounter:IsSafeZoneBypassActive(), tostring(sys.encounter:IsSafeZoneBypassActive()))
          -- Tease Rebecca -> mini-boss -> defeat
          sys.encounter:DebugSelectDialogChoice(207814, 0)
          sys.cast:DespawnAllActiveCast()
          ctx.data.rebeccaChecked = true
          return "wait", "resolving_rebecca_defeat"
        end
        if sys.state:IsRebeccaTeased() and sys.state:IsRebeccaKilled() and sys.state:HasTakemuraKnocked() then
          h.addCheck(ctx, "rebecca_teased_killed_and_knock", true, "teased=1 killed=1 knocked=1")
          return "done"
        end
        return "wait", "waiting_takemura_knock"
      end
    },
    {
      name = "takemura_door_trap_and_boss_fight",
      timeout = 15.0,
      abortOnTimeout = true,
      run = function(ctx, elapsed)
        local sys = h.getSystems()
        if not ctx.data.doorTested then
          ctx.data.doorTested = true
          -- Test [Open door] -> instant flatline reason 1 (dry-captured via DebugSetSuppressLethalKillForTest)
          sys.encounter:DebugSelectDialogChoice(207815, 0)
          local r1 = sys.state:GetFlatlineReason()
          h.addCheck(ctx, "takemura_open_door_flatline_reason1", r1 == 1, "flatline_reason=" .. tostring(r1))

          -- Re-open door hub and select [Don't open] -> Takemura boss breach + defeat
          sys.state:SetTakemuraKnocked(false)
          sys.encounter:DebugTriggerStep4Beat(2)
          sys.encounter:DebugSelectDialogChoice(207815, 1)
          ctx.data.bossSpawnAt = elapsed
          return "wait", "spawning_takemura_boss"
        end
        if (elapsed - (ctx.data.bossSpawnAt or 0.0)) < 2.0 then
          return "wait", "settling_room204_visual"
        end
        return "done"
      end
    },
    h.makeScreenshotStep("room204_takemura"),
    {
      name = "takemura_defeat_and_corridor_camera_trap",
      timeout = 15.0,
      abortOnTimeout = true,
      run = function(ctx, elapsed)
        local sys = h.getSystems()
        if not ctx.data.defeated then
          ctx.data.defeated = true
          sys.encounter:DebugTriggerStep4Beat(3)
          local td = sys.state:IsTakemuraDefeated()
          local st = sys.state:GetStageInt()
          h.addCheck(ctx, "takemura_defeated_to_notell_wait", td and st == 13, string.format("defeated=%s stage=%d", tostring(td), st))
          -- Step out into corridor (-1127.81, 1320.02, 27.73) -> camera Synapse Burnout reason 2
          sys.cast:TeleportPlayerTo(-1127.81, 1320.02, 27.73, 85.0, false)
          return "wait", "stepping_into_corridor"
        end
        if not ctx.data.corridorTested then
          if sys.state:GetFlatlineReason() ~= 2 then
            sys.encounter:DebugTriggerStep4Beat(4)
          end
          local r2 = sys.state:GetFlatlineReason()
          if r2 ~= 2 and elapsed < 6.0 then
            return "wait", "waiting_camera_burnout"
          end
          h.addCheck(ctx, "corridor_camera_burnout_reason2", r2 == 2, "flatline_reason=" .. tostring(r2))
          ctx.data.corridorTested = true
          -- Return inside Room 204 and expire 30m wait clock
          sys.cast:TeleportPlayerTo(-1129.58, 1327.25, 28.0, 0.0, true)
          sys.encounter:DebugExpireActiveWaitClock()
          return "wait", "waiting_motel_wait_done"
        end
        if sys.state:IsMotelWaitDone() then
          h.addCheck(ctx, "motel_wait_done", true, "motel_wait_done=1")
          sys.feedback:DebugSetSuppressLethalKillForTest(false)
          return "done"
        end
        return "wait", "waiting_motel_wait_done"
      end
    }
  }
end

local function buildStep4KiwiAliveVerdictRevokeAndBurnout(h)
  return {
    {
      name = "kiwi_alive_north_pier_verdict_and_revoke",
      timeout = 18.0,
      abortOnTimeout = true,
      run = function(ctx, elapsed)
        local sys = h.getSystems()
        if not ctx.data.init then
          ctx.data.init = true
          sys.encounter:DebugSetTestKickoffBypass(true)
          sys.encounter:DebugResetRuntimeState()
          sys.state:Reset2078StoryFacts()
          sys.feedback:DebugSetSuppressLethalKillForTest(true)
          local qs = Game.GetQuestsSystem()
          if qs then
            qs:SetFact(CName.new("edgerunners_kiwi_dead"), 0)
            qs:SetFact(CName.new("edgerunners_kiwi_tracker_accepted"), 1)
          end
          sys.state:SetStageInt(14)
          h.teleportPlayer(-1620.0, 2960.0, 7.5, 90.0, false)
          return "wait", "teleporting_to_north_pier"
        end
        if not ctx.data.verdictStarted then
          if elapsed < 2.0 then return "wait", "settling_north_pier" end
          ctx.data.verdictStarted = true
          if not sys.state:IsMysteriousStrangerRevoked() then
            sys.encounter:DebugTriggerStep4Beat(6)
          end
          ctx.data.verdictAt = elapsed
          return "wait", "spawning_kiwi_verdict"
        end
        if (elapsed - (ctx.data.verdictAt or 0.0)) < 2.0 then
          return "wait", "settling_kiwi_visual"
        end
        local revokedFact = sys.state:IsMysteriousStrangerRevoked()
        local bridgeCleared = not sys.state:HasMysteriousStrangerFrom2076()
        h.addCheck(ctx, "mysterious_stranger_revoked", revokedFact and bridgeCleared, string.format("revoked=%s bridgeCleared=%s", tostring(revokedFact), tostring(bridgeCleared)))
        return "done"
      end
    },
    h.makeScreenshotStep("kiwi_finale"),
    {
      name = "kiwi_attack_burnout_and_let_leave",
      timeout = 12.0,
      abortOnTimeout = true,
      run = function(ctx)
        local sys = h.getSystems()
        -- Test [Attack Kiwi] -> Synapse Burnout reason 3
        sys.encounter:DebugSelectDialogChoice(207816, 1)
        local r3 = sys.state:GetFlatlineReason()
        h.addCheck(ctx, "kiwi_attack_burnout_reason3", r3 == 3, "flatline_reason=" .. tostring(r3))

        -- Re-trigger hub and select [Let Kiwi leave] -> QuestComplete (15)
        sys.encounter:DebugTriggerStep4Beat(6)
        sys.encounter:DebugSelectDialogChoice(207816, 0)
        local done = sys.state:IsKiwiVerdictDone()
        local st = sys.state:GetStageInt()
        local noRestr = not sys.feedback:HasAnyModGameplayRestriction()
        h.addCheck(ctx, "kiwi_let_leave_quest_complete", done and st == 15 and noRestr, string.format("done=%s stage=%d noRestr=%s", tostring(done), st, tostring(noRestr)))
        sys.feedback:DebugSetSuppressLethalKillForTest(false)
        return "done"
      end
    }
  }
end

local function buildStep4KiwiDeadBranchComplete(h)
  return {
    {
      name = "kiwi_dead_skips_final_meet_to_15",
      timeout = 12.0,
      abortOnTimeout = true,
      run = function(ctx)
        local sys = h.getSystems()
        sys.encounter:DebugSetTestKickoffBypass(true)
        sys.encounter:DebugResetRuntimeState()
        sys.state:Reset2078StoryFacts()
        local qs = Game.GetQuestsSystem()
        if qs then
          qs:SetFact(CName.new("edgerunners_kiwi_dead"), 1)
        end
        sys.state:SetStageInt(13)
        sys.state:StartWaitClock(3, 1800)
        sys.encounter:DebugTriggerStep4Beat(5)
        local st = sys.state:GetStageInt()
        local castCnt = sys.cast:GetActiveCastCount()
        h.addCheck(ctx, "kiwi_dead_skips_to_quest_complete", st == 15 and castCnt == 0, string.format("stage=%d cast=%d", st, castCnt))
        return "done"
      end
    }
  }
end

-- ---------------------------------------------------------------------------
-- Gameplay-Faithful Live E2E Suite (-Suite gameplay): gp1 .. gp5
-- Zero DebugTriggerStep*Beat / DespawnAllActiveCast / DebugExpireActiveWaitClock
-- ---------------------------------------------------------------------------

local function killAllAliveByRole(sys, h, roleInt)
  local killed = 0
  for _ = 1, 12 do
    local npc = sys.cast:GetFirstAlivePuppetByRoleInt(roleInt)
    if not npc then break end
    h.killNpcByPlayer(npc)
    killed = killed + 1
  end
  return killed
end

local function buildGp1Act1WarmupsAndLucyWait1(h)
  return {
    {
      name = "gp1_natural_kickoff_outside_q204",
      timeout = 20.0,
      abortOnTimeout = true,
      run = function(ctx, elapsed)
        local sys = h.getSystems()
        if not ctx.data.init then
          ctx.data.init = true
          sys.encounter:DebugSetTestKickoffBypass(false)
          sys.encounter:DebugResetRuntimeState()
          sys.state:Reset2078StoryFacts()
          -- Teleport to Watson outside q204 exclusion AND >58m from Warmup1 (-1542.1, 993.0, 23.8)
          h.setFreeRoamSceneTier1()
          h.teleportPlayer(-1610.0, 993.0, 23.8, 0.0, false)
          return "wait", "teleporting_outside_q204"
        end
        if sys.cast:IsTeleportSettling() or elapsed < 2.0 then
          return "wait", "settling_watson_kickoff"
        end
        if sys.state:GetStageInt() == 1 then
          local jOk, jState = h.checkJournalEntryState("quests/side_quest/edgerunners_2078/phase_step1/01_warmup_little_china", "gameJournalQuestObjective", "Active")
          local pOk, pState = h.checkJournalEntryState("quests/side_quest/edgerunners_2078/phase_step1/01_warmup_little_china/pin_warmup_little_china", "gameJournalQuestMultiMapPin", "Active")
          h.addCheck(ctx, "gp1_natural_kickoff_stage1", true, "stage=1 bypass=false")
          h.addCheck(ctx, "gp1_journal_warmup1_active", jOk and pOk, string.format("obj=%s pin=%s", tostring(jState), tostring(pState)))
          return "done"
        end
        return "wait", "waiting_natural_stage1"
      end
    },
    {
      name = "gp1_warmup1_spatial_attitudes_weakking_and_combat",
      timeout = 28.0,
      abortOnTimeout = true,
      run = function(ctx, elapsed)
        local sys = h.getSystems()
        if not ctx.data.enteredW1 then
          ctx.data.enteredW1 = true
          h.teleportPlayer(-1552.0, 993.0, 23.8, 0.0, false)
          return "wait", "approaching_warmup1"
        end
        if not ctx.data.checkedWeakKingGrace then
          local wk = sys.cast:GetFirstAlivePuppetByRoleInt(0)
          local reb = sys.cast:GetFirstAlivePuppetByRoleInt(1)
          local en = sys.cast:GetFirstAlivePuppetByRoleInt(4)
          if not wk or not reb or not en then
            return "wait", "waiting_warmup1_cast_attach"
          end
          -- Assert stage did not skip while pending/alive
          h.addCheck(ctx, "gp1_warmup1_no_instant_skip", sys.state:GetStageInt() == 1, "stage=" .. tostring(sys.state:GetStageInt()))
          local wkAtt = h.getNpcAttitude(wk)
          local rebAtt = h.getNpcAttitude(reb)
          local enAtt = h.getNpcAttitude(en)
          h.addCheck(ctx, "gp1_warmup1_attitudes",
            string.find(wkAtt, "Friendly", 1, true) ~= nil
            and string.find(rebAtt, "Friendly", 1, true) ~= nil
            and string.find(enAtt, "Hostile", 1, true) ~= nil,
            string.format("wk=%s reb=%s enemy=%s", wkAtt, rebAtt, enAtt))
          local hasGrace = sys.cast:HasRoleGodMode(0) == true
          local wkHp = tonumber(sys.cast:GetRoleMaxHealth(0)) or -1.0
          local rebHp = tonumber(sys.cast:GetRoleMaxHealth(1)) or -1.0
          h.addCheck(ctx, "gp1_weakking_grace_active_early", hasGrace, "godMode=" .. tostring(hasGrace))
          h.addCheck(ctx, "gp1_weakking_scaled_max_hp", wkHp > 0.0 and (rebHp <= 0.0 or wkHp < rebHp), string.format("wkMaxHp=%.1f rebMaxHp=%.1f", wkHp, rebHp))
          ctx.data.checkedWeakKingGrace = true
          ctx.data.graceCheckedAt = elapsed
          return "wait", "waiting_weakking_grace_expire"
        end
        if not ctx.data.checkedGraceEnd then
          if (elapsed - ctx.data.graceCheckedAt) < 1.8 then
            return "wait", "waiting_1_8s_for_grace_end"
          end
          local stillGrace = sys.cast:HasRoleGodMode(0) == true
          h.addCheck(ctx, "gp1_weakking_grace_cleared_after_1_5s", not stillGrace, "godMode=" .. tostring(stillGrace))
          ctx.data.checkedGraceEnd = true
          killAllAliveByRole(sys, h, 4)
          return "wait", "clearing_warmup1_enemies"
        end
        if sys.cast:GetActiveEnemyCount() > 0 then
          killAllAliveByRole(sys, h, 4)
          return "wait", "killing_remaining_warmup1_enemies"
        end
        if sys.state:GetStageInt() == 2 and sys.state:GetWarmupCount() == 1 then
          h.addCheck(ctx, "gp1_warmup1_cleared_to_stage2", true, "stage=2 warmups=1")
          return "done"
        end
        return "wait", "waiting_stage2"
      end
    },
    {
      name = "gp1_warmup2_spatial_and_combat",
      timeout = 28.0,
      abortOnTimeout = true,
      run = function(ctx, elapsed)
        local sys = h.getSystems()
        if not ctx.data.outerW2 then
          ctx.data.outerW2 = true
          h.teleportPlayer(-1185.0, 2666.0, 7.16, 0.0, false)
          return "wait", "approaching_warmup2_outer"
        end
        if not ctx.data.innerW2 then
          if sys.cast:IsTeleportSettling() or elapsed < 1.5 then
            return "wait", "settling_warmup2_outer"
          end
          ctx.data.innerW2 = true
          h.teleportPlayer(-1134.0, 2662.0, 7.16, -78.0, false)
          return "wait", "entering_warmup2_anchor"
        end
        if not ctx.data.w2Spawned then
          if sys.state:GetStageInt() == 3 and sys.state:GetWarmupCount() == 2 then
            ctx.data.w2Spawned = true
          elseif sys.cast:GetFirstAlivePuppetByRoleInt(4) == nil then
            return "wait", "waiting_warmup2_enemies"
          else
            ctx.data.w2Spawned = true
            killAllAliveByRole(sys, h, 4)
            return "wait", "killing_warmup2_enemies"
          end
        end
        if sys.cast:GetActiveEnemyCount() > 0 then
          killAllAliveByRole(sys, h, 4)
          return "wait", "killing_remaining_warmup2_enemies"
        end
        if sys.state:GetStageInt() == 3 and sys.state:GetWarmupCount() == 2 then
          local smsOk, smsSt = h.checkJournalEntryState("contacts/edgerunners2078_lucy/conv_lucy_step1/msg_lucy_wait1", "gameJournalPhoneMessage", "Active")
          h.addCheck(ctx, "gp1_warmup2_cleared_to_stage3", true, "stage=3 warmups=2")
          h.addCheck(ctx, "gp1_lucy_wait1_sms_active", smsOk, "sms=" .. tostring(smsSt))
          return "done"
        end
        return "wait", "waiting_stage3"
      end
    },
    {
      name = "gp1_real_timesystem_wait1_and_sendinput_disagree",
      timeout = 28.0,
      abortOnTimeout = true,
      run = function(ctx, elapsed)
        local sys = h.getSystems()
        if not ctx.data.advPartial then
          ctx.data.advPartial = true
          h.advanceGameTime(600)
          ctx.data.partialAt = elapsed
          return "wait", "checking_non_expiry_after_600s"
        end
        if not ctx.data.checkedPartial then
          if (elapsed - ctx.data.partialAt) < 1.0 then
            return "wait", "ticking_after_600s"
          end
          local stillWaiting = (sys.state:GetWaitActive() == 1 and sys.encounter:GetActiveDialogHubId() == 0)
          h.addCheck(ctx, "gp1_wait1_not_expired_at_600s", stillWaiting, "wait=" .. tostring(sys.state:GetWaitActive()) .. " rem=" .. tostring(sys.state:GetWaitRemainingSeconds()))
          ctx.data.checkedPartial = true
          h.advanceGameTime(1300)
          return "wait", "advancing_1300s_to_expire_wait1"
        end
        return h.confirmDialogViaInput(ctx, 207801, 1, "gp1_lucy_wait1_disagree_sendinput")
      end
    },
    {
      name = "gp1_verify_lucy_despawn_and_vik_wakeup",
      timeout = 18.0,
      abortOnTimeout = true,
      run = function(ctx, elapsed)
        local sys = h.getSystems()
        if elapsed < 3.5 then return "wait", "waiting_real_2_6s_vik_wakeup" end
        if sys.state:IsKnockoutPending() or sys.cast:IsTeleportSettling() then
          return "wait", "settling_vik_wakeup"
        end
        local lucyAlive = sys.cast:GetFirstAlivePuppetByRoleInt(2) ~= nil
        local p = Game.GetPlayer()
        local pos = p and p:GetWorldPosition() or nil
        local zDelta = pos and math.abs(pos.z - 11.65) or 999.0
        h.addCheck(ctx, "gp1_lucy_despawned_after_choice", not lucyAlive, "lucyAlive=" .. tostring(lucyAlive))
        h.addCheck(ctx, "gp1_vik_wakeup_indoor_z", zDelta < 2.0 and sys.state:GetStageInt() == 10, string.format("z=%.2f stage=%d", pos and pos.z or -1, sys.state:GetStageInt()))
        return "done"
      end
    },
    h.makeScreenshotStep("gp1_vik_wakeup")
  }
end

local function buildGp2Act2SmsPrepAttitudesAndSafezone(h)
  return {
    {
      name = "gp2_sms_wait1_feedback_and_ignore",
      timeout = 15.0,
      abortOnTimeout = true,
      run = function(ctx)
        local sys = h.getSystems()
        sys.encounter:DebugSetTestKickoffBypass(false)
        sys.encounter:DebugResetRuntimeState()
        sys.state:Reset2078StoryFacts()
        sys.state:SetWarmupCount(2)
        sys.state:SetStageInt(3)
        sys.state:StartWaitClock(1, 1800)
        sys.feedback:SendLucySms("msg_lucy_wait1", true)

        -- Reply "wait" first -> stays Stage 3
        local okW, detW = h.triggerSmsReply("choice_lucy_wait",
          "contacts/edgerunners2078_lucy/conv_lucy_step1/msg_lucy_wait1",
          "contacts/edgerunners2078_lucy/conv_lucy_step1/ch_lucy_wait1/choice_lucy_wait")
        h.addCheck(ctx, "gp2_sms_wait1_stays_stage3", okW and sys.state:GetStageInt() == 3, detW .. " stage=" .. tostring(sys.state:GetStageInt()))

        -- Reply "ignore" -> Stage 4
        local okI, detI = h.triggerSmsReply("choice_lucy_ignore",
          "contacts/edgerunners2078_lucy/conv_lucy_step1/msg_lucy_wait1",
          "contacts/edgerunners2078_lucy/conv_lucy_step1/ch_lucy_wait1/choice_lucy_ignore")
        h.addCheck(ctx, "gp2_sms_ignore1_to_stage4", okI and sys.state:GetStageInt() == 4, detI .. " stage=" .. tostring(sys.state:GetStageInt()))
        return "done"
      end
    },
    {
      name = "gp2_allfoods_spatial_sendinput_and_combat",
      timeout = 28.0,
      abortOnTimeout = true,
      run = function(ctx, elapsed)
        local sys = h.getSystems()
        if not ctx.data.outerAf then
          ctx.data.outerAf = true
          h.teleportPlayer(-825.0, 2168.0, 52.85, 67.0, false)
          return "wait", "approaching_allfoods_outer"
        end
        if not ctx.data.innerAf then
          if sys.cast:IsTeleportSettling() or elapsed < 1.5 then return "wait", "settling_af_outer" end
          ctx.data.innerAf = true
          h.teleportPlayer(-760.0, 2168.0, 52.85, 67.0, false)
          return "wait", "entering_allfoods_anchor"
        end
        if not ctx.data.checkedNeutral then
          local royce = sys.cast:GetFirstAlivePuppetByRoleInt(5)
          local guard = sys.cast:GetFirstAlivePuppetByRoleInt(6)
          if not royce or not guard then return "wait", "waiting_allfoods_cast" end
          local rAtt = h.getNpcAttitude(royce)
          local gAtt = h.getNpcAttitude(guard)
          h.addCheck(ctx, "gp2_allfoods_neutral_on_spawn",
            string.find(rAtt, "Neutral", 1, true) ~= nil and string.find(gAtt, "Neutral", 1, true) ~= nil,
            string.format("royce=%s guard=%s", rAtt, gAtt))
          ctx.data.checkedNeutral = true
        end
        if not ctx.data.hubConfirmed then
          local res, det = h.confirmDialogViaInput(ctx, 207803, 0, "gp2_allfoods_grab_sendinput")
          if res ~= "done" then return res, det end
          ctx.data.hubConfirmed = true
          return "wait", "checking_allfoods_hostile"
        end
        if not ctx.data.checkedHostile then
          local royce = sys.cast:GetFirstAlivePuppetByRoleInt(5)
          if royce then
            local rAtt = h.getNpcAttitude(royce)
            h.addCheck(ctx, "gp2_allfoods_hostile_after_grab", string.find(rAtt, "Hostile", 1, true) ~= nil, "royce=" .. rAtt)
          end
          ctx.data.checkedHostile = true
          killAllAliveByRole(sys, h, 5)
          killAllAliveByRole(sys, h, 6)
          return "wait", "killing_allfoods"
        end
        if sys.cast:GetFirstAlivePuppetByRoleInt(5) or sys.cast:GetFirstAlivePuppetByRoleInt(6) then
          killAllAliveByRole(sys, h, 5)
          killAllAliveByRole(sys, h, 6)
          return "wait", "killing_remaining_allfoods"
        end
        if sys.state:HasFlathead() and sys.state:GetAllFoodsResolved() == 1 then
          local jOk, jSt = h.checkJournalEntryState("quests/side_quest/edgerunners_2078/phase_step1/04a_allfoods_flathead", "gameJournalQuestObjective", "Succeeded")
          h.addCheck(ctx, "gp2_allfoods_flathead_earned", jOk, "flathead=1 af=1 obj=" .. tostring(jSt))
          return "done"
        end
        return "wait", "waiting_allfoods_complete"
      end
    },
    {
      name = "gp2_meredith_spatial_ambush_and_combat",
      timeout = 28.0,
      abortOnTimeout = true,
      run = function(ctx, elapsed)
        local sys = h.getSystems()
        if not ctx.data.outerMer then
          ctx.data.outerMer = true
          h.teleportPlayer(-990.0, 2180.0, 53.0, 180.0, false)
          return "wait", "meredith_outer"
        end
        if not ctx.data.midMer then
          if sys.cast:IsTeleportSettling() or elapsed < 1.2 then return "wait", "settling_mer_outer" end
          ctx.data.midMer = true
          h.teleportPlayer(-952.0, 2180.0, 53.0, 180.0, false)
          return "wait", "meredith_spawn_ring"
        end
        if not ctx.data.checkedMerNeutral then
          local mer = sys.cast:GetFirstAlivePuppetByRoleInt(7)
          if not mer then return "wait", "waiting_meredith_attach" end
          local mAtt = h.getNpcAttitude(mer)
          local smsOk, smsSt = h.checkJournalEntryState("contacts/edgerunners2078_meredith/conv_meredith_step2/msg_meredith_meet", "gameJournalPhoneMessage", "Active")
          h.addCheck(ctx, "gp2_meredith_neutral_and_sms", string.find(mAtt, "Neutral", 1, true) ~= nil and smsOk, string.format("att=%s sms=%s", mAtt, tostring(smsSt)))
          ctx.data.checkedMerNeutral = true
          -- Step inside <=18m spatial ambush ring
          h.teleportPlayer(-928.0, 2180.0, 53.0, 180.0, false)
          return "wait", "stepping_into_meredith_ambush"
        end
        if not ctx.data.checkedMerHostile then
          if sys.state:GetMeredithAmbushed() < 1 then return "wait", "waiting_meredith_ambush" end
          local mer = sys.cast:GetFirstAlivePuppetByRoleInt(7)
          if mer then
            local mAtt = h.getNpcAttitude(mer)
            h.addCheck(ctx, "gp2_meredith_hostile_on_ambush", string.find(mAtt, "Hostile", 1, true) ~= nil, "att=" .. mAtt)
          end
          ctx.data.checkedMerHostile = true
          killAllAliveByRole(sys, h, 7)
          killAllAliveByRole(sys, h, 8)
          return "wait", "killing_meredith_squad"
        end
        if sys.cast:GetFirstAlivePuppetByRoleInt(7) or sys.cast:GetFirstAlivePuppetByRoleInt(8) then
          killAllAliveByRole(sys, h, 7)
          killAllAliveByRole(sys, h, 8)
          return "wait", "killing_remaining_meredith"
        end
        if sys.state:GetMeredithAmbushed() == 2 then
          local jOk, jSt = h.checkJournalEntryState("quests/side_quest/edgerunners_2078/phase_step1/04b_optional_meredith", "gameJournalQuestObjective", "Succeeded")
          h.addCheck(ctx, "gp2_meredith_defeated", jOk, "mer=2 obj=" .. tostring(jSt))
          return "done"
        end
        return "wait", "waiting_meredith_done"
      end
    },
    {
      name = "gp2_judy_safezone_sendinput_and_retreat",
      timeout = 28.0,
      abortOnTimeout = true,
      run = function(ctx, elapsed)
        local sys = h.getSystems()
        if not ctx.data.outerJudy then
          ctx.data.outerJudy = true
          h.teleportPlayer(-855.0, 1859.91, 43.12, 90.0, false)
          return "wait", "judy_outer"
        end
        if not ctx.data.innerJudy then
          if sys.cast:IsTeleportSettling() or elapsed < 1.2 then return "wait", "settling_judy_outer" end
          ctx.data.innerJudy = true
          h.teleportPlayer(-895.13, 1859.91, 43.12, 90.0, true)
          return "wait", "entering_judy_apartment"
        end
        if sys.cast:IsTeleportSettling() then
          return "wait", "settling_judy_indoor"
        end
        if not ctx.data.checkedJudySpawn then
          local judy = sys.cast:GetFirstAlivePuppetByRoleInt(9)
          if not judy or not sys.encounter:IsSafeZoneBypassActive() then
            return "wait", "waiting_judy_and_safezone"
          end
          local jAtt = h.getNpcAttitude(judy)
          local smsOk, smsSt = h.checkJournalEntryState("contacts/edgerunners2078_judy/conv_judy_step2/msg_judy_warn", "gameJournalPhoneMessage", "Active")
          local szOk, szDet = h.checkSafeZoneWeaponUnlocked()
          h.addCheck(ctx, "gp2_judy_neutral_sms_and_safezone", string.find(jAtt, "Neutral", 1, true) ~= nil and smsOk and szOk, string.format("att=%s sms=%s %s", jAtt, tostring(smsSt), szDet))
          ctx.data.checkedJudySpawn = true
        end
        if not ctx.data.refusedJudy then
          if sys.encounter:GetPendingDialogHubId() == 207805 and not ctx.data.nudgedJudy then
            ctx.data.nudgedJudy = true
            -- Step 2m into open doorway so any vanilla apartment prop prompt clears naturally
            h.teleportPlayer(-893.0, 1861.0, 43.12, 180.0, false)
            return "wait", "clearing_apartment_prop_prompt"
          end
          local res, det = h.confirmDialogViaInput(ctx, 207805, 1, "gp2_judy_refuse_sendinput")
          if res ~= "done" then return res, det end
          ctx.data.refusedJudy = true
          return "wait", "checking_judy_hostile"
        end
        if not ctx.data.retreatedJudy then
          local judy = sys.cast:GetFirstAlivePuppetByRoleInt(9)
          if judy then
            local jAtt = h.getNpcAttitude(judy)
            h.addCheck(ctx, "gp2_judy_hostile_after_refuse", string.find(jAtt, "Hostile", 1, true) ~= nil, "att=" .. jAtt)
          end
          ctx.data.retreatedJudy = true
          h.teleportPlayer(-860.0, 1859.91, 43.12, 0.0, false)
          return "wait", "retreating_from_judy"
        end
        if sys.state:GetJudyWarned() == 3 and not sys.encounter:IsSafeZoneBypassActive() and sys.cast:GetFirstAlivePuppetByRoleInt(9) == nil then
          h.addCheck(ctx, "gp2_judy_retreat_deaggro", true, "judy=3 szBypass=false despawned=true")
          return "done"
        end
        return "wait", "waiting_judy_retreat_clear"
      end
    },
    {
      name = "gp2_konpeki_approach_and_wait2_sms",
      timeout = 24.0,
      abortOnTimeout = true,
      run = function(ctx, elapsed)
        local sys = h.getSystems()
        if not ctx.data.outerK then
          ctx.data.outerK = true
          h.teleportPlayer(-2345.0, 1696.0, 18.4, -62.0, false)
          return "wait", "konpeki_outer"
        end
        if not ctx.data.innerK then
          if sys.cast:IsTeleportSettling() or elapsed < 1.5 then return "wait", "settling_konpeki_outer" end
          ctx.data.innerK = true
          -- Inside <=52m EncounterTriggerRadius, outside >12m KonpekiEntrancePosition door auto-ignore
          h.teleportPlayer(-2312.0, 1696.0, 18.4, -62.0, false)
          return "wait", "entering_konpeki_approach"
        end
        if sys.state:GetStageInt() == 5 and sys.encounter:GetActiveDialogHubId() == 207807 and not ctx.data.testedSms2 then
          ctx.data.testedSms2 = true
          local okW2, detW2 = h.triggerSmsReply("choice_lucy_wait2_wait",
            "contacts/edgerunners2078_lucy/conv_lucy_step1/msg_lucy_wait2",
            "contacts/edgerunners2078_lucy/conv_lucy_step1/ch_lucy_wait2/choice_lucy_wait2_wait")
          h.addCheck(ctx, "gp2_sms_wait2_clears_hub207807", okW2 and sys.encounter:GetActiveDialogHubId() == 0 and sys.state:GetStageInt() == 5, detW2 .. " hub=" .. tostring(sys.encounter:GetActiveDialogHubId()))

          local okI2, detI2 = h.triggerSmsReply("choice_lucy_wait2_ignore",
            "contacts/edgerunners2078_lucy/conv_lucy_step1/msg_lucy_wait2",
            "contacts/edgerunners2078_lucy/conv_lucy_step1/ch_lucy_wait2/choice_lucy_wait2_ignore")
          h.addCheck(ctx, "gp2_sms_ignore2_to_stage6", okI2 and sys.state:GetStageInt() == 6, detI2 .. " stage=" .. tostring(sys.state:GetStageInt()))
          return "done"
        end
        return "wait", "waiting_stage5_and_hub207807"
      end
    },
    h.makeScreenshotStep("gp2_konpeki_ready")
  }
end

local function buildGp3Act3KonpekiHeistRealTriggers(h)
  return {
    {
      name = "gp3_waterfront_arrival_and_enter_lobby",
      timeout = 28.0,
      abortOnTimeout = true,
      run = function(ctx, elapsed)
        local sys = h.getSystems()
        if not ctx.data.init then
          ctx.data.init = true
          sys.encounter:DebugSetTestKickoffBypass(false)
          sys.encounter:DebugResetRuntimeState()
          sys.state:Reset2078StoryFacts()
          sys.state:SetKingDead(false)
          sys.state:SetHasFlathead(true)
          sys.state:SetStageInt(6)
          h.teleportPlayer(-2278.0, 1696.0, 18.4, 45.0, false)
          return "wait", "arriving_konpeki_waterfront"
        end
        if sys.cast:IsTeleportSettling() then
          return "wait", "settling_waterfront"
        end
        return h.confirmDialogViaInput(ctx, 207809, 0, "gp3_enter_konpeki_sendinput")
      end
    },
    {
      name = "gp3_verify_lobby_emp_flathead_and_safezone",
      timeout = 24.0,
      abortOnTimeout = true,
      run = function(ctx, elapsed)
        local sys = h.getSystems()
        if sys.cast:IsTeleportSettling() or elapsed < 1.5 then
          return "wait", "settling_konpeki_lobby"
        end
        local fh = sys.cast:GetFirstPuppetByRoleInt(12)
        local fhSilentCnt = tonumber(sys.cast:GetSilentKillCountByRoleInt(12)) or 0
        local wk = sys.cast:GetFirstAlivePuppetByRoleInt(0)
        local guard = sys.cast:GetFirstAlivePuppetByRoleInt(13)
        local fhReady = (fh ~= nil) or (fhSilentCnt >= 1)
        if not fhReady or not wk or not guard then
          return "wait", string.format("waiting_lobby_cast_attach(fh=%s,sk=%d,wk=%s,g=%s)", tostring(fh ~= nil), fhSilentCnt, tostring(wk ~= nil), tostring(guard ~= nil))
        end
        local fhDead = (fh ~= nil and fh:IsDead() == true) or (fhSilentCnt >= 1)
        local wkAtt = h.getNpcAttitude(wk)
        local gAtt = h.getNpcAttitude(guard)
        local szOk, szDet = h.checkSafeZoneWeaponUnlocked()
        local floorDelta = sys.cast:ProbeIndoorFloorDelta(-2249.72, 1708.18, 18.43)
        h.addCheck(ctx, "gp3_lobby_branch2_and_floor", sys.state:GetStageInt() == 7 and sys.state:GetKonpekiBranch() == 2 and floorDelta >= 0.0 and floorDelta < 1.0, string.format("stage=%d branch=%d floorDelta=%.3f", sys.state:GetStageInt(), sys.state:GetKonpekiBranch(), floorDelta))
        h.addCheck(ctx, "gp3_lobby_flathead_emp_dead", fhDead, "flatheadIsDead=" .. tostring(fhDead))
        h.addCheck(ctx, "gp3_lobby_attitudes_and_safezone", string.find(wkAtt, "Friendly", 1, true) ~= nil and string.find(gAtt, "Hostile", 1, true) ~= nil and szOk, string.format("wk=%s guard=%s %s", wkAtt, gAtt, szDet))
        return "done"
      end
    },
    h.makeScreenshotStep("gp3_lobby"),
    {
      name = "gp3_lobby_lift_to_penthouse_and_murder_beats",
      timeout = 40.0,
      abortOnTimeout = true,
      run = function(ctx, elapsed)
        local sys = h.getSystems()
        if not ctx.data.atLift then
          ctx.data.atLift = true
          h.teleportPlayer(-2228.35, 1769.23, 20.0, 45.0, true)
          return "wait", "moving_to_lobby_lift"
        end
        if not ctx.data.liftConfirmed then
          if sys.cast:IsTeleportSettling() then return "wait", "settling_lift" end
          local res, det = h.confirmDialogViaInput(ctx, 207810, 0, "gp3_lobby_lift_sendinput")
          if res ~= "done" then return res, det end
          ctx.data.liftConfirmed = true
          return "wait", "riding_lift_to_z308"
        end
        if sys.cast:IsTeleportSettling() then
          return "wait", "settling_penthouse_z308"
        end
        if not ctx.data.checkedPenthouse then
          local hanako = sys.cast:GetFirstAlivePuppetByRoleInt(11)
          local yori = sys.cast:GetFirstAlivePuppetByRoleInt(10)
          if not hanako or not yori then return "wait", "waiting_penthouse_cast" end
          local hAtt = h.getNpcAttitude(hanako)
          local yAtt = h.getNpcAttitude(yori)
          local floorDelta = sys.cast:ProbeIndoorFloorDelta(-2214.47, 1757.85, 307.61)
          h.addCheck(ctx, "gp3_penthouse_floor_and_attitudes",
            floorDelta >= 0.0 and floorDelta < 0.5
            and string.find(hAtt, "Neutral", 1, true) ~= nil
            and string.find(yAtt, "Neutral", 1, true) ~= nil,
            string.format("floorDelta=%.3f hanako=%s yori=%s", floorDelta, hAtt, yAtt))
          ctx.data.checkedPenthouse = true
        end
        if not ctx.data.safeConfirmed then
          local res, det = h.confirmDialogViaInput(ctx, 207811, 0, "gp3_penthouse_hide_sendinput")
          if res ~= "done" then return res, det end
          ctx.data.safeConfirmed = true
          return "wait", "watching_3_beat_murder_setpiece"
        end
        if sys.state:GetHanakoMurderSeen() == 1 and sys.state:HasNetrunnerBailed() and sys.encounter:GetActiveDialogHubId() == 207812 then
          local hanako = sys.cast:GetFirstPuppetByRoleInt(11)
          local hanakoDead = (hanako ~= nil and hanako:IsDead() == true)
          local yoriGone = (sys.cast:GetFirstAlivePuppetByRoleInt(10) == nil)
          h.addCheck(ctx, "gp3_penthouse_3beat_complete", hanakoDead and yoriGone, string.format("hanakoDead=%s yoriGone=%s hub=207812", tostring(hanakoDead), tostring(yoriGone)))
          return "done"
        end
        return "wait", "waiting_3beat_delaycallbacks"
      end
    },
    h.makeScreenshotStep("gp3_penthouse"),
    {
      name = "gp3_hard_escape_and_natural_waterfront_exit",
      timeout = 28.0,
      abortOnTimeout = true,
      run = function(ctx, elapsed)
        local sys = h.getSystems()
        if not ctx.data.escConfirmed then
          local res, det = h.confirmDialogViaInput(ctx, 207812, 0, "gp3_escape_lift_sendinput")
          if res ~= "done" then return res, det end
          ctx.data.escConfirmed = true
          return "wait", "entering_escape_gauntlet"
        end
        if sys.cast:IsTeleportSettling() then
          return "wait", "settling_escape_lobby"
        end
        if not ctx.data.movedExit then
          if sys.cast:GetFirstAlivePuppetByRoleInt(13) == nil and sys.cast:GetFirstAlivePuppetByRoleInt(14) == nil then
            return "wait", "waiting_escape_enemies"
          end
          local en = sys.cast:GetFirstAlivePuppetByRoleInt(14) or sys.cast:GetFirstAlivePuppetByRoleInt(13)
          local eAtt = h.getNpcAttitude(en)
          h.addCheck(ctx, "gp3_escape_arasaka_hostile", string.find(eAtt, "Hostile", 1, true) ~= nil, "att=" .. eAtt)
          ctx.data.movedExit = true
          h.teleportPlayer(-2287.89, 1690.35, 18.34, 225.0, false)
          return "wait", "reaching_waterfront_exit"
        end
        if sys.state:GetStageInt() == 11 and sys.state:HasKonpekiEscaped() and not sys.state:IsKonpekiAlarmActive() then
          h.addCheck(ctx, "gp3_natural_escape_complete", true, "stage=11 escaped=1 alarm=0")
          return "done"
        end
        return "wait", "waiting_escape_complete"
      end
    },
    h.makeScreenshotStep("gp3_escape")
  }
end

local function buildGp4Act4MotelCombatTimeAndKiwi(h)
  return {
    {
      name = "gp4_room204_spatial_rebecca_and_takemura_combat",
      timeout = 36.0,
      abortOnTimeout = true,
      run = function(ctx, elapsed)
        local sys = h.getSystems()
        if not ctx.data.outerR204 then
          ctx.data.outerR204 = true
          sys.encounter:DebugSetTestKickoffBypass(false)
          sys.encounter:DebugResetRuntimeState()
          sys.state:Reset2078StoryFacts()
          local qs = Game.GetQuestsSystem()
          if qs then
            qs:SetFact(CName.new("edgerunners_kiwi_dead"), 0)
            qs:SetFact(CName.new("edgerunners_kiwi_tracker_accepted"), 1)
          end
          sys.state:SetStageInt(11)
          h.teleportPlayer(-1160.0, 1327.25, 28.0, 0.0, false)
          return "wait", "outside_room204"
        end
        if not ctx.data.innerR204 then
          if sys.cast:IsTeleportSettling() or elapsed < 1.2 then return "wait", "settling_outside_room204" end
          ctx.data.innerR204 = true
          h.teleportPlayer(-1129.58, 1327.25, 28.0, 0.0, true)
          return "wait", "entering_room204"
        end
        if sys.cast:IsTeleportSettling() then return "wait", "settling_room204" end
        if not ctx.data.checkedRebNeutral then
          local reb = sys.cast:GetFirstAlivePuppetByRoleInt(1)
          if not reb or not sys.encounter:IsSafeZoneBypassActive() then return "wait", "waiting_rebecca_and_sz" end
          local rAtt = h.getNpcAttitude(reb)
          local szOk, szDet = h.checkSafeZoneWeaponUnlocked()
          h.addCheck(ctx, "gp4_room204_rebecca_neutral_and_sz", string.find(rAtt, "Neutral", 1, true) ~= nil and szOk, string.format("att=%s %s", rAtt, szDet))
          ctx.data.checkedRebNeutral = true
        end
        if not ctx.data.teasedReb then
          local res, det = h.confirmDialogViaInput(ctx, 207814, 0, "gp4_rebecca_tease_sendinput")
          if res ~= "done" then return res, det end
          ctx.data.teasedReb = true
          return "wait", "rebecca_turning_hostile"
        end
        if not ctx.data.killedReb then
          local reb = sys.cast:GetFirstAlivePuppetByRoleInt(1)
          if not reb then return "wait", "waiting_rebecca_ref" end
          local rAtt = h.getNpcAttitude(reb)
          h.addCheck(ctx, "gp4_rebecca_hostile_after_tease", string.find(rAtt, "Hostile", 1, true) ~= nil, "att=" .. rAtt)
          h.killNpcByPlayer(reb)
          ctx.data.killedReb = true
          return "wait", "waiting_rebecca_ondeath"
        end
        if not ctx.data.bracedTakemura then
          if not (sys.state:IsRebeccaKilled() and sys.state:HasTakemuraKnocked()) then
            return "wait", "waiting_takemura_knock"
          end
          if not ctx.data.checkedDeadmeatSms then
            local smsOk, smsSt = h.checkJournalEntryState("contacts/edgerunners2078_lucy/conv_lucy_step1/msg_lucy_motel_deadmeat", "gameJournalPhoneMessage", "Active")
            h.addCheck(ctx, "gp4_rebecca_ondeath_and_sms", smsOk, "rebeccaKilled=1 knock=1 sms=" .. tostring(smsSt))
            ctx.data.checkedDeadmeatSms = true
          end
          local res, det = h.confirmDialogViaInput(ctx, 207815, 1, "gp4_takemura_brace_sendinput")
          if res ~= "done" then return res, det end
          ctx.data.bracedTakemura = true
          return "wait", "spawning_takemura_boss"
        end
        local tak = sys.cast:GetFirstAlivePuppetByRoleInt(15)
        if not tak then
          return "wait", "waiting_takemura_attach"
        end
        -- Pending-spawn guard prevented instant skip!
        local tAtt = h.getNpcAttitude(tak)
        h.addCheck(ctx, "gp4_takemura_spawned_hostile_no_skip", sys.state:GetStageInt() == 12 and string.find(tAtt, "Hostile", 1, true) ~= nil, "stage=12 att=" .. tAtt)
        return "done"
      end
    },
    h.makeScreenshotStep("gp4_room204_takemura"),
    {
      name = "gp4_kill_takemura_corridor_trap_and_real_wait",
      timeout = 28.0,
      abortOnTimeout = true,
      run = function(ctx, elapsed)
        local sys = h.getSystems()
        if not ctx.data.killedTak then
          killAllAliveByRole(sys, h, 15)
          ctx.data.killedTak = true
          return "wait", "waiting_takemura_ondeath"
        end
        if not ctx.data.inWaitStage then
          if not (sys.state:IsTakemuraDefeated() and sys.state:GetStageInt() == 13 and sys.state:GetWaitActive() == 3) then
            return "wait", "waiting_stage13_wait3"
          end
          h.addCheck(ctx, "gp4_takemura_ondeath_to_stage13", true, "takemuraDefeated=1 stage=13 wait=3")
          ctx.data.inWaitStage = true
          -- Suppress lethal kill ONLY for non-terminal corridor trap probe
          sys.feedback:DebugSetSuppressLethalKillForTest(true)
          h.teleportPlayer(-1127.81, 1320.02, 27.73, 85.0, false)
          return "wait", "probing_corridor_camera_trap"
        end
        if not ctx.data.probedCorridor then
          if sys.state:GetFlatlineReason() ~= 2 then
            return "wait", "waiting_natural_corridor_flatline2"
          end
          h.addCheck(ctx, "gp4_corridor_camera_trap_natural", true, "flatline_reason=2")
          ctx.data.probedCorridor = true
          sys.state:SetFlatlineReason(0)
          h.teleportPlayer(-1129.58, 1327.25, 28.0, 0.0, true)
          return "wait", "returning_inside_room204"
        end
        if sys.cast:IsTeleportSettling() then return "wait", "settling_room204_return" end
        if not ctx.data.advPartial3 then
          ctx.data.advPartial3 = true
          h.advanceGameTime(600)
          ctx.data.partial3At = elapsed
          return "wait", "checking_wait3_non_expiry"
        end
        if not ctx.data.advExpire3 then
          if (elapsed - ctx.data.partial3At) < 1.0 then return "wait", "ticking_wait3_600s" end
          h.addCheck(ctx, "gp4_wait3_not_expired_at_600s", sys.state:GetStageInt() == 13, "stage=" .. tostring(sys.state:GetStageInt()))
          ctx.data.advExpire3 = true
          h.advanceGameTime(1300)
          return "wait", "expiring_wait3_via_timesystem"
        end
        if sys.state:GetStageInt() == 14 and sys.state:IsMotelWaitDone() then
          local smsOk, smsSt = h.checkJournalEntryState("contacts/edgerunners2078_lucy/conv_lucy_step1/msg_lucy_motel_unhinged", "gameJournalPhoneMessage", "Active")
          h.addCheck(ctx, "gp4_motel_wait_done_to_stage14", smsOk, "stage=14 sms=" .. tostring(smsSt))
          return "done"
        end
        return "wait", "waiting_stage14"
      end
    },
    {
      name = "gp4_crossmap_1_7km_to_kiwi_pier",
      timeout = 28.0,
      abortOnTimeout = true,
      run = function(ctx, elapsed)
        local sys = h.getSystems()
        if not ctx.data.outerPier then
          ctx.data.outerPier = true
          -- 1.7km cross-map outdoor teleport (>150m triggers outdoor settle + simAdvancingTicks reset)
          h.teleportPlayer(-1665.0, 2960.0, 7.5, 90.0, false)
          return "wait", "crossmap_teleport_to_north_pier"
        end
        if not ctx.data.innerPier then
          if sys.cast:IsTeleportSettling() or not h.isGameplayFullyReady() then
            return "wait", "settling_1_7km_outdoor_streaming"
          end
          ctx.data.innerPier = true
          h.teleportPlayer(-1625.0, 2960.0, 7.5, 90.0, false)
          return "wait", "approaching_kiwi_pier"
        end
        local kiwi = sys.cast:GetFirstAlivePuppetByRoleInt(3)
        if not kiwi or sys.encounter:GetActiveDialogHubId() ~= 207816 then
          return "wait", "waiting_kiwi_spawn_and_hub207816"
        end
        local kAtt = h.getNpcAttitude(kiwi)
        local rev = sys.state:IsMysteriousStrangerRevoked() and (not sys.state:HasMysteriousStrangerFrom2076())
        h.addCheck(ctx, "gp4_kiwi_spawn_neutral_and_revoked", string.find(kAtt, "Neutral", 1, true) ~= nil and rev, string.format("att=%s revoked=%s", kAtt, tostring(rev)))
        return "done"
      end
    },
    h.makeScreenshotStep("gp4_kiwi_finale"),
    {
      name = "gp4_kiwi_bump_immunity_attack_and_leave",
      timeout = 24.0,
      abortOnTimeout = true,
      run = function(ctx, elapsed)
        local sys = h.getSystems()
        if not ctx.data.bumped then
          local kiwi = sys.cast:GetFirstAlivePuppetByRoleInt(3)
          if not kiwi then return "fail", "kiwi_missing" end
          h.damageNpcHealthPct(kiwi, 1.0)
          ctx.data.bumped = true
          ctx.data.bumpAt = elapsed
          return "wait", "testing_kiwi_1pct_bump_immunity"
        end
        if not ctx.data.checkedBump then
          if (elapsed - ctx.data.bumpAt) < 1.2 then return "wait", "ticking_after_1pct_bump" end
          h.addCheck(ctx, "gp4_kiwi_1pct_bump_no_false_burnout", sys.state:GetFlatlineReason() == 0, "flatline_reason=" .. tostring(sys.state:GetFlatlineReason()))
          ctx.data.checkedBump = true
          local kiwi = sys.cast:GetFirstAlivePuppetByRoleInt(3)
          if kiwi then
            h.hitNpcByPlayer(kiwi)
          end
          return "wait", "testing_kiwi_player_hit_burnout"
        end
        if not ctx.data.checkedAttack then
          if sys.state:GetFlatlineReason() ~= 3 then
            return "wait", "waiting_kiwi_burnout_reason3"
          end
          h.addCheck(ctx, "gp4_kiwi_20pct_damage_triggers_burnout3", true, "flatline_reason=3")
          sys.state:SetFlatlineReason(0)
          sys.feedback:DebugSetSuppressLethalKillForTest(false)
          ctx.data.checkedAttack = true
        end
        local res, det = h.confirmDialogViaInput(ctx, 207816, 0, "gp4_kiwi_leave_sendinput")
        if res ~= "done" then return res, det end
        local jOk, jSt = h.checkJournalEntryState("quests/side_quest/edgerunners_2078/phase_step1/15_quest_complete", "gameJournalQuestObjective", "Succeeded")
        h.addCheck(ctx, "gp4_quest_complete_stage15", sys.state:GetStageInt() == 15 and sys.state:IsKiwiVerdictDone() and jOk, string.format("stage=%d done=%s obj=%s", sys.state:GetStageInt(), tostring(sys.state:IsKiwiVerdictDone()), tostring(jSt)))
        return "done"
      end
    }
  }
end

local function buildGp5EdgeCasesWeakkingPrecombatAndReload(h)
  return {
    {
      name = "gp5_weakking_real_combat_mortality",
      timeout = 24.0,
      abortOnTimeout = true,
      run = function(ctx, elapsed)
        local sys = h.getSystems()
        if not ctx.data.init then
          ctx.data.init = true
          sys.encounter:DebugSetTestKickoffBypass(false)
          sys.encounter:DebugResetRuntimeState()
          sys.state:Reset2078StoryFacts()
          h.setFreeRoamSceneTier1()
          sys.state:SetStageInt(1)
          h.teleportPlayer(-1552.0, 993.0, 23.8, 0.0, false)
          return "wait", "spawning_warmup1_for_weakking"
        end
        if not ctx.data.checkedEarlyGrace then
          local wk = sys.cast:GetFirstAlivePuppetByRoleInt(0)
          if not wk then return "wait", "waiting_weakking_attach" end
          local earlyGrace = sys.cast:HasRoleGodMode(0) == true
          h.addCheck(ctx, "gp5_weakking_early_grace_blocks_kill", earlyGrace, "godMode=" .. tostring(earlyGrace))
          ctx.data.checkedEarlyGrace = true
          ctx.data.wkAttachedAt = elapsed
          return "wait", "waiting_1_8s_for_mortality"
        end
        if not ctx.data.killedWk then
          if (elapsed - ctx.data.wkAttachedAt) < 1.8 then return "wait", "waiting_grace_expiry" end
          local wk = sys.cast:GetFirstAlivePuppetByRoleInt(0)
          if not wk then return "fail", "weakking_missing" end
          h.killNpcByPlayer(wk)
          ctx.data.killedWk = true
          return "wait", "waiting_king_dead_fact"
        end
        if sys.state:IsKingDead() then
          h.addCheck(ctx, "gp5_weakking_ondeath_sets_king_dead", true, "king_dead=1")
          return "done"
        end
        return "wait", "waiting_king_dead_fact"
      end
    },
    {
      name = "gp5_prechoice_combat_allfoods_judy_and_rebecca",
      timeout = 40.0,
      abortOnTimeout = true,
      run = function(ctx, elapsed)
        local sys = h.getSystems()
        -- (a) Pre-choice All Foods kill before touching Hub 207803
        if not ctx.data.afStart then
          ctx.data.afStart = true
          sys.encounter:DebugResetRuntimeState()
          sys.state:Reset2078StoryFacts()
          sys.state:SetStageInt(4)
          h.teleportPlayer(-760.0, 2168.0, 52.85, 67.0, false)
          return "wait", "spawning_allfoods_prechoice"
        end
        if not ctx.data.afCleared then
          if not ctx.data.afKilled then
            local royce = sys.cast:GetFirstAlivePuppetByRoleInt(5)
            local g = sys.cast:GetFirstAlivePuppetByRoleInt(6)
            if not royce or not g or sys.encounter:GetActiveDialogHubId() ~= 207803 then
              return "wait", "waiting_allfoods_and_hub207803"
            end
            killAllAliveByRole(sys, h, 5)
            killAllAliveByRole(sys, h, 6)
            ctx.data.afKilled = true
            return "wait", "resolving_prechoice_allfoods"
          end
          if sys.cast:GetFirstAlivePuppetByRoleInt(5) or sys.cast:GetFirstAlivePuppetByRoleInt(6) then
            killAllAliveByRole(sys, h, 5)
            killAllAliveByRole(sys, h, 6)
            return "wait", "killing_remaining_af"
          end
          if sys.state:HasFlathead() and sys.state:GetAllFoodsResolved() == 1 and sys.encounter:GetActiveDialogHubId() == 0 then
            h.addCheck(ctx, "gp5_prechoice_allfoods_kill_resolves", true, "flathead=1 af=1 hub=0")
            ctx.data.afCleared = true
            -- (b) Hostile Judy kill
            h.teleportPlayer(-895.13, 1859.91, 43.12, 90.0, true)
            return "wait", "moving_to_judy_for_kill"
          end
          return "wait", "waiting_prechoice_allfoods"
        end

        if not ctx.data.judyCleared then
          if sys.cast:IsTeleportSettling() then return "wait", "settling_judy" end
          if not ctx.data.judyRefused then
            local judy = sys.cast:GetFirstAlivePuppetByRoleInt(9)
            if not judy then return "wait", "waiting_judy_spawn" end
            local res, det = h.confirmDialogViaInput(ctx, 207805, 1, "gp5_judy_refuse_sendinput")
            if res ~= "done" then return res, det end
            ctx.data.judyRefused = true
            return "wait", "judy_now_hostile"
          end
          if not ctx.data.judyKilled then
            if sys.state:GetJudyWarned() ~= 2 then
              return "wait", "waiting_judy_warned_2"
            end
            local judy = sys.cast:GetFirstAlivePuppetByRoleInt(9)
            if not judy then return "wait", "waiting_hostile_judy_ref" end
            h.killNpcByPlayer(judy)
            ctx.data.judyKilled = true
            return "wait", "resolving_hostile_judy_kill"
          end
          if sys.state:GetJudyWarned() == 3 and not sys.encounter:IsSafeZoneBypassActive() and sys.encounter:GetActiveDialogHubId() == 0 then
            local jOk, jSt = h.checkJournalEntryState("quests/side_quest/edgerunners_2078/phase_step1/04c_optional_judy", "gameJournalQuestObjective", "Succeeded")
            h.addCheck(ctx, "gp5_hostile_judy_kill_resolves_and_clears_sz", jOk, "judy=3 szBypass=false obj=" .. tostring(jSt))
            ctx.data.judyCleared = true
            -- (c) Pre-choice Room 204 Rebecca kill before touching Hub 207814
            sys.encounter:DebugResetRuntimeState()
            sys.state:Reset2078StoryFacts()
            sys.state:SetStageInt(11)
            h.teleportPlayer(-1129.58, 1327.25, 28.0, 0.0, true)
            return "wait", "moving_to_room204_prechoice_rebecca"
          end
          return "wait", "waiting_judy_kill_resolve"
        end

        if sys.cast:IsTeleportSettling() then return "wait", "settling_room204" end
        if not ctx.data.rebKilled then
          local reb = sys.cast:GetFirstAlivePuppetByRoleInt(1)
          if not reb or sys.encounter:GetActiveDialogHubId() ~= 207814 then
            return "wait", "waiting_rebecca_and_hub207814"
          end
          h.killNpcByPlayer(reb)
          ctx.data.rebKilled = true
          return "wait", "resolving_prechoice_rebecca"
        end
        if sys.state:IsRebeccaKilled() and sys.state:HasTakemuraKnocked() and sys.encounter:GetActiveDialogHubId() == 207815 then
          h.addCheck(ctx, "gp5_prechoice_rebecca_kill_triggers_takemura", true, "rebKilled=1 knock=1 hub=207815")
          return "done"
        end
        return "wait", "waiting_prechoice_rebecca_knock"
      end
    },
    {
      name = "gp5_deferred_foreign_hub_retry",
      timeout = 18.0,
      abortOnTimeout = true,
      run = function(ctx, elapsed)
        local sys = h.getSystems()
        if not ctx.data.pushedForeign then
          ctx.data.pushedForeign = true
          -- Clear Hub 207815, push synthetic foreign hub, let DirectorTick try to re-open 207815
          sys.encounter:ClearScrollableDialogHub(0)
          h.pushForeignDialogHub(999901, "Synthetic Foreign Hub")
          return "wait", "waiting_pending_hub_cache"
        end
        if not ctx.data.clearedForeign then
          local pendId = sys.encounter:GetPendingDialogHubId()
          if pendId ~= 207815 then
            -- Keep foreign hub alive against native InteractionSystem clears until DirectorTick runs
            h.pushForeignDialogHub(999901, "Synthetic Foreign Hub")
            return "wait", "waiting_pending_207815_got_" .. tostring(pendId)
          end
          h.addCheck(ctx, "gp5_foreign_hub_defers_quest_hub", true, "pendingHubId=207815")
          h.clearForeignDialogHub()
          ctx.data.clearedForeign = true
          return "wait", "waiting_directortick_retry_207815"
        end
        if sys.encounter:GetActiveDialogHubId() == 207815 and sys.encounter:GetPendingDialogHubId() == 0 then
          h.addCheck(ctx, "gp5_directortick_auto_displays_deferred_hub", true, "activeHub=207815 pending=0")
          return "done"
        end
        return "wait", "waiting_hub_207815_restore"
      end
    },
    {
      name = "gp5_mid_notellmotel_quicksave_and_reload_recovery",
      timeout = 120.0,
      abortOnTimeout = true,
      run = function(ctx, elapsed, dt)
        local sys = h.getSystems()
        if not ctx.data.prepSave then
          ctx.data.prepSave = true
          h.setFreeRoamSceneTier1()
          sys.encounter:ClearScrollableDialogHub(0)
          ctx.data.prepAt = elapsed
          return "wait", "preparing_quicksave"
        end
        if not ctx.data.saved then
          local p = Game.GetPlayer()
          local inCombat = (p ~= nil and p:IsInCombat() == true)
          if inCombat and (elapsed - ctx.data.prepAt) < 12.0 then
            return "wait", "waiting_combat_clear_for_quicksave"
          end
          if (elapsed - ctx.data.prepAt) < 0.25 then
            return "wait", "settling_before_quicksave"
          end
          sys.encounter:ClearScrollableDialogHub(0)
          -- Send real hardware F5 key (QuickSave) via Win32 SendInput
          local doneF5, okF5, detF5 = h.sendHardwareKeyStep(ctx, "f5", 1, "gp5_f5_quicksave")
          if not doneF5 then
            return "wait", "sending_f5_quicksave"
          end
          ctx.data.saved = true
          h.addCheck(ctx, "gp5_quicksave_dispatched", okF5, "via_SendInput_F5 " .. tostring(detF5))
          if not okF5 then return "fail", "quicksave_f5_failed" end
          ctx.data.savedAt = elapsed
          return "wait", "flushing_quicksave"
        end
        if not ctx.data.reloadReady then
          if (elapsed - ctx.data.savedAt) < 4.0 then
            return "wait", "waiting_quicksave_flush"
          end
          local res, det = h.reloadLatestQuickSaveStep(ctx, elapsed, dt)
          if res ~= "done" then return res, det end
          ctx.data.reloadReady = true
          return "wait", "waiting_onrestored_hub207815"
        end
        if sys.state:GetStageInt() == 12 and sys.state:HasTakemuraKnocked() and sys.encounter:GetActiveDialogHubId() == 207815 then
          h.addCheck(ctx, "gp5_onrestored_recovers_notell_hub207815", true, "stage=12 knocked=1 hub=207815")
          return "done"
        end
        return "wait", "waiting_onrestored_hub207815"
      end
    }
  }
end

local function buildGp6UntestedBranchesAndIdleTick(h)
  return {
    {
      name = "gp6_lucy_wait1_accept_and_idle_tick_stop",
      timeout = 24.0,
      abortOnTimeout = true,
      run = function(ctx, elapsed)
        local sys = h.getSystems()
        if not ctx.data.init then
          ctx.data.init = true
          sys.encounter:DebugSetTestKickoffBypass(true)
          sys.state:Reset2078StoryFacts()
          sys.encounter:DebugResetRuntimeState()
          h.addCheck(ctx, "gp6_director_tick_active_initially", sys.encounter:IsDirectorTickActive() == true, tostring(sys.encounter:IsDirectorTickActive()))
          sys.state:SetWarmupCount(2)
          sys.state:SetStageInt(3)
          sys.state:StartWaitClock(1, 1800)
          sys.encounter:DebugExpireActiveWaitClock()
          return "wait", "waiting_lucy_wait1_hub207801"
        end
        if not ctx.data.accepted1 then
          if sys.encounter:GetActiveDialogHubId() ~= 207801 then
            return "wait", "waiting_hub_207801_got_" .. tostring(sys.encounter:GetActiveDialogHubId())
          end
          sys.encounter:DebugSelectDialogChoice(207801, 0)
          ctx.data.accepted1 = true
          ctx.data.accepted1At = elapsed
          return "wait", "waiting_tick_stop_after_wait1_accept"
        end
        if (elapsed - ctx.data.accepted1At) < 1.2 then
          return "wait", "waiting_1_2s_for_idle_tick_stop"
        end
        local stage10 = sys.state:GetStageInt()
        local calledOff = sys.state:GetFactValue(CName.new("edgerunners2078_heist_called_off"))
        local p = Game.GetPlayer()
        local pos = p and p:GetWorldPosition() or nil
        local notAtVik = (pos == nil) or (math.abs(pos.z - 11.65) > 2.0)
        local tickStopped = (sys.encounter:IsDirectorTickActive() == false)
        h.addCheck(ctx, "gp6_wait1_accept_called_off_no_vik", stage10 == 10 and calledOff == 1 and notAtVik, string.format("stage=%d calledOff=%d z=%.2f", stage10, calledOff, pos and pos.z or -1))
        h.addCheck(ctx, "gp6_wait1_accept_stops_director_tick", tickStopped, "tickActive=" .. tostring(sys.encounter:IsDirectorTickActive()))
        -- Reset and verify director tick restarts
        sys.state:Reset2078StoryFacts()
        sys.encounter:DebugResetRuntimeState()
        ctx.data.resetAt = elapsed
        return "done"
      end
    },
    {
      name = "gp6_reset_restarts_tick_and_wait2_accept_and_refuse",
      timeout = 32.0,
      abortOnTimeout = true,
      run = function(ctx, elapsed)
        local sys = h.getSystems()
        if not ctx.data.checkedRestart then
          if elapsed < 0.6 then return "wait", "verifying_tick_restart" end
          h.addCheck(ctx, "gp6_debug_reset_restarts_director_tick", sys.encounter:IsDirectorTickActive() == true, "tickActive=" .. tostring(sys.encounter:IsDirectorTickActive()))
          ctx.data.checkedRestart = true
          -- Lucy Wait #2 [Accept] (Stage 5 -> Wait2 clock expired -> Hub 207806 choice 0)
          sys.state:SetStageInt(5)
          sys.state:StartWaitClock(2, 1800)
          sys.encounter:DebugExpireActiveWaitClock()
          return "wait", "waiting_hub_207806_accept"
        end
        if not ctx.data.wait2Accepted then
          if sys.encounter:GetActiveDialogHubId() ~= 207806 then
            return "wait", "waiting_hub_207806_got_" .. tostring(sys.encounter:GetActiveDialogHubId())
          end
          sys.encounter:DebugSelectDialogChoice(207806, 0)
          ctx.data.wait2Accepted = true
          ctx.data.wait2AccAt = elapsed
          return "wait", "waiting_tick_stop_wait2_accept"
        end
        if not ctx.data.checkedWait2Accept then
          if (elapsed - ctx.data.wait2AccAt) < 1.2 then
            return "wait", "waiting_1_2s_wait2_idle_tick"
          end
          local st = sys.state:GetStageInt()
          local co = sys.state:GetFactValue(CName.new("edgerunners2078_heist_called_off"))
          local p = Game.GetPlayer()
          local pos = p and p:GetWorldPosition() or nil
          local notAtVik = (pos == nil) or (math.abs(pos.z - 11.65) > 2.0)
          local stopped = (sys.encounter:IsDirectorTickActive() == false)
          h.addCheck(ctx, "gp6_wait2_accept_called_off_and_idle_tick", st == 10 and co == 2 and notAtVik and stopped, string.format("stage=%d calledOff=%d z=%.2f tickActive=%s", st, co, pos and pos.z or -1, tostring(sys.encounter:IsDirectorTickActive())))
          ctx.data.checkedWait2Accept = true
          -- Lucy Wait #2 [Refuse] -> Vik wakeup (Z ~ 11.65), Stage 10, calledOff=2
          sys.state:Reset2078StoryFacts()
          sys.encounter:DebugResetRuntimeState()
          sys.state:SetStageInt(5)
          sys.state:StartWaitClock(2, 1800)
          sys.encounter:DebugExpireActiveWaitClock()
          return "wait", "waiting_hub_207806_refuse"
        end
        if not ctx.data.wait2Refused then
          if sys.encounter:GetActiveDialogHubId() ~= 207806 then
            return "wait", "waiting_hub_207806_refuse_got_" .. tostring(sys.encounter:GetActiveDialogHubId())
          end
          sys.encounter:DebugSelectDialogChoice(207806, 1)
          ctx.data.wait2Refused = true
          ctx.data.wait2RefAt = elapsed
          return "wait", "waiting_wait2_refuse_vik_wakeup"
        end
        if (elapsed - ctx.data.wait2RefAt) < 3.5 or sys.state:IsKnockoutPending() or sys.cast:IsIndoorTeleportSettling() then
          return "wait", "settling_wait2_vik_wakeup"
        end
        local p = Game.GetPlayer()
        local pos = p and p:GetWorldPosition() or nil
        local zDelta = pos and math.abs(pos.z - 11.65) or 999.0
        local st = sys.state:GetStageInt()
        local co = sys.state:GetFactValue(CName.new("edgerunners2078_heist_called_off"))
        h.addCheck(ctx, "gp6_wait2_refuse_vik_wakeup", zDelta < 2.0 and st == 10 and co == 2, string.format("z=%.2f stage=%d calledOff=%d", pos and pos.z or -1, st, co))
        return "done"
      end
    },
    {
      name = "gp6_allfoods_skip_judy_peaceful_rebecca_vent_and_stage15_idle",
      timeout = 36.0,
      abortOnTimeout = true,
      run = function(ctx, elapsed)
        local sys = h.getSystems()
        if not ctx.data.afInit then
          ctx.data.afInit = true
          sys.state:Reset2078StoryFacts()
          sys.encounter:DebugResetRuntimeState()
          sys.state:SetStageInt(4)
          h.teleportPlayer(-754.0, 2168.0, 52.85, 67.0, false)
          return "wait", "moving_to_allfoods_skip"
        end
        if not ctx.data.afSkipped then
          if sys.cast:IsTeleportSettling() then return "wait", "settling_allfoods" end
          if not ctx.data.afTriggered then
            ctx.data.afTriggered = true
            if sys.encounter:GetActiveDialogHubId() ~= 207803 then
              sys.encounter:DebugTriggerStep2Beat(1)
            end
            return "wait", "waiting_hub_207803"
          end
          if sys.encounter:GetActiveDialogHubId() ~= 207803 then
            if sys.encounter:GetPendingDialogHubId() == 207803 then
              h.clearForeignDialogHub()
            end
            return "wait", "waiting_hub_207803"
          end
          sys.encounter:DebugSelectDialogChoice(207803, 1)
          local afRes = sys.state:GetAllFoodsResolved()
          local hasFh = sys.state:HasFlathead()
          h.addCheck(ctx, "gp6_allfoods_skip_flathead", afRes == 2 and not hasFh, string.format("af=%d hasFlathead=%s", afRes, tostring(hasFh)))
          ctx.data.afSkipped = true
          -- Judy [Leave peacefully] (Hub 207805 choice 0)
          h.teleportPlayer(-895.13, 1859.91, 43.12, 90.0, true)
          return "wait", "moving_to_judy_peaceful"
        end
        if not ctx.data.judyPeaceful then
          if sys.cast:IsTeleportSettling() then return "wait", "settling_judy" end
          if not ctx.data.judyTriggered then
            ctx.data.judyTriggered = true
            h.clearForeignDialogHub()
            if sys.encounter:GetActiveDialogHubId() ~= 207805 then
              sys.encounter:DebugTriggerStep2Beat(3)
            end
            return "wait", "waiting_hub_207805"
          end
          if sys.encounter:GetActiveDialogHubId() ~= 207805 then
            if sys.encounter:GetPendingDialogHubId() == 207805 then
              h.clearForeignDialogHub()
            end
            return "wait", "waiting_hub_207805"
          end
          sys.encounter:DebugSelectDialogChoice(207805, 0)
          local jw = sys.state:GetJudyWarned()
          local p = Game.GetPlayer()
          local inCombat = (p ~= nil and p:IsInCombat() == true)
          h.addCheck(ctx, "gp6_judy_leave_peacefully", jw == 1 and not inCombat, string.format("judy_warned=%d inCombat=%s", jw, tostring(inCombat)))
          ctx.data.judyPeaceful = true
          -- Room 204 [Let Rebecca vent] (Hub 207814 choice 1)
          sys.state:Reset2078StoryFacts()
          sys.encounter:DebugResetRuntimeState()
          sys.state:SetStageInt(11)
          h.teleportPlayer(-1129.58, 1327.25, 28.0, 0.0, true)
          return "wait", "moving_to_room204_vent"
        end
        if not ctx.data.rebVented then
          if sys.cast:IsTeleportSettling() then return "wait", "settling_room204" end
          if not ctx.data.motelTriggered then
            ctx.data.motelTriggered = true
            h.clearForeignDialogHub()
            if sys.state:GetStageInt() ~= 12 then
              sys.encounter:DebugTriggerStep4Beat(1)
            end
            return "wait", "waiting_hub_207814"
          end
          if sys.encounter:GetActiveDialogHubId() ~= 207814 then
            if sys.encounter:GetPendingDialogHubId() == 207814 then
              h.clearForeignDialogHub()
            end
            return "wait", "waiting_hub_207814"
          end
          sys.encounter:DebugSelectDialogChoice(207814, 1)
          ctx.data.rebVented = true
          ctx.data.rebVentAt = elapsed
          return "wait", "waiting_hub_207815_after_vent"
        end
        if not ctx.data.rebChecked then
          if sys.encounter:GetActiveDialogHubId() ~= 207815 and (elapsed - ctx.data.rebVentAt) < 5.0 then
            return "wait", "waiting_hub_207815"
          end
          local teased = sys.state:IsRebeccaTeased()
          local killed = sys.state:IsRebeccaKilled()
          local knocked = sys.state:HasTakemuraKnocked()
          local rebAlive = (sys.cast:GetFirstAlivePuppetByRoleInt(1) ~= nil)
          local hub15 = (sys.encounter:GetActiveDialogHubId() == 207815)
          h.addCheck(ctx, "gp6_rebecca_vent_keeps_alive_opens_207815", (not teased) and (not killed) and knocked and rebAlive and hub15, string.format("teased=%s killed=%s knock=%s rebAlive=%s hub=%d", tostring(teased), tostring(killed), tostring(knocked), tostring(rebAlive), sys.encounter:GetActiveDialogHubId()))
          ctx.data.rebChecked = true
          -- Stage 15 (QuestComplete) via Kiwi peaceful finale -> IsDirectorTickActive() == false
          sys.state:Reset2078StoryFacts()
          sys.encounter:DebugResetRuntimeState()
          local qs = Game.GetQuestsSystem()
          if qs then
            qs:SetFact(CName.new("edgerunners_kiwi_dead"), 0)
          end
          sys.state:SetStageInt(14)
          sys.encounter:DebugTriggerStep4Beat(6)
          sys.encounter:DebugSelectDialogChoice(207816, 0)
          ctx.data.stage15At = elapsed
          return "wait", "waiting_stage15_idle_tick_stop"
        end
        if (elapsed - ctx.data.stage15At) < 1.2 then
          return "wait", "waiting_1_2s_stage15_idle"
        end
        local st15 = sys.state:GetStageInt()
        local stopped15 = (sys.encounter:IsDirectorTickActive() == false)
        h.addCheck(ctx, "gp6_stage15_stops_director_tick", st15 == 15 and stopped15, string.format("stage=%d tickActive=%s", st15, tostring(sys.encounter:IsDirectorTickActive())))
        return "done"
      end
    }
  }
end

local function buildGp7RealLethalFlatline(h, params)
  local reloadSaveName = (params and params.reloadSaveName and tostring(params.reloadSaveName) ~= "") and tostring(params.reloadSaveName) or "ManualSave-900"
  return {
    {
      name = "gp7_real_lethal_flatline_over_teleport_guard",
      timeout = 24.0,
      abortOnTimeout = true,
      run = function(ctx, elapsed)
        local sys = h.getSystems()
        if not ctx.data.init then
          ctx.data.init = true
          sys.encounter:DebugSetTestKickoffBypass(true)
          sys.state:Reset2078StoryFacts()
          sys.encounter:DebugResetRuntimeState()
          sys.feedback:DebugSetSuppressLethalKillForTest(false)
          sys.state:SetStageInt(11)
          -- Indoor teleport activates Edgerunners2078_TeleportGuard godmode (~1.5s window)
          h.teleportPlayer(-1129.58, 1327.25, 28.0, 0.0, true)
          ctx.data.tpAt = elapsed
          return "wait", "activating_teleport_guard"
        end
        if not ctx.data.firedKill then
          if (elapsed - ctx.data.tpAt) < 0.25 then
            return "wait", "waiting_guard_apply"
          end
          local guardActive = sys.cast:IsIndoorTeleportSettling() == true
          h.addCheck(ctx, "gp7_teleport_guard_active_before_flatline", guardActive, "settling=" .. tostring(guardActive))
          sys.state:SetStageInt(12)
          sys.state:SetTakemuraKnocked(false)
          sys.encounter:DebugTriggerStep4Beat(2)
          sys.encounter:DebugSelectDialogChoice(207815, 0)
          ctx.data.firedKill = true
          ctx.data.killAt = elapsed
          return "wait", "waiting_player_flatline"
        end
        local p = Game.GetPlayer()
        local isDead = false
        local hp = 100.0
        if p then
          pcall(function() isDead = (p:IsDead() == true) end)
          pcall(function()
            local sps = Game.GetStatPoolsSystem()
            if sps then
              hp = tonumber(sps:GetStatPoolValue(p:GetEntityID(), gamedataStatPoolType.Health, false)) or hp
            end
          end)
        end
        if isDead or hp <= 0.0 then
          h.addCheck(ctx, "gp7_real_flatline_killed_player", true, string.format("isDead=%s hp=%.1f reason=%d", tostring(isDead), hp, sys.state:GetFlatlineReason()))
          sys.feedback:DebugSetSuppressLethalKillForTest(true)
          return "done"
        end
        if (elapsed - ctx.data.killAt) >= 4.5 then
          sys.feedback:DebugSetSuppressLethalKillForTest(true)
          return "fail", string.format("player_survived_flatline:isDead=%s_hp=%.1f", tostring(isDead), hp)
        end
        return "wait", "waiting_player_death"
      end
    },
    {
      name = "gp7_reload_clean_save_after_flatline",
      timeout = 120.0,
      abortOnTimeout = true,
      run = function(ctx, elapsed, dt)
        local res, det = h.reloadNamedSaveStep(ctx, reloadSaveName, elapsed, dt)
        if res ~= "done" then return res, det end
        local p = Game.GetPlayer()
        local isDead = false
        if p then pcall(function() isDead = (p:IsDead() == true) end) end
        h.addCheck(ctx, "gp7_player_alive_after_reload", (p ~= nil and not isDead), string.format("save=%s isDead=%s", reloadSaveName, tostring(isDead)))
        return "done"
      end
    }
  }
end

local function buildFreeRoamOrganicKickoff(h)
  return {
    {
      name = "freeroam_organic_stage0_to_1",
      timeout = 20.0,
      abortOnTimeout = true,
      run = function(ctx, elapsed)
        local sys = h.getSystems()
        if not ctx.data.init then
          ctx.data.init = true
          sys.encounter:DebugSetTestKickoffBypass(false)
          sys.state:Reset2078StoryFacts()
          sys.encounter:DebugResetRuntimeState()
          local blocked = (sys.encounter:IsFreeRoamKickoffBlocked() == true)
          h.addCheck(ctx, "freeroam_not_q204_blocked", not blocked, "blocked=" .. tostring(blocked))
          if blocked then
            return "fail", "freeroam_save_unexpectedly_blocked_by_q204_gate"
          end
          return "wait", "waiting_organic_director_kickoff"
        end
        local st = sys.state:GetStageInt()
        if st >= 1 then
          local tickActive = (sys.encounter:IsDirectorTickActive() == true)
          local jOk, jSt = h.checkJournalEntryState("quests/side_quest/edgerunners_2078/phase_step1/01_warmup_little_china", "gameJournalQuestObjective", "Active")
          h.addCheck(ctx, "freeroam_organic_kickoff_stage1", st == 1 and tickActive, string.format("stage=%d tickActive=%s elapsed=%.2fs", st, tostring(tickActive), elapsed))
          h.addCheck(ctx, "freeroam_organic_objective_active", jOk, "obj=" .. tostring(jSt))
          return "done"
        end
        return "wait", "waiting_stage_1_got_" .. tostring(st)
      end
    }
  }
end

local function buildVoicePackParity(h, params)
  local expectedPack = "FrenchVanilla"
  if params and params.expectedPack ~= nil then
    expectedPack = tostring(params.expectedPack)
  end

  if expectedPack == "Chatterbox" then
    return {
      {
        name = "voice_pack_chatterbox_loaded_and_probes",
        timeout = 20.0,
        abortOnTimeout = true,
        run = function(ctx)
          local sys = h.getSystems()
          local packId = tostring(sys.feedback:GetLoadedVoicePackId() or "")
          h.addCheck(ctx, "voice_pack_id_chatterbox", packId == "Chatterbox", "packId=" .. packId)
          if packId ~= "Chatterbox" then
            return "fail", "expected_Chatterbox_got_" .. packId
          end

          local p = Game.GetPlayer()
          local gName = p and NameToString(p:GetResolvedGenderName()) or "Male"
          local vClip = (gName == "Female") and "v_f_002" or "v_m_002"

          local cbProbes = {
            { speaker = "V", clip = vClip, fbKey = "Edgerunners2078_Journal_Reply_LucyWait2_Wait", mustContain = "30 minutes" },
            { speaker = "Viktor", clip = "viktor_001", fbKey = "Edgerunners2078_Sub_Vik_Wakeup", mustContain = "" },
            { speaker = "Takemura", clip = "takemura_001", fbKey = "Edgerunners2078_Sub_Motel_TakemuraKnock", mustContain = "" }
          }
          for _, pr in ipairs(cbProbes) do
            local beforeCnt = tonumber(sys.feedback:GetLastPlayedVoiceCount()) or 0
            sys.feedback:PlayVoiceLine(pr.speaker, pr.clip, CName.new(pr.fbKey), "", 4.0)
            local afterCnt = tonumber(sys.feedback:GetLastPlayedVoiceCount()) or 0
            local gotText = tostring(sys.feedback:GetLastPlayedVoiceText() or "")
            local okMatch = (afterCnt == beforeCnt + 1) and (gotText ~= "") and (pr.mustContain == "" or string.find(string.lower(gotText), string.lower(pr.mustContain), 1, true) ~= nil)
            h.addCheck(ctx, "chatterbox_probe_" .. pr.clip, okMatch, string.format("cnt=%d->%d text=%s", beforeCnt, afterCnt, gotText))
          end

          sys.feedback:StopActiveVoiceLine()
          sys.feedback:ClearSubtitle()
          return "done"
        end
      }
    }
  end

  if expectedPack == "" then
    return {
      {
        name = "voice_pack_none_graceful_subtitle_fallback",
        timeout = 20.0,
        abortOnTimeout = true,
        run = function(ctx)
          local sys = h.getSystems()
          local packId = tostring(sys.feedback:GetLoadedVoicePackId() or "")
          h.addCheck(ctx, "voice_pack_id_empty", packId == "", "packId=" .. packId)
          if packId ~= "" then
            return "fail", "expected_empty_packId_got_" .. packId
          end

          local noneProbes = {
            { speaker = "Rebecca", clip = "rebecca_001", fbKey = "Edgerunners2078_Sub_Warmup1_Start" },
            { speaker = "Kiwi", clip = "kiwi_001", fbKey = "Edgerunners2078_Sub_Kiwi_Verdict" },
            { speaker = "V", clip = "v_f_001", fbKey = "Edgerunners2078_Journal_Reply_LucyWait" }
          }
          for _, pr in ipairs(noneProbes) do
            local beforeCnt = tonumber(sys.feedback:GetLastPlayedVoiceCount()) or 0
            sys.feedback:PlayVoiceLine(pr.speaker, pr.clip, CName.new(pr.fbKey), "", 4.0)
            local afterCnt = tonumber(sys.feedback:GetLastPlayedVoiceCount()) or 0
            local gotText = tostring(sys.feedback:GetLastPlayedVoiceText() or "")
            local okFallback = (afterCnt == beforeCnt + 1) and (gotText ~= "") and (gotText ~= pr.fbKey)
            h.addCheck(ctx, "none_fallback_probe_" .. pr.clip, okFallback, string.format("cnt=%d->%d text=%s", beforeCnt, afterCnt, gotText))
          end

          sys.feedback:StopActiveVoiceLine()
          sys.feedback:ClearSubtitle()
          return "done"
        end
      }
    }
  end

  return {
    {
      name = "voice_pack_loaded_and_unshadowed",
      timeout = 12.0,
      abortOnTimeout = true,
      run = function(ctx)
        local sys = h.getSystems()
        local packId = tostring(sys.feedback:GetLoadedVoicePackId() or "")
        h.addCheck(ctx, "voice_pack_id_french_vanilla", packId == "FrenchVanilla", "packId=" .. packId)
        local cb2076PackId = tostring(GetLocalizedTextByKey(CName.new("Edgerunners2076_VO_pack_id")) or "")
        local cb2076Ok = (cb2076PackId ~= "" and cb2076PackId ~= "Edgerunners2076_VO_pack_id")
        h.addCheck(ctx, "cb2076_voice_pack_coinstall_intact", cb2076Ok, "cb2076_packId=" .. cb2076PackId)
        if packId ~= "FrenchVanilla" then
          return "fail", "expected_FrenchVanilla_got_" .. packId
        end
        return "done"
      end
    },
    {
      name = "voice_pack_dispatch_and_subtitle_parity",
      timeout = 20.0,
      abortOnTimeout = true,
      run = function(ctx)
        local sys = h.getSystems()
        local p = Game.GetPlayer()
        local gName = p and NameToString(p:GetResolvedGenderName()) or "Male"
        local isFemale = (gName == "Female")
        local expectedVClip = isFemale and "v_f_001" or "v_m_001"
        local expectedVEvent = isFemale and "test_foliage_loop" or "test_grouping_loop_01"

        local probes = {
          {
            input = "rebecca_001",
            clip = "rebecca_001",
            event = "vo_test_ui_01",
            text = "Alright V, King's got our flank -- let's clear these gonks fast!"
          },
          {
            input = "lucy_004",
            clip = "lucy_004",
            event = "w_test_charge_ready",
            text = "You actually came to Konpeki?! Are you trying to get everyone killed?! Call it off right now!"
          },
          {
            input = "kiwi_001",
            clip = "kiwi_001",
            event = "w_test_dry_fire",
            text = "This message is from Lucy, though it goes for me as well. You are the most unprincipled, unrestrained merc I have ever met."
          },
          {
            input = "king_002",
            clip = "king_002",
            event = "w_test_first_equip",
            text = "Safe's completely empty! Shh -- someone's coming, behind the screen!"
          },
          {
            input = "netrunner_001",
            clip = "netrunner_001",
            event = "w_test_hit",
            text = "Code Red! Arasaka ICE is burning my deck -- I'm jacking out! You're on your own!"
          },
          {
            input = "takemura_001",
            clip = "takemura_001",
            event = "test_env_sheep",
            text = "Get out. Let's not waste time."
          },
          {
            input = "v_001",
            clip = expectedVClip,
            event = expectedVEvent,
            text = "We wait..."
          }
        }

        for _, pr in ipairs(probes) do
          local beforeCnt = tonumber(sys.feedback:GetLastPlayedVoiceCount()) or 0
          local okPlay = sys.feedback:DebugPlayVoiceClip(pr.input)
          local afterCnt = tonumber(sys.feedback:GetLastPlayedVoiceCount()) or 0
          local gotClip = tostring(sys.feedback:GetLastPlayedVoiceClip() or "")
          local gotEvent = tostring(sys.feedback:GetLastPlayedVoiceEvent() or "")
          local gotText = tostring(sys.feedback:GetLastPlayedVoiceText() or "")
          local passed = (okPlay == true)
            and (afterCnt == beforeCnt + 1)
            and (gotClip == pr.clip)
            and (gotEvent == pr.event)
            and (gotText == pr.text)
          h.addCheck(ctx, "voice_probe_" .. pr.input, passed,
            string.format("ok=%s cnt=%d->%d clip=%s ev=%s text=%s",
              tostring(okPlay), beforeCnt, afterCnt, gotClip, gotEvent, gotText))
        end

        -- Leave a clean iconic subtitle on screen for the visual screenshot step
        sys.feedback:DebugPlayVoiceClip("rebecca_001")
        return "done"
      end
    },
    h.makeScreenshotStep("voice_subtitle"),
    {
      name = "voice_pack_cleanup",
      timeout = 8.0,
      abortOnTimeout = false,
      run = function(ctx)
        local sys = h.getSystems()
        sys.feedback:StopActiveVoiceLine()
        sys.feedback:ClearSubtitle()
        h.addCheck(ctx, "voice_cleanup_ok", true, "stopped_and_cleared")
        return "done"
      end
    }
  }
end

function M.build(name, helpers, params)
  if name == "s0_q204_gate_and_boot" then
    return buildS0Q204GateAndBoot(helpers)
  elseif name == "step1_lucy_wait1_vik_wakeup" then
    return buildStep1LucyWait1VikWakeup(helpers)
  elseif name == "step2_prep_and_lucy_wait2" then
    return buildStep2PrepAndLucyWait2(helpers)
  elseif name == "step3_branch2_flathead_penthouse_murder" then
    return buildStep3Branch2FlatheadPenthouseMurder(helpers)
  elseif name == "step3_branch1_king_dead_metal_detector" then
    return buildStep3NonFlatheadBranch(helpers, true, 1)
  elseif name == "step3_branch3_no_flathead_loud" then
    return buildStep3NonFlatheadBranch(helpers, false, 3)
  elseif name == "step4_notell_motel_and_traps" then
    return buildStep4NoTellMotelAndTraps(helpers)
  elseif name == "step4_kiwi_alive_verdict_revoke_and_burnout" then
    return buildStep4KiwiAliveVerdictRevokeAndBurnout(helpers)
  elseif name == "step4_kiwi_dead_branch_complete" then
    return buildStep4KiwiDeadBranchComplete(helpers)
  elseif name == "gp1_act1_warmups_and_lucy_wait1" then
    return buildGp1Act1WarmupsAndLucyWait1(helpers)
  elseif name == "gp2_act2_sms_prep_attitudes_and_safezone" then
    return buildGp2Act2SmsPrepAttitudesAndSafezone(helpers)
  elseif name == "gp3_act3_konpeki_heist_real_triggers" then
    return buildGp3Act3KonpekiHeistRealTriggers(helpers)
  elseif name == "gp4_act4_motel_combat_time_and_kiwi" then
    return buildGp4Act4MotelCombatTimeAndKiwi(helpers)
  elseif name == "gp5_edge_cases_weakking_precombat_and_reload" then
    return buildGp5EdgeCasesWeakkingPrecombatAndReload(helpers)
  elseif name == "gp6_untested_branches_and_idle_tick" then
    return buildGp6UntestedBranchesAndIdleTick(helpers)
  elseif name == "gp7_real_lethal_flatline" then
    return buildGp7RealLethalFlatline(helpers, params)
  elseif name == "freeroam_organic_kickoff" then
    return buildFreeRoamOrganicKickoff(helpers)
  elseif name == "voice_pack_parity" then
    return buildVoicePackParity(helpers, params)
  end
  return nil
end

return M

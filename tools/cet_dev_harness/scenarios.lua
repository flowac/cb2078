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
      timeout = 20.0,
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
          sys.cast:TeleportPlayerTo(-1620.0, 2960.0, 7.5, 90.0, false)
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
  end
  return nil
end

return M

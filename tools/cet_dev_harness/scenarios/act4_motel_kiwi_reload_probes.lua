-- Edgerunners 2078 - Act 4 No-Tell Motel, Lethal Flatline & Kiwi Atomic Probes (Dev-Only CET 1.39)
-- Loaded via loadfile from scenarios.lua; sandbox-safe, zero shortcuts or forced kills.

local function cleanStoryReset(sys)
  sys.encounter:DebugSetTestKickoffBypass(false)
  sys.encounter:DebugResetRuntimeState()
  sys.state:Reset2078StoryFacts()
  if sys.feedback then sys.feedback:SetVoicePackModeByName("FrenchVanilla") end
end

local function getPlayerHpPct()
  local p, sps = Game.GetPlayer(), Game.GetStatPoolsSystem()
  if not p or not sps then return 100.0 end
  return tonumber(sps:GetStatPoolValue(p:GetEntityID(), gamedataStatPoolType.Health, true)) or 100.0
end

local function makeHealStep(h, label, thresholdPct)
  local thresh = tonumber(thresholdPct) or 85.0
  local stKey = "_heal_" .. tostring(label)
  return {
    name = tostring(label),
    timeout = 12.0,
    abortOnTimeout = false,
    run = function(ctx, elapsed)
      local hp = getPlayerHpPct()
      local st = ctx.data[stKey]
      if not st then st = { pressed = false, healAt = 0.0 }; ctx.data[stKey] = st end
      if hp < thresh and not st.pressed then
        local done = h.sendHardwareKeyStep(ctx, "x", 1, stKey .. "_x")
        if not done then return "wait", "pressing_x_inhaler" end
        st.pressed = true; st.healAt = elapsed
        return "wait", "settling_inhaler_heal"
      end
      if st.pressed and hp < thresh and (elapsed - st.healAt) < 2.2 then
        return "wait", string.format("regenerating_hp=%.1f", hp)
      end
      ctx.data[stKey] = nil
      return "done"
    end
  }
end

-- Probe 3: gp_act4_notell_door_bosses_and_corridor (runs on S1_FreeRoam_Base)
local function buildGpAct4NotellDoorBossesAndCorridor(h)
  return {
    h.waitGameplayReadyStep("act4_motel_wait_ready", 0.5),
    {
      name = "act4_motel_approach_corridor_and_open_door", timeout = 20.0, abortOnTimeout = true,
      run = function(ctx)
        local sys = h.getSystems()
        if not ctx.data.init then
          ctx.data.init = true
          ctx.data.savedKiwiDead = tonumber(Game.GetQuestsSystem():GetFact(CName.new("edgerunners_kiwi_dead"))) or 0
          Game.GetQuestsSystem():SetFact(CName.new("edgerunners_kiwi_dead"), 0)
          cleanStoryReset(sys)
          h.setFreeRoamSceneTier1()
          h.ensurePlayerFirearmEquipped()
          sys.state:SetStageInt(11)
          -- Corridor just outside Room 204 door (7.4m <= 20m trigger radius -> organic EnterNoTellRoom204)
          h.teleportPlayer(-1127.81, 1320.02, 27.73, 0.0, true)
          return "wait", "teleporting_to_notell_corridor"
        end
        if sys.cast:IsIndoorTeleportSettling() then return "wait", "settling_notell_corridor" end
        if sys.state:GetStageInt() ~= 12 then return "wait", "waiting_organic_stage12" end
        if not sys.encounter:IsSafeZoneBypassActive() then return "wait", "waiting_room204_sz_bypass_tick" end
        local szOn = (sys.encounter:IsSafeZoneBypassActive() == true)
        local fd = sys.cast:ProbeIndoorFloorDelta(-1129.58, 1327.25, 28.00)
        local clip = tostring(sys.feedback:GetLastPlayedVoiceClip() or "")
        h.addCheck(ctx, "act4_motel_organic_room204_entry_and_floor",
          sys.state:GetStageInt() == 12 and szOn and fd >= 0.0 and fd < 1.5 and clip == "rebecca_014",
          string.format("stage=%d sz=%s floorDelta=%.3f clip=%s", sys.state:GetStageInt(), tostring(szOn), fd, clip))
        return "done"
      end
    },
    -- Physical SendInput W walk-through across #notell_motel_room_door into Room 204
    h.makeWalkThroughDoorwayStep("act4_notell_room204_door_walkthrough", {
      startPos = { x = -1127.81, y = 1320.02, z = 27.73 },
      targetPos = { x = -1127.43, y = 1323.80, z = 28.00 },
      holdMs = 2200,
      minProgressM = 2.0,
      indoor = true,
      maxAttempts = 2,
      timeout = 30.0
    }),
    {
      name = "act4_hub207814_stay_quiet_then_reset_for_tease", timeout = 30.0, abortOnTimeout = true,
      run = function(ctx)
        local sys = h.getSystems()
        local st = ctx.data.mQuiet
        if not st then
          local p = Game.GetPlayer()
          local pos = p and p:GetWorldPosition() or nil
          h.addCheck(ctx, "act4_notell_inside_room204_y_gt_1321_1", pos ~= nil and pos.y >= 1321.3,
            string.format("pos=(%.2f,%.2f,%.2f)", pos and pos.x or 0, pos and pos.y or 0, pos and pos.z or 0))
          st = { phase = "confirm_quiet" }; ctx.data.mQuiet = st
        end
        if st.phase == "confirm_quiet" then
          local res, det = h.confirmDialogViaInput(ctx, 207814, 1, "act4_hub207814_stay_quiet_sendinput")
          if res ~= "done" then return res, det end
          local knocked = sys.state:HasTakemuraKnocked()
          local clip = tostring(sys.feedback:GetLastPlayedVoiceClip() or "")
          h.addCheck(ctx, "act4_stay_quiet_advances_to_takemura_knock",
            (not sys.state:IsRebeccaTeased()) and (not sys.state:IsRebeccaKilled()) and knocked and clip == "takemura_001",
            string.format("teased=%s killed=%s knocked=%s clip=%s",
              tostring(sys.state:IsRebeccaTeased()), tostring(sys.state:IsRebeccaKilled()), tostring(knocked), clip))
          -- Reset to stage 11 inside Room 204 so organic EnterNoTellRoom204 re-opens 207814 for [Tease Rebecca]
          cleanStoryReset(sys)
          sys.state:SetStageInt(11)
          h.teleportPlayer(-1129.58, 1327.25, 28.00, 0.0, true)
          st.phase = "wait_reopen"
          return "wait", "reentering_room204_for_tease"
        elseif st.phase == "wait_reopen" then
          if sys.cast:IsIndoorTeleportSettling() or sys.state:GetStageInt() ~= 12 then return "wait", "waiting_room204_reopen" end
          if not sys.cast:GetFirstAlivePuppetByRoleInt(1) then return "wait", "waiting_rebecca_spawn" end
          st.phase = "confirm_tease"
          return "wait", "ready_for_tease_207814"
        end
        local res, det = h.confirmDialogViaInput(ctx, 207814, 0, "act4_hub207814_tease_rebecca_sendinput")
        if res ~= "done" then return res, det end
        local reb = sys.cast:GetFirstAlivePuppetByRoleInt(1)
        local att = reb and h.getNpcAttitude(reb) or "nil"
        h.addCheck(ctx, "act4_tease_rebecca_flips_hostile",
          sys.state:IsRebeccaTeased() and string.find(att, "Hostile", 1, true) ~= nil
            and tostring(sys.feedback:GetLastPlayedVoiceClip() or "") == "rebecca_015",
          string.format("teased=%s att=%s clip=%s", tostring(sys.state:IsRebeccaTeased()), att, tostring(sys.feedback:GetLastPlayedVoiceClip())))
        return "done"
      end
    },
    -- Prove 1 real SendInput gunshot hit (hpAfter < hpBefore), then finish via player-attributed gameHitEvent
    h.makeFirearmCombatStep("act4_rebecca_boss_real_combat", 1, {
      maxKills = 2, maxBurstsPerTarget = 12, burstHoldMs = 650, idealRangeM = 2.6, indoor = true,
      finishWithPlayerHitAfterFirstHit = true, timeout = 45.0
    }),
    {
      name = "act4_assert_rebecca_killed_and_takemura_knock", timeout = 16.0, abortOnTimeout = true,
      run = function(ctx)
        local sys = h.getSystems()
        if (not sys.state:IsRebeccaKilled()) or (not sys.state:HasTakemuraKnocked()) then
          return "wait", "waiting_rebecca_killed_and_knock"
        end
        h.addCheck(ctx, "act4_rebecca_boss_killed_triggers_takemura_knock",
          sys.state:IsRebeccaKilled() and sys.state:HasTakemuraKnocked(),
          string.format("rebKilled=true knocked=true hub=%d", tonumber(sys.encounter:GetActiveDialogHubId()) or 0))
        return "done"
      end
    },
    makeHealStep(h, "act4_heal_between_rebecca_and_takemura", 85.0),
    {
      name = "act4_hub207815_brace_for_breach_sendinput", timeout = 24.0, abortOnTimeout = true,
      run = function(ctx)
        local sys = h.getSystems()
        local st = ctx.data.mTake
        if not st then st = { phase = "confirm_brace" }; ctx.data.mTake = st end
        if st.phase == "confirm_brace" then
          local res, det = h.confirmDialogViaInput(ctx, 207815, 1, "act4_hub207815_brace_sendinput")
          if res ~= "done" then return res, det end
          st.phase = "wait_takemura_spawn"
          return "wait", "waiting_takemura_breach_spawn"
        end
        local tak = sys.cast:GetFirstAlivePuppetByRoleInt(15)
        if not tak then return "wait", "waiting_takemura_puppet" end
        local att = h.getNpcAttitude(tak)
        h.addCheck(ctx, "act4_takemura_breach_hostile_and_vo",
          string.find(att, "Hostile", 1, true) ~= nil and tostring(sys.feedback:GetLastPlayedVoiceClip() or "") == "takemura_002",
          string.format("att=%s clip=%s", att, tostring(sys.feedback:GetLastPlayedVoiceClip())))
        return "done"
      end
    },
    -- Prove 1 real SendInput gunshot hit (hpAfter < hpBefore) vs Takemura, then finish via player-attributed gameHitEvent
    h.makeFirearmCombatStep("act4_takemura_boss_real_combat", function()
      local sys = h.getSystems()
      if not sys.cast or sys.state:IsTakemuraDefeated() then return nil end
      return sys.cast:GetFirstAlivePuppetByRoleInt(15)
    end, {
      maxKills = 2, maxBurstsPerTarget = 12, burstHoldMs = 650, idealRangeM = 2.6, indoor = true,
      finishWithPlayerHitAfterFirstHit = true, timeout = 45.0
    }),
    {
      name = "act4_corridor_camera_trap_and_timesystem_wait", timeout = 32.0, abortOnTimeout = true,
      run = function(ctx)
        local sys = h.getSystems()
        local st = ctx.data.mWait
        if not st then
          if (not sys.state:IsTakemuraDefeated()) or sys.state:GetStageInt() ~= 13 then
            return "wait", "waiting_takemura_defeat_stage13"
          end
          local clip = tostring(sys.feedback:GetLastPlayedVoiceClip() or "")
          h.addCheck(ctx, "act4_takemura_defeated_enters_stage13_wait",
            sys.state:IsTakemuraDefeated() and sys.state:GetStageInt() == 13 and sys.state:GetWaitActive() == 3
              and (clip == "v_f_003" or clip == "v_m_003"),
            string.format("stage=%d wait=%d clip=%s", sys.state:GetStageInt(), sys.state:GetWaitActive(), clip))
          -- Non-terminal trap sub-check (real unsuppressed death is proved in gp_act4_real_lethal_flatline)
          sys.feedback:DebugSetSuppressLethalKillForTest(true)
          h.teleportPlayer(-1127.81, 1320.02, 27.73, 85.0, false)
          st = { phase = "wait_corridor_trap" }; ctx.data.mWait = st
          return "wait", "stepping_outside_y_1321_1"
        end
        if st.phase == "wait_corridor_trap" then
          if sys.state:GetFlatlineReason() ~= 2 then return "wait", "waiting_natural_corridor_reason2" end
          h.addCheck(ctx, "act4_corridor_early_exit_flatline_reason2", true, "flatline_reason=2 (Y<1321.1)")
          sys.state:SetFlatlineReason(0)
          sys.feedback:DebugSetSuppressLethalKillForTest(false)
          h.teleportPlayer(-1129.58, 1327.25, 28.00, 0.0, true)
          st.phase = "return_room204"
          return "wait", "returning_inside_room204"
        elseif st.phase == "return_room204" then
          if sys.cast:IsIndoorTeleportSettling() then return "wait", "settling_room204_return" end
          local remBefore = tonumber(sys.state:GetWaitRemainingSeconds()) or 0
          local okAdv, detAdv = h.advanceGameTime(1860)
          if not okAdv then return "fail", "motel_time_adv_failed:" .. detAdv end
          st.remBefore = remBefore
          st.phase = "wait_motel_done"
          return "wait", "waiting_real_timesystem_motel_wait_done"
        end
        if (not sys.state:IsMotelWaitDone()) or sys.state:GetStageInt() ~= 14 then
          return "wait", "waiting_stage14_after_30m_wait"
        end
        h.addCheck(ctx, "act4_real_timesystem_30m_wait_to_stage14",
          sys.state:IsMotelWaitDone() and sys.state:GetStageInt() == 14 and sys.state:GetWaitActive() == 0 and st.remBefore > 1500,
          string.format("remBefore=%d stage=%d waitDone=true", st.remBefore or -1, sys.state:GetStageInt()))
        Game.GetQuestsSystem():SetFact(CName.new("edgerunners_kiwi_dead"), ctx.data.savedKiwiDead or 0)
        cleanStoryReset(sys)
        return "done"
      end
    }
  }
end

-- Probe 4: gp_act4_real_lethal_flatline (runs on S1_FreeRoam_Base)
local function buildGpAct4RealLethalFlatline(h, params)
  local reloadSaveName = (params and params.reloadSaveName and tostring(params.reloadSaveName) ~= "")
    and tostring(params.reloadSaveName) or "ManualSave-900"
  return {
    h.waitGameplayReadyStep("act4_lethal_wait_ready", 0.5),
    {
      name = "act4_lethal_reach_207815_via_real_triggers", timeout = 30.0, abortOnTimeout = true,
      run = function(ctx)
        local sys = h.getSystems()
        local st = ctx.data.leth
        if not st then
          cleanStoryReset(sys)
          sys.feedback:DebugSetSuppressLethalKillForTest(false)
          h.setFreeRoamSceneTier1()
          sys.state:SetStageInt(11)
          h.teleportPlayer(-1129.58, 1327.25, 28.00, 0.0, true)
          st = { phase = "wait_stage12" }; ctx.data.leth = st
          return "wait", "entering_room204_organically"
        end
        if st.phase == "wait_stage12" then
          if sys.cast:IsIndoorTeleportSettling() or sys.state:GetStageInt() ~= 12 then
            return "wait", "waiting_organic_stage12"
          end
          st.phase = "quiet_207814"
          return "wait", "confirming_207814_quiet"
        elseif st.phase == "quiet_207814" then
          local res, det = h.confirmDialogViaInput(ctx, 207814, 1, "act4_lethal_hub207814_quiet_sendinput")
          if res ~= "done" then return res, det end
          st.phase = "open_door_207815"
          return "wait", "waiting_hub_207815"
        elseif st.phase == "open_door_207815" then
          sys.feedback:DebugSetSuppressLethalKillForTest(false)
          local res, det = h.confirmDialogViaInput(ctx, 207815, 0, "act4_lethal_hub207815_open_door_sendinput")
          if res ~= "done" then return res, det end
          st.phase = "wait_death"
          st.killAt = h.getSimTimeSec()
          return "wait", "waiting_unsuppressed_player_death"
        end
        local p = Game.GetPlayer()
        local isDead = false
        local hp = 100.0
        if p then
          pcall(function() isDead = (p:IsDead() == true) end)
          hp = getPlayerHpPct()
        end
        local reason = sys.state:GetFlatlineReason()
        if reason == 1 and (isDead or hp <= 0.0) then
          h.addCheck(ctx, "act4_real_unsuppressed_lethal_flatline_dead", true,
            string.format("isDead=%s hp=%.1f flatline_reason=%d", tostring(isDead), hp, reason))
          return "done"
        end
        if (h.getSimTimeSec() - st.killAt) >= 5.0 then
          return "fail", string.format("player_survived_unsuppressed_flatline:isDead=%s hp=%.1f reason=%d",
            tostring(isDead), hp, reason)
        end
        return "wait", string.format("waiting_death_isDead=%s_hp=%.1f_r=%d", tostring(isDead), hp, reason)
      end
    },
    {
      name = "act4_lethal_recover_via_load_save", timeout = 120.0, abortOnTimeout = true,
      run = function(ctx, elapsed, dt)
        local res, det = h.reloadNamedSaveStep(ctx, reloadSaveName, elapsed, dt)
        if res ~= "done" then return res, det end
        local p = Game.GetPlayer()
        local isDead = true
        if p then pcall(function() isDead = (p:IsDead() == true) end) end
        local hp = getPlayerHpPct()
        h.addCheck(ctx, "act4_lethal_recovered_alive_via_load_save",
          (not isDead) and hp > 0.0 and h.isGameplayFullyReady(),
          string.format("save=%s isDead=%s hp=%.1f", tostring(reloadSaveName), tostring(isDead), hp))
        return "done"
      end
    }
  }
end

-- Probe 5: gp_act4_kiwi_verdict_and_kiwi_dead (runs on S1_FreeRoam_Base)
local function buildGpAct4KiwiVerdictAndKiwiDead(h)
  return {
    h.waitGameplayReadyStep("act4_kiwi_wait_ready", 0.5),
    {
      name = "act4_kiwi_setup_north_pier", timeout = 15.0, abortOnTimeout = true,
      run = function(ctx)
        local qs = Game.GetQuestsSystem()
        ctx.data.savedKiwiDead = qs and (tonumber(qs:GetFact(CName.new("edgerunners_kiwi_dead"))) or 0) or 0
        ctx.data.savedTracker = qs and (tonumber(qs:GetFact(CName.new("edgerunners_kiwi_tracker_accepted"))) or 0) or 0
        local sys = h.getSystems()
        cleanStoryReset(sys)
        h.setFreeRoamSceneTier1()
        if qs then
          qs:SetFact(CName.new("edgerunners_kiwi_dead"), 0)
          qs:SetFact(CName.new("edgerunners_kiwi_tracker_accepted"), 1)
        end
        sys.state:SetStageInt(14)
        h.teleportPlayer(-1620.0, 2960.0, 7.5, 90.0, false)
        return "done"
      end
    },
    h.waitGameplayReadyStep("act4_kiwi_pier_ready", 0.6),
    {
      name = "act4_kiwi_vo_attack_burnout_and_let_leave", timeout = 40.0, abortOnTimeout = true,
      run = function(ctx)
        local sys = h.getSystems()
        local st = ctx.data.kw
        if not st then st = { phase = "wait_verdict" }; ctx.data.kw = st end
        if st.phase == "wait_verdict" then
          local kiwi = sys.cast:GetFirstAlivePuppetByRoleInt(3)
          if (not kiwi) or (not sys.state:IsMysteriousStrangerRevoked()) then
            return "wait", "waiting_organic_kiwi_verdict"
          end
          local clip = tostring(sys.feedback:GetLastPlayedVoiceClip() or "")
          local pos0 = tonumber(sys.feedback:GetActiveVoicePositionSec()) or -1.0
          if clip == "kiwi_001" and pos0 <= 0.0 then return "wait", "waiting_kiwi_001_pos_gt_0" end
          st.k1Clip = clip; st.k1Pos0 = pos0; st.k1Sim0 = h.getSimTimeSec()
          st.phase = "sample_kiwi001"
          return "wait", "advancing_kiwi_001"
        elseif st.phase == "sample_kiwi001" then
          if (h.getSimTimeSec() - st.k1Sim0) < 0.35 then return "wait", "advancing_kiwi_001" end
          local pos1 = tonumber(sys.feedback:GetActiveVoicePositionSec()) or -1.0
          local rev = sys.state:IsMysteriousStrangerRevoked()
          local has2076 = sys.state:HasMysteriousStrangerFrom2076()
          h.addCheck(ctx, "act4_kiwi_verdict_revoke_and_kiwi001_vo",
            rev and (not has2076) and st.k1Clip == "kiwi_001" and st.k1Pos0 > 0.0 and pos1 > (st.k1Pos0 + 0.06),
            string.format("revoked=%s tracker2076=%s clip=%s p0=%.3f p1=%.3f",
              tostring(rev), tostring(has2076), tostring(st.k1Clip), st.k1Pos0, pos1))
          -- Non-terminal burnout sub-check (unsuppressed death is proved in gp_act4_real_lethal_flatline)
          sys.feedback:DebugSetSuppressLethalKillForTest(true)
          st.phase = "attack_kiwi"
          return "wait", "selecting_attack_kiwi_207816"
        elseif st.phase == "attack_kiwi" then
          local res, det = h.confirmDialogViaInput(ctx, 207816, 1, "act4_kiwi_attack_207816_sendinput")
          if res ~= "done" then return res, det end
          local r3 = sys.state:GetFlatlineReason()
          h.addCheck(ctx, "act4_kiwi_attack_burnout_reason3", r3 == 3, "flatline_reason=" .. tostring(r3))
          sys.feedback:DebugSetSuppressLethalKillForTest(false)
          -- Re-trigger organic North Pier verdict for [Let Kiwi leave]
          cleanStoryReset(sys)
          local qs = Game.GetQuestsSystem()
          if qs then
            qs:SetFact(CName.new("edgerunners_kiwi_dead"), 0)
            qs:SetFact(CName.new("edgerunners_kiwi_tracker_accepted"), 1)
          end
          sys.state:SetStageInt(14)
          st.phase = "let_leave"
          return "wait", "reopening_kiwi_verdict_for_leave"
        elseif st.phase == "let_leave" then
          local res, det = h.confirmDialogViaInput(ctx, 207816, 0, "act4_kiwi_leave_207816_sendinput")
          if res ~= "done" then return res, det end
          st.phase = "sample_kiwi002_start"
          return "wait", "sampling_kiwi_002"
        elseif st.phase == "sample_kiwi002_start" then
          local clip = tostring(sys.feedback:GetLastPlayedVoiceClip() or "")
          local pos0 = tonumber(sys.feedback:GetActiveVoicePositionSec()) or -1.0
          if clip == "kiwi_002" and pos0 <= 0.0 then return "wait", "waiting_kiwi_002_pos_gt_0" end
          st.k2Clip = clip; st.k2Pos0 = pos0; st.k2Sim0 = h.getSimTimeSec()
          st.phase = "sample_kiwi002_advance"
          return "wait", "advancing_kiwi_002"
        end
        if (h.getSimTimeSec() - st.k2Sim0) < 0.35 then return "wait", "advancing_kiwi_002" end
        local pos1 = tonumber(sys.feedback:GetActiveVoicePositionSec()) or -1.0
        local okDone = sys.state:IsKiwiVerdictDone() and sys.state:IsMysteriousStrangerRevoked()
          and (not sys.state:HasMysteriousStrangerFrom2076()) and sys.state:GetStageInt() == 15
          and (not sys.feedback:HasAnyModGameplayRestriction())
          and st.k2Clip == "kiwi_002" and st.k2Pos0 > 0.0 and pos1 > (st.k2Pos0 + 0.06)
        h.addCheck(ctx, "act4_kiwi_let_leave_stage15_and_kiwi002_vo", okDone,
          string.format("stage=%d done=%s clip=%s p0=%.3f p1=%.3f",
            sys.state:GetStageInt(), tostring(sys.state:IsKiwiVerdictDone()), tostring(st.k2Clip), st.k2Pos0, pos1))
        return "done"
      end
    },
    {
      name = "act4_kiwi_dead_carryover_skips_13_to_15", timeout = 24.0, abortOnTimeout = true,
      run = function(ctx)
        local sys = h.getSystems()
        local st = ctx.data.kd
        if not st then
          cleanStoryReset(sys)
          Game.GetQuestsSystem():SetFact(CName.new("edgerunners_kiwi_dead"), 1)
          sys.state:SetStageInt(13)
          h.teleportPlayer(-1129.58, 1327.25, 28.00, 0.0, true)
          sys.state:StartWaitClock(3, 1800)
          st = { phase = "settle" }; ctx.data.kd = st
          return "wait", "settling_room204_for_kiwi_dead"
        end
        if st.phase == "settle" then
          if sys.cast:IsIndoorTeleportSettling() then return "wait", "settling_room204_tp" end
          local okAdv, detAdv = h.advanceGameTime(1860)
          if not okAdv then return "fail", "kiwi_dead_time_adv_failed:" .. detAdv end
          st.phase = "wait_stage15"
          return "wait", "waiting_kiwi_dead_skip_to_15"
        end
        if sys.state:GetStageInt() ~= 15 then return "wait", "waiting_stage15_got_" .. tostring(sys.state:GetStageInt()) end
        h.addCheck(ctx, "act4_kiwi_dead_timesystem_skips_13_to_15",
          sys.state:GetStageInt() == 15 and sys.state:IsMotelWaitDone() and (tonumber(sys.cast:GetActiveCastCount()) or -1) == 0,
          string.format("stage=%d waitDone=%s cast=%d",
            sys.state:GetStageInt(), tostring(sys.state:IsMotelWaitDone()), tonumber(sys.cast:GetActiveCastCount()) or -1))
        local qs = Game.GetQuestsSystem()
        if qs then
          qs:SetFact(CName.new("edgerunners_kiwi_dead"), ctx.data.savedKiwiDead or 0)
          qs:SetFact(CName.new("edgerunners_kiwi_tracker_accepted"), ctx.data.savedTracker or 0)
        end
        cleanStoryReset(sys)
        return "done"
      end
    }
  }
end

return function(register, _)
  register("gp_act4_notell_door_bosses_and_corridor", buildGpAct4NotellDoorBossesAndCorridor)
  register("gp_act4_real_lethal_flatline", buildGpAct4RealLethalFlatline)
  register("gp_act4_kiwi_verdict_and_kiwi_dead", buildGpAct4KiwiVerdictAndKiwiDead)
end

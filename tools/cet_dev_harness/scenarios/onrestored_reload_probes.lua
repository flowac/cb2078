-- Edgerunners 2078 - OnRestored Real F5 QuickSave + Load Matrix Probe (Dev-Only CET 1.39)
-- Loaded via loadfile from scenarios.lua; sandbox-safe, zero shortcuts or forced kills.

local function cleanStoryReset(sys)
  sys.encounter:DebugSetTestKickoffBypass(false)
  if sys.cast then sys.cast:DespawnAllActiveCast() end
  sys.encounter:DebugResetRuntimeState()
  sys.state:Reset2078StoryFacts()
  if sys.feedback then sys.feedback:SetVoicePackModeByName("FrenchVanilla") end
end

local function isSavingBlockedNow()
  local inCombat, locked = false, false
  pcall(function()
    local p = Game.GetPlayer()
    if p then inCombat = (p:IsInCombat() == true) end
  end)
  pcall(function()
    local slm = Game.GetSaveLocksManager()
    if slm then locked = (slm:IsSavingLocked() == true) end
  end)
  return (inCombat or locked), inCombat, locked
end

local function makeQuickSaveAndReloadStep(h, label, opts)
  local o = type(opts) == "table" and opts or {}
  local flushSec = tonumber(o.flushSec) or 1.0
  local allowSaveLockCheck = (o.skipCombatWait ~= true)
  local stKey = "_qsrl_" .. tostring(label)
  return {
    name = tostring(label),
    timeout = 95.0,
    abortOnTimeout = true,
    run = function(ctx, elapsed, dt)
      local sys = h.getSystems()
      local st = ctx.data[stKey]
      if not st then st = { phase = "prep", prepAt = elapsed }; ctx.data[stKey] = st end
      if st.phase == "prep" then
        if allowSaveLockCheck then
          local blocked, inC, lck = isSavingBlockedNow()
          if blocked then
            if (elapsed - st.prepAt) >= 2.5 and not st.steppedBack and type(o.onCombatBlocked) == "function" then
              st.steppedBack = true
              pcall(o.onCombatBlocked, sys, ctx)
            end
            return "wait", string.format("waiting_save_unlock_combat=%s_lock=%s", tostring(inC), tostring(lck))
          end
        end
        if sys.encounter then sys.encounter:ClearScrollableDialogHub(0) end
        if allowSaveLockCheck and (elapsed - st.prepAt) < 0.35 then
          return "wait", "settling_hud_before_f5"
        end
        local ss0 = h.getSaveCompleteState()
        st.gen0 = ss0.gen or 0
        st.hq0 = ss0.handleQuickSaveCount or 0
        st.phase = "send_f5"
        return "wait", "sending_f5_quicksave"
      elseif st.phase == "send_f5" then
        if sys.encounter then sys.encounter:ClearScrollableDialogHub(0) end
        local done, okF5, detF5 = h.requestKeyHold(ctx, "f5", 120, stKey .. "_f5")
        if not done then return "wait", "sending_f5_quicksave" end
        st.f5Ok = okF5
        st.f5Det = tostring(detF5 or "")
        st.f5SentAt = elapsed
        if okF5 then
          st.phase = "wait_f5"
          return "wait", "waiting_f5_saving_complete"
        end
        st.genBeforeCpp = (h.getSaveCompleteState().gen or st.gen0)
        st.phase = "fallback_cpp"
        return "wait", "f5_input_failed_trying_cpp_quicksave"
      elseif st.phase == "wait_f5" then
        local ss = h.getSaveCompleteState()
        if (ss.gen or 0) > st.gen0 then
          if ss.lastSaveSuccess then
            h.addCheck(ctx, label .. "_quicksave_verified", true,
              string.format("via=SendInput_F5 gen=%d->%d hq=%d->%d det=%s",
                st.gen0, ss.gen, st.hq0, ss.handleQuickSaveCount or 0, st.f5Det))
            st.savedAt = elapsed
            st.phase = "flush"
            return "wait", "flushing_verified_f5_quicksave"
          end
          st.f5FailLocks = tostring(ss.locks or "")
          st.genBeforeCpp = ss.gen
          st.phase = "fallback_cpp"
          return "wait", "f5_save_rejected_trying_cpp_quicksave"
        end
        if (elapsed - st.f5SentAt) >= 1.8 then
          st.genBeforeCpp = ss.gen or st.gen0
          st.phase = "fallback_cpp"
          return "wait", "f5_no_save_event_trying_cpp_quicksave"
        end
        return "wait", "waiting_f5_saving_complete"
      elseif st.phase == "fallback_cpp" then
        local okQ, detQ = h.requestQuickSave()
        st.cppOk = okQ
        st.cppDet = tostring(detQ or "")
        st.cppSentAt = elapsed
        if not okQ then
          ctx.data[stKey] = nil
          return "fail", string.format("quicksave_cpp_fallback_failed f5=%s(%s) cpp=%s",
            tostring(st.f5Ok), st.f5Det, st.cppDet)
        end
        st.phase = "wait_cpp"
        return "wait", "waiting_cpp_saving_complete"
      elseif st.phase == "wait_cpp" then
        local ss = h.getSaveCompleteState()
        local baseGen = st.genBeforeCpp or st.gen0
        if (ss.gen or 0) > baseGen then
          if ss.lastSaveSuccess then
            h.addCheck(ctx, label .. "_quicksave_verified", true,
              string.format("via=SystemRequestsHandler_QuickSave gen=%d->%d hq=%d->%d f5=%s(%s) cpp=%s",
                st.gen0, ss.gen, st.hq0, ss.handleQuickSaveCount or 0, tostring(st.f5Ok), st.f5Det, st.cppDet))
            st.savedAt = elapsed
            st.phase = "flush"
            return "wait", "flushing_verified_cpp_quicksave"
          end
          ctx.data[stKey] = nil
          return "fail", string.format("quicksave_engine_rejected locks=[%s] f5Locks=[%s] cpp=%s",
            tostring(ss.locks or ""), tostring(st.f5FailLocks or ""), st.cppDet)
        end
        if (elapsed - st.cppSentAt) >= 2.5 then
          local _, inC, lck = isSavingBlockedNow()
          ctx.data[stKey] = nil
          return "fail", string.format("quicksave_unverified_timeout gen=%d/%d hq=%d->%d inC=%s lck=%s f5=%s(%s) cpp=%s",
            ss.gen or 0, st.gen0, st.hq0, ss.handleQuickSaveCount or 0, tostring(inC), tostring(lck),
            tostring(st.f5Ok), st.f5Det, st.cppDet)
        end
        return "wait", "waiting_cpp_saving_complete"
      elseif st.phase == "flush" then
        if (elapsed - st.savedAt) < flushSec then return "wait", "waiting_quicksave_flush" end
        st.phase = "reload"
        return "wait", "reloading_latest_quicksave"
      end
      local res, det = h.reloadLatestQuickSaveStep(ctx, elapsed, dt)
      if res ~= "done" then return res, det end
      ctx.data[stKey] = nil
      return "done"
    end
  }
end

-- Probe 6: gp_onrestored_save_reload_matrix (runs on S1_FreeRoam_Base)
-- Verifies real QuickSave (F5) + load_save (OnRestored) across all 4 required checkpoints:
--   (a) mid-Warm-Up active cast/combat
--   (d) active wait-clock (Days + Sec target survives reload and expires via TimeSystem)
--   (c) edgerunners2078_knockout_pending == 1 (SanitizePlayerRestrictionsOnLoad)
--   (b) Konpeki Penthouse Z=308 (player & cast stay at Z~308 with director resumed)
-- Ordered (a) -> (d) -> (c) -> (b) so (a)/(d)/(c) stay on verified solid Watson ground before lifting to Z=308.
local function buildGpOnRestoredSaveReloadMatrix(h, params)
  local reloadSaveName = (params and params.reloadSaveName and tostring(params.reloadSaveName) ~= "")
    and tostring(params.reloadSaveName) or "ManualSave-900"
  return {
    h.waitGameplayReadyStep("onrestored_wait_ready", 0.5),
    {
      name = "onrestored_pre_quicksave_lock_guard", timeout = 120.0, abortOnTimeout = true,
      run = function(ctx, elapsed, dt)
        local st = ctx.data._preLock
        if not st then
          local locked = false
          pcall(function()
            local slm = Game.GetSaveLocksManager()
            if slm then locked = (slm:IsSavingLocked() == true) end
          end)
          pcall(function()
            if not locked and Game.IsSavingLocked then
              locked = (Game.IsSavingLocked() == true)
            end
          end)
          if not locked then
            return "done"
          end
          st = { reloading = true }
          ctx.data._preLock = st
        end
        local res, det = h.reloadNamedSaveStep(ctx, reloadSaveName, elapsed, dt)
        if res ~= "done" then return res, det end
        ctx.data._preLock = nil
        return "done"
      end
    },
    h.waitGameplayReadyStep("onrestored_post_lock_guard_ready", 0.5),
    -- (a) Mid-Warm-Up active cast/combat
    {
      name = "cp_a_setup_mid_warmup_active_cast", timeout = 24.0, abortOnTimeout = true,
      run = function(ctx)
        local sys = h.getSystems()
        if not ctx.data.cpAInit then
          ctx.data.cpAInit = true
          cleanStoryReset(sys)
          h.setFreeRoamSceneTier1()
          sys.state:SetStageInt(1)
          -- 49m from Warmup1Anchor (-1542.1, 993.0, 23.8): inside 52m trigger radius, out of instant aggro
          h.teleportPlayer(-1591.0, 993.0, 23.8, 0.0, false)
          return "wait", "teleporting_to_warmup1_edge"
        end
        if sys.cast:IsTeleportSettling() then return "wait", "settling_warmup1_edge" end
        local castCnt = tonumber(sys.cast:GetActiveCastCount()) or 0
        local enCnt = tonumber(sys.cast:GetActiveEnemyCount()) or 0
        if castCnt < 3 or enCnt < 1 then return "wait", string.format("waiting_warmup1_cast=%d_en=%d", castCnt, enCnt) end
        h.addCheck(ctx, "cp_a_pre_save_warmup_cast_active", true, string.format("stage=1 cast=%d enemies=%d", castCnt, enCnt))
        return "done"
      end
    },
    makeQuickSaveAndReloadStep(h, "cp_a_warmup_quicksave_reload", {
      flushSec = 1.0,
      onCombatBlocked = function(_, ctx)
        ctx.data.cpASteppedBack = true
        h.teleportPlayer(-1598.0, 993.0, 23.8, 0.0, false)
      end
    }),
    {
      name = "cp_a_verify_onrestored_warmup_recovered", timeout = 20.0, abortOnTimeout = true,
      run = function(ctx)
        local sys = h.getSystems()
        local st = sys.state:GetStageInt()
        local tick = (sys.encounter:IsDirectorTickActive() == true)
        if ctx.data.cpASteppedBack and not ctx.data.cpAReentered then
          ctx.data.cpAReentered = true
          h.teleportPlayer(-1591.0, 993.0, 23.8, 0.0, false)
          return "wait", "reentering_warmup1_radius_after_stepback"
        end
        if sys.cast:IsTeleportSettling() then return "wait", "settling_reenter_warmup1" end
        local castCnt = tonumber(sys.cast:GetActiveCastCount()) or 0
        local enCnt = tonumber(sys.cast:GetActiveEnemyCount()) or 0
        if castCnt < 3 or enCnt < 1 then
          return "wait", string.format("waiting_onrestored_warmup_respawn_st=%d_cast=%d_en=%d", st, castCnt, enCnt)
        end
        h.addCheck(ctx, "cp_a_onrestored_mid_warmup_cast_and_director_resumed",
          st == 1 and tick and castCnt >= 3 and enCnt >= 1,
          string.format("stage=%d tick=%s cast=%d enemies=%d", st, tostring(tick), castCnt, enCnt))
        return "done"
      end
    },
    -- (d) Active wait-clock (Days + Sec target survives reload and expires via TimeSystem)
    {
      name = "cp_d_setup_active_wait_clock", timeout = 16.0, abortOnTimeout = true,
      run = function(ctx)
        local sys = h.getSystems()
        cleanStoryReset(sys)
        h.setFreeRoamSceneTier1()
        sys.state:SetWarmupCount(2)
        sys.state:SetStageInt(3)
        sys.state:StartWaitClock(1, 1800)
        ctx.data.waitDay0 = sys.state:GetFactValue(CName.new("edgerunners2078_wait_target_day"))
        ctx.data.waitSec0 = sys.state:GetFactValue(CName.new("edgerunners2078_wait_target_sec"))
        local rem0 = tonumber(sys.state:GetWaitRemainingSeconds()) or 0
        local _, inC, lck = isSavingBlockedNow()
        h.addCheck(ctx, "cp_d_pre_save_wait_clock_armed",
          sys.state:GetWaitActive() == 1 and rem0 > 1500,
          string.format("wait=1 day=%d sec=%d rem=%d inC=%s lck=%s", ctx.data.waitDay0, ctx.data.waitSec0, rem0, tostring(inC), tostring(lck)))
        return "done"
      end
    },
    makeQuickSaveAndReloadStep(h, "cp_d_waitclock_quicksave_reload", { flushSec = 1.0 }),
    {
      name = "cp_d_verify_wait_clock_survives_reload_and_expires_via_timesystem", timeout = 24.0, abortOnTimeout = true,
      run = function(ctx)
        local sys = h.getSystems()
        local st = ctx.data.cpD
        if not st then
          local wa = sys.state:GetWaitActive()
          local d1 = sys.state:GetFactValue(CName.new("edgerunners2078_wait_target_day"))
          local s1 = sys.state:GetFactValue(CName.new("edgerunners2078_wait_target_sec"))
          local rem1 = tonumber(sys.state:GetWaitRemainingSeconds()) or 0
          h.addCheck(ctx, "cp_d_onrestored_wait_clock_target_preserved",
            wa == 1 and d1 == ctx.data.waitDay0 and s1 == ctx.data.waitSec0 and rem1 > 1400,
            string.format("wait=%d day=%d/%d sec=%d/%d rem=%d",
              wa, d1, ctx.data.waitDay0 or -1, s1, ctx.data.waitSec0 or -1, rem1))
          local okAdv, detAdv = h.advanceGameTime(1860)
          if not okAdv then return "fail", "cp_d_time_adv_failed:" .. detAdv end
          st = { phase = "wait_hub" }; ctx.data.cpD = st
          return "wait", "waiting_timesystem_expiry_hub_207801"
        end
        if tonumber(sys.encounter:GetActiveDialogHubId()) ~= 207801 then
          return "wait", "waiting_hub_207801_after_reload_expiry"
        end
        h.addCheck(ctx, "cp_d_onrestored_wait_clock_expired_via_timesystem",
          (tonumber(sys.state:GetWaitRemainingSeconds()) or -1) == 0 and tonumber(sys.encounter:GetActiveDialogHubId()) == 207801,
          "rem=0 hub=207801")
        return "done"
      end
    },
    -- (c) edgerunners2078_knockout_pending == 1 -> SanitizePlayerRestrictionsOnLoad (hub 207801 is already open on solid Watson street)
    {
      name = "cp_c_setup_knockout_pending_and_restrictions", timeout = 24.0, abortOnTimeout = true,
      run = function(ctx)
        local sys = h.getSystems()
        local st = ctx.data.cpC
        if not st then
          st = { phase = "disagree_207801" }; ctx.data.cpC = st
        end
        if st.phase == "disagree_207801" then
          local res, det = h.confirmDialogViaInput(ctx, 207801, 1, "cp_c_disagree_207801_sendinput")
          if res ~= "done" then return res, det end
          st.phase = "wait_ko_active"
          return "wait", "waiting_knockout_pending_1"
        end
        if not sys.state:IsKnockoutPending() or not sys.feedback:HasAnyModGameplayRestriction() then
          return "wait", "waiting_knockout_effects"
        end
        local _, inC, lck = isSavingBlockedNow()
        h.addCheck(ctx, "cp_c_pre_save_knockout_pending_and_restrictions_active", true,
          string.format("knockout_pending=1 hasModRestriction=true inC=%s lck=%s", tostring(inC), tostring(lck)))
        return "done"
      end
    },
    makeQuickSaveAndReloadStep(h, "cp_c_knockout_quicksave_reload", { flushSec = 0.5, skipCombatWait = true }),
    {
      name = "cp_c_verify_onrestored_sanitizes_knockout_restrictions", timeout = 14.0, abortOnTimeout = true,
      run = function(ctx, elapsed)
        local sys = h.getSystems()
        local p = Game.GetPlayer()
        local noW = p and (StatusEffectSystem.ObjectHasStatusEffect(p, TweakDBID.new("GameplayRestriction.NoWeapons")) == true) or false
        local noM = p and (StatusEffectSystem.ObjectHasStatusEffect(p, TweakDBID.new("GameplayRestriction.NoMovement")) == true) or false
        local jsh = p and (StatusEffectSystem.ObjectHasStatusEffect(p, TweakDBID.new("BaseStatusEffect.JohnnySicknessHeavy")) == true) or false
        local koPend = sys.state:IsKnockoutPending()
        local anyRestr = sys.feedback:HasAnyModGameplayRestriction()
        if (koPend or anyRestr or noW or noM or jsh) and elapsed < 2.5 then
          return "wait", string.format("waiting_deferred_knockout_sanitize koPend=%s any=%s", tostring(koPend), tostring(anyRestr))
        end
        local stageNow = sys.state:GetStageInt()
        local calledOff = sys.state:GetFactValue(CName.new("edgerunners2078_heist_called_off"))
        h.addCheck(ctx, "cp_c_onrestored_sanitized_knockout_restrictions",
          stageNow == 10 and calledOff == 1 and (not koPend) and (not anyRestr) and (not noW) and (not noM) and (not jsh),
          string.format("st=%d co=%d koPend=%s anyRestr=%s noW=%s noM=%s jsh=%s",
            stageNow, calledOff, tostring(koPend), tostring(anyRestr), tostring(noW), tostring(noM), tostring(jsh)))
        return "done"
      end
    },
    -- (b) Konpeki Penthouse Z=308 (player & cast stay at Z~308 with director resumed)
    {
      name = "cp_b_setup_konpeki_penthouse_z308", timeout = 45.0, abortOnTimeout = true,
      run = function(ctx)
        local sys = h.getSystems()
        local st = ctx.data.cpB
        if not st then
          cleanStoryReset(sys)
          h.setFreeRoamSceneTier1()
          sys.state:SetKingDead(false)
          sys.state:SetHasFlathead(true)
          sys.state:SetStageInt(6)
          h.teleportPlayer(-2278.0, 1696.0, 18.4, -62.0, false)
          st = { phase = "enter_207809" }; ctx.data.cpB = st
          return "wait", "moving_to_konpeki_waterfront"
        end
        if st.phase == "enter_207809" then
          if sys.cast:IsTeleportSettling() then return "wait", "settling_waterfront" end
          local res, det = h.confirmDialogViaInput(ctx, 207809, 0, "cp_b_enter_207809_sendinput")
          if res ~= "done" then return res, det end
          st.phase = "move_lift"
          return "wait", "settling_lobby_after_207809"
        elseif st.phase == "move_lift" then
          if sys.cast:IsIndoorTeleportSettling() then return "wait", "settling_lobby_tp" end
          h.teleportPlayer(-2228.35, 1769.23, 20.00, 0.0, true)
          st.phase = "lift_207810"
          return "wait", "moving_to_lobby_lift"
        elseif st.phase == "lift_207810" then
          if sys.cast:IsIndoorTeleportSettling() then return "wait", "settling_lift_tp" end
          local res, det = h.confirmDialogViaInput(ctx, 207810, 0, "cp_b_lift_207810_sendinput")
          if res ~= "done" then return res, det end
          st.phase = "wait_z308"
          return "wait", "settling_penthouse_z308"
        elseif st.phase == "wait_z308" then
          if sys.cast:IsIndoorTeleportSettling() or sys.state:GetStageInt() ~= 8 then
            return "wait", "settling_penthouse_z308"
          end
          local castCnt = tonumber(sys.cast:GetActiveCastCount()) or 0
          if castCnt < 2 then return "wait", "waiting_penthouse_cast_pre_save" end
          -- Step out of the Penthouse elevator cabin onto verified suite floor (CP2077 blocks F5 inside elevators)
          h.teleportPlayer(-2217.50, 1756.50, 307.75, -66.0, true)
          st.phase = "settle_suite_floor"
          return "wait", "stepping_out_of_elevator_to_penthouse_suite"
        end
        if sys.cast:IsIndoorTeleportSettling() then return "wait", "settling_suite_floor" end
        local castCnt = tonumber(sys.cast:GetActiveCastCount()) or 0
        sys.encounter:ClearScrollableDialogHub(0)
        local p = Game.GetPlayer()
        local pos = p and p:GetWorldPosition() or nil
        local _, inC, lck = isSavingBlockedNow()
        h.addCheck(ctx, "cp_b_pre_save_penthouse_z308_ready",
          pos ~= nil and math.abs(pos.z - 308.0) < 2.0 and castCnt >= 2,
          string.format("z=%.2f cast=%d inC=%s lck=%s hub=%d", pos and pos.z or -1, castCnt, tostring(inC), tostring(lck), tonumber(sys.encounter:GetActiveDialogHubId()) or -1))
        return "done"
      end
    },
    makeQuickSaveAndReloadStep(h, "cp_b_penthouse_quicksave_reload", { flushSec = 1.0 }),
    {
      name = "cp_b_verify_onrestored_penthouse_z308_and_cast", timeout = 24.0, abortOnTimeout = true,
      run = function(ctx)
        local sys = h.getSystems()
        local st = sys.state:GetStageInt()
        local tick = (sys.encounter:IsDirectorTickActive() == true)
        local castCnt = tonumber(sys.cast:GetActiveCastCount()) or 0
        local hana = sys.cast:GetFirstAlivePuppetByRoleInt(11)
        local yori = sys.cast:GetFirstAlivePuppetByRoleInt(10)
        local hubId = tonumber(sys.encounter:GetActiveDialogHubId()) or 0
        if st ~= 8 or castCnt < 2 or not hana or not yori or hubId ~= 207811 then
          return "wait", string.format("waiting_onrestored_z308_st=%d_cast=%d_hub=%d", st, castCnt, hubId)
        end
        local p = Game.GetPlayer()
        local pPos = p and p:GetWorldPosition() or nil
        local hPos = hana:GetWorldPosition()
        local yPos = yori:GetWorldPosition()
        local pOk = pPos ~= nil and math.abs(pPos.z - 308.0) < 2.0
        local cOk = hPos ~= nil and math.abs(hPos.z - 308.0) < 3.0 and yPos ~= nil and math.abs(yPos.z - 308.0) < 3.0
        h.addCheck(ctx, "cp_b_onrestored_penthouse_z308_player_cast_and_director",
          st == 8 and tick and pOk and cOk and hubId == 207811,
          string.format("st=%d tick=%s pZ=%.2f hZ=%.2f yZ=%.2f hub=%d cast=%d",
            st, tostring(tick), pPos and pPos.z or -1, hPos and hPos.z or -1, yPos and yPos.z or -1, hubId, castCnt))
        cleanStoryReset(sys)
        return "done"
      end
    }
  }
end

return function(register, _)
  register("gp_onrestored_save_reload_matrix", buildGpOnRestoredSaveReloadMatrix)
end

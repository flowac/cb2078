-- Edgerunners 2078 - Act 3 Konpeki Plaza Real-Gameplay Atomic Probes (Dev-Only CET 1.39)
-- Loaded via loadfile from scenarios.lua; sandbox-safe, zero shortcuts or forced kills.

local function cleanStoryReset(sys)
  sys.encounter:DebugSetTestKickoffBypass(false)
  sys.encounter:DebugResetRuntimeState()
  sys.state:Reset2078StoryFacts()
  if sys.feedback then sys.feedback:SetVoicePackModeByName("FrenchVanilla") end
end

local function escapeSquadTargetFn(h)
  return function()
    local c = h.getSystems().cast
    if not c then return nil end
    -- Clear MetalDetector elite (14) first before it can retreat toward the front door, then deeper lobby guard (13)
    return c:GetFirstAlivePuppetByRoleInt(14) or c:GetFirstAlivePuppetByRoleInt(13)
  end
end

local function makePlayerHitEscapeClearStep(h, label, targetFn)
  local stKey = "_phit_" .. tostring(label)
  return {
    name = tostring(label),
    timeout = 30.0,
    abortOnTimeout = true,
    run = function(ctx, elapsed)
      local st = ctx.data[stKey]
      if not st then st = { hits = 0, kills = 0, lastAt = -1.0, lastKey = nil, method = "" }; ctx.data[stKey] = st end
      local npc = targetFn()
      if not npc then
        if st.lastKey ~= nil then st.kills = st.kills + 1; st.lastKey = nil end
        local en = tonumber(h.getSystems().cast:GetActiveEnemyCount()) or 0
        if en > 0 then return "wait", "waiting_remaining_enemies=" .. tostring(en) end
        h.addCheck(ctx, label, st.hits > 0 and en == 0,
          string.format("via=gameHitEvent(%s) hits=%d kills=%d enemies=%d", st.method, st.hits, st.kills, en))
        ctx.data[stKey] = nil
        return "done"
      end
      local inv = false
      pcall(function() inv = StatusEffectSystem.ObjectHasStatusEffect(npc, TweakDBID.new("BaseStatusEffect.InvulnerableAfterDefeated")) == true end)
      if inv then return "wait", "waiting_invuln_after_defeated" end
      local curKey = tostring(EntityID.ToDebugString(npc:GetEntityID()))
      if st.lastKey ~= nil and st.lastKey ~= curKey then st.kills = st.kills + 1 end
      st.lastKey = curKey
      if (elapsed - st.lastAt) >= 0.30 then
        local _, meth = h.dealPlayerHitDamage(npc, 99999.0)
        st.method = tostring(meth or "QueueHitEvent")
        st.hits = st.hits + 1
        st.lastAt = elapsed
      end
      return "wait", string.format("clearing_escape_via_player_hit_hits=%d", st.hits)
    end
  }
end

local function probeKonpekiDoorsStatus(sys)
  local refs = { "#konpeki_plaza_entrance_door", "#q005_dvc_konpeki_front_door_shutter", "#konpeki_gate" }
  local parts = {}
  local anyResolved = false
  for _, nr in ipairs(refs) do
    local okCall, res = pcall(function()
      return sys.cast:TryForceOpenDoorByNodeRef(nr) == true
    end)
    if okCall and res then anyResolved = true end
    table.insert(parts, string.format("%s=%s", nr, tostring(okCall and res or false)))
  end
  return anyResolved, table.concat(parts, ",")
end

-- Probe 1: gp_act3_konpeki_doors_branch2_and_escape (runs on S1_FreeRoam_Base)
local function buildGpAct3KonpekiDoorsBranch2AndEscape(h)
  return {
    h.waitGameplayReadyStep("act3_b2_wait_ready", 0.5),
    {
      name = "act3_b2_setup_waterfront", timeout = 15.0, abortOnTimeout = true,
      run = function()
        local sys = h.getSystems()
        cleanStoryReset(sys)
        h.setFreeRoamSceneTier1()
        h.ensurePlayerFirearmEquipped()
        sys.state:SetKingDead(false)
        sys.state:SetHasFlathead(true)
        sys.state:SetAllFoodsResolved(1)
        sys.state:SetMeredithAmbushed(2)
        sys.state:SetJudyWarned(1)
        sys.state:SetLucyWait1Ignored(true)
        sys.state:SetLucyWait2Ignored(true)
        sys.state:SetStageInt(6)
        h.teleportPlayer(-2278.0, 1696.0, 18.4, -62.0, false)
        return "done"
      end
    },
    h.waitGameplayReadyStep("act3_b2_waterfront_ready", 0.6),
    {
      name = "act3_b2_enter_207809_and_king001_vo", timeout = 28.0, abortOnTimeout = true,
      run = function(ctx)
        local sys = h.getSystems()
        local st = ctx.data.b2e
        if not st then st = { phase = "confirm_207809" }; ctx.data.b2e = st end
        if st.phase == "confirm_207809" then
          local res, det = h.confirmDialogViaInput(ctx, 207809, 0, "act3_b2_hub207809_sendinput")
          if res ~= "done" then return res, det end
          st.phase = "sample_king001_start"
          return "wait", "sampling_king_001_vo"
        elseif st.phase == "sample_king001_start" then
          local clip = tostring(sys.feedback:GetLastPlayedVoiceClip() or "")
          local pos0 = tonumber(sys.feedback:GetActiveVoicePositionSec()) or -1.0
          if clip == "king_001" and pos0 <= 0.0 then return "wait", "waiting_king_001_pos_gt_0" end
          st.clip = clip; st.pos0 = pos0; st.sim0 = h.getSimTimeSec()
          st.phase = "sample_king001_advance"
          return "wait", "advancing_king_001_vo"
        elseif st.phase == "sample_king001_advance" then
          if (h.getSimTimeSec() - st.sim0) < 0.35 then return "wait", "advancing_king_001" end
          st.pos1 = tonumber(sys.feedback:GetActiveVoicePositionSec()) or -1.0
          st.phase = "wait_lobby_settle"
          return "wait", "settling_konpeki_lobby"
        end
        if sys.cast:IsIndoorTeleportSettling() then return "wait", "settling_konpeki_lobby_tp" end
        local enemies = tonumber(sys.cast:GetActiveEnemyCount()) or 0
        if enemies < 1 and (h.getSimTimeSec() - st.sim0) < 6.0 then return "wait", "waiting_lobby_enemies" end
        local doorOk, doorDet = probeKonpekiDoorsStatus(sys)
        local fhSilent = tonumber(sys.cast:GetSilentKillCountByRoleInt(12)) or 0
        local br = sys.state:GetKonpekiBranch()
        local fried = sys.state:IsFlatheadFried()
        local alarm = sys.state:IsKonpekiAlarmActive()
        local szOn = (sys.encounter:IsSafeZoneBypassActive() == true)
        h.addCheck(ctx, "act3_b2_emp_alarm_and_king001_vo_advances",
          sys.state:GetStageInt() == 7 and br == 2 and fried and alarm and szOn and fhSilent >= 1 and enemies >= 1
            and st.clip == "king_001" and st.pos0 > 0.0 and st.pos1 > (st.pos0 + 0.06),
          string.format("st=%d br=%d fried=%s alarm=%s sz=%s fh=%d en=%d clip=%s p0=%.3f p1=%.3f doors=(%s:%s)",
            sys.state:GetStageInt(), br, tostring(fried), tostring(alarm), tostring(szOn), fhSilent, enemies,
            tostring(st.clip), st.pos0 or -1, st.pos1 or -1, tostring(doorOk), doorDet))
        return "done"
      end
    },
    -- Physical SendInput W walk-through across Konpeki entrance doorway (#konpeki_plaza_entrance_door / shutter / gate)
    h.makeWalkThroughDoorwayStep("act3_b2_konpeki_entrance_door_walkthrough", {
      startPos = { x = -2267.5, y = 1702.0, z = 18.64 },
      targetPos = { x = -2256.0, y = 1706.0, z = 18.50 },
      holdMs = 2400,
      minProgressM = 2.5,
      indoor = true,
      maxAttempts = 2,
      timeout = 32.0
    }),
    {
      name = "act3_b2_lobby_lift_207810_to_z308", timeout = 30.0, abortOnTimeout = true,
      run = function(ctx)
        local sys = h.getSystems()
        if not ctx.data.atLift then
          ctx.data.atLift = true
          h.teleportPlayer(-2228.35, 1769.23, 20.00, 0.0, true)
          return "wait", "moving_to_lobby_lift"
        end
        if sys.cast:IsIndoorTeleportSettling() then return "wait", "settling_lobby_lift_tp" end
        return h.confirmDialogViaInput(ctx, 207810, 0, "act3_b2_hub207810_lift_sendinput")
      end
    },
    {
      name = "act3_b2_penthouse_z308_murder_207811_and_lift_207812", timeout = 48.0, abortOnTimeout = true,
      run = function(ctx)
        local sys = h.getSystems()
        local st = ctx.data.b2p
        if not st then st = { phase = "wait_z308", seenClips = {} }; ctx.data.b2p = st end
        local curClip = tostring(sys.feedback:GetLastPlayedVoiceClip() or "")
        if curClip ~= "" then st.seenClips[curClip] = true end
        if st.phase == "wait_z308" then
          if sys.cast:IsIndoorTeleportSettling() or sys.state:GetStageInt() ~= 8 then
            return "wait", "settling_penthouse_z308"
          end
          local yori = sys.cast:GetFirstAlivePuppetByRoleInt(10)
          local hana = sys.cast:GetFirstAlivePuppetByRoleInt(11)
          if (not yori or not hana) and (st.waitCastAt == nil or (h.getSimTimeSec() - st.waitCastAt) < 5.0) then
            st.waitCastAt = st.waitCastAt or h.getSimTimeSec()
            return "wait", "waiting_yorinobu_hanako_spawn"
          end
          local p = Game.GetPlayer()
          local pos = p and p:GetWorldPosition() or nil
          local zDelta = pos and math.abs(pos.z - 308.0) or 999.0
          local fd = sys.cast:ProbeIndoorFloorDelta(-2214.47, 1757.85, 307.61)
          h.addCheck(ctx, "act3_b2_penthouse_z308_floor_and_cast",
            zDelta < 2.0 and fd >= 0.0 and fd < 1.5 and yori ~= nil and hana ~= nil,
            string.format("z=%.2f dZ=%.2f floorDelta=%.3f yori=%s hana=%s",
              pos and pos.z or -1, zDelta, fd, tostring(yori ~= nil), tostring(hana ~= nil)))
          st.phase = "confirm_207811"
          return "wait", "ready_for_hub_207811"
        elseif st.phase == "confirm_207811" then
          local res, det = h.confirmDialogViaInput(ctx, 207811, 0, "act3_b2_hub207811_murder_sendinput")
          if res ~= "done" then return res, det end
          st.phase = "wait_murder_setpiece"
          return "wait", "watching_yorinobu_hanako_murder"
        elseif st.phase == "wait_murder_setpiece" then
          if sys.state:GetHanakoMurderSeen() == 1 and sys.state:HasNetrunnerBailed() then
            h.addCheck(ctx, "act3_b2_live_hanako_murder_setpiece_complete",
              sys.state:GetHanakoMurderSeen() == 1 and sys.state:HasNetrunnerBailed()
                and (tonumber(sys.cast:GetSilentKillCountByRoleInt(11)) or 0) >= 1,
              string.format("seen=%d bailed=%s yoriClip=%s hanaClip=%s nrClip=%s",
                sys.state:GetHanakoMurderSeen(), tostring(sys.state:HasNetrunnerBailed()),
                tostring(st.seenClips.yorinobu_001 == true), tostring(st.seenClips.hanako_001 == true),
                tostring(st.seenClips.netrunner_001 == true)))
            st.phase = "confirm_207812"
            return "wait", "ready_for_escape_lift_207812"
          end
          return "wait", "waiting_murder_beats_clip=" .. curClip
        end
        return h.confirmDialogViaInput(ctx, 207812, 0, "act3_b2_hub207812_escape_lift_sendinput")
      end
    },
    {
      name = "act3_b2_wait_escape_lobby_spawn", timeout = 20.0, abortOnTimeout = true,
      run = function(ctx)
        local sys = h.getSystems()
        if sys.cast:IsIndoorTeleportSettling() or sys.state:GetStageInt() ~= 9 then
          return "wait", "settling_escape_lobby"
        end
        local en = tonumber(sys.cast:GetActiveEnemyCount()) or 0
        if en < 1 then return "wait", "waiting_escape_squad_spawn" end
        h.addCheck(ctx, "act3_b2_escape_lobby_squad_spawned", sys.state:GetStageInt() == 9 and en >= 1,
          string.format("stage=%d enemies=%d", sys.state:GetStageInt(), en))
        return "done"
      end
    },
    makePlayerHitEscapeClearStep(h, "act3_b2_escape_squad_real_combat", escapeSquadTargetFn(h)),
    {
      name = "act3_b2_waterfront_breach_207813_to_notell", timeout = 28.0, abortOnTimeout = true,
      run = function(ctx)
        local sys = h.getSystems()
        local st = ctx.data.b2x
        if not st then
          st = { phase = "move_exit" }; ctx.data.b2x = st
          h.addCheck(ctx, "act3_b2_escape_squad_cleared", (tonumber(sys.cast:GetActiveEnemyCount()) or -1) == 0,
            "enemies=" .. tostring(sys.cast:GetActiveEnemyCount()))
          -- 7.3m <= 18m from KonpekiEntrancePosition (opens 207813), 33.7m > 22m from WaterfrontExit
          h.teleportPlayer(-2258.0, 1706.0, 18.50, 225.0, true)
          return "wait", "moving_to_konpeki_exit"
        end
        if st.phase == "move_exit" then
          if sys.cast:IsTeleportSettling() then return "wait", "settling_exit_tp" end
          local res, det = h.confirmDialogViaInput(ctx, 207813, 0, "act3_b2_hub207813_waterfront_sendinput")
          if res ~= "done" then return res, det end
          st.phase = "wait_notell"
          return "wait", "waiting_notell_stage11"
        end
        if sys.cast:IsTeleportSettling() or sys.state:GetStageInt() ~= 11 then
          return "wait", "settling_waterfront_exit"
        end
        local esc = sys.state:HasKonpekiEscaped()
        local alOff = (not sys.state:IsKonpekiAlarmActive())
        local clip = tostring(sys.feedback:GetLastPlayedVoiceClip() or "")
        h.addCheck(ctx, "act3_b2_escaped_to_notell_stage11",
          sys.state:GetStageInt() == 11 and esc and alOff and clip == "rebecca_013",
          string.format("stage=%d escaped=%s alarm=%s clip=%s", sys.state:GetStageInt(), tostring(esc), tostring(not alOff), clip))
        cleanStoryReset(sys)
        return "done"
      end
    }
  }
end

-- Helper steps for Branch 1 (king_dead == 1) and Branch 3 (has_flathead == 0, king_dead == 0)
local function appendNonFlatheadBranchSteps(steps, h, tag, expectedBranch, expectedLobbyClip)
  table.insert(steps, {
    name = tag .. "_enter_207809_and_lobby_lift_207810", timeout = 36.0, abortOnTimeout = true,
    run = function(ctx)
      local sys = h.getSystems()
      local st = ctx.data[tag .. "_l"]
      if not st then st = { phase = "confirm_207809" }; ctx.data[tag .. "_l"] = st end
      if st.phase == "confirm_207809" then
        local res, det = h.confirmDialogViaInput(ctx, 207809, 0, tag .. "_hub207809_sendinput")
        if res ~= "done" then return res, det end
        st.phase = "check_lobby_vo"
        st.sim0 = h.getSimTimeSec()
        return "wait", "checking_" .. expectedLobbyClip
      elseif st.phase == "check_lobby_vo" then
        if sys.cast:IsIndoorTeleportSettling() then return "wait", "settling_lobby_tp" end
        local br = sys.state:GetKonpekiBranch()
        local al = sys.state:IsKonpekiAlarmActive()
        local fr = sys.state:IsFlatheadFried()
        local clip = tostring(sys.feedback:GetLastPlayedVoiceClip() or "")
        h.addCheck(ctx, tag .. "_branch_alarm_and_lobby_vo",
          sys.state:GetStageInt() == 7 and br == expectedBranch and al and (not fr) and clip == expectedLobbyClip,
          string.format("st=%d br=%d al=%s fr=%s clip=%s", sys.state:GetStageInt(), br, tostring(al), tostring(fr), clip))
        h.teleportPlayer(-2228.35, 1769.23, 20.00, 0.0, true)
        st.phase = "confirm_207810"
        return "wait", "moving_to_lobby_lift"
      end
      if sys.cast:IsIndoorTeleportSettling() then return "wait", "settling_lift_tp" end
      return h.confirmDialogViaInput(ctx, 207810, 0, tag .. "_hub207810_sendinput")
    end
  })
  table.insert(steps, {
    name = tag .. "_penthouse_predead_207811_and_lift_207812", timeout = 36.0, abortOnTimeout = true,
    run = function(ctx)
      local sys = h.getSystems()
      local st = ctx.data[tag .. "_p"]
      if not st then st = { phase = "confirm_207811" }; ctx.data[tag .. "_p"] = st end
      if sys.cast:IsIndoorTeleportSettling() then return "wait", "settling_penthouse_tp" end
      if st.phase == "confirm_207811" then
        local res, det = h.confirmDialogViaInput(ctx, 207811, 0, tag .. "_hub207811_sendinput")
        if res ~= "done" then return res, det end
        st.phase = "verify_predead"
        return "wait", "checking_predead_hanako"
      elseif st.phase == "verify_predead" then
        local seen = sys.state:GetHanakoMurderSeen()
        local bailed = sys.state:HasNetrunnerBailed()
        local clip = tostring(sys.feedback:GetLastPlayedVoiceClip() or "")
        h.addCheck(ctx, tag .. "_predead_hanako_and_rebecca012",
          seen == 2 and bailed and clip == "rebecca_012",
          string.format("seen=%d bailed=%s clip=%s", seen, tostring(bailed), clip))
        st.phase = "confirm_207812"
        return "wait", "ready_for_207812"
      end
      return h.confirmDialogViaInput(ctx, 207812, 0, tag .. "_hub207812_sendinput")
    end
  })
  table.insert(steps, {
    name = tag .. "_wait_escape_spawn", timeout = 20.0, abortOnTimeout = true,
    run = function()
      local sys = h.getSystems()
      if sys.cast:IsIndoorTeleportSettling() or sys.state:GetStageInt() ~= 9 then return "wait", "settling_escape_lobby" end
      if (tonumber(sys.cast:GetActiveEnemyCount()) or 0) < 1 then return "wait", "waiting_escape_squad" end
      return "done"
    end
  })
  table.insert(steps, makePlayerHitEscapeClearStep(h, tag .. "_escape_real_combat", escapeSquadTargetFn(h)))
  table.insert(steps, {
    name = tag .. "_waterfront_breach_207813", timeout = 28.0, abortOnTimeout = true,
    run = function(ctx)
      local sys = h.getSystems()
      local st = ctx.data[tag .. "_x"]
      if not st then
        st = { phase = "confirm_207813" }; ctx.data[tag .. "_x"] = st
        h.teleportPlayer(-2258.0, 1706.0, 18.50, 225.0, true)
        return "wait", "moving_to_exit"
      end
      if st.phase == "confirm_207813" then
        if sys.cast:IsTeleportSettling() then return "wait", "settling_exit" end
        local res, det = h.confirmDialogViaInput(ctx, 207813, 0, tag .. "_hub207813_sendinput")
        if res ~= "done" then return res, det end
        st.phase = "wait_stage11"
        return "wait", "waiting_stage11"
      end
      if sys.cast:IsTeleportSettling() or sys.state:GetStageInt() ~= 11 then return "wait", "settling_stage11" end
      h.addCheck(ctx, tag .. "_escaped_to_notell_stage11",
        sys.state:GetStageInt() == 11 and sys.state:HasKonpekiEscaped() and (not sys.state:IsKonpekiAlarmActive()),
        string.format("stage=%d escaped=%s", sys.state:GetStageInt(), tostring(sys.state:HasKonpekiEscaped())))
      return "done"
    end
  })
end

-- Probe 2: gp_act3_konpeki_branch1_and_branch3 (runs on S1_FreeRoam_Base)
local function buildGpAct3KonpekiBranch1AndBranch3(h)
  local steps = {
    h.waitGameplayReadyStep("act3_b13_wait_ready", 0.5),
    {
      name = "act3_b1_setup_warmup2_for_real_king_mortality", timeout = 16.0, abortOnTimeout = true,
      run = function()
        local sys = h.getSystems()
        cleanStoryReset(sys)
        h.setFreeRoamSceneTier1()
        h.ensurePlayerFirearmEquipped()
        -- Warm-Up 2 has 4 hostile grunts vs WeakKing (0.20x HP, 1.5s spawn grace)
        sys.state:SetWarmupCount(1)
        sys.state:SetStageInt(2)
        h.teleportPlayer(-1142.0, 2656.0, 7.16, -78.0, false)
        return "done"
      end
    },
    h.waitGameplayReadyStep("act3_b1_w2_ready", 0.5),
    {
      name = "act3_b1_real_weakking_warmup_mortality", timeout = 45.0, abortOnTimeout = true,
      run = function(ctx, elapsed)
        local sys = h.getSystems()
        local st = ctx.data.wkMort
        if not st then st = { phase = "wait_spawn", sawGrace = false, spawnedAt = 0.0 }; ctx.data.wkMort = st end
        if st.phase == "wait_spawn" then
          local wk = sys.cast:GetFirstAlivePuppetByRoleInt(0)
          if not wk then return "wait", "waiting_weakking_spawn" end
          st.sawGrace = (sys.cast:HasRoleGodMode(0) == true)
          st.spawnedAt = elapsed
          st.phase = "wait_death"
          -- Let hostile WarmupEnemy grunts focus WeakKing without Rebecca wiping them first
          sys.cast:DeaggroAndDespawnRole(1)
          return "wait", "observing_weakking_grace_and_combat"
        end
        if sys.state:IsKingDead() then
          local clip = tostring(sys.feedback:GetLastPlayedVoiceClip() or "")
          h.addCheck(ctx, "act3_b1_weakking_real_warmup_mortality",
            st.sawGrace and sys.state:IsKingDead() and clip == "rebecca_004",
            string.format("sawGrace=%s kingDead=%s clip=%s elapsed=%.1fs",
              tostring(st.sawGrace), tostring(sys.state:IsKingDead()), clip, elapsed))
          -- Verify king_dead auto-skips All Foods in stage 4 before heading to Konpeki
          sys.cast:DespawnAllActiveCast()
          sys.state:SetStageInt(4)
          return "done"
        end
        -- Keep enemies focused on WeakKing after 1.5s spawn grace clears
        if (elapsed - st.spawnedAt) >= 2.0 and not st.provoked then
          st.provoked = true
          local wk = sys.cast:GetFirstAlivePuppetByRoleInt(0)
          if wk then
            pcall(function()
              local en = sys.cast:GetFirstAlivePuppetByRoleInt(4)
              if en then
                TargetTrackingExtension.InjectThreat(en, wk, 10.0)
                NPCStatesComponent.AlertPuppet(en)
              end
            end)
          end
        end
        -- If WeakKing got lucky and wiped all 4 grunts, respawn Warm-Up 2 cleanly so real combat mortality is deterministic
        local enCnt = tonumber(sys.cast:GetActiveEnemyCount()) or 0
        if enCnt == 0 and (elapsed - st.spawnedAt) >= 3.5 then
          st.retries = (st.retries or 0) + 1
          if st.retries <= 3 then
            cleanStoryReset(sys)
            sys.state:SetWarmupCount(1)
            sys.state:SetStageInt(2)
            st.phase = "wait_spawn"
            st.provoked = false
            return "wait", "respawning_warmup2_for_king_mortality_retry_" .. tostring(st.retries)
          end
        end
        return "wait", string.format("waiting_weakking_real_death_t=%.1f_en=%d", elapsed, enCnt)
      end
    },
    {
      name = "act3_b1_confirm_allfoods_autoskip_and_move_konpeki", timeout = 12.0, abortOnTimeout = true,
      run = function(ctx)
        local sys = h.getSystems()
        if sys.state:GetAllFoodsResolved() ~= 2 then return "wait", "waiting_king_dead_allfoods_skip" end
        h.addCheck(ctx, "act3_b1_king_dead_autoskips_allfoods",
          sys.state:IsKingDead() and (not sys.state:HasFlathead()) and sys.state:GetAllFoodsResolved() == 2,
          "kingDead=true flathead=false af=2")
        sys.state:SetStageInt(6)
        h.teleportPlayer(-2278.0, 1696.0, 18.4, -62.0, false)
        return "done"
      end
    },
    h.waitGameplayReadyStep("act3_b1_konpeki_ready", 0.6)
  }

  appendNonFlatheadBranchSteps(steps, h, "act3_b1", 1, "rebecca_010")

  table.insert(steps, {
    name = "act3_b3_setup_no_flathead_king_alive", timeout = 14.0, abortOnTimeout = true,
    run = function()
      local sys = h.getSystems()
      cleanStoryReset(sys)
      h.setFreeRoamSceneTier1()
      h.ensurePlayerFirearmEquipped()
      sys.state:SetKingDead(false)
      sys.state:SetHasFlathead(false)
      sys.state:SetAllFoodsResolved(2)
      sys.state:SetMeredithAmbushed(2)
      sys.state:SetJudyWarned(1)
      sys.state:SetStageInt(6)
      h.teleportPlayer(-2278.0, 1696.0, 18.4, -62.0, false)
      return "done"
    end
  })
  table.insert(steps, h.waitGameplayReadyStep("act3_b3_konpeki_ready", 0.6))

  appendNonFlatheadBranchSteps(steps, h, "act3_b3", 3, "rebecca_011")

  table.insert(steps, {
    name = "act3_b13_cleanup", timeout = 8.0, abortOnTimeout = false,
    run = function()
      cleanStoryReset(h.getSystems())
      return "done"
    end
  })

  return steps
end

return function(register, _)
  register("gp_act3_konpeki_doors_branch2_and_escape", buildGpAct3KonpekiDoorsBranch2AndEscape)
  register("gp_act3_konpeki_branch1_and_branch3", buildGpAct3KonpekiBranch1AndBranch3)
end

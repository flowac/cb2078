-- Edgerunners 2078 - Act 0 & Act 1 Real-Gameplay Atomic Probes (Dev-Only CET 1.39)
-- Loaded via loadfile from scenarios.lua; sandbox-safe, zero debug shortcuts.

local CB2076_GATE_FACTS = {
  "edgerunners_act1_path", "edgerunners_badlands_extraction_active", "edgerunners_triage_active",
  "edgerunners_mikoshi_raid_phase", "edgerunners_first_escape_phase", "edgerunners_q116_cyberspace_active",
  "edgerunners_corpo_plaza_resolved", "edgerunners_quest_failed",
  "edgerunners_rebecca_dead", "edgerunners_lucy_dead", "edgerunners_viktor_dead"
}

local function snapshotFacts(names)
  local saved, qs = {}, Game.GetQuestsSystem()
  if not qs then return saved end
  for _, n in ipairs(names) do saved[n] = tonumber(qs:GetFact(CName.new(n))) or 0 end
  return saved
end

local function restoreFacts(saved)
  local qs = Game.GetQuestsSystem()
  if not qs or type(saved) ~= "table" then return end
  for n, v in pairs(saved) do qs:SetFact(CName.new(n), tonumber(v) or 0) end
end

local function setFact(name, val)
  local qs = Game.GetQuestsSystem()
  if qs then qs:SetFact(CName.new(name), tonumber(val) or 0) end
end

local function cleanStoryReset(sys)
  sys.encounter:DebugSetTestKickoffBypass(false)
  sys.encounter:DebugResetRuntimeState()
  sys.state:Reset2078StoryFacts()
  if sys.feedback then sys.feedback:SetVoicePackModeByName("FrenchVanilla") end
end

local function dist2d(a, bx, by)
  if not a then return 9999.0 end
  local dx, dy = a.x - bx, a.y - by
  return math.sqrt(dx * dx + dy * dy)
end

local function trackVoSample(h, ctx)
  local fb = h.getSystems().feedback
  if not fb then return end
  local clip = tostring(fb:GetLastPlayedVoiceClip() or "")
  local pos = tonumber(fb:GetActiveVoicePositionSec()) or -1.0
  if pos > 0.0 and clip ~= "" then
    local prevMin = ctx.data.voSamples[clip .. "_min"]
    if prevMin == nil or pos < prevMin then ctx.data.voSamples[clip .. "_min"] = pos end
    local prevMax = ctx.data.voSamples[clip .. "_max"] or -1.0
    if pos > prevMax then ctx.data.voSamples[clip .. "_max"] = pos end
  end
end

-- Probe 1: freeroam_organic_kickoff (runs on S1_FreeRoam_Base)
local function buildFreeRoamOrganicKickoff(h)
  return {
    h.waitGameplayReadyStep("freeroam_wait_ready", 0.5),
    {
      name = "freeroam_organic_stage0_to_1", timeout = 22.0, abortOnTimeout = true,
      run = function(ctx, elapsed)
        local sys = h.getSystems()
        if not ctx.data.init then
          ctx.data.init = true
          ctx.data.savedCb = snapshotFacts(CB2076_GATE_FACTS)
          for _, n in ipairs(CB2076_GATE_FACTS) do setFact(n, 0) end
          cleanStoryReset(sys)
          local blocked = (sys.encounter:IsFreeRoamKickoffBlocked() == true)
          h.addCheck(ctx, "freeroam_not_q204_blocked", not blocked, "blocked=" .. tostring(blocked))
          if blocked then restoreFacts(ctx.data.savedCb); return "fail", "freeroam_save_blocked_by_kickoff_gate" end
          return "wait", "waiting_organic_director_kickoff"
        end
        local st = sys.state:GetStageInt()
        if st >= 1 then
          local tickActive = (sys.encounter:IsDirectorTickActive() == true)
          local jOk, jSt = h.checkJournalEntryState("quests/side_quest/edgerunners_2078/phase_step1/01_warmup_little_china", "gameJournalQuestObjective", "Active")
          local pOk, pSt = h.checkJournalEntryState("quests/side_quest/edgerunners_2078/phase_step1/01_warmup_little_china/pin_warmup_little_china", "gameJournalQuestMultiMapPin", "Active")
          h.addCheck(ctx, "freeroam_organic_kickoff_stage1", st == 1 and tickActive,
            string.format("stage=%d tickActive=%s elapsed=%.2fs", st, tostring(tickActive), elapsed))
          h.addCheck(ctx, "freeroam_organic_objective_and_pin_active", jOk and pOk,
            string.format("obj=%s pin=%s", tostring(jSt), tostring(pSt)))
          restoreFacts(ctx.data.savedCb)
          return "done"
        end
        return "wait", "waiting_stage_1_got_" .. tostring(st)
      end
    }
  }
end

-- Probe 2: gp_q204_and_cb2076_coinstall_gates (runs on S0_PostEnding_Base)
local function buildGpQ204AndCb2076CoinstallGates(h)
  return {
    h.waitGameplayReadyStep("q204_gates_wait_ready", 0.5),
    { name = "self_position_q204_pacifica", timeout = 12.0, abortOnTimeout = true, run = function()
      cleanStoryReset(h.getSystems()); h.teleportPlayer(-2477.21, -2440.08, 17.59, 0.0, false); return "done"
    end },
    h.waitGameplayReadyStep("q204_selfpos_tp_ready", 0.5),
    {
      name = "verify_q204_120m_pacifica_gate", timeout = 14.0, abortOnTimeout = true,
      run = function(ctx)
        local sys = h.getSystems()
        if not ctx.data.init then
          ctx.data.init = true
          ctx.data.savedCb = snapshotFacts(CB2076_GATE_FACTS)
          for _, n in ipairs(CB2076_GATE_FACTS) do setFact(n, 0) end
          cleanStoryReset(sys)
          ctx.data.sim0 = h.getSimTimeSec()
          return "wait", "holding_in_q204_apartment"
        end
        if (h.getSimTimeSec() - ctx.data.sim0) < 1.3 then return "wait", "verifying_q204_no_advance" end
        local p = Game.GetPlayer()
        local pos = p and p:GetWorldPosition() or nil
        local distQ = dist2d(pos, -2477.21, -2440.08)
        local blocked, st, castCnt = (sys.encounter:IsFreeRoamKickoffBlocked() == true), sys.state:GetStageInt(), tonumber(sys.cast:GetActiveCastCount()) or 0
        h.addCheck(ctx, "q204_120m_gate_holds_stage0", distQ < 120.0 and blocked and st == 0 and castCnt == 0,
          string.format("dist=%.1fm blocked=%s stage=%d cast=%d", distQ, tostring(blocked), st, castCnt))
        h.setFreeRoamSceneTier1()
        h.teleportPlayer(-1610.0, 993.0, 23.8, 0.0, false)
        return "done"
      end
    },
    h.waitGameplayReadyStep("q204_watson_tp_ready", 0.5),
    {
      name = "verify_cb2076_deferral_and_mortality_guards", timeout = 18.0, abortOnTimeout = true,
      run = function(ctx)
        local sys, st = h.getSystems(), ctx.data.cg
        if not st then
          st = { phase = "active_story", simAt = h.getSimTimeSec() }
          ctx.data.cg = st
          setFact("edgerunners_act1_path", 1); setFact("edgerunners_corpo_plaza_resolved", 0); setFact("edgerunners_quest_failed", 0)
          cleanStoryReset(sys)
          return "wait", "testing_cb2076_active_deferral"
        end
        if st.phase == "active_story" then
          if (h.getSimTimeSec() - st.simAt) < 1.1 then return "wait", "holding_active_cb2076" end
          local blkActive, stActive = (sys.encounter:IsFreeRoamKickoffBlocked() == true), sys.state:GetStageInt()
          setFact("edgerunners_corpo_plaza_resolved", 1)
          local blkResolved = (sys.encounter:IsFreeRoamKickoffBlocked() == true)
          h.addCheck(ctx, "cb2076_active_story_deferral_guard", blkActive and stActive == 0 and (not blkResolved),
            string.format("blkActive=%s stage=%d blkResolved=%s", tostring(blkActive), stActive, tostring(blkResolved)))

          setFact("edgerunners_act1_path", 0); setFact("edgerunners_corpo_plaza_resolved", 0)
          setFact("edgerunners_rebecca_dead", 1); sys.state:SetStageInt(0)
          local blkReb = (sys.encounter:IsFreeRoamKickoffBlocked() == true)
          setFact("edgerunners_rebecca_dead", 0)
          setFact("edgerunners_lucy_dead", 1); sys.state:SetStageInt(0)
          local blkLucy = (sys.encounter:IsFreeRoamKickoffBlocked() == true)
          setFact("edgerunners_lucy_dead", 0)
          h.addCheck(ctx, "cb2076_rebecca_and_lucy_mortality_guards", blkReb and blkLucy,
            string.format("rebeccaDeadBlk=%s lucyDeadBlk=%s", tostring(blkReb), tostring(blkLucy)))

          sys.state:SetStageInt(0)
          st.phase = "wait_organic_stage1"
          return "wait", "waiting_organic_kickoff_after_guards_clear"
        end
        if sys.state:GetStageInt() >= 1 then
          h.addCheck(ctx, "organic_kickoff_after_cb2076_clear", sys.state:GetStageInt() == 1, "stage=" .. tostring(sys.state:GetStageInt()))
          return "done"
        end
        return "wait", "waiting_stage1_after_cb2076_clear"
      end
    },
    {
      name = "verify_viktor_mortality_vo_guard_real_collapse", timeout = 28.0, abortOnTimeout = true,
      run = function(ctx, elapsed)
        local sys, st = h.getSystems(), ctx.data.vik
        if not st then
          st = { phase = "expire_clock" }; ctx.data.vik = st
          cleanStoryReset(sys); setFact("edgerunners_viktor_dead", 1)
          sys.state:SetWarmupCount(2); sys.state:SetStageInt(3); sys.state:StartWaitClock(1, 1800)
          local okAdv, advDet = h.advanceGameTime(1860)
          if not okAdv then restoreFacts(ctx.data.savedCb); return "fail", "time_advance_failed:" .. advDet end
          return "wait", "waiting_lucy_hub_for_viktor_guard"
        end
        if st.phase == "expire_clock" then
          local res, det = h.confirmDialogViaInput(ctx, 207801, 1, "vik_guard_disagree_sendinput")
          if res ~= "done" then return res, det end
          st.phase = "wait_wakeup"; st.disagreeAt = elapsed
          return "wait", "waiting_system_collapse_to_vik_clinic"
        end
        if (elapsed - st.disagreeAt) < 3.2 then return "wait", "settling_collapse_timer" end
        if sys.state:IsKnockoutPending() or sys.cast:IsIndoorTeleportSettling() then return "wait", "waiting_vik_indoor_settle" end
        local p = Game.GetPlayer()
        local pos = p and p:GetWorldPosition() or nil
        local zDelta = pos and math.abs(pos.z - 11.65) or 999.0
        local lastClip = tostring(sys.feedback:GetLastPlayedVoiceClip() or "")
        h.addCheck(ctx, "viktor_dead_suppresses_viktor_001_vo",
          zDelta < 2.0 and (not sys.state:IsKnockoutPending()) and (lastClip ~= "viktor_001"),
          string.format("z=%.2f zDelta=%.2f lastClip=%s", pos and pos.z or -1, zDelta, lastClip))
        restoreFacts(ctx.data.savedCb)
        cleanStoryReset(sys)
        return "done"
      end
    }
  }
end

-- Probe 3: gp_act1_warmups_real_combat (runs on S1_FreeRoam_Base)
local function buildGpAct1WarmupsRealCombat(h)
  return {
    h.waitGameplayReadyStep("wcombat_wait_ready", 0.5),
    {
      name = "leave_q204_to_watson", timeout = 14.0, abortOnTimeout = true,
      run = function(ctx)
        local sys = h.getSystems()
        ctx.data.voSamples = {}
        cleanStoryReset(sys)
        h.teleportPlayer(-1610.0, 993.0, 23.8, 0.0, false)
        return "done"
      end
    },
    h.waitGameplayReadyStep("wcombat_watson_tp_ready", 0.5),
    {
      name = "organic_kickoff_and_prep_firearm", timeout = 20.0, abortOnTimeout = true,
      run = function(ctx)
        local sys = h.getSystems()
        if not ctx.data.init then
          ctx.data.init = true
          h.setFreeRoamSceneTier1()
          h.ensurePlayerFirearmEquipped()
          return "wait", "waiting_organic_stage1"
        end
        if sys.state:GetStageInt() == 1 then
          h.addCheck(ctx, "act1_organic_stage1_kickoff", true, "stage=1")
          h.teleportPlayer(-1552.0, 993.0, 23.8, 0.0, false)
          return "done"
        end
        return "wait", "waiting_organic_stage1"
      end
    },
    h.waitGameplayReadyStep("w1_tp_ready", 0.35),
    {
      name = "warmup1_spawn_attitudes_and_vo_rebecca001", timeout = 18.0, abortOnTimeout = true,
      run = function(ctx)
        local sys = h.getSystems()
        local en, reb = sys.cast:GetFirstAlivePuppetByRoleInt(4), sys.cast:GetFirstAlivePuppetByRoleInt(1)
        if not en or not reb then return "wait", "waiting_warmup1_cast" end
        local clip, pos = tostring(sys.feedback:GetLastPlayedVoiceClip() or ""), tonumber(sys.feedback:GetActiveVoicePositionSec()) or -1.0
        if clip == "rebecca_001" and pos <= 0.0 then return "wait", "waiting_rebecca_001_pos_gt_0" end
        local rebAtt, enAtt = h.getNpcAttitude(reb), h.getNpcAttitude(en)
        ctx.data.voSamples.rebecca_001_start = pos
        h.addCheck(ctx, "warmup1_cast_attitudes_and_rebecca001_started",
          sys.state:GetStageInt() == 1 and string.find(rebAtt, "Friendly", 1, true) ~= nil
            and string.find(enAtt, "Hostile", 1, true) ~= nil and clip == "rebecca_001" and pos > 0.0,
          string.format("stage=%d reb=%s en=%s clip=%s pos=%.3f", sys.state:GetStageInt(), rebAtt, enAtt, clip, pos))
        return "done"
      end
    },
    h.makeFirearmCombatStep("warmup1_real_firearm_clear", 4, {
      maxKills = 8, maxBurstsPerTarget = 18, burstHoldMs = 650, idealRangeM = 3.2, indoor = false, timeout = 85.0,
      onAfterBurst = function(ctx) trackVoSample(h, ctx) end
    }),
    {
      name = "warmup1_clear_vo_rebecca002_and_move_w2", timeout = 18.0, abortOnTimeout = true,
      run = function(ctx)
        local sys = h.getSystems()
        trackVoSample(h, ctx)
        if sys.state:GetStageInt() < 2 then return "wait", "waiting_warmup1_clear_stage2" end
        local fb, st = sys.feedback, ctx.data.w1vo
        local curClip = tostring(fb:GetLastPlayedVoiceClip() or "")
        local curPos = tonumber(fb:GetActiveVoicePositionSec()) or -1.0
        if not st then
          local preMax = ctx.data.voSamples.rebecca_002_max or -1.0
          if curPos <= 0.0 and preMax <= 0.0 then return "wait", "waiting_rebecca_002_pos_start" end
          local startPos = curPos > 0.0 and curPos or (ctx.data.voSamples.rebecca_002_min or preMax)
          st = { pos0 = startPos, maxPos = math.max(curPos, preMax), sim0 = h.getSimTimeSec(), clip = curClip }
          ctx.data.w1vo = st
          return "wait", "sampling_rebecca_002_advance"
        end
        if curPos > st.maxPos then st.maxPos = curPos end
        if (h.getSimTimeSec() - st.sim0) < 0.25 and (curPos > 0.0 or st.maxPos <= (st.pos0 + 0.08)) then
          return "wait", "advancing_rebecca_002"
        end
        local bestPos = math.max(curPos, st.maxPos, ctx.data.voSamples.rebecca_002_max or -1.0)
        local minPos = math.min(st.pos0, ctx.data.voSamples.rebecca_002_min or st.pos0)
        local r1Max = ctx.data.voSamples.rebecca_001_max or ctx.data.voSamples.rebecca_001_start or -1.0
        local voOk = (st.clip == "rebecca_002") and (bestPos > (minPos + 0.06) or bestPos >= 0.15)
        h.addCheck(ctx, "warmup1_cleared_stage2_vo_rebecca002_advances",
          sys.state:GetStageInt() == 2 and sys.state:GetWarmupCount() == 1 and voOk,
          string.format("stage=%d wc=%d clip=%s p0=%.3f pBest=%.3f r001Max=%.3f",
            sys.state:GetStageInt(), sys.state:GetWarmupCount(), st.clip, minPos, bestPos, r1Max))
        return "done"
      end
    },
    {
      name = "heal_between_warmups_and_move_w2", timeout = 12.0, abortOnTimeout = false,
      run = function(ctx, elapsed)
        local p, sps = Game.GetPlayer(), Game.GetStatPoolsSystem()
        local hp = (p and sps) and (tonumber(sps:GetStatPoolValue(p:GetEntityID(), gamedataStatPoolType.Health, true)) or 100.0) or 100.0
        if hp < 85.0 and not ctx.data.healedW1 then
          local done = h.sendHardwareKeyStep(ctx, "x", 1, "w1_heal_x")
          if not done then return "wait", "pressing_x_inhaler" end
          ctx.data.healedW1 = true; ctx.data.healAt = elapsed
          return "wait", "settling_inhaler_heal"
        end
        if ctx.data.healedW1 and hp < 85.0 and (elapsed - (ctx.data.healAt or 0.0)) < 2.5 then
          return "wait", string.format("regenerating_hp=%.1f", hp)
        end
        h.teleportPlayer(-1134.0, 2662.0, 7.16, -78.0, false)
        return "done"
      end
    },
    h.waitGameplayReadyStep("w2_tp_ready", 0.35),
    {
      name = "warmup2_spawn_and_vo_rebecca003", timeout = 18.0, abortOnTimeout = true,
      run = function(ctx)
        local sys = h.getSystems()
        if not sys.cast:GetFirstAlivePuppetByRoleInt(4) then return "wait", "waiting_warmup2_enemies" end
        local clip, pos = tostring(sys.feedback:GetLastPlayedVoiceClip() or ""), tonumber(sys.feedback:GetActiveVoicePositionSec()) or -1.0
        if (clip == "rebecca_003" or clip == "rebecca_004") and pos <= 0.0 then return "wait", "waiting_rebecca_003_pos_gt_0" end
        ctx.data.voSamples.rebecca_003_start = pos
        h.addCheck(ctx, "warmup2_spawned_and_vo_rebecca003_started",
          (clip == "rebecca_003" or clip == "rebecca_004") and pos > 0.0,
          string.format("clip=%s pos=%.3f enemies=%d", clip, pos, tonumber(sys.cast:GetActiveEnemyCount()) or 0))
        return "done"
      end
    },
    h.makeFirearmCombatStep("warmup2_real_firearm_clear", 4, {
      maxKills = 10, maxBurstsPerTarget = 18, burstHoldMs = 650, idealRangeM = 3.2, indoor = false, timeout = 95.0,
      onAfterBurst = function(ctx) trackVoSample(h, ctx) end
    }),
    {
      name = "warmup2_clear_vo_rebecca005_and_lucy_wait1", timeout = 20.0, abortOnTimeout = true,
      run = function(ctx)
        local sys = h.getSystems()
        trackVoSample(h, ctx)
        if sys.state:GetStageInt() < 3 then return "wait", "waiting_warmup2_clear_stage3" end
        local fb, st = sys.feedback, ctx.data.w2vo
        local curClip = tostring(fb:GetLastPlayedVoiceClip() or "")
        local curPos = tonumber(fb:GetActiveVoicePositionSec()) or -1.0
        if not st then
          local preMax = ctx.data.voSamples.rebecca_005_max or -1.0
          if curPos <= 0.0 and preMax <= 0.0 then return "wait", "waiting_rebecca_005_pos_start" end
          local startPos = curPos > 0.0 and curPos or (ctx.data.voSamples.rebecca_005_min or preMax)
          st = { pos0 = startPos, maxPos = math.max(curPos, preMax), sim0 = h.getSimTimeSec(), clip = curClip }
          ctx.data.w2vo = st
          return "wait", "sampling_rebecca_005_advance"
        end
        if curPos > st.maxPos then st.maxPos = curPos end
        if (h.getSimTimeSec() - st.sim0) < 0.25 and (curPos > 0.0 or st.maxPos <= (st.pos0 + 0.08)) then
          return "wait", "advancing_rebecca_005"
        end
        local bestPos = math.max(curPos, st.maxPos, ctx.data.voSamples.rebecca_005_max or -1.0)
        local minPos = math.min(st.pos0, ctx.data.voSamples.rebecca_005_min or st.pos0)
        local msgOk, msgSt = h.checkJournalEntryState("contacts/edgerunners2078_lucy/conv_lucy_step1/msg_lucy_wait1", "gameJournalPhoneMessage", "Active")
        local r3Max = ctx.data.voSamples.rebecca_003_max or ctx.data.voSamples.rebecca_003_start or -1.0
        local r4Max = ctx.data.voSamples.rebecca_004_max or -1.0
        local voOk = (st.clip == "rebecca_005") and (bestPos > (minPos + 0.06) or bestPos >= 0.15)
        h.addCheck(ctx, "warmup2_cleared_to_lucy_wait1_and_rebecca005_advances",
          sys.state:GetStageInt() == 3 and sys.state:GetWarmupCount() == 2 and sys.state:GetWaitActive() == 1
            and msgOk and voOk,
          string.format("stage=%d wc=%d wait=%d sms=%s clip=%s p0=%.3f pBest=%.3f r003Max=%.3f r004Max=%.3f",
            sys.state:GetStageInt(), sys.state:GetWarmupCount(), sys.state:GetWaitActive(),
            tostring(msgSt), st.clip, minPos, bestPos, r3Max, r4Max))
        cleanStoryReset(sys)
        return "done"
      end
    }
  }
end

-- Probe 4: gp_act1_lucy_wait1_time_and_hub (runs on S1_FreeRoam_Base)
local function buildGpAct1LucyWait1TimeAndHub(h)
  return {
    h.waitGameplayReadyStep("wait1_hub_wait_ready", 0.5),
    {
      name = "setup_watson_for_lucy_wait1_accept", timeout = 18.0, abortOnTimeout = true,
      run = function(ctx)
        local sys = h.getSystems()
        ctx.data.savedVik = snapshotFacts({ "edgerunners_viktor_dead" })
        setFact("edgerunners_viktor_dead", 0)
        cleanStoryReset(sys); h.setFreeRoamSceneTier1()
        h.teleportPlayer(-1610.0, 993.0, 23.8, 0.0, false)
        return "done"
      end
    },
    h.waitGameplayReadyStep("wait1_watson_tp_ready", 0.5),
    {
      name = "wait1_real_time_expiry_and_scroll_up_down_accept", timeout = 28.0, abortOnTimeout = true,
      run = function(ctx, elapsed)
        local sys, st = h.getSystems(), ctx.data.brA
        if not st then
          st = { phase = "wait_hub" }; ctx.data.brA = st
          sys.state:SetWarmupCount(2); sys.state:SetStageInt(3); sys.state:StartWaitClock(1, 1800)
          local remBefore = tonumber(sys.state:GetWaitRemainingSeconds()) or 0
          local okAdv, advDet = h.advanceGameTime(1860)
          local remAfter = tonumber(sys.state:GetWaitRemainingSeconds()) or -1
          h.addCheck(ctx, "wait1_real_timesystem_expiry_accept", okAdv and remBefore > 1500 and remAfter == 0,
            string.format("rem=%d->%d %s", remBefore, remAfter, advDet))
          return "wait", "waiting_lucy_hub_207801"
        end
        if st.phase == "wait_hub" then
          if tonumber(sys.encounter:GetActiveDialogHubId()) ~= 207801 then return "wait", "waiting_hub_207801" end
          st.phase = "scroll_down"; return "wait", "testing_scroll_down"
        elseif st.phase == "scroll_down" then
          local done, okS, det = h.sendHardwareKeyStep(ctx, "down", 1, "w1_acc_down")
          if not done then return "wait", "sending_down" end
          if not okS then return "fail", "down_failed:" .. tostring(det) end
          st.phase = "check_idx1"; st.phaseAt = elapsed; return "wait", "checking_idx_1"
        elseif st.phase == "check_idx1" then
          if (tonumber(sys.encounter:GetActiveDialogSelectedIndex()) or -1) == 1 then
            st.sawIdx1 = true; st.phase = "scroll_up"; return "wait", "testing_scroll_up"
          end
          if (elapsed - st.phaseAt) >= 2.0 then return "fail", "scroll_down_did_not_select_1" end
          return "wait", "waiting_idx_1"
        elseif st.phase == "scroll_up" then
          local done, okS, det = h.sendHardwareKeyStep(ctx, "up", 1, "w1_acc_up")
          if not done then return "wait", "sending_up" end
          if not okS then return "fail", "up_failed:" .. tostring(det) end
          st.phase = "check_idx0"; st.phaseAt = elapsed; return "wait", "checking_idx_0"
        elseif st.phase == "check_idx0" then
          if (tonumber(sys.encounter:GetActiveDialogSelectedIndex()) or -1) == 0 then
            h.addCheck(ctx, "hub_207801_scroll_down_and_up_verified", st.sawIdx1 == true, "0->1->0")
            st.phase = "apply_accept"; return "wait", "applying_accept"
          end
          if (elapsed - st.phaseAt) >= 2.0 then return "fail", "scroll_up_did_not_select_0" end
          return "wait", "waiting_idx_0"
        elseif st.phase == "apply_accept" then
          local res, det = h.confirmDialogViaInput(ctx, 207801, 0, "wait1_accept_sendinput")
          if res ~= "done" then return res, det end
          st.phase = "verify_accept"; st.doneAt = elapsed; return "wait", "settling_accept_calloff"
        end
        if (elapsed - st.doneAt) < 1.2 then return "wait", "verifying_idle_tick_stop" end
        local stageEnd = sys.state:GetStageInt()
        local calledOff = sys.state:GetFactValue(CName.new("edgerunners2078_heist_called_off"))
        local disagreed = sys.state:GetFactValue(CName.new("edgerunners2078_lucy_wait1_disagreed"))
        local tickStopped = (sys.encounter:IsDirectorTickActive() == false)
        local smsOk, smsSt = h.checkJournalEntryState("contacts/edgerunners2078_lucy/conv_lucy_step1/msg_lucy_called_off_accept", "gameJournalPhoneMessage", "Active")
        h.addCheck(ctx, "wait1_accept_calloff_stage10_and_tick_stopped",
          stageEnd == 10 and calledOff == 1 and disagreed == 0 and tickStopped and smsOk,
          string.format("stage=%d calledOff=%d disagreed=%d tickStopped=%s sms=%s", stageEnd, calledOff, disagreed, tostring(tickStopped), tostring(smsSt)))
        return "done"
      end
    },
    {
      name = "wait1_real_time_expiry_disagree_and_vik_wakeup", timeout = 32.0, abortOnTimeout = true,
      run = function(ctx, elapsed)
        local sys, st = h.getSystems(), ctx.data.brB
        if not st then
          st = { phase = "confirm_disagree" }; ctx.data.brB = st
          cleanStoryReset(sys); setFact("edgerunners_viktor_dead", 0)
          sys.state:SetWarmupCount(2); sys.state:SetStageInt(3); sys.state:StartWaitClock(1, 1800)
          local okAdv, advDet = h.advanceGameTime(1860)
          if not okAdv then restoreFacts(ctx.data.savedVik); return "fail", "time_advance_b_failed:" .. advDet end
          return "wait", "waiting_hub_207801_disagree"
        end
        if st.phase == "confirm_disagree" then
          local res, det = h.confirmDialogViaInput(ctx, 207801, 1, "wait1_disagree_sendinput")
          if res ~= "done" then return res, det end
          st.phase = "wait_wakeup"; st.disagreeAt = elapsed; return "wait", "waiting_system_collapse_vik_wakeup"
        elseif st.phase == "wait_wakeup" then
          local clipNow = tostring(sys.feedback:GetLastPlayedVoiceClip() or "")
          if clipNow ~= "viktor_001" then
            if (elapsed - st.disagreeAt) < 2.2 then return "wait", "waiting_collapse_delay" end
            return "wait", "waiting_viktor_001_start"
          end
          local pos0 = tonumber(sys.feedback:GetActiveVoicePositionSec()) or -1.0
          if pos0 <= 0.0 then return "wait", "waiting_viktor_001_pos" end
          st.vikPos0 = pos0; st.vikSim0 = h.getSimTimeSec(); st.phase = "verify_vik_vo"
          return "wait", "sampling_viktor_001_advance"
        elseif st.phase == "verify_vik_vo" then
          if (h.getSimTimeSec() - st.vikSim0) < 0.45 then return "wait", "advancing_viktor_001" end
          st.vikPos1 = tonumber(sys.feedback:GetActiveVoicePositionSec()) or -1.0
          st.phase = "wait_indoor_settle"
          return "wait", "settling_vik_indoor_tp"
        end
        if sys.state:IsKnockoutPending() or sys.cast:IsIndoorTeleportSettling() then return "wait", "settling_vik_indoor_tp" end
        local p = Game.GetPlayer()
        local pos = p and p:GetWorldPosition() or nil
        local zDelta = pos and math.abs(pos.z - 11.65) or 999.0
        local vikPos1 = st.vikPos1 or -1.0
        local clip = tostring(sys.feedback:GetLastPlayedVoiceClip() or "")
        local noRestr = (sys.feedback:HasAnyModGameplayRestriction() == false)
        local calledOff = sys.state:GetFactValue(CName.new("edgerunners2078_heist_called_off"))
        local disagreed = sys.state:GetFactValue(CName.new("edgerunners2078_lucy_wait1_disagreed"))
        h.addCheck(ctx, "wait1_disagree_vik_indoor_wakeup_and_viktor001_vo",
          zDelta < 2.0 and (not sys.state:IsKnockoutPending()) and noRestr
            and sys.state:GetStageInt() == 10 and calledOff == 1 and disagreed == 1
            and clip == "viktor_001" and vikPos1 > (st.vikPos0 + 0.10),
          string.format("z=%.2f dZ=%.2f stage=%d co=%d dis=%d restr=%s clip=%s p0=%.3f p1=%.3f",
            pos and pos.z or -1, zDelta, sys.state:GetStageInt(), calledOff, disagreed, tostring(not noRestr), clip, st.vikPos0, vikPos1))
        restoreFacts(ctx.data.savedVik); cleanStoryReset(sys)
        return "done"
      end
    }
  }
end

return function(register, _)
  register("freeroam_organic_kickoff", buildFreeRoamOrganicKickoff)
  register("gp_q204_and_cb2076_coinstall_gates", buildGpQ204AndCb2076CoinstallGates)
  register("gp_act1_warmups_real_combat", buildGpAct1WarmupsRealCombat)
  register("gp_act1_lucy_wait1_time_and_hub", buildGpAct1LucyWait1TimeAndHub)
end

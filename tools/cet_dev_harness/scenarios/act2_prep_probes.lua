-- Edgerunners 2078 - Act 2 Prep & SMS Real-Gameplay Atomic Probes (Dev-Only CET 1.39)
-- Loaded via loadfile from scenarios.lua; sandbox-safe, zero debug shortcuts.

local function cleanStoryReset(sys)
  sys.encounter:DebugSetTestKickoffBypass(false)
  sys.encounter:DebugResetRuntimeState()
  sys.state:Reset2078StoryFacts()
  if sys.feedback then sys.feedback:SetVoicePackModeByName("FrenchVanilla") end
end

local function isFemaleV()
  local p = Game.GetPlayer()
  if not p then return false end
  local ok, g = pcall(function() return tostring(NameToString(p:GetResolvedGenderName()) or "") end)
  return (ok and g == "Female")
end

-- Probe 5: gp_act2_sms_ui_and_spatial_ignores (runs on S1_FreeRoam_Base)
local function buildGpAct2SmsUiAndSpatialIgnores(h)
  local expV1 = isFemaleV() and "v_f_001" or "v_m_001"
  local expV2 = isFemaleV() and "v_f_002" or "v_m_002"
  return {
    h.waitGameplayReadyStep("act2_sms_wait_ready", 0.5),
    {
      name = "setup_wait1_for_real_phone_sms_ui", timeout = 15.0, abortOnTimeout = true,
      run = function(ctx)
        local sys = h.getSystems()
        ctx.data.savedVik = tonumber(Game.GetQuestsSystem():GetFact(CName.new("edgerunners_viktor_dead"))) or 0
        Game.GetQuestsSystem():SetFact(CName.new("edgerunners_viktor_dead"), 0)
        cleanStoryReset(sys)
        h.teleportPlayer(-1610.0, 993.0, 23.8, 0.0, false)
        return "done"
      end
    },
    h.waitGameplayReadyStep("act2_sms_watson_ready", 0.5),
    {
      name = "clear_epilogue_and_send_wait1_sms", timeout = 10.0, abortOnTimeout = true,
      run = function()
        local sys = h.getSystems()
        h.setFreeRoamSceneTier1()
        sys.state:SetWarmupCount(2); sys.state:SetStageInt(3); sys.state:StartWaitClock(1, 1800)
        sys.feedback:SendLucySmsWithChoiceGroup("msg_lucy_wait1", "ch_lucy_wait1", "choice_lucy_wait", "choice_lucy_ignore")
        return "done"
      end
    },
    h.makeSmsReplyViaUiStep("sms_ui_wait1_wait_reply", "choice_lucy_wait",
      "contacts/edgerunners2078_lucy/conv_lucy_step1/msg_lucy_wait1",
      { choicePath = "contacts/edgerunners2078_lucy/conv_lucy_step1/ch_lucy_wait1/choice_lucy_wait", timeout = 28.0 }),
    {
      name = "assert_wait1_wait_and_reactivate_for_ignore", timeout = 10.0, abortOnTimeout = true,
      run = function(ctx)
        local sys = h.getSystems()
        local clip = tostring(sys.feedback:GetLastPlayedVoiceClip() or "")
        local st, wa = sys.state:GetStageInt(), sys.state:GetWaitActive()
        h.addCheck(ctx, "sms_ui_wait1_wait_keeps_stage3_and_plays_v001",
          st == 3 and wa == 1 and (clip == expV1 or clip == "v_f_001" or clip == "v_m_001"),
          string.format("stage=%d wait=%d clip=%s", st, wa, clip))
        sys.feedback:SendLucySmsWithChoiceGroup("msg_lucy_wait1", "ch_lucy_wait1", "choice_lucy_wait", "choice_lucy_ignore")
        return "done"
      end
    },
    h.makeSmsReplyViaUiStep("sms_ui_wait1_ignore_reply", "choice_lucy_ignore",
      "contacts/edgerunners2078_lucy/conv_lucy_step1/msg_lucy_wait1",
      { choicePath = "contacts/edgerunners2078_lucy/conv_lucy_step1/ch_lucy_wait1/choice_lucy_ignore", timeout = 28.0 }),
    {
      name = "assert_wait1_sms_ignore_and_prep_spatial_ignore1", timeout = 12.0, abortOnTimeout = true,
      run = function(ctx)
        local sys = h.getSystems()
        local st, ig1, wa = sys.state:GetStageInt(), sys.state:IsLucyWait1Ignored(), sys.state:GetWaitActive()
        h.addCheck(ctx, "sms_ui_wait1_ignore_advances_stage4", st == 4 and ig1 and wa == 0,
          string.format("stage=%d ignored1=%s wait=%d", st, tostring(ig1), wa))
        cleanStoryReset(sys); sys.state:SetWarmupCount(2); sys.state:SetStageInt(3); sys.state:StartWaitClock(1, 1800)
        h.teleportPlayer(-754.0, 2168.0, 52.85, 67.0, false)
        return "done"
      end
    },
    h.waitGameplayReadyStep("act2_spatial_allfoods_ready", 0.5),
    {
      name = "assert_wait1_spatial_ignore_and_approach_konpeki_wait2", timeout = 18.0, abortOnTimeout = true,
      run = function(ctx)
        local sys = h.getSystems()
        if sys.state:GetStageInt() ~= 4 or not sys.state:IsLucyWait1Ignored() then return "wait", "waiting_allfoods_spatial_ignore1" end
        h.addCheck(ctx, "wait1_spatial_ignore_at_allfoods_50m",
          sys.state:GetStageInt() == 4 and sys.state:IsLucyWait1Ignored() and sys.state:GetWaitActive() == 0,
          "stage=4 lucy_wait1_ignored=1")
        sys.state:SetAllFoodsResolved(2); sys.state:SetMeredithAmbushed(2); sys.state:SetJudyWarned(1)
        h.teleportPlayer(-2278.0, 1696.0, 18.4, -62.0, false)
        return "done"
      end
    },
    h.waitGameplayReadyStep("act2_konpeki_wait2_ready", 0.5),
    {
      name = "wait_organic_stage5_lucy_wait2", timeout = 14.0, abortOnTimeout = true,
      run = function(ctx)
        local sys = h.getSystems()
        if sys.state:GetStageInt() == 5 and sys.state:GetWaitActive() == 2 then
          h.addCheck(ctx, "organic_konpeki_approach_enters_stage5_wait2", true, "stage=5 wait=2 hub=" .. tostring(sys.encounter:GetActiveDialogHubId()))
          return "done"
        end
        return "wait", "waiting_organic_stage5"
      end
    },
    h.makeSmsReplyViaUiStep("sms_ui_wait2_wait_reply", "choice_lucy_wait2_wait",
      "contacts/edgerunners2078_lucy/conv_lucy_step1/msg_lucy_wait2",
      { choicePath = "contacts/edgerunners2078_lucy/conv_lucy_step1/ch_lucy_wait2/choice_lucy_wait2_wait", timeout = 28.0 }),
    {
      name = "assert_wait2_wait_and_reactivate_for_ignore", timeout = 10.0, abortOnTimeout = true,
      run = function(ctx)
        local sys = h.getSystems()
        local clip = tostring(sys.feedback:GetLastPlayedVoiceClip() or "")
        local hubId = tonumber(sys.encounter:GetActiveDialogHubId()) or -1
        h.addCheck(ctx, "sms_ui_wait2_wait_clears_hub207807_and_plays_v002",
          sys.state:GetStageInt() == 5 and hubId == 0 and (clip == expV2 or clip == "v_f_002" or clip == "v_m_002"),
          string.format("stage=%d hub=%d clip=%s", sys.state:GetStageInt(), hubId, clip))
        sys.feedback:SendLucySmsWithChoiceGroup("msg_lucy_wait2", "ch_lucy_wait2", "choice_lucy_wait2_wait", "choice_lucy_wait2_ignore")
        return "done"
      end
    },
    h.makeSmsReplyViaUiStep("sms_ui_wait2_ignore_reply", "choice_lucy_wait2_ignore",
      "contacts/edgerunners2078_lucy/conv_lucy_step1/msg_lucy_wait2",
      { choicePath = "contacts/edgerunners2078_lucy/conv_lucy_step1/ch_lucy_wait2/choice_lucy_wait2_ignore", timeout = 28.0 }),
    {
      name = "assert_wait2_sms_ignore_and_prep_spatial_ignore2", timeout = 14.0, abortOnTimeout = true,
      run = function(ctx)
        local sys = h.getSystems()
        h.addCheck(ctx, "sms_ui_wait2_ignore_advances_stage6",
          sys.state:GetStageInt() == 6 and sys.state:IsLucyWait2Ignored() and sys.state:GetWaitActive() == 0,
          string.format("stage=%d ig2=%s wait=%d", sys.state:GetStageInt(), tostring(sys.state:IsLucyWait2Ignored()), sys.state:GetWaitActive()))
        cleanStoryReset(sys)
        sys.state:SetAllFoodsResolved(2); sys.state:SetMeredithAmbushed(2); sys.state:SetJudyWarned(1)
        sys.state:SetStageInt(5); sys.state:StartWaitClock(2, 1800)
        h.teleportPlayer(-2264.84, 1703.43, 18.64, 45.0, false)
        return "done"
      end
    },
    h.waitGameplayReadyStep("act2_spatial_konpeki_ready", 0.5),
    {
      name = "assert_wait2_spatial_ignore_and_setup_hub207806", timeout = 16.0, abortOnTimeout = true,
      run = function(ctx)
        local sys = h.getSystems()
        if sys.state:GetStageInt() ~= 6 or not sys.state:IsLucyWait2Ignored() then return "wait", "waiting_konpeki_spatial_ignore2" end
        h.addCheck(ctx, "wait2_spatial_ignore_at_konpeki_entrance_12m",
          sys.state:GetStageInt() == 6 and sys.state:IsLucyWait2Ignored() and sys.state:GetWaitActive() == 0,
          "stage=6 lucy_wait2_ignored=1")
        h.teleportPlayer(-2278.0, 1696.0, 18.4, -62.0, false)
        return "done"
      end
    },
    h.waitGameplayReadyStep("act2_hub207806_ready", 0.5),
    {
      name = "wait2_time_expiry_and_hub207806_backdown", timeout = 28.0, abortOnTimeout = true,
      run = function(ctx, elapsed)
        local sys, st = h.getSystems(), ctx.data.w2a
        if not st then
          st = { phase = "confirm_backdown" }; ctx.data.w2a = st
          cleanStoryReset(sys)
          sys.state:SetAllFoodsResolved(2); sys.state:SetMeredithAmbushed(2); sys.state:SetJudyWarned(1)
          sys.state:SetStageInt(5); sys.state:StartWaitClock(2, 1800)
          local okAdv, detAdv = h.advanceGameTime(1860)
          if not okAdv then return "fail", "w2a_time_adv_failed:" .. detAdv end
          return "wait", "waiting_hub_207806"
        end
        if st.phase == "confirm_backdown" then
          local res, det = h.confirmDialogViaInput(ctx, 207806, 0, "wait2_hub_backdown_sendinput")
          if res ~= "done" then return res, det end
          st.phase = "verify"; st.doneAt = elapsed; return "wait", "settling_wait2_backdown"
        end
        if (elapsed - st.doneAt) < 0.5 then return "wait", "settling_wait2_backdown" end
        local co = sys.state:GetFactValue(CName.new("edgerunners2078_heist_called_off"))
        h.addCheck(ctx, "wait2_hub207806_backdown_stage10", sys.state:GetStageInt() == 10 and co == 2,
          string.format("stage=%d calledOff=%d clip=%s", sys.state:GetStageInt(), co, tostring(sys.feedback:GetLastPlayedVoiceClip())))
        return "done"
      end
    },
    {
      name = "wait2_time_expiry_and_hub207806_refuse_collapse", timeout = 32.0, abortOnTimeout = true,
      run = function(ctx, elapsed)
        local sys, st = h.getSystems(), ctx.data.w2b
        if not st then
          st = { phase = "confirm_refuse" }; ctx.data.w2b = st
          cleanStoryReset(sys)
          sys.state:SetAllFoodsResolved(2); sys.state:SetMeredithAmbushed(2); sys.state:SetJudyWarned(1)
          sys.state:SetStageInt(5); sys.state:StartWaitClock(2, 1800)
          local okAdv, detAdv = h.advanceGameTime(1860)
          if not okAdv then return "fail", "w2b_time_adv_failed:" .. detAdv end
          return "wait", "waiting_hub_207806_refuse"
        end
        if st.phase == "confirm_refuse" then
          local res, det = h.confirmDialogViaInput(ctx, 207806, 1, "wait2_hub_refuse_sendinput")
          if res ~= "done" then return res, det end
          st.phase = "wait_wakeup"; st.refuseAt = elapsed; return "wait", "waiting_wait2_system_collapse"
        end
        if (elapsed - st.refuseAt) < 3.2 then return "wait", "waiting_collapse_delay" end
        if sys.state:IsKnockoutPending() or sys.cast:IsIndoorTeleportSettling() then return "wait", "settling_vik_wakeup" end
        local p = Game.GetPlayer()
        local pos = p and p:GetWorldPosition() or nil
        local zDelta = pos and math.abs(pos.z - 11.65) or 999.0
        local co = sys.state:GetFactValue(CName.new("edgerunners2078_heist_called_off"))
        h.addCheck(ctx, "wait2_hub207806_refuse_vik_wakeup",
          zDelta < 2.0 and (not sys.state:IsKnockoutPending()) and sys.state:GetStageInt() == 10 and co == 2
            and tostring(sys.feedback:GetLastPlayedVoiceClip() or "") == "viktor_001",
          string.format("z=%.2f dZ=%.2f stage=%d co=%d clip=%s",
            pos and pos.z or -1, zDelta, sys.state:GetStageInt(), co, tostring(sys.feedback:GetLastPlayedVoiceClip())))
        Game.GetQuestsSystem():SetFact(CName.new("edgerunners_viktor_dead"), ctx.data.savedVik or 0)
        cleanStoryReset(sys)
        return "done"
      end
    }
  }
end

-- Probe 6: gp_act2_allfoods_and_meredith_escape (runs on S1_FreeRoam_Base)
local function buildGpAct2AllfoodsAndMeredithEscape(h)
  return {
    h.waitGameplayReadyStep("af_mer_wait_ready", 0.5),
    {
      name = "approach_allfoods_outer_for_streaming", timeout = 15.0, abortOnTimeout = true,
      run = function()
        local sys = h.getSystems()
        cleanStoryReset(sys)
        sys.state:SetKingDead(false); sys.state:SetStageInt(4)
        -- Outer ring (> 52m from All Foods) so Northside geometry streams before spawning Royce
        h.teleportPlayer(-825.0, 2168.0, 52.85, 67.0, false)
        return "done"
      end
    },
    h.waitGameplayReadyStep("af_outer_tp_ready", 1.2),
    {
      name = "enter_allfoods_apron", timeout = 12.0, abortOnTimeout = true,
      run = function()
        h.setFreeRoamSceneTier1()
        h.ensurePlayerFirearmEquipped()
        h.teleportPlayer(-760.0, 2168.0, 52.85, 67.0, false)
        return "done"
      end
    },
    h.waitGameplayReadyStep("af_tp_ready", 0.5),
    {
      name = "allfoods_hub207803_grab_sendinput", timeout = 24.0, abortOnTimeout = true,
      run = function(ctx)
        local sys = h.getSystems()
        if not ctx.data.checkedPreAtt then
          local royce, guard = sys.cast:GetFirstAlivePuppetByRoleInt(5), sys.cast:GetFirstAlivePuppetByRoleInt(6)
          if not royce or not guard then return "wait", "waiting_allfoods_cast" end
          local rAtt, gAtt = h.getNpcAttitude(royce), h.getNpcAttitude(guard)
          h.addCheck(ctx, "allfoods_pre_choice_neutral",
            string.find(rAtt, "Neutral", 1, true) ~= nil and string.find(gAtt, "Neutral", 1, true) ~= nil,
            string.format("royce=%s guard=%s", rAtt, gAtt))
          ctx.data.checkedPreAtt = true
        end
        local res, det = h.confirmDialogViaInput(ctx, 207803, 0, "allfoods_grab_sendinput")
        if res ~= "done" then return res, det end
        local royce = sys.cast:GetFirstAlivePuppetByRoleInt(5)
        local rAttAfter = royce and h.getNpcAttitude(royce) or "cleared"
        h.addCheck(ctx, "allfoods_grab_flips_hostile",
          rAttAfter == "cleared" or string.find(rAttAfter, "Hostile", 1, true) ~= nil, "royceAfter=" .. tostring(rAttAfter))
        return "done"
      end
    },
    h.makeFirearmCombatStep("allfoods_real_firearm_clear", function()
      local c = h.getSystems().cast
      return c and (c:GetFirstAlivePuppetByRoleInt(5) or c:GetFirstAlivePuppetByRoleInt(6)) or nil
    end, { maxKills = 8, maxBurstsPerTarget = 18, burstHoldMs = 650, idealRangeM = 3.2, indoor = false, timeout = 85.0 }),
    {
      name = "assert_flathead_grabbed_and_test_skip_branch", timeout = 26.0, abortOnTimeout = true,
      run = function(ctx)
        local sys, st = h.getSystems(), ctx.data.afSkip
        if not st then
          if not sys.state:HasFlathead() or sys.state:GetAllFoodsResolved() ~= 1 then return "wait", "waiting_allfoods_grab_resolution" end
          h.addCheck(ctx, "allfoods_flathead_acquired_via_combat",
            sys.state:HasFlathead() and sys.state:GetAllFoodsResolved() == 1 and tostring(sys.feedback:GetLastPlayedVoiceClip() or "") == "rebecca_007",
            string.format("flathead=%s af=%d clip=%s", tostring(sys.state:HasFlathead()), sys.state:GetAllFoodsResolved(), tostring(sys.feedback:GetLastPlayedVoiceClip())))
          cleanStoryReset(sys); sys.state:SetKingDead(false); sys.state:SetStageInt(4)
          h.teleportPlayer(-760.0, 2168.0, 52.85, 67.0, false)
          ctx.data.afSkip = { phase = "confirm_skip" }
          return "wait", "respawning_allfoods_for_skip"
        end
        if sys.cast:IsTeleportSettling() then return "wait", "settling_skip_tp" end
        local res, det = h.confirmDialogViaInput(ctx, 207803, 1, "allfoods_skip_sendinput")
        if res ~= "done" then return res, det end
        h.addCheck(ctx, "allfoods_skip_flathead_resolved",
          (not sys.state:HasFlathead()) and sys.state:GetAllFoodsResolved() == 2 and tostring(sys.feedback:GetLastPlayedVoiceClip() or "") == "rebecca_008",
          string.format("flathead=%s af=%d clip=%s", tostring(sys.state:HasFlathead()), sys.state:GetAllFoodsResolved(), tostring(sys.feedback:GetLastPlayedVoiceClip())))
        -- 32m from Meredith (-920, 2173.5, 51.05): inside 52m spawn radius, outside 18m auto-ambush radius
        h.teleportPlayer(-952.0, 2173.5, 51.5, 180.0, false)
        return "done"
      end
    },
    h.waitGameplayReadyStep("meredith_approach_ready", 0.5),
    {
      name = "meredith_hub207804_ambush_vo_and_escape", timeout = 32.0, abortOnTimeout = true,
      run = function(ctx)
        local sys, st = h.getSystems(), ctx.data.mer
        if not st then st = { phase = "confirm_hub" }; ctx.data.mer = st end
        if st.phase == "confirm_hub" then
          if not sys.cast:GetFirstAlivePuppetByRoleInt(7) then return "wait", "waiting_meredith_spawn" end
          local res, det = h.confirmDialogViaInput(ctx, 207804, 0, "meredith_hub_207804_sendinput")
          if res ~= "done" then return res, det end
          st.phase = "sample_vo_start"; return "wait", "sampling_meredith_001_vo"
        elseif st.phase == "sample_vo_start" then
          local clip, pos0 = tostring(sys.feedback:GetLastPlayedVoiceClip() or ""), tonumber(sys.feedback:GetActiveVoicePositionSec()) or -1.0
          if clip == "meredith_001" and pos0 <= 0.0 then return "wait", "waiting_meredith_001_pos_gt_0" end
          st.pos0 = pos0; st.sim0 = h.getSimTimeSec(); st.clip = clip; st.phase = "sample_vo_advance"
          return "wait", "advancing_meredith_001_vo"
        elseif st.phase == "sample_vo_advance" then
          if (h.getSimTimeSec() - st.sim0) < 0.45 then return "wait", "advancing_meredith_001" end
          local pos1 = tonumber(sys.feedback:GetActiveVoicePositionSec()) or -1.0
          local mNpc = sys.cast:GetFirstAlivePuppetByRoleInt(7)
          local mAtt = mNpc and h.getNpcAttitude(mNpc) or "nil"
          h.addCheck(ctx, "meredith_ambush_hostile_and_meredith001_vo_advances",
            sys.state:GetMeredithAmbushed() == 1 and string.find(mAtt, "Hostile", 1, true) ~= nil
              and st.clip == "meredith_001" and st.pos0 > 0.0 and pos1 > (st.pos0 + 0.10),
            string.format("mer=%d att=%s clip=%s p0=%.3f p1=%.3f", sys.state:GetMeredithAmbushed(), mAtt, st.clip, st.pos0, pos1))
          h.teleportPlayer(-835.0, 2173.5, 51.5, 90.0, false) -- 85m > 65m escape radius
          st.phase = "wait_escape"; return "wait", "escaping_meredith_gt_65m"
        end
        if sys.cast:IsTeleportSettling() then return "wait", "settling_meredith_escape" end
        if sys.state:GetMeredithAmbushed() ~= 2 then return "wait", "waiting_meredith_escape_state2" end
        local remMer, remEsc = sys.cast:GetFirstAlivePuppetByRoleInt(7), sys.cast:GetFirstAlivePuppetByRoleInt(8)
        h.addCheck(ctx, "meredith_spatial_escape_gt65m_resolved",
          sys.state:GetMeredithAmbushed() == 2 and remMer == nil and remEsc == nil,
          string.format("mer=%d remMer=%s remEsc=%s", sys.state:GetMeredithAmbushed(), tostring(remMer ~= nil), tostring(remEsc ~= nil)))
        cleanStoryReset(sys)
        return "done"
      end
    }
  }
end

-- Probe 7: gp_act2_judy_safezone_and_retreat (runs on S1_FreeRoam_Base)
local function buildGpAct2JudySafezoneAndRetreat(h)
  return {
    h.waitGameplayReadyStep("judy_probe_wait_ready", 0.5),
    {
      name = "approach_judy_apartment_indoor", timeout = 15.0, abortOnTimeout = true,
      run = function()
        local sys = h.getSystems()
        cleanStoryReset(sys); h.ensurePlayerFirearmEquipped(); h.setFreeRoamSceneTier1()
        sys.state:SetStageInt(4); sys.state:SetAllFoodsResolved(2); sys.state:SetMeredithAmbushed(2)
        h.teleportPlayer(-895.13, 1859.91, 43.12, 90.0, true)
        return "done"
      end
    },
    h.waitGameplayReadyStep("judy_indoor_tp_ready", 0.5),
    {
      name = "judy_branch_a_leave_peacefully", timeout = 24.0, abortOnTimeout = true,
      run = function(ctx)
        local sys = h.getSystems()
        if not ctx.data.judySpawnedA then
          local judy = sys.cast:GetFirstAlivePuppetByRoleInt(9)
          if not judy then return "wait", "waiting_judy_indoor_spawn" end
          local jAtt, szOn = h.getNpcAttitude(judy), (sys.encounter:IsSafeZoneBypassActive() == true)
          h.addCheck(ctx, "judy_indoor_spawn_and_safezone_bypass", string.find(jAtt, "Neutral", 1, true) ~= nil and szOn,
            string.format("att=%s szBypass=%s clip=%s", jAtt, tostring(szOn), tostring(sys.feedback:GetLastPlayedVoiceClip())))
          ctx.data.judySpawnedA = true
        end
        if sys.encounter:GetPendingDialogHubId() == 207805 and not ctx.data.nudgedJudyA then
          ctx.data.nudgedJudyA = true
          h.teleportPlayer(-893.0, 1861.0, 43.12, 180.0, true)
          return "wait", "clearing_apartment_prop_prompt_a"
        end
        local res, det = h.confirmDialogViaInput(ctx, 207805, 0, "judy_leave_peacefully_sendinput")
        if res ~= "done" then return res, det end
        local szOff = (sys.encounter:IsSafeZoneBypassActive() == false)
        h.addCheck(ctx, "judy_leave_peacefully_state1",
          sys.state:GetJudyWarned() == 1 and szOff and sys.cast:GetFirstAlivePuppetByRoleInt(9) == nil
            and tostring(sys.feedback:GetLastPlayedVoiceClip() or "") == "judy_002",
          string.format("judy_warned=%d szBypass=%s clip=%s", sys.state:GetJudyWarned(), tostring(not szOff), tostring(sys.feedback:GetLastPlayedVoiceClip())))
        cleanStoryReset(sys); sys.state:SetStageInt(4); sys.state:SetAllFoodsResolved(2); sys.state:SetMeredithAmbushed(2)
        return "done"
      end
    },
    {
      name = "judy_branch_b_refuse_firearm_unlock_and_retreat", timeout = 28.0, abortOnTimeout = true,
      run = function(ctx)
        local sys, st = h.getSystems(), ctx.data.jb
        if not st then st = { phase = "confirm_refuse" }; ctx.data.jb = st end
        if st.phase == "confirm_refuse" then
          if not sys.cast:GetFirstAlivePuppetByRoleInt(9) then return "wait", "waiting_judy_respawn_b" end
          if sys.encounter:GetPendingDialogHubId() == 207805 and not st.nudgedB then
            st.nudgedB = true
            h.teleportPlayer(-893.0, 1861.0, 43.12, 180.0, true)
            return "wait", "clearing_apartment_prop_prompt_b"
          end
          local res, det = h.confirmDialogViaInput(ctx, 207805, 1, "judy_refuse_sendinput")
          if res ~= "done" then return res, det end
          local judy = sys.cast:GetFirstAlivePuppetByRoleInt(9)
          local jAtt, szOn = judy and h.getNpcAttitude(judy) or "nil", (sys.encounter:IsSafeZoneBypassActive() == true)
          local wOk, wDet = h.checkSafeZoneWeaponUnlocked()
          h.addCheck(ctx, "judy_refuse_hostile_and_safezone_firearm_unlocked",
            sys.state:GetJudyWarned() == 2 and string.find(jAtt, "Hostile", 1, true) ~= nil and szOn and wOk,
            string.format("judy_warned=%d att=%s szBypass=%s %s clip=%s",
              sys.state:GetJudyWarned(), jAtt, tostring(szOn), tostring(wDet), tostring(sys.feedback:GetLastPlayedVoiceClip())))
          h.teleportPlayer(-860.0, 1859.91, 43.12, 0.0, false) -- 35.13m > 18m retreat radius
          st.phase = "wait_retreat"; return "wait", "retreating_gt_18m_from_judy"
        end
        if sys.cast:IsTeleportSettling() then return "wait", "settling_judy_retreat" end
        if sys.state:GetJudyWarned() ~= 3 then return "wait", "waiting_judy_retreat_deaggro" end
        local szOff = (sys.encounter:IsSafeZoneBypassActive() == false)
        h.addCheck(ctx, "judy_retreat_gt18m_deaggro_state3",
          sys.state:GetJudyWarned() == 3 and szOff and sys.cast:GetFirstAlivePuppetByRoleInt(9) == nil
            and tostring(sys.feedback:GetLastPlayedVoiceClip() or "") == "judy_004",
          string.format("judy_warned=%d szBypass=%s clip=%s", sys.state:GetJudyWarned(), tostring(not szOff), tostring(sys.feedback:GetLastPlayedVoiceClip())))
        cleanStoryReset(sys)
        return "done"
      end
    }
  }
end

return function(register, _)
  register("gp_act2_sms_ui_and_spatial_ignores", buildGpAct2SmsUiAndSpatialIgnores)
  register("gp_act2_allfoods_and_meredith_escape", buildGpAct2AllfoodsAndMeredithEscape)
  register("gp_act2_judy_safezone_and_retreat", buildGpAct2JudySafezoneAndRetreat)
end

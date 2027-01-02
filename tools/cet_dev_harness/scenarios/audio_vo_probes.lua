-- Edgerunners 2078 - Audioware & HUD Subtitle Atomic Probes (Dev-Only CET 1.39)
-- Registered via loadfile("scenarios/audio_vo_probes.lua") from scenarios.lua.
-- Strictly sandbox-safe (zero require / package.loaded / _G; zero .archive swapping).

local VOICE_MANIFEST = {
  { id = "rebecca_001", cb = "Alright V, King's got our flank -- let's clear these gonks fast!" },
  { id = "rebecca_002", cb = "Clean sweep! Next warm-up is up at the Northside Crane Dockyard." },
  { id = "rebecca_003", cb = "Dockyard's crawling with mercs. Stay sharp, King -- don't eat lead!" },
  { id = "rebecca_004", cb = "Shit! King's flatlined! We're finishing this without him!" },
  { id = "rebecca_005", cb = "Two for two! Wait -- Lucy's blowing up your holo." },
  { id = "rebecca_006", cb = "Screw waiting around -- let's roll on All Foods and prep Konpeki 2.0!" },
  { id = "rebecca_007", cb = "Got the Flathead! Let's move on Konpeki Plaza!" },
  { id = "rebecca_008", cb = "No Flathead? Fine, we shoot our way in!" },
  { id = "rebecca_009", cb = "Lucy can yell all she wants -- Konpeki 2.0 is a go!" },
  { id = "rebecca_010", cb = "Whoops! Metal detector tripped -- guns hot, V!" },
  { id = "rebecca_011", cb = "No Flathead, no subtlety -- blast straight to the lift, V!" },
  { id = "rebecca_012", cb = "Safe's bone dry and Hanako's already flatlined! Whole tower's locking down!" },
  { id = "rebecca_013", cb = "Made it out! Zero eddies, zero loot -- regroup at the No-Tell Motel!" },
  { id = "rebecca_014", cb = "Zero loot! Zero payout! We nearly got flatlined at Konpeki for NOTHING, V!" },
  { id = "rebecca_015", cb = "Don't you EVER bring up David's last mission! I'm gonna paint Room 204 with you!" },
  { id = "lucy_001", cb = "I told you to wait, V. Call off Konpeki 2.0 right now." },
  { id = "lucy_002", cb = "Smartest choice you've made all week. Stay out of Konpeki." },
  { id = "lucy_003", cb = "Then you leave me no choice. Sleep it off at Vik's." },
  { id = "lucy_004", cb = "You actually came to Konpeki?! Are you trying to get everyone killed?! Call it off right now!" },
  { id = "lucy_005", cb = "Good. Go home before Arasaka buries you." },
  { id = "lucy_006", cb = "I warned you twice, V. Shutting you down." },
  { id = "kiwi_001", cb = "This message is from Lucy, though it goes for me as well. You are the most unprincipled, unrestrained merc I have ever met." },
  { id = "kiwi_002", cb = "Mysterious Stranger is revoked. Don't ever cross our path again, you reckless gonk." },
  { id = "king_001", cb = "Security EMP'd the Flathead! Alarm's live -- push for the penthouse lift!" },
  { id = "king_002", cb = "Safe's completely empty! Shh -- someone's coming, behind the screen!" },
  { id = "netrunner_001", cb = "Code Red! Arasaka ICE is burning my deck -- I'm jacking out! You're on your own!" },
  { id = "viktor_001", cb = "Easy there, V... Lucy had you dropped off with a fried neural port. Heist's off.", fv = "Eeaasy there. Don't move just yet." },
  { id = "royce_001", cb = "Another Flathead?! You've got balls walking back onto my turf, V!", fv = "All right, you want the Flathead? I better see some eddies." },
  { id = "meredith_001", cb = "Losing another convoy? Open fire -- waste this merc!", fv = "Try to fuck me in any way, and I'll be seeing you real soon." },
  { id = "judy_001", cb = "Get out of my apartment, V. Now. I'm not helping you do Konpeki again.", fv = "Got nothin' more to say to each other. Thought I made that clear." },
  { id = "judy_002", cb = "Good. Stay out of trouble, V.", fv = "All right. Enough." },
  { id = "judy_003", cb = "I told you to leave! Take the hint!", fv = "I'm done playing around!" },
  { id = "judy_004", cb = "And stay out!", fv = "Get lost." },
  { id = "yorinobu_001", cb = "You clung to Father's ghosts too long, sister. Arasaka dies with you.", fv = "Violent delights with violent ends..." },
  { id = "hanako_001", cb = "Yorinobu -- stop! What have you done?!", fv = "What have you done?! Now you will have to face them all!" },
  { id = "takemura_001", cb = "V! Open this door immediately! Arasaka knows you were in that penthouse!", fv = "Get out. Let's not waste time." },
  { id = "takemura_002", cb = "Foolish merc. You should have stayed dead the first time.", fv = "I have eagerly awaited this!" },
  { id = "v_f_001", cb = "Fine. I'll wait 30 minutes.", fv = "We wait..." },
  { id = "v_m_001", cb = "Fine. I'll wait 30 minutes.", fv = "We wait..." },
  { id = "v_f_002", cb = "Fine. I'll wait here 30 minutes.", fv = "All right, all right..." },
  { id = "v_m_002", cb = "Fine. I'll wait here 30 minutes.", fv = "All right, all right..." },
  { id = "v_f_003", cb = "Takemura's down. Lay low in Room 204 for 30 minutes -- Lucy's watching the corridor cameras.", fv = "Neutralized. Down to the last." },
  { id = "v_m_003", cb = "Takemura's down. Lay low in Room 204 for 30 minutes -- Lucy's watching the corridor cameras.", fv = "Neutralized. Down to the last." }
}

local function restoreCleanVoiceState(sys)
  if sys and sys.feedback then
    pcall(function() sys.feedback:StopActiveVoiceLine(); sys.feedback:ClearSubtitle(); sys.feedback:SetVoicePackModeByName("FrenchVanilla") end)
  end
end

local function hasSubtitleRootOnHudLayer()
  local ok, found = pcall(function()
    local hudLayer = Game.GetInkSystem():GetLayer(CName.new("inkHUDLayer"))
    local vwin = hudLayer and hudLayer:GetVirtualWindow() or nil
    return vwin ~= nil and (vwin:GetWidgetByPathName(CName.new("Edgerunners2078SubtitleRoot")) ~= nil)
  end)
  return (ok and found == true)
end

-- ---------------------------------------------------------------------------
-- Probe 1: vo_manifest_43_durations_and_packs
-- ---------------------------------------------------------------------------

local function buildVoManifest43DurationsAndPacks(h)
  return {
    h.waitGameplayReadyStep("vo_manifest_wait_ready", 0.5),
    {
      name = "assert_codeware_audioware_and_coinstall", timeout = 12.0, abortOnTimeout = true,
      run = function(ctx)
        local sys = h.getSystems()
        if not (sys.state and sys.feedback) then return "fail", "missing_2078_systems" end
        local sc = Game.GetScriptableSystemsContainer()
        local hasCwLocSys = (sc ~= nil) and (sc:Get(CName.new("Codeware.Localization.LocalizationSystem")) ~= nil)
        local cwReady = (sys.feedback:IsCodewareLocalizationReady() == true)
        local hasAwSubSys = (sc ~= nil) and (sc:Get(CName.new("Audioware.SubtitleSubSystem")) ~= nil)
        local awVer = tostring(sys.feedback:GetAudiowareVersion() or "")
        h.addCheck(ctx, "codeware_localization_attached", hasCwLocSys and cwReady,
          string.format("sys=%s ready=%s", tostring(hasCwLocSys), tostring(cwReady)))
        h.addCheck(ctx, "audioware_attached", hasAwSubSys and awVer ~= "",
          string.format("subtitleSubSys=%s version=%s", tostring(hasAwSubSys), awVer))
        local snap = h.buildSnapshot()
        local co = (type(snap) == "table" and type(snap.coinstall) == "table") and snap.coinstall or {}
        ctx.metrics.audiowareVersion = awVer
        ctx.metrics.coinstallCb2076 = (co.cb2076 == true)
        ctx.metrics.coinstallCb2079 = (co.cb2079 == true)
        h.addCheck(ctx, "coinstall_systems_recorded", true,
          string.format("cb2076=%s cb2079=%s cwLoc=%s awExt=%s",
            tostring(co.cb2076 == true), tostring(co.cb2079 == true),
            tostring(co.codewareLocalization == true), tostring(co.audiowareExt == true)))
        return "done"
      end
    },
    {
      name = "verify_43_clips_frenchvanilla_chatterbox_unknown_and_none", timeout = 20.0, abortOnTimeout = true,
      run = function(ctx)
        local sys = h.getSystems()
        local fb = sys.feedback
        restoreCleanVoiceState(sys)

        -- FrenchVanilla: 43/43 durations > 0 + exact subtitles (incl. 17 vanilla lines)
        local setFvOk = (fb:SetVoicePackModeByName("FrenchVanilla") == true)
        h.addCheck(ctx, "mode_frenchvanilla_active",
          setFvOk and (tonumber(fb:GetVoicePackModeInt()) == 0)
            and (fb:GetVoicePackModeName() == "FrenchVanilla") and (fb:GetLoadedVoicePackId() == "FrenchVanilla"),
          string.format("set=%s int=%d name=%s packId=%s", tostring(setFvOk),
            tonumber(fb:GetVoicePackModeInt()) or -1, tostring(fb:GetVoicePackModeName()), tostring(fb:GetLoadedVoicePackId())))

        local fvDurOk, fvSubOk, fvBad = 0, 0, {}
        for _, entry in ipairs(VOICE_MANIFEST) do
          local expFv = entry.fv or entry.cb
          local snd = tostring(fb:GetVoiceSoundNameForClip(entry.id, "FrenchVanilla") or "")
          local dur = tonumber(fb:GetVoiceClipDurationSec(entry.id)) or -1.0
          local sub = tostring(fb:GetVoiceSubtitleForClip(entry.id) or "")
          if dur > 0.0 and snd == ("fv_" .. entry.id) then fvDurOk = fvDurOk + 1
          else table.insert(fvBad, string.format("fv_dur:%s=%.3f(%s)", entry.id, dur, snd)) end
          if sub == expFv then fvSubOk = fvSubOk + 1
          else table.insert(fvBad, string.format("fv_sub:%s got='%s'", entry.id, sub)) end
        end
        h.addCheck(ctx, "frenchvanilla_43_durations_and_subtitles", fvDurOk == 43 and fvSubOk == 43,
          string.format("dur=%d/43 sub=%d/43 bad=[%s]", fvDurOk, fvSubOk, table.concat(fvBad, "; ")))

        -- Spot-play FrenchVanilla vanilla line, then switch to Chatterbox (verifies immediate stop)
        fb:DebugPlayVoiceClip("royce_001")
        h.addCheck(ctx, "frenchvanilla_live_vanilla_line",
          fb:GetLastPlayedVoiceEvent() == "fv_royce_001"
            and fb:GetLastPlayedVoiceText() == "All right, you want the Flathead? I better see some eddies.",
          string.format("ev=%s sub=%s", tostring(fb:GetLastPlayedVoiceEvent()), tostring(fb:GetLastPlayedVoiceText())))

        -- Chatterbox: 43/43 durations > 0 + exact full script subtitles + 17 distinct overrides
        local setCbOk = (fb:SetVoicePackModeByName("Chatterbox") == true)
        local stoppedOnSwitch = (fb:HasActiveVoiceHandle() == false)
        h.addCheck(ctx, "mode_chatterbox_active_and_stopped_prev",
          setCbOk and stoppedOnSwitch and (tonumber(fb:GetVoicePackModeInt()) == 1)
            and (fb:GetVoicePackModeName() == "Chatterbox") and (fb:GetLoadedVoicePackId() == "Chatterbox"),
          string.format("set=%s stopped=%s int=%d name=%s packId=%s", tostring(setCbOk), tostring(stoppedOnSwitch),
            tonumber(fb:GetVoicePackModeInt()) or -1, tostring(fb:GetVoicePackModeName()), tostring(fb:GetLoadedVoicePackId())))

        local cbDurOk, cbSubOk, distinct17, cbBad = 0, 0, 0, {}
        for _, entry in ipairs(VOICE_MANIFEST) do
          local snd = tostring(fb:GetVoiceSoundNameForClip(entry.id, "Chatterbox") or "")
          local dur = tonumber(fb:GetVoiceClipDurationSec(entry.id)) or -1.0
          local sub = tostring(fb:GetVoiceSubtitleForClip(entry.id) or "")
          if dur > 0.0 and snd == ("cb_" .. entry.id) then cbDurOk = cbDurOk + 1
          else table.insert(cbBad, string.format("cb_dur:%s=%.3f(%s)", entry.id, dur, snd)) end
          if sub == entry.cb then cbSubOk = cbSubOk + 1
          else table.insert(cbBad, string.format("cb_sub:%s got='%s'", entry.id, sub)) end
          if entry.fv ~= nil and entry.fv ~= sub then distinct17 = distinct17 + 1 end
        end
        h.addCheck(ctx, "chatterbox_43_durations_and_subtitles",
          cbDurOk == 43 and cbSubOk == 43 and distinct17 == 17,
          string.format("dur=%d/43 sub=%d/43 distinct17=%d/17 bad=[%s]", cbDurOk, cbSubOk, distinct17, table.concat(cbBad, "; ")))

        -- Unknown clip ID duration < 0 (bridge + native AudioSystemExt)
        local unkDur = tonumber(fb:GetVoiceClipDurationSec("nonexistent_clip_999")) or 0.0
        local nativeUnkOk, nativeUnkVal = true, -1.0
        pcall(function()
          local ext = Game.GetAudioSystemExt and Game.GetAudioSystemExt() or nil
          if ext then nativeUnkVal = tonumber(ext:Duration(CName.new("edgerunners2078_nonexistent_clip_999"))) or 0.0; nativeUnkOk = (nativeUnkVal < 0.0) end
        end)
        h.addCheck(ctx, "unknown_clip_duration_negative", unkDur < 0.0 and nativeUnkOk, string.format("bridge=%.2f native=%.2f", unkDur, nativeUnkVal))

        -- None mode: 0 audio handle, script subtitle still displayed
        local setNoneOk = (fb:SetVoicePackModeByName("None") == true)
        fb:DebugPlayVoiceClip("royce_001")
        local expNoneLine = "Another Flathead?! You've got balls walking back onto my turf, V!"
        local noneOk = setNoneOk and (tonumber(fb:GetVoicePackModeInt()) == 2) and (fb:GetLoadedVoicePackId() == "")
          and (not fb:HasActiveVoiceHandle()) and ((tonumber(fb:GetActiveVoicePositionSec()) or 0.0) < 0.0)
          and (fb:GetLastPlayedVoiceEvent() == "") and fb:IsSubtitleVisible() and (fb:GetSubtitleLineText() == expNoneLine)
        h.addCheck(ctx, "mode_none_silent_with_script_subtitle", noneOk,
          string.format("int=%d handle=%s pos=%.2f ev='%s' vis=%s line='%s'",
            tonumber(fb:GetVoicePackModeInt()) or -1, tostring(fb:HasActiveVoiceHandle()),
            tonumber(fb:GetActiveVoicePositionSec()) or 0.0, tostring(fb:GetLastPlayedVoiceEvent()),
            tostring(fb:IsSubtitleVisible()), tostring(fb:GetSubtitleLineText())))

        ctx.metrics.manifestCount, ctx.metrics.fvDurOk, ctx.metrics.cbDurOk = #VOICE_MANIFEST, fvDurOk, cbDurOk
        restoreCleanVoiceState(sys)
        h.addCheck(ctx, "cleanup_restored_frenchvanilla",
          fb:GetVoicePackModeName() == "FrenchVanilla" and (not fb:HasActiveVoiceHandle()) and (not fb:IsSubtitleVisible()),
          "mode=" .. tostring(fb:GetVoicePackModeName()))
        return "done"
      end
    }
  }
end

-- Probe 2: vo_playback_cutoff_pause_and_gender
local function buildVoPlaybackCutoffPauseAndGender(h)
  return {
    h.waitGameplayReadyStep("vo_playback_wait_ready", 0.5),
    {
      name = "verify_2d_position_advancement_and_cutoff", timeout = 14.0, abortOnTimeout = true,
      run = function(ctx, elapsed)
        local sys = h.getSystems()
        local fb, st = sys.feedback, ctx.data.p2d
        if not st then
          restoreCleanVoiceState(sys)
          sys.cast:DespawnAllActiveCast()
          fb:DebugPlayVoiceClip("netrunner_001")
          ctx.data.p2d = { phase = "wait_start", startAt = elapsed }
          return "wait", "starting_2d_netrunner_001"
        end
        if st.phase == "wait_start" then
          local pos = tonumber(fb:GetActiveVoicePositionSec()) or -1.0
          if pos >= 0.0 and (elapsed - st.startAt) >= 0.15 then
            st.pos0, st.sim0 = pos, h.getSimTimeSec()
            st.hasHandle, st.isSpatial = (fb:HasActiveVoiceHandle() == true), (fb:IsActiveVoiceSpatial() == true)
            st.phase = "advance"
            return "wait", "advancing_2d_position"
          end
          return "wait", string.format("waiting_2d_start_pos=%.3f", pos)
        end
        local simDelta = h.getSimTimeSec() - st.sim0
        if simDelta < 0.75 then return "wait", string.format("advancing_sim=%.2f", simDelta) end
        local pos1 = tonumber(fb:GetActiveVoicePositionSec()) or -1.0
        h.addCheck(ctx, "voice_2d_position_advances",
          st.hasHandle and (not st.isSpatial) and pos1 > (st.pos0 + 0.25),
          string.format("handle=%s spatial=%s pos0=%.3f pos1=%.3f simDelta=%.2f",
            tostring(st.hasHandle), tostring(st.isSpatial), st.pos0, pos1, simDelta))
        fb:StopActiveVoiceLine()
        local posAfter = tonumber(fb:GetActiveVoicePositionSec()) or 0.0
        h.addCheck(ctx, "stop_active_voice_cutoff_immediate",
          (not fb:HasActiveVoiceHandle()) and posAfter < 0.0,
          string.format("handleAfter=%s posAfter=%.3f", tostring(fb:HasActiveVoiceHandle()), posAfter))
        return "done"
      end
    },
    {
      name = "verify_esc_pause_freeze_and_unpause_resume", timeout = 24.0, abortOnTimeout = true,
      run = function(ctx, elapsed)
        local fb, st = h.getSystems().feedback, ctx.data.escPause
        if not st then
          fb:StopActiveVoiceLine()
          fb:DebugPlayVoiceClip("kiwi_001")
          ctx.data.escPause = { phase = "wait_playing", phaseAt = elapsed, retries = 0 }
          return "wait", "starting_kiwi_001_for_pause"
        end
        if st.phase == "wait_playing" then
          local pos = tonumber(fb:GetActiveVoicePositionSec()) or -1.0
          if pos >= 0.30 then st.phase = "send_open_esc"; st.phaseAt = elapsed; return "wait", "opening_pause_menu" end
          return "wait", string.format("waiting_pos_0.3_got_%.3f", pos)
        elseif st.phase == "send_open_esc" then
          local done, okSend, det = h.sendHardwareKeyStep(ctx, "escape", 1, "vo_esc_open")
          if not done then return "wait", "sending_esc_open" end
          if not okSend then return "fail", "esc_open_failed:" .. tostring(det) end
          st.phase = "wait_in_menu"; st.phaseAt = elapsed; return "wait", "waiting_IsInMenu_true"
        elseif st.phase == "wait_in_menu" then
          if h.isInMenuNow() then st.phase = "menu_settle"; st.menuAt = os.clock(); return "wait", "settling_in_pause_menu" end
          if (elapsed - st.phaseAt) >= 2.5 and st.retries < 1 then
            st.retries = st.retries + 1; st.phase = "send_open_esc"; return "wait", "retrying_esc_open"
          end
          return "wait", "waiting_IsInMenu_true"
        elseif st.phase == "menu_settle" then
          if (os.clock() - st.menuAt) < 0.25 then return "wait", "settling_pause_pos" end
          st.posPause0, st.holdStart, st.phase = tonumber(fb:GetActiveVoicePositionSec()) or -1.0, os.clock(), "menu_hold"
          return "wait", "holding_pause_menu"
        elseif st.phase == "menu_hold" then
          if (os.clock() - st.holdStart) < 1.1 then return "wait", "holding_pause_menu" end
          st.posPause1, st.stillInMenu, st.retries = tonumber(fb:GetActiveVoicePositionSec()) or -1.0, h.isInMenuNow(), 0
          st.phase = "send_close_esc"; st.phaseAt = elapsed; return "wait", "closing_pause_menu"
        elseif st.phase == "send_close_esc" then
          local done, okSend, det = h.sendHardwareKeyStep(ctx, "escape", 1, "vo_esc_close")
          if not done then return "wait", "sending_esc_close" end
          if not okSend then return "fail", "esc_close_failed:" .. tostring(det) end
          st.phase = "wait_out_menu"; st.phaseAt = elapsed; return "wait", "waiting_IsInMenu_false"
        elseif st.phase == "wait_out_menu" then
          if not h.isInMenuNow() then st.resumeSim0 = h.getSimTimeSec(); st.phase = "resume_advance"; return "wait", "verifying_resume" end
          if (elapsed - st.phaseAt) >= 2.5 and st.retries < 2 then
            st.retries = st.retries + 1; st.phase = "send_close_esc"; return "wait", "retrying_esc_close"
          end
          return "wait", "waiting_IsInMenu_false"
        end
        local simDelta = h.getSimTimeSec() - st.resumeSim0
        if simDelta < 0.75 then return "wait", "advancing_post_unpause" end
        local posResume = tonumber(fb:GetActiveVoicePositionSec()) or -1.0
        local drift = math.abs(st.posPause1 - st.posPause0)
        h.addCheck(ctx, "esc_pause_freezes_position",
          st.stillInMenu and st.posPause0 >= 0.0 and drift <= 0.15,
          string.format("inMenu=%s p0=%.3f p1=%.3f drift=%.3f", tostring(st.stillInMenu), st.posPause0, st.posPause1, drift))
        h.addCheck(ctx, "esc_unpause_resumes_position",
          (not h.isInMenuNow()) and posResume > (st.posPause1 + 0.25),
          string.format("p1=%.3f resumed=%.3f simDelta=%.2f", st.posPause1, posResume, simDelta))
        fb:StopActiveVoiceLine()
        return "done"
      end
    },
    {
      name = "verify_female_and_male_v_clip_routing", timeout = 12.0, abortOnTimeout = true,
      run = function(ctx)
        local fb = h.getSystems().feedback
        fb:SetVoicePackModeByName("FrenchVanilla")
        local p = Game.GetPlayer()
        local gender = p and tostring(NameToString(p:GetResolvedGenderName()) or "") or ""
        local expectedPrefix = (gender == "Female") and "v_f_" or "v_m_"
        local routeOk, details = true, {}
        for i = 1, 3 do
          local baseId, expClip = "v_00" .. tostring(i), expectedPrefix .. "00" .. tostring(i)
          local played = (fb:DebugPlayVoiceClip(baseId) == true)
          local gotClip, gotEv = tostring(fb:GetLastPlayedVoiceClip() or ""), tostring(fb:GetLastPlayedVoiceEvent() or "")
          local is2d = (fb:HasActiveVoiceHandle() == true) and (fb:IsActiveVoiceSpatial() == false)
          if not (played and gotClip == expClip and gotEv == ("fv_" .. expClip) and is2d) then routeOk = false end
          table.insert(details, string.format("%s->%s(%s)", baseId, gotClip, gotEv))
        end
        h.addCheck(ctx, "v_gender_auto_routing_v001_003", routeOk and (gender == "Female" or gender == "Male"),
          string.format("gender=%s [%s]", gender, table.concat(details, ", ")))
        local expOk, badExp = true, {}
        for _, cid in ipairs({ "v_f_001", "v_f_002", "v_f_003", "v_m_001", "v_m_002", "v_m_003" }) do
          local fvDur = tonumber(fb:GetVoiceClipDurationSecInMode(cid, "FrenchVanilla")) or -1.0
          local cbDur = tonumber(fb:GetVoiceClipDurationSecInMode(cid, "Chatterbox")) or -1.0
          local played = (fb:DebugPlayVoiceClip(cid) == true)
          local is2d = (fb:HasActiveVoiceHandle() == true) and (fb:IsActiveVoiceSpatial() == false)
          if not (fvDur > 0.0 and cbDur > 0.0 and played and fb:GetLastPlayedVoiceEvent() == ("fv_" .. cid) and is2d) then
            expOk = false; table.insert(badExp, cid)
          end
        end
        h.addCheck(ctx, "v_explicit_female_and_male_clips_2d", expOk,
          string.format("checked=6 bad=[%s]", table.concat(badExp, ",")))
        fb:StopActiveVoiceLine()
        return "done"
      end
    },
    {
      name = "teleport_north_pier_for_spatial_cast", timeout = 15.0, abortOnTimeout = true,
      run = function()
        local sys = h.getSystems()
        sys.encounter:DebugSetTestKickoffBypass(true); sys.encounter:DebugResetRuntimeState(); sys.state:Reset2078StoryFacts()
        sys.feedback:DebugSetSuppressLethalKillForTest(true)
        local qs = Game.GetQuestsSystem(); if qs then qs:SetFact(CName.new("edgerunners_kiwi_dead"), 0) end
        sys.state:SetStageInt(14); h.teleportPlayer(-1620.0, 2960.0, 7.5, 90.0, false)
        return "done"
      end
    },
    h.waitGameplayReadyStep("vo_spatial_tp_ready", 0.5),
    {
      name = "verify_spatial_cast_emitter_vs_2d_and_cleanup", timeout = 20.0, abortOnTimeout = true,
      run = function(ctx, elapsed)
        local sys = h.getSystems()
        local fb, st = sys.feedback, ctx.data.spatial
        if not st then st = { phase = "wait_cast" }; ctx.data.spatial = st end
        if st.phase == "wait_cast" then
          local kiwi = sys.cast:GetFirstAlivePuppetByRoleInt(3)
          if not kiwi then
            if elapsed >= 2.0 and not st.nudged then st.nudged = true; sys.encounter:DebugTriggerStep4Beat(6) end
            return "wait", "waiting_live_kiwi_cast_npc"
          end
          fb:StopActiveVoiceLine()
          fb:DebugPlayVoiceClip("kiwi_001")
          st.playAt, st.phase = elapsed, "wait_spatial_start"
          return "wait", "starting_spatial_kiwi_001"
        elseif st.phase == "wait_spatial_start" then
          local pos = tonumber(fb:GetActiveVoicePositionSec()) or -1.0
          if pos >= 0.0 and (elapsed - st.playAt) >= 0.20 then
            st.pos0, st.sim0 = pos, h.getSimTimeSec()
            st.reg, st.isSp = (fb:IsCastRoleEmitterRegistered(3) == true), (fb:IsActiveVoiceSpatial() == true)
            st.emCnt, st.phase = tonumber(fb:GetAudiowareEmittersCount()) or 0, "spatial_advance"
            return "wait", "advancing_spatial_voice"
          end
          return "wait", string.format("waiting_spatial_pos=%.3f", pos)
        end
        if (h.getSimTimeSec() - st.sim0) < 0.70 then return "wait", "advancing_spatial_sim" end
        local pos1 = tonumber(fb:GetActiveVoicePositionSec()) or -1.0
        h.addCheck(ctx, "spatial_cast_emitter_registered_and_advancing",
          st.reg and st.isSp and st.emCnt >= 1 and pos1 > (st.pos0 + 0.20),
          string.format("reg=%s spatial=%s emitters=%d pos0=%.3f pos1=%.3f",
            tostring(st.reg), tostring(st.isSp), st.emCnt, st.pos0, pos1))
        -- While cast NPC is still alive, 2D V and holo lines MUST stay non-spatial
        fb:DebugPlayVoiceClip("v_003")
        local vH, vSp = (fb:HasActiveVoiceHandle() == true), (fb:IsActiveVoiceSpatial() == true)
        fb:DebugPlayVoiceClip("netrunner_001")
        local hH, hSp = (fb:HasActiveVoiceHandle() == true), (fb:IsActiveVoiceSpatial() == true)
        h.addCheck(ctx, "v_and_holo_stay_2d_with_live_cast", vH and (not vSp) and hH and (not hSp),
          string.format("v=(%s,%s) holo=(%s,%s)", tostring(vH), tostring(vSp), tostring(hH), tostring(hSp)))
        restoreCleanVoiceState(sys)
        sys.cast:DespawnAllActiveCast(); sys.feedback:DebugSetSuppressLethalKillForTest(false)
        sys.encounter:DebugResetRuntimeState(); sys.state:Reset2078StoryFacts(); sys.encounter:DebugSetTestKickoffBypass(false)
        local regAfter = (fb:IsCastRoleEmitterRegistered(3) == true)
        h.addCheck(ctx, "cleanup_despawn_unregisters_emitter",
          (not regAfter) and (not fb:HasActiveVoiceHandle()) and fb:GetVoicePackModeName() == "FrenchVanilla",
          string.format("regAfter=%s handle=%s mode=%s", tostring(regAfter), tostring(fb:HasActiveVoiceHandle()), tostring(fb:GetVoicePackModeName())))
        return "done"
      end
    }
  }
end

-- Probe 3: vo_hud_subtitle_lifecycle
local function buildVoHudSubtitleLifecycle(h)
  return {
    h.waitGameplayReadyStep("vo_hud_wait_ready", 0.5),
    {
      name = "verify_hud_subtitle_modes_and_widget_props", timeout = 12.0, abortOnTimeout = true,
      run = function(ctx)
        local sys = h.getSystems()
        local fb = sys.feedback
        restoreCleanVoiceState(sys)
        local hudRoot, hudHidden, hudOp = (fb:HasValidHudRoot() == true), (fb:IsHudForceHidden() == true), (tonumber(fb:GetHudVirtualWindowOpacity()) or -1.0)
        h.addCheck(ctx, "codeware_inkhudlayer_root_ready", hudRoot and (not hudHidden) and hudOp >= 0.95,
          string.format("root=%s hidden=%s vwinOp=%.2f", tostring(hudRoot), tostring(hudHidden), hudOp))
        local cases = {
          { mode = "FrenchVanilla", line = "All right, you want the Flathead? I better see some eddies.", wantHandle = true },
          { mode = "Chatterbox", line = "Another Flathead?! You've got balls walking back onto my turf, V!", wantHandle = true },
          { mode = "None", line = "Another Flathead?! You've got balls walking back onto my turf, V!", wantHandle = false }
        }
        for _, tc in ipairs(cases) do
          fb:SetVoicePackModeByName(tc.mode)
          fb:DebugPlayVoiceClip("royce_001")
          local vis, op = (fb:IsSubtitleVisible() == true), (tonumber(fb:GetSubtitleOpacity()) or 0.0)
          local spk, line = tostring(fb:GetSubtitleSpeakerText() or ""), tostring(fb:GetSubtitleLineText() or "")
          local delayOn, handleOn, mounted = (fb:HasSubtitleDelayActive() == true), (fb:HasActiveVoiceHandle() == true), hasSubtitleRootOnHudLayer()
          h.addCheck(ctx, "hud_subtitle_mode_" .. string.lower(tc.mode),
            vis and op >= 0.95 and spk == "Royce: " and line == tc.line and delayOn and (handleOn == tc.wantHandle) and mounted,
            string.format("vis=%s op=%.2f mounted=%s delay=%s handle=%s spk='%s' line='%s'",
              tostring(vis), op, tostring(mounted), tostring(delayOn), tostring(handleOn), spk, line))
        end
        return "done"
      end
    },
    {
      name = "verify_generation_guarded_overwrite", timeout = 12.0, abortOnTimeout = true,
      run = function(ctx)
        local fb, st = h.getSystems().feedback, ctx.data.genGuard
        if not st then
          fb:SetVoicePackModeByName("FrenchVanilla")
          fb:DebugPlayVoiceClip("judy_004") -- Line A: 2.5s auto-hide timer
          ctx.data.genGuard = { phase = "wait_overwrite", simStart = h.getSimTimeSec() }
          return "wait", "showing_line_a_judy_004"
        end
        if st.phase == "wait_overwrite" then
          if (h.getSimTimeSec() - st.simStart) < 0.45 then return "wait", "waiting_before_line_b" end
          fb:DebugPlayVoiceClip("kiwi_001") -- Line B: 7.58s timer overwrites Line A
          local spkNow, lineNow = tostring(fb:GetSubtitleSpeakerText() or ""), tostring(fb:GetSubtitleLineText() or "")
          st.immediateOk = (fb:IsSubtitleVisible() == true) and ((tonumber(fb:GetSubtitleOpacity()) or 0.0) >= 0.95)
            and spkNow == "Kiwi: " and (string.find(lineNow, "unprincipled, unrestrained merc", 1, true) ~= nil)
          st.phase = "wait_past_line_a_expiry"
          return "wait", "waiting_past_line_a_2.5s_expiry"
        end
        if (h.getSimTimeSec() - st.simStart) < 2.95 then return "wait", "waiting_past_line_a_expiry" end
        local vis, op = (fb:IsSubtitleVisible() == true), (tonumber(fb:GetSubtitleOpacity()) or 0.0)
        local spk, line = tostring(fb:GetSubtitleSpeakerText() or ""), tostring(fb:GetSubtitleLineText() or "")
        local survived = vis and op >= 0.95 and spk == "Kiwi: "
          and (string.find(line, "unprincipled, unrestrained merc", 1, true) ~= nil) and (fb:HasSubtitleDelayActive() == true)
        h.addCheck(ctx, "generation_guarded_back_to_back_overwrite", st.immediateOk and survived,
          string.format("imm=%s vis=%s op=%.2f delay=%s spk='%s'",
            tostring(st.immediateOk), tostring(vis), op, tostring(fb:HasSubtitleDelayActive()), spk))
        return "done"
      end
    },
    {
      name = "verify_subtitle_auto_hide_timeout_and_cleanup", timeout = 12.0, abortOnTimeout = true,
      run = function(ctx)
        local sys = h.getSystems()
        local fb, st = sys.feedback, ctx.data.autoHide
        if not st then
          fb:SetVoicePackModeByName("FrenchVanilla"); fb:DebugPlayVoiceClip("judy_004") -- 0.71s clip -> 2.5s auto-hide
          ctx.data.autoHide = { simStart = h.getSimTimeSec(), shownVis = (fb:IsSubtitleVisible() == true), shownDelay = (fb:HasSubtitleDelayActive() == true), shownLine = tostring(fb:GetSubtitleLineText() or "") }
          return "wait", "waiting_2.5s_subtitle_autohide"
        end
        local simAge = h.getSimTimeSec() - st.simStart
        if simAge < 2.0 then return "wait", string.format("waiting_autohide_%.2fs", simAge) end
        local vis = (fb:IsSubtitleVisible() == true)
        if vis and simAge < 6.0 then return "wait", string.format("polling_autohide_%.2fs", simAge) end
        local op, delayOn = (tonumber(fb:GetSubtitleOpacity()) or 0.0), (fb:HasSubtitleDelayActive() == true)
        local lineNow, stillMounted = tostring(fb:GetSubtitleLineText() or ""), hasSubtitleRootOnHudLayer()
        h.addCheck(ctx, "subtitle_auto_hide_after_duration",
          st.shownVis and st.shownDelay and st.shownLine == "Get lost."
            and (not vis) and op <= 0.01 and (not delayOn) and lineNow == "" and (not stillMounted),
          string.format("shown=(%s,%s,'%s') after=%.2fs vis=%s op=%.2f delay=%s mounted=%s",
            tostring(st.shownVis), tostring(st.shownDelay), st.shownLine, simAge,
            tostring(vis), op, tostring(delayOn), tostring(stillMounted)))
        restoreCleanVoiceState(sys)
        h.addCheck(ctx, "hud_cleanup_restored_frenchvanilla",
          fb:GetVoicePackModeName() == "FrenchVanilla" and (not fb:HasActiveVoiceHandle()) and (not fb:IsSubtitleVisible()),
          "mode=" .. tostring(fb:GetVoicePackModeName()))
        return "done"
      end
    }
  }
end

return function(register, _)
  register("vo_manifest_43_durations_and_packs", buildVoManifest43DurationsAndPacks)
  register("vo_playback_cutoff_pause_and_gender", buildVoPlaybackCutoffPauseAndGender)
  register("vo_hud_subtitle_lifecycle", buildVoHudSubtitleLifecycle)
end

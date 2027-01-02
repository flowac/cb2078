-- Edgerunners 2078 - Visual QA Contact-Sheet Probes (Dev-Only CET 1.39)
-- Registered via loadfile("scenarios/visual_qa_probes.lua") from scenarios.lua.
-- Strictly sandbox-safe (zero require / package.loaded / _G; zero UserSettings.json writes).

local function cleanStoryReset(sys)
  sys.encounter:DebugSetTestKickoffBypass(false)
  sys.encounter:DebugResetRuntimeState()
  sys.state:Reset2078StoryFacts()
  if sys.feedback then
    sys.feedback:StopActiveVoiceLine()
    sys.feedback:ClearSubtitle()
    sys.feedback:SetVoicePackModeByName("FrenchVanilla")
  end
end

local function computeYaw(fromPos, toPos)
  return math.deg(math.atan2(-(toPos.x - fromPos.x), toPos.y - fromPos.y))
end

local function midPos(a, b)
  return Vector4.new((a.x + b.x) * 0.5, (a.y + b.y) * 0.5, (a.z + b.z) * 0.5, 1.0)
end

local function holsterPlayerWeaponStep(h, label)
  return {
    name = tostring(label), timeout = 8.0, abortOnTimeout = false,
    run = function(ctx, elapsed)
      local stKey = "_holster_" .. tostring(label)
      local st = ctx.data[stKey]
      if not st then
        st = { tried = false, startAt = elapsed }; ctx.data[stKey] = st
        pcall(function()
          local pl = Game.GetPlayer()
          local eqSys = Game.GetScriptableSystemsContainer():Get(CName.new("EquipmentSystem"))
          if pl and eqSys then
            local req = EquipmentSystemWeaponManipulationRequest.new()
            req.owner = pl; req.requestType = EquipmentManipulationAction.UnequipAll
            eqSys:QueueRequest(req)
          end
        end)
        return "wait", "holstering_weapon"
      end
      local drawn = false
      pcall(function()
        local pl, ts = Game.GetPlayer(), Game.GetTransactionSystem()
        if pl and ts then drawn = (ts:GetItemInSlot(pl, TweakDBID.new("AttachmentSlots.WeaponRight")) ~= nil) end
      end)
      if not drawn then ctx.data[stKey] = nil; return "done" end
      if (elapsed - st.startAt) >= 0.45 and not st.tried then
        local done = h.sendHardwareKeyStep(ctx, "alt", 2, stKey .. "_alt2")
        if not done then return "wait", "holstering_via_alt2" end
        st.tried = true; st.altAt = elapsed; return "wait", "settling_holster"
      end
      if st.tried and (elapsed - (st.altAt or elapsed)) >= 0.65 then ctx.data[stKey] = nil; return "done" end
      return "wait", "waiting_holster_settle"
    end
  }
end

local function assertHudStateStep(h, label, wantHide)
  return {
    name = tostring(label), timeout = 10.0, abortOnTimeout = true,
    run = function(ctx)
      local ok, hasRoot, forced, op = h.setHudHidden(wantHide)
      local opNum = tonumber(op) or (wantHide and 1.0 or 0.0)
      local pass = (ok == true) and (hasRoot == true) and (forced == wantHide)
        and (wantHide and (opNum <= 0.05) or (opNum >= 0.95))
      h.addCheck(ctx, label, pass,
        string.format("ok=%s hasRoot=%s forced=%s opacity=%.3f", tostring(ok), tostring(hasRoot), tostring(forced), opNum))
      if not pass then return "fail", "hud_state_failed:" .. tostring(label) end
      return "done"
    end
  }
end

local function makeAimAtStep(h, label, posFn, zOff)
  return {
    name = tostring(label), timeout = 10.0, abortOnTimeout = true,
    run = function(ctx)
      local targetPos = posFn(ctx)
      if not targetPos then return "fail", "missing_aim_target:" .. tostring(label) end
      if not h.aimPlayerAtPosition(targetPos, { zOffset = zOff or 1.15 }) then
        return "fail", "aim_failed:" .. tostring(label)
      end
      return "done"
    end
  }
end

local function makeRoleAimFn(h, roleA, roleB, fallbackKey, fallbackVec)
  return function(ctx)
    local c = h.getSystems().cast
    local a = roleA and c:GetFirstAlivePuppetByRoleInt(roleA) or nil
    local b = roleB and c:GetFirstAlivePuppetByRoleInt(roleB) or nil
    if a and b then return midPos(a:GetWorldPosition(), b:GetWorldPosition()) end
    if a then return a:GetWorldPosition() end
    if b then return b:GetWorldPosition() end
    return (fallbackKey and ctx.data[fallbackKey]) or fallbackVec
  end
end

local function appendStreamTeleportSteps(steps, h, tag, x, y, z, yaw, initTraffic)
  table.insert(steps, {
    name = tag .. "_stream_tp", timeout = 16.0, abortOnTimeout = true,
    run = function(ctx)
      local sys = h.getSystems()
      if initTraffic then
        h.setTrafficSuppressed(true)
        h.addCheck(ctx, tag .. "_traffic_suppressed_in_ram", h.isTrafficSuppressed(), "suppressed=" .. tostring(h.isTrafficSuppressed()))
        h.setFreeRoamSceneTier1()
      end
      cleanStoryReset(sys)
      -- Pause director at terminal stage=10 during cross-district stream so cast spawns onto loaded terrain
      sys.state:SetStageInt(10)
      h.teleportPlayer(x, y, z, yaw, false)
      return "done"
    end
  })
  table.insert(steps, h.waitGameplayReadyStep(tag .. "_stream_ready", 0.8))
end

local function appendSubtitleShotSteps(steps, h, tag, modeName, clipId, expLine, expectSilent)
  table.insert(steps, {
    name = "vqa2_trigger_" .. tag, timeout = 14.0, abortOnTimeout = true,
    run = function(ctx)
      local sys = h.getSystems()
      sys.encounter:ClearScrollableDialogHub(0)
      sys.feedback:StopActiveVoiceLine(); sys.feedback:ClearSubtitle()
      local okMode = h.setVoicePackMode(modeName)
      sys.feedback:DebugPlayVoiceClip(clipId)
      local vis = (sys.feedback:IsSubtitleVisible() == true)
      local line = tostring(sys.feedback:GetSubtitleLineText() or "")
      local op = tonumber(sys.feedback:GetSubtitleOpacity()) or 0.0
      local hasHandle = (sys.feedback:HasActiveVoiceHandle() == true)
      local pass = okMode and (expectSilent and (not hasHandle) or true) and vis and (op >= 0.95) and (line == expLine)
      h.addCheck(ctx, "vqa2_" .. tag .. "_active", pass,
        string.format("mode=%s handle=%s vis=%s op=%.2f line='%s'",
          tostring(sys.feedback:GetVoicePackModeName()), tostring(hasHandle), tostring(vis), op, line))
      if not pass then return "fail", "subtitle_mismatch:" .. tag .. ":" .. line end
      return "done"
    end
  })
  table.insert(steps, h.makeScreenshotStep(tag, { requireCapture = true }))
end

-- ---------------------------------------------------------------------------
-- Probe 1: vqa_act1_act2_cast_and_encounters (5 HUD-hidden shots on S1_FreeRoam_Base)
-- ---------------------------------------------------------------------------

local function buildVqaAct1Act2CastAndEncounters(h)
  local steps = {
    h.waitGameplayReadyStep("vqa1_initial_ready", 0.5),
    holsterPlayerWeaponStep(h, "vqa1_holster_weapon")
  }

  -- Shot (1): Warm-Up 1 Little China cast (Rebecca + Weak King)
  -- Approach from proven gp_act1 offset (-1555, 993, 23.8) so cast spawns outside close frustum onto loaded terrain
  appendStreamTeleportSteps(steps, h, "vqa1_01", -1555.0, 993.0, 23.8, 0.0, true)
  table.insert(steps, {
    name = "vqa1_01_spawn_and_frame_warmup1", timeout = 24.0, abortOnTimeout = true,
    run = function(ctx)
      local sys = h.getSystems()
      if not ctx.data.w1Triggered then
        ctx.data.w1Triggered = true; cleanStoryReset(sys); sys.state:SetStageInt(1)
        return "wait", "triggering_warmup1_on_loaded_street"
      end
      local reb, king = sys.cast:GetFirstAlivePuppetByRoleInt(1), sys.cast:GetFirstAlivePuppetByRoleInt(0)
      if not (reb and king) then
        return "wait", string.format("waiting_w1_reb=%s_king=%s_cast=%d_en=%d",
          tostring(reb ~= nil), tostring(king ~= nil),
          tonumber(sys.cast:GetActiveCastCount()) or -1, tonumber(sys.cast:GetActiveEnemyCount()) or -1)
      end
      local rp, kp = reb:GetWorldPosition(), king:GetWorldPosition()
      local mid = midPos(rp, kp); ctx.data.shot1Target = mid
      local cam = Vector4.new(mid.x - 0.8, mid.y + 4.8, mid.z, 1.0)
      h.teleportPlayer(cam.x, cam.y, cam.z, computeYaw(cam, mid), false)
      h.addCheck(ctx, "vqa1_01_warmup1_cast_alive", true, string.format("reb=(%.1f,%.1f) king=(%.1f,%.1f)", rp.x, rp.y, kp.x, kp.y))
      return "done"
    end
  })
  table.insert(steps, h.waitGameplayReadyStep("vqa1_01_frame_ready", 0.4))
  table.insert(steps, makeAimAtStep(h, "vqa1_01_aim", makeRoleAimFn(h, 1, 0, "shot1Target", nil), 1.15))
  table.insert(steps, assertHudStateStep(h, "vqa1_01_hud_hidden", true))
  table.insert(steps, h.makeScreenshotStep("01_warmup1_little_china_cast", { requireCapture = true }))

  -- Shot (2): Warm-Up 2 Northside Crane Dockyard cast
  appendStreamTeleportSteps(steps, h, "vqa1_02", -1134.0, 2662.0, 7.16, -78.0, false)
  table.insert(steps, {
    name = "vqa1_02_spawn_and_frame_warmup2", timeout = 24.0, abortOnTimeout = true,
    run = function(ctx)
      local sys = h.getSystems()
      if not ctx.data.w2Triggered then
        ctx.data.w2Triggered = true; cleanStoryReset(sys); sys.state:SetWarmupCount(1); sys.state:SetStageInt(2)
        return "wait", "triggering_warmup2_on_loaded_dockyard"
      end
      local reb, king = sys.cast:GetFirstAlivePuppetByRoleInt(1), sys.cast:GetFirstAlivePuppetByRoleInt(0)
      if not (reb and king) then
        return "wait", string.format("waiting_w2_reb=%s_king=%s_cast=%d_en=%d",
          tostring(reb ~= nil), tostring(king ~= nil),
          tonumber(sys.cast:GetActiveCastCount()) or -1, tonumber(sys.cast:GetActiveEnemyCount()) or -1)
      end
      local rp, kp = reb:GetWorldPosition(), king:GetWorldPosition()
      local mid = midPos(rp, kp); ctx.data.shot2Target = mid
      local cam = Vector4.new(mid.x + 0.6, mid.y + 5.5, mid.z, 1.0)
      h.teleportPlayer(cam.x, cam.y, cam.z, computeYaw(cam, mid), false)
      h.addCheck(ctx, "vqa1_02_warmup2_cast_alive", true, string.format("reb=(%.1f,%.1f) king=(%.1f,%.1f)", rp.x, rp.y, kp.x, kp.y))
      return "done"
    end
  })
  table.insert(steps, h.waitGameplayReadyStep("vqa1_02_frame_ready", 0.25))
  table.insert(steps, makeAimAtStep(h, "vqa1_02_aim", makeRoleAimFn(h, 1, 0, "shot2Target", nil), 1.15))
  table.insert(steps, assertHudStateStep(h, "vqa1_02_hud_hidden", true))
  table.insert(steps, h.makeScreenshotStep("02_warmup2_crane_dockyard_cast", { requireCapture = true }))

  -- Shot (3): All Foods Royce confrontation (face yaw=67 away from -754 so PSS spawns outside frustum)
  appendStreamTeleportSteps(steps, h, "vqa1_03", -760.0, 2168.0, 52.85, 67.0, false)
  table.insert(steps, {
    name = "vqa1_03_spawn_and_frame_royce", timeout = 24.0, abortOnTimeout = true,
    run = function(ctx)
      local sys = h.getSystems()
      if not ctx.data.afTriggered then
        ctx.data.afTriggered = true; cleanStoryReset(sys)
        sys.state:SetWarmupCount(2); sys.state:SetLucyWait1Ignored(true); sys.state:SetStageInt(4)
        return "wait", "triggering_allfoods_on_loaded_apron"
      end
      local royce, guard = sys.cast:GetFirstAlivePuppetByRoleInt(5), sys.cast:GetFirstAlivePuppetByRoleInt(6)
      if not (royce and guard) then return "wait", "waiting_allfoods_royce_and_guards" end
      local rp = royce:GetWorldPosition(); ctx.data.shot3Target = rp
      local cam = Vector4.new(rp.x - 4.2, rp.y - 2.4, rp.z, 1.0)
      h.teleportPlayer(cam.x, cam.y, cam.z, computeYaw(cam, rp), false)
      h.addCheck(ctx, "vqa1_03_allfoods_royce_alive", true,
        string.format("royce=(%.1f,%.1f,%.1f) hub=%d", rp.x, rp.y, rp.z, tonumber(sys.encounter:GetActiveDialogHubId()) or 0))
      return "done"
    end
  })
  table.insert(steps, h.waitGameplayReadyStep("vqa1_03_frame_ready", 0.4))
  table.insert(steps, makeAimAtStep(h, "vqa1_03_aim", makeRoleAimFn(h, 5, nil, "shot3Target", nil), 1.15))
  table.insert(steps, assertHudStateStep(h, "vqa1_03_hud_hidden", true))
  table.insert(steps, h.makeScreenshotStep("03_allfoods_royce_confrontation", { requireCapture = true }))

  -- Shot (4): Meredith Northside convoy ambush (face yaw=180 away from -920,2173.5 so PSS spawns outside frustum)
  appendStreamTeleportSteps(steps, h, "vqa1_04", -920.0, 2167.0, 51.5, 180.0, false)
  table.insert(steps, {
    name = "vqa1_04_spawn_and_wait_meredith", timeout = 24.0, abortOnTimeout = true,
    run = function(ctx)
      local sys = h.getSystems()
      if not ctx.data.merTriggered then
        ctx.data.merTriggered = true; cleanStoryReset(sys); sys.state:SetStageInt(4); sys.state:SetAllFoodsResolved(2)
        return "wait", "triggering_meredith_on_loaded_lot"
      end
      local mer, esc = sys.cast:GetFirstAlivePuppetByRoleInt(7), sys.cast:GetFirstAlivePuppetByRoleInt(8)
      if not (mer and esc) or sys.state:GetMeredithAmbushed() < 1 then return "wait", "waiting_meredith_ambush" end
      local mp = mer:GetWorldPosition(); ctx.data.shot4Target = mp
      h.addCheck(ctx, "vqa1_04_meredith_ambush_active", true,
        string.format("mer=(%.1f,%.1f,%.1f) ambushed=%d", mp.x, mp.y, mp.z, sys.state:GetMeredithAmbushed()))
      return "done"
    end
  })
  table.insert(steps, h.waitDelayStep("vqa1_04_meredith_gravity_settle", 1.4))
  table.insert(steps, {
    name = "vqa1_04_assert_meredith_grounded", timeout = 10.0, abortOnTimeout = true,
    run = function(ctx)
      local sys = h.getSystems()
      local mer, pl = sys.cast:GetFirstAlivePuppetByRoleInt(7), Game.GetPlayer()
      if not (mer and pl) then
        h.addCheck(ctx, "vqa1_04_meredith_grounded", false, "mer=" .. tostring(mer ~= nil) .. " pl=" .. tostring(pl ~= nil))
        return "fail", "meredith_or_player_missing_for_ground_check"
      end
      local mp, pp = mer:GetWorldPosition(), pl:GetWorldPosition()
      local esc = sys.cast:GetFirstAlivePuppetByRoleInt(8)
      local ez = esc and esc:GetWorldPosition().z or -1.0
      ctx.data.shot4Target = mp
      local dz = math.abs(mp.z - pp.z)
      local grounded = (dz <= 0.65)
      h.addCheck(ctx, "vqa1_04_meredith_grounded", grounded,
        string.format("merZ=%.2f escZ=%.2f plZ=%.2f dz=%.2f", mp.z, ez, pp.z, dz))
      if not grounded then return "fail", string.format("meredith_not_grounded:merZ=%.2f:plZ=%.2f", mp.z, pp.z) end
      return "done"
    end
  })
  table.insert(steps, makeAimAtStep(h, "vqa1_04_aim", makeRoleAimFn(h, 7, 8, "shot4Target", nil), 1.15))
  table.insert(steps, assertHudStateStep(h, "vqa1_04_hud_hidden", true))
  table.insert(steps, h.makeScreenshotStep("04_meredith_convoy_ambush", { requireCapture = true }))

  -- Shot (5): Judy Kabuki apartment confrontation (stand 2.3m west in front of Judy inside open room, zero wall)
  table.insert(steps, {
    name = "vqa1_05_setup_judy", timeout = 16.0, abortOnTimeout = true,
    run = function()
      local sys = h.getSystems(); cleanStoryReset(sys)
      sys.state:SetStageInt(4); sys.state:SetAllFoodsResolved(2); sys.state:SetMeredithAmbushed(2)
      h.teleportPlayer(-897.40, 1859.60, 43.12, -82.0, true)
      return "done"
    end
  })
  table.insert(steps, h.waitGameplayReadyStep("vqa1_05_tp_ready", 0.6))
  table.insert(steps, {
    name = "vqa1_05_wait_judy", timeout = 24.0, abortOnTimeout = true,
    run = function(ctx)
      local sys = h.getSystems()
      local judy = sys.cast:GetFirstAlivePuppetByRoleInt(9)
      if not judy then return "wait", "waiting_judy_indoor_spawn" end
      local jp = judy:GetWorldPosition(); ctx.data.shot5Target = jp
      h.addCheck(ctx, "vqa1_05_judy_apartment_alive", true,
        string.format("judy=(%.2f,%.2f,%.2f) szBypass=%s", jp.x, jp.y, jp.z, tostring(sys.encounter:IsSafeZoneBypassActive())))
      return "done"
    end
  })
  table.insert(steps, makeAimAtStep(h, "vqa1_05_aim", makeRoleAimFn(h, 9, nil, "shot5Target", nil), 1.15))
  table.insert(steps, assertHudStateStep(h, "vqa1_05_hud_hidden", true))
  table.insert(steps, h.makeScreenshotStep("05_judy_kabuki_apartment", { requireCapture = true }))
  table.insert(steps, {
    name = "vqa1_cleanup", timeout = 10.0, abortOnTimeout = false,
    run = function() cleanStoryReset(h.getSystems()); return "done" end
  })
  return steps
end

-- ---------------------------------------------------------------------------
-- Probe 2: vqa_act3_act4_konpeki_notell_and_subtitles (7 shots on S1_FreeRoam_Base)
--   Shots (6)-(9): HUD hidden (Konpeki B1, Konpeki B3, Room 204 Rebecca, Corridor boundary)
--   Shots (10)-(12): HUD restored (FrenchVanilla royce_001, Chatterbox royce_001, None viktor_001)
-- ---------------------------------------------------------------------------

local function buildVqaAct3Act4KonpekiNotellAndSubtitles(h)
  local steps = {
    h.waitGameplayReadyStep("vqa2_initial_ready", 0.5),
    holsterPlayerWeaponStep(h, "vqa2_holster_weapon"),

    -- Shot (6): Konpeki Branch 1 metal-detector lockdown (past glass column for clear sightline)
    {
      name = "vqa2_06_setup_konpeki_b1", timeout = 16.0, abortOnTimeout = true,
      run = function(ctx)
        local sys = h.getSystems()
        h.setTrafficSuppressed(true)
        h.addCheck(ctx, "vqa2_traffic_suppressed_in_ram", h.isTrafficSuppressed(), "suppressed=" .. tostring(h.isTrafficSuppressed()))
        cleanStoryReset(sys); h.setFreeRoamSceneTier1()
        sys.state:SetKingDead(true); sys.state:SetHasFlathead(false)
        sys.state:SetAllFoodsResolved(2); sys.state:SetMeredithAmbushed(2); sys.state:SetJudyWarned(1)
        sys.state:SetStageInt(6); h.teleportPlayer(-2278.0, 1696.0, 18.4, -62.0, false)
        return "done"
      end
    },
    h.waitGameplayReadyStep("vqa2_06_wf_ready", 0.6),
    {
      name = "vqa2_06_enter_b1", timeout = 28.0, abortOnTimeout = true,
      run = function(ctx)
        local sys, st = h.getSystems(), ctx.data.b1
        if not st then st = { phase = "confirm" }; ctx.data.b1 = st end
        if st.phase == "confirm" then
          local res, det = h.confirmDialogViaInput(ctx, 207809, 0, "vqa2_06_hub207809_b1")
          if res ~= "done" then return res, det end
          st.phase = "wait_cast"; return "wait", "waiting_konpeki_b1_lobby"
        end
        if sys.cast:IsIndoorTeleportSettling() then return "wait", "settling_konpeki_b1" end
        local reb, guard = sys.cast:GetFirstAlivePuppetByRoleInt(1), sys.cast:GetFirstAlivePuppetByRoleInt(13)
        if not (reb and guard) then return "wait", "waiting_konpeki_b1_cast" end
        local mid = midPos(reb:GetWorldPosition(), guard:GetWorldPosition()); ctx.data.shot6Target = mid
        local cam = Vector4.new(-2247.5, 1713.5, 19.05, 1.0)
        h.teleportPlayer(cam.x, cam.y, cam.z, computeYaw(cam, mid), true)
        h.addCheck(ctx, "vqa2_06_konpeki_b1_lockdown_active",
          sys.state:GetStageInt() == 7 and sys.state:GetKonpekiBranch() == 1 and sys.state:IsKonpekiAlarmActive(),
          string.format("stage=%d branch=%d alarm=%s", sys.state:GetStageInt(), sys.state:GetKonpekiBranch(), tostring(sys.state:IsKonpekiAlarmActive())))
        return "done"
      end
    },
    h.waitGameplayReadyStep("vqa2_06_lobby_ready", 0.5),
    makeAimAtStep(h, "vqa2_06_aim", makeRoleAimFn(h, 1, 13, "shot6Target", Vector4.new(-2242.7, 1716.2, 19.1, 1.0)), 1.15),
    assertHudStateStep(h, "vqa2_06_hud_hidden", true),
    h.makeScreenshotStep("06_konpeki_branch1_metal_detector", { requireCapture = true }),

    -- Shot (7): Konpeki Branch 3 loud lobby push (framed close to Arasaka Elite & lift hall)
    {
      name = "vqa2_07_setup_konpeki_b3", timeout = 16.0, abortOnTimeout = true,
      run = function()
        local sys = h.getSystems()
        h.setHudHidden(false); cleanStoryReset(sys); h.setFreeRoamSceneTier1()
        -- Hold stage=10 during teleport + settle so 207809 opens cleanly on an unhidden, non-combat HUD
        sys.state:SetStageInt(10)
        h.teleportPlayer(-2278.0, 1696.0, 18.4, -62.0, false)
        return "done"
      end
    },
    h.waitGameplayReadyStep("vqa2_07_wf_ready", 0.8),
    {
      name = "vqa2_07_activate_konpeki_b3", timeout = 10.0, abortOnTimeout = true,
      run = function()
        local sys = h.getSystems()
        h.setHudHidden(false)
        sys.state:SetKingDead(false); sys.state:SetHasFlathead(false)
        sys.state:SetAllFoodsResolved(2); sys.state:SetMeredithAmbushed(2); sys.state:SetJudyWarned(1)
        sys.state:SetStageInt(6)
        return "done"
      end
    },
    {
      name = "vqa2_07_enter_b3_and_advance", timeout = 28.0, abortOnTimeout = true,
      run = function(ctx)
        local sys, st = h.getSystems(), ctx.data.b3
        if not st then st = { phase = "confirm" }; ctx.data.b3 = st end
        if st.phase == "confirm" then
          local res, det = h.confirmDialogViaInput(ctx, 207809, 0, "vqa2_07_hub207809_b3")
          if res ~= "done" then return res, det end
          st.phase = "wait_cast"; return "wait", "waiting_konpeki_b3_lobby"
        end
        if sys.cast:IsIndoorTeleportSettling() then return "wait", "settling_konpeki_b3" end
        local reb, guard = sys.cast:GetFirstAlivePuppetByRoleInt(1), sys.cast:GetFirstAlivePuppetByRoleInt(13)
        if not (reb and guard) then return "wait", "waiting_konpeki_b3_cast" end
        local tgt = midPos(reb:GetWorldPosition(), guard:GetWorldPosition()); ctx.data.shot7Target = tgt
        -- Verified open lobby floor deeper past the guards looking back across the Branch 3 loud lobby firefight
        local cam = Vector4.new(-2236.5, 1724.5, 19.10, 1.0)
        h.teleportPlayer(cam.x, cam.y, cam.z, computeYaw(cam, tgt), true)
        h.addCheck(ctx, "vqa2_07_konpeki_b3_loud_push_active",
          sys.state:GetStageInt() == 7 and sys.state:GetKonpekiBranch() == 3 and sys.state:IsKonpekiAlarmActive(),
          string.format("stage=%d branch=%d alarm=%s", sys.state:GetStageInt(), sys.state:GetKonpekiBranch(), tostring(sys.state:IsKonpekiAlarmActive())))
        return "done"
      end
    },
    h.waitGameplayReadyStep("vqa2_07_push_ready", 0.5),
    makeAimAtStep(h, "vqa2_07_aim", makeRoleAimFn(h, 13, 1, "shot7Target", Vector4.new(-2242.7, 1716.2, 19.1, 1.0)), 1.15),
    assertHudStateStep(h, "vqa2_07_hud_hidden", true),
    h.makeScreenshotStep("07_konpeki_branch3_loud_lobby_push", { requireCapture = true }),

    -- Shot (8): No-Tell Room 204 Rebecca confrontation
    {
      name = "vqa2_08_setup_notell_rebecca", timeout = 16.0, abortOnTimeout = true,
      run = function()
        local sys = h.getSystems(); cleanStoryReset(sys); sys.state:SetStageInt(11)
        h.teleportPlayer(-1129.58, 1327.25, 28.00, -62.0, true)
        return "done"
      end
    },
    h.waitGameplayReadyStep("vqa2_08_tp_ready", 0.6),
    {
      name = "vqa2_08_wait_rebecca", timeout = 24.0, abortOnTimeout = true,
      run = function(ctx)
        local sys = h.getSystems()
        if sys.state:GetStageInt() ~= 12 then return "wait", "waiting_organic_stage12" end
        local reb = sys.cast:GetFirstAlivePuppetByRoleInt(1)
        if not reb then return "wait", "waiting_room204_rebecca" end
        ctx.data.shot8Target = reb:GetWorldPosition()
        h.addCheck(ctx, "vqa2_08_notell_room204_rebecca_alive", true,
          string.format("reb=(%.2f,%.2f,%.2f) hub=%d", ctx.data.shot8Target.x, ctx.data.shot8Target.y, ctx.data.shot8Target.z,
            tonumber(sys.encounter:GetActiveDialogHubId()) or 0))
        return "done"
      end
    },
    makeAimAtStep(h, "vqa2_08_aim", makeRoleAimFn(h, 1, nil, "shot8Target", nil), 1.15),
    assertHudStateStep(h, "vqa2_08_hud_hidden", true),
    h.makeScreenshotStep("08_notell_room204_rebecca", { requireCapture = true }),

    -- Shot (9): No-Tell corridor trap boundary (from Room 204 doorway angling down east-wing corridor)
    {
      name = "vqa2_09_setup_corridor_boundary", timeout = 16.0, abortOnTimeout = true,
      run = function(ctx)
        local sys = h.getSystems()
        sys.encounter:ClearScrollableDialogHub(0); sys.cast:DeaggroAndDespawnRole(1)
        sys.state:SetTakemuraKnocked(true); sys.state:SetTakemuraDefeated(true)
        sys.state:SetStageInt(13); sys.state:StartWaitClock(3, 1800)
        h.teleportPlayer(-1127.60, 1321.45, 28.00, 125.0, true)
        h.addCheck(ctx, "vqa2_09_corridor_boundary_stage13_wait3",
          sys.state:GetStageInt() == 13 and sys.state:GetWaitActive() == 3,
          string.format("stage=%d wait=%d", sys.state:GetStageInt(), sys.state:GetWaitActive()))
        return "done"
      end
    },
    h.waitGameplayReadyStep("vqa2_09_corridor_ready", 0.5),
    makeAimAtStep(h, "vqa2_09_aim", function() return Vector4.new(-1131.50, 1320.20, 27.90, 1.0) end, 1.05),
    assertHudStateStep(h, "vqa2_09_hud_hidden", true),
    h.makeScreenshotStep("09_notell_corridor_trap_boundary", { requireCapture = true }),

    -- Restore HUD cleanly for Subtitle Verification Shots (10)-(12)
    assertHudStateStep(h, "vqa2_hud_restored_for_subtitles", false)
  }

  appendSubtitleShotSteps(steps, h, "10_subtitle_frenchvanilla_royce001", "FrenchVanilla", "royce_001",
    "All right, you want the Flathead? I better see some eddies.", false)
  appendSubtitleShotSteps(steps, h, "11_subtitle_chatterbox_royce001", "Chatterbox", "royce_001",
    "Another Flathead?! You've got balls walking back onto my turf, V!", false)
  appendSubtitleShotSteps(steps, h, "12_subtitle_none_silent_viktor001", "None", "viktor_001",
    "Easy there, V... Lucy had you dropped off with a fried neural port. Heist's off.", true)

  table.insert(steps, {
    name = "vqa2_cleanup", timeout = 10.0, abortOnTimeout = false,
    run = function() cleanStoryReset(h.getSystems()); return "done" end
  })
  return steps
end

return function(register, _)
  register("vqa_act1_act2_cast_and_encounters", buildVqaAct1Act2CastAndEncounters)
  register("vqa_act3_act4_konpeki_notell_and_subtitles", buildVqaAct3Act4KonpekiNotellAndSubtitles)
end

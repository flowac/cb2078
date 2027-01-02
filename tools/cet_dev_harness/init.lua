-- Edgerunners 2078 - Dev-Only CET 1.39 File-RPC v2 Harness
-- Strictly dev-only for automated Game-in-the-Loop (GITL) testing.
-- Sandbox-safe loadfile router; pure in-RAM QA state with zero UserSettings.json writes.

local Edgerunners2078Dev = {
  rpc = {
    version = "2.1.0",
    pollInterval = 0.15,
    pollAccum = 0.0,
    readyAccum = 0.0,
    cmdFile = "gitl_cmd.json",
    resultFile = "gitl_result.json",
    readyFile = "gitl_ready.json",
    ssReqFile = "gitl_screenshot_req.json",
    ssAckFile = "gitl_screenshot_ack.json",
    inputReqFile = "gitl_input_req.json",
    inputAckFile = "gitl_input_ack.json",
    inputSeq = 0,
    activeTask = nil,
    requestsHandler = nil,
    saveController = nil,
    hudPhoneCtrl = nil,
    smsPopupCtrl = nil,
    messengerDialogCtrl = nil,
    phoneOpenedByTask = false,
    savesList = {},
    savesGen = 0,
    saveCompleteGen = 0,
    lastSaveSuccess = false,
    lastSaveLocks = "",
    handleQuickSaveCount = 0,
    saveMetaByName = {},
    saveMetaByIndex = {},
    inEngagement = false,
    inInitUser = false,
    inInitialLoading = false,
    inLoadingScreen = false,
    loadingSkipReady = false,
    onMainMenu = false,
    simAdvancingTicks = 0,
    lastSimStamp = -1.0,
    lastTeleportAt = 0.0,
    hudForcedHidden = false,
    fppCameraDirty = false,
    qaTrafficSuppressed = false,
    qaTrafficWasSuppressed = false,
    qaTrafficSweepAccum = 0.0,
    qaTrafficSweeps = 0,
    qaClearedVehicles = 0,
    qaClearedPeds = 0,
    qaProtectedEntities = {},
    qaProtectedCount = 0,
    qaSavedGameOptions = {},
    qaLastGameOptionsApplied = {},
    qaLastSweepPos = nil,
    qaSweepLastErr = nil,
    qaPreventionDisabled = false,
    qaPreventionWasDisabled = false,
    qaClearedWantedCount = 0,
    qaLastWantedClearClock = -999.0
  }
}

local Scenarios = nil
local lastScenarioLoadError = nil

local function reloadScenarios()
  local chunk, loadErr = loadfile("scenarios.lua")
  if not chunk then
    Scenarios = nil
    lastScenarioLoadError = "loadfile error: " .. tostring(loadErr)
    print("[Edgerunners2078Dev] Failed to load scenarios.lua: " .. lastScenarioLoadError)
    return false, lastScenarioLoadError
  end
  local okExec, modOrErr = pcall(chunk)
  if not okExec then
    Scenarios = nil
    lastScenarioLoadError = "exec error: " .. tostring(modOrErr)
    print("[Edgerunners2078Dev] Failed to execute scenarios.lua: " .. lastScenarioLoadError)
    return false, lastScenarioLoadError
  end
  if type(modOrErr) ~= "table" or type(modOrErr.build) ~= "function" then
    Scenarios = nil
    lastScenarioLoadError = "scenarios.lua did not return a table with a build() function"
    print("[Edgerunners2078Dev] " .. lastScenarioLoadError)
    return false, lastScenarioLoadError
  end
  Scenarios = modOrErr
  lastScenarioLoadError = nil
  return true, nil
end

-- ---------------------------------------------------------------------------
-- JSON & Atomic File Helpers
-- ---------------------------------------------------------------------------

local function sanitizeForJson(val, depth)
  depth = depth or 0
  if depth > 8 then return tostring(val) end
  local t = type(val)
  if t == "nil" or t == "boolean" or t == "string" then
    return val
  elseif t == "number" then
    if val ~= val or val == math.huge or val == -math.huge then
      return 0
    end
    return val
  elseif t == "table" then
    local out = {}
    for k, v in pairs(val) do
      local ks = type(k) == "number" and k or tostring(k)
      out[ks] = sanitizeForJson(v, depth + 1)
    end
    return out
  else
    return tostring(val)
  end
end

local function writeJsonAtomic(path, payload)
  local okEnc, encoded = pcall(function() return json.encode(sanitizeForJson(payload, 0)) end)
  if not okEnc or not encoded then
    return false
  end
  local tmp = path .. ".tmp"
  local f = io.open(tmp, "wb")
  if not f then
    return false
  end
  f:write(encoded)
  f:close()
  for _ = 1, 3 do
    os.remove(path)
    if os.rename(tmp, path) then
      return true
    end
  end
  os.remove(tmp)
  return false
end

local function consumeJsonFile(path)
  local f = io.open(path, "rb")
  if not f then
    return nil
  end
  local raw = f:read("*a")
  f:close()
  os.remove(path)
  if not raw or raw == "" then
    return nil
  end
  local okDec, data = pcall(function() return json.decode(raw) end)
  if not okDec then
    return nil
  end
  return data
end

-- ---------------------------------------------------------------------------
-- Engine / System Accessors (Edgerunners2078 + Read-Only Co-Install Probes)
-- ---------------------------------------------------------------------------

local function getSystem(name)
  local ok, sys = pcall(function()
    local sc = Game.GetScriptableSystemsContainer()
    if not sc then return nil end
    return sc:Get(CName.new(name))
  end)
  if ok then return sys end
  return nil
end

local function getSystems()
  return {
    state = getSystem("Edgerunners2078.Edgerunners2078StateSystem"),
    cast = getSystem("Edgerunners2078.Edgerunners2078CastSystem"),
    feedback = getSystem("Edgerunners2078.Edgerunners2078FeedbackSystem"),
    encounter = getSystem("Edgerunners2078.Edgerunners2078EncounterSystem")
  }
end

local function isPreGameNow()
  local ok, val = pcall(function()
    local handler = Game.GetSystemRequestsHandler()
    if handler then
      return handler:IsPreGame() == true
    end
    return false
  end)
  if ok then return val end
  return false
end

local function isInMenuNow()
  local ok, val = pcall(function()
    local bbSys = Game.GetBlackboardSystem()
    if not bbSys then return false end
    local defs = Game.GetAllBlackboardDefs()
    if not defs or not defs.UI_System then return false end
    local bb = bbSys:Get(defs.UI_System)
    if not bb then return false end
    return bb:GetBool(defs.UI_System.IsInMenu) == true
  end)
  if ok then return val end
  return false
end

local function getSimTimeSec()
  local ok, val = pcall(function()
    return EngineTime.ToFloat(Game.GetSimTime())
  end)
  if ok and type(val) == "number" and val == val then
    return val
  end
  return -1.0
end

local function getPlayerEntityIdStr()
  local ok, str = pcall(function()
    local p = Game.GetPlayer()
    if not p then return "" end
    return tostring(EntityID.ToDebugString(p:GetEntityID()))
  end)
  if ok and str then return str end
  return ""
end

local function getLiveRequestsHandler()
  local rpc = Edgerunners2078Dev.rpc
  local ok, h = pcall(function() return Game.GetSystemRequestsHandler() end)
  if ok and h then
    rpc.requestsHandler = h
    return h
  end
  if rpc.requestsHandler then
    return rpc.requestsHandler
  end
  return nil
end

local function isGameplayFullyReady()
  local rpc = Edgerunners2078Dev.rpc
  if rpc.inInitialLoading or rpc.inEngagement or rpc.inInitUser or rpc.inLoadingScreen then
    return false
  end
  if rpc.simAdvancingTicks < 3 then
    return false
  end
  if isPreGameNow() or isInMenuNow() then
    return false
  end
  local p = Game.GetPlayer()
  if not p then
    return false
  end
  local pos = p:GetWorldPosition()
  if not pos or (math.abs(pos.x) < 0.01 and math.abs(pos.y) < 0.01 and math.abs(pos.z) < 0.01) then
    return false
  end
  local sys = getSystems()
  if not (sys.state and sys.cast and sys.feedback and sys.encounter) then
    return false
  end
  local okSnap, snapping = pcall(function() return sys.encounter:IsGroundSnapActive() == true end)
  if okSnap and snapping then
    return false
  end
  return true
end

local function probeCoInstallSystems()
  local co = {
    codewareLocalization = false,
    audiowareExt = false,
    cb2076 = false,
    cb2079 = false
  }
  pcall(function()
    local sc = Game.GetScriptableSystemsContainer()
    if not sc then return end
    co.codewareLocalization = (sc:Get(CName.new("Codeware.Localization.LocalizationSystem")) ~= nil)
    co.audiowareExt = (sc:Get(CName.new("Audioware.AudioSystemExt")) ~= nil) or (Game.GetAudioSystemExt ~= nil and Game.GetAudioSystemExt() ~= nil)
    co.cb2076 = (sc:Get(CName.new("Edgerunners2076.EdgerunnersStateSystem")) ~= nil) or (sc:Get(CName.new("EdgerunnersStateSystem")) ~= nil) or (sc:Get(CName.new("Edgerunners2076.Edgerunners2076StateSystem")) ~= nil) -- cb2076 read-only coinstall probe
    co.cb2079 = (sc:Get(CName.new("Edgerunners2079.Edgerunners2079StateSystem")) ~= nil)
  end)
  return co
end

local function buildSnapshot()
  local rpc = Edgerunners2078Dev.rpc
  local sys = getSystems()
  local snap = {
    systems = {
      state = (sys.state ~= nil),
      cast = (sys.cast ~= nil),
      feedback = (sys.feedback ~= nil),
      encounter = (sys.encounter ~= nil)
    },
    simTime = getSimTimeSec(),
    isPreGame = isPreGameNow(),
    inMenu = isInMenuNow(),
    coinstall = probeCoInstallSystems()
  }
  local p = Game.GetPlayer()
  if p then
    local okPos, pos = pcall(function() return p:GetWorldPosition() end)
    if okPos and pos then
      snap.pos = { x = pos.x, y = pos.y, z = pos.z }
    end
    local okRep, isRep = pcall(function() return p:IsReplacer() == true end)
    if okRep then snap.isReplacer = isRep end
  end
  if sys.state then
    pcall(function()
      snap.facts = {
        stage = sys.state:GetStageInt(),
        warmup_count = sys.state:GetWarmupCount(),
        heist_called_off = sys.state:GetFactValue(CName.new("edgerunners2078_heist_called_off")),
        lucy_wait1_ignored = sys.state:IsLucyWait1Ignored() and 1 or 0,
        lucy_wait2_ignored = sys.state:IsLucyWait2Ignored() and 1 or 0,
        knockout_pending = sys.state:IsKnockoutPending() and 1 or 0,
        king_dead = sys.state:IsKingDead() and 1 or 0,
        has_flathead = sys.state:HasFlathead() and 1 or 0,
        allfoods_resolved = sys.state:GetAllFoodsResolved(),
        meredith_ambushed = sys.state:GetMeredithAmbushed(),
        judy_warned = sys.state:GetJudyWarned(),
        wait_active = sys.state:GetWaitActive(),
        rebecca_teased = sys.state:IsRebeccaTeased() and 1 or 0,
        rebecca_killed = sys.state:IsRebeccaKilled() and 1 or 0,
        takemura_knocked = sys.state:HasTakemuraKnocked() and 1 or 0,
        takemura_defeated = sys.state:IsTakemuraDefeated() and 1 or 0,
        motel_wait_done = sys.state:IsMotelWaitDone() and 1 or 0,
        mysterious_stranger_revoked = sys.state:IsMysteriousStrangerRevoked() and 1 or 0,
        kiwi_verdict_done = sys.state:IsKiwiVerdictDone() and 1 or 0,
        flatline_reason = sys.state:GetFlatlineReason(),
        voice_pack_mode = sys.state:GetVoicePackMode(),
        cb2076_kiwi_dead = sys.state:IsKiwiDeadFrom2076() and 1 or 0,
        cb2076_kiwi_tracker_accepted = sys.state:HasMysteriousStrangerFrom2076() and 1 or 0
      }
    end)
  end
  if sys.encounter then
    pcall(function()
      snap.diagnostic = tostring(sys.encounter:GetDiagnosticSummary())
      snap.kickoffBlocked = (sys.encounter:IsFreeRoamKickoffBlocked() == true)
      snap.safeZoneBypass = (sys.encounter:IsSafeZoneBypassActive() == true)
      snap.activeDialogHub = tonumber(sys.encounter:GetActiveDialogHubId()) or 0
    end)
  end
  if sys.cast then
    pcall(function()
      snap.activeCastCount = tonumber(sys.cast:GetActiveCastCount()) or 0
      snap.activeEnemyCount = tonumber(sys.cast:GetActiveEnemyCount()) or 0
    end)
  end
  if sys.feedback then
    pcall(function()
      snap.hud = {
        hasValidRoot = (sys.feedback:HasValidHudRoot() == true),
        forceHidden = (sys.feedback:IsHudForceHidden() == true),
        virtualWindowOpacity = tonumber(sys.feedback:GetHudVirtualWindowOpacity()) or -1.0,
        subtitleVisible = (sys.feedback:IsSubtitleVisible() == true),
        subtitleOpacity = tonumber(sys.feedback:GetSubtitleOpacity()) or 0.0,
        subtitleSpeaker = tostring(sys.feedback:GetSubtitleSpeakerText() or ""),
        subtitleLine = tostring(sys.feedback:GetSubtitleLineText() or ""),
        subtitleDelayActive = (sys.feedback:HasSubtitleDelayActive() == true)
      }
      snap.audio = {
        codewareLocReady = (sys.feedback:IsCodewareLocalizationReady() == true),
        audiowareVersion = tostring(sys.feedback:GetAudiowareVersion() or ""),
        emittersCount = tonumber(sys.feedback:GetAudiowareEmittersCount()) or 0,
        voicePackModeInt = tonumber(sys.feedback:GetVoicePackModeInt()) or 0,
        voicePackModeName = tostring(sys.feedback:GetVoicePackModeName() or ""),
        loadedVoicePackId = tostring(sys.feedback:GetLoadedVoicePackId() or ""),
        hasActiveHandle = (sys.feedback:HasActiveVoiceHandle() == true),
        activeVoiceSpatial = (sys.feedback:IsActiveVoiceSpatial() == true),
        activeVoicePosSec = tonumber(sys.feedback:GetActiveVoicePositionSec()) or -1.0,
        lastVoiceClip = tostring(sys.feedback:GetLastPlayedVoiceClip() or ""),
        lastVoiceEvent = tostring(sys.feedback:GetLastPlayedVoiceEvent() or ""),
        lastVoiceCount = tonumber(sys.feedback:GetLastPlayedVoiceCount()) or 0,
        lastVoiceText = tostring(sys.feedback:GetLastPlayedVoiceText() or "")
      }
    end)
  end
  local wantedLevel = 0
  local isChasing = false
  pcall(function()
    local prevSys = Game.GetScriptableSystemsContainer():Get(CName.new("PreventionSystem"))
    if prevSys then
      wantedLevel = tonumber(prevSys:GetHeatStageAsInt()) or 0
      isChasing = (prevSys:IsChasingPlayer() == true)
    end
  end)
  snap.prevention = {
    wantedLevel = wantedLevel,
    isChasing = isChasing,
    qaTrafficSuppressed = (rpc.qaTrafficSuppressed == true),
    qaTrafficWasSuppressed = (rpc.qaTrafficWasSuppressed == true),
    qaTrafficSweeps = rpc.qaTrafficSweeps or 0,
    qaClearedVehicles = rpc.qaClearedVehicles or 0,
    qaClearedPeds = rpc.qaClearedPeds or 0,
    qaProtectedCount = rpc.qaProtectedCount or 0,
    qaPreventionDisabled = (rpc.qaPreventionDisabled == true),
    qaPreventionWasDisabled = (rpc.qaPreventionWasDisabled == true),
    qaClearedWantedCount = rpc.qaClearedWantedCount or 0
  }
  if rpc.qaSweepLastErr ~= nil then
    snap.prevention.qaSweepLastErr = tostring(rpc.qaSweepLastErr)
  end
  return snap
end

-- ---------------------------------------------------------------------------
-- Pure In-RAM HUD, FPP Camera, Traffic/Crowd & NCPD Suppression (Zero UserSettings Writes)
-- ---------------------------------------------------------------------------

local function setHudHiddenInternal(hidden)
  local rpc = Edgerunners2078Dev.rpc
  local wantHide = (hidden == true)
  local hasRoot = false
  local forced = false
  local opacity = -1.0
  local sys = getSystems()
  if sys.feedback then
    pcall(function()
      sys.feedback:SetForceHiddenForCapture(wantHide)
      hasRoot = (sys.feedback:HasValidHudRoot() == true)
      forced = (sys.feedback:IsHudForceHidden() == true)
      opacity = tonumber(sys.feedback:GetHudVirtualWindowOpacity()) or -1.0
    end)
  end
  rpc.hudForcedHidden = forced
  if wantHide then
    local ok = (sys.feedback ~= nil) and hasRoot and forced and (opacity <= 0.05)
    return ok, hasRoot, forced, opacity
  else
    local ok = (sys.feedback == nil) or (not forced)
    return ok, hasRoot, forced, opacity
  end
end

local function resetFppCameraInternal()
  local rpc = Edgerunners2078Dev.rpc
  local okReset = false
  pcall(function()
    local pl = Game.GetPlayer()
    if not pl then return end
    local cam = pl:GetFPPCameraComponent()
    if cam then
      cam:SetLocalPosition(Vector4.new(0.0, 0.0, 0.0, 0.0))
      cam:SetLocalOrientation(Quaternion.new(0.0, 0.0, 0.0, 1.0))
      okReset = true
    end
  end)
  rpc.fppCameraDirty = false
  return okReset
end

local QA_GAMEOPTION_CANDIDATES = {
  { grp = "Crowd", opt = "Enabled", suppressVal = false },
  { grp = "Crowd", opt = "EnablePedestrians", suppressVal = false },
  { grp = "Crowd", opt = "EnableVehicles", suppressVal = false },
  { grp = "Traffic", opt = "Enabled", suppressVal = false },
  { grp = "Traffic", opt = "StopSpawn", suppressVal = true }
}

local function shouldAutoSuppressTraffic(scName, params)
  if type(params) == "table" then
    if params.suppressTraffic == true then return true end
    if params.suppressTraffic == false then return false end
  end
  if type(scName) ~= "string" then return false end
  return (string.find(scName, "^vqa_") ~= nil)
end

local function entityIdKey(entOrId)
  if entOrId == nil then return nil end
  if type(entOrId) == "string" or type(entOrId) == "number" then
    local s = tostring(entOrId)
    return (s ~= "" and s ~= "0" and s ~= "0ULL") and s or nil
  end
  local okDirect, dh = pcall(function() return entOrId.hash end)
  if okDirect and dh ~= nil then
    local s = tostring(dh)
    if s ~= "" and s ~= "0" and s ~= "0ULL" then return s end
  end
  local okEnt, eh = pcall(function()
    local eid = entOrId:GetEntityID()
    return (eid ~= nil and eid.hash ~= nil) and tostring(eid.hash) or nil
  end)
  if okEnt and eh ~= nil and eh ~= "" and eh ~= "0" and eh ~= "0ULL" then return eh end
  return nil
end

local function protectQaEntity(entOrId)
  local rpc = Edgerunners2078Dev.rpc
  local key = entityIdKey(entOrId)
  if not key then return false end
  if not rpc.qaProtectedEntities[key] then
    rpc.qaProtectedEntities[key] = true
    rpc.qaProtectedCount = (rpc.qaProtectedCount or 0) + 1
  end
  return true
end

local function isProtectedQaNpc(npc, npcKey, pss)
  local rpc = Edgerunners2078Dev.rpc
  if not npc or (npcKey and rpc.qaProtectedEntities[npcKey]) then return true end
  local okChk, protected = pcall(function()
    if npc:IsPlayer() or npc:IsQuest() or npc:IsVendor() or npc:IsPrevention() or npc:IsDead() then return true end
    if not npc:IsCrowd() then return true end
    if pss then
      local nid = npc:GetEntityID()
      if nid and pss:IsEntityRegistered(nid) then return true end
    end
    local att = npc:GetAttitudeAgent()
    if att then
      local grp = tostring(NameToString(att:GetAttitudeGroup()) or "")
      if string.find(grp, "edgerunners2078", 1, true) ~= nil then return true end
    end
    return false
  end)
  return (not okChk) or (protected == true)
end

local function isProtectedQaVehicle(veh, vehKey, mountedKey, pss)
  local rpc = Edgerunners2078Dev.rpc
  if not veh then return true end
  if vehKey and (rpc.qaProtectedEntities[vehKey] or (mountedKey and vehKey == mountedKey)) then
    return true
  end
  local okChk, protected = pcall(function()
    if veh:IsPlayerVehicle() or veh:IsPlayerMounted() or veh:IsQuest() or veh:IsPrevention() then return true end
    local vps = veh:GetVehiclePS()
    if vps and vps:GetIsPlayerVehicle() then return true end
    if veh:IsA("vehicleAVBaseObject") or veh:IsA("AVObject") then return true end
    if pss then
      local vid = veh:GetEntityID()
      if vid and pss:IsEntityRegistered(vid) then return true end
    end
    return (not veh:IsCrowdVehicle())
  end)
  return (not okChk) or (protected == true)
end

local function resetQaSuppressionCounters()
  local rpc = Edgerunners2078Dev.rpc
  rpc.qaProtectedEntities = {}
  rpc.qaProtectedCount = 0
  rpc.qaLastGameOptionsApplied = {}
  rpc.qaTrafficWasSuppressed = false
  rpc.qaTrafficSweeps = 0
  rpc.qaClearedVehicles = 0
  rpc.qaClearedPeds = 0
  rpc.qaPreventionWasDisabled = false
  rpc.qaClearedWantedCount = 0
  rpc.qaLastWantedClearClock = -999.0
  rpc.qaSweepLastErr = nil
end

local function setQaPreventionHold(disableHold)
  local rpc = Edgerunners2078Dev.rpc
  if isPreGameNow() then
    if not disableHold then rpc.qaPreventionDisabled = false end
    return false
  end
  local ok, queued = pcall(function()
    local prevSys = Game.GetScriptableSystemsContainer():Get(CName.new("PreventionSystem"))
    if not prevSys then return false end
    local req = TogglePreventionSystem.new()
    req.isActive = (not disableHold)
    req.sourceName = CName.new("cb2078_qa_suppress")
    prevSys:QueueRequest(req)
    return true
  end)
  if disableHold then
    if ok and queued then
      rpc.qaPreventionDisabled = true
      rpc.qaPreventionWasDisabled = true
    end
  else
    rpc.qaPreventionDisabled = false
  end
  return (ok and queued == true)
end

local function clearQaWantedHeatIfActive(throttled)
  local rpc = Edgerunners2078Dev.rpc
  if isPreGameNow() then return false end
  local nowClk = os.clock()
  if throttled and (nowClk - (rpc.qaLastWantedClearClock or -999.0)) < 1.0 then return false end
  local prevSys, heat, chasing = nil, 0, false
  pcall(function()
    prevSys = Game.GetScriptableSystemsContainer():Get(CName.new("PreventionSystem"))
    if prevSys then
      heat = tonumber(prevSys:GetHeatStageAsInt()) or 0
      chasing = (prevSys:IsChasingPlayer() == true)
    end
  end)
  if not (heat > 0 or chasing) then return false end
  rpc.qaLastWantedClearClock = nowClk
  pcall(function()
    if prevSys then
      local offR = TogglePreventionSystem.new()
      offR.isActive = false
      offR.sourceName = CName.new("cb2078_qa_heat_clear")
      prevSys:QueueRequest(offR)
      local onR = TogglePreventionSystem.new()
      onR.isActive = true
      onR.sourceName = CName.new("cb2078_qa_heat_clear")
      prevSys:QueueRequest(onR)
    end
  end)
  rpc.qaClearedWantedCount = (rpc.qaClearedWantedCount or 0) + 1
  if rpc.qaTrafficSuppressed then setQaPreventionHold(true) end
  return true
end

local function sweepQaAmbientTrafficAndCrowds()
  local rpc = Edgerunners2078Dev.rpc
  if isPreGameNow() or isInMenuNow() or rpc.inInitialLoading or rpc.inLoadingScreen then return end
  if rpc.qaTrafficSuppressed then
    clearQaWantedHeatIfActive(true)
    if not rpc.qaPreventionDisabled then setQaPreventionHold(true) end
  end
  local pl = Game.GetPlayer()
  if not pl then return end
  rpc.qaTrafficSweeps = (rpc.qaTrafficSweeps or 0) + 1
  local okPos, vp = pcall(function() return pl:GetWorldPosition() end)
  if okPos and vp then rpc.qaLastSweepPos = { x = vp.x, y = vp.y, z = vp.z } end

  local okSweep, sweepErr = pcall(function()
    local ts = Game.GetTargetingSystem()
    if not ts then return end
    local pss = Game.GetPreventionSpawnSystem()
    local ws = Game.GetWorkspotSystem()
    local mf = Game.GetMountingFacility()
    local mountedKey = entityIdKey(pl:GetMountedVehicle())

    local query = TSQ_ALL()
    query.testedSet = TargetingSet.Complete
    query.maxDistance = 85.0
    query.filterObjectByDistance = true
    query.includeSecondaryTargets = true
    query.ignoreInstigator = true

    local okParts, r1, r2 = pcall(function() return ts:GetTargetParts(pl, query) end)
    if not okParts then
      if not rpc.qaSweepLastErr then rpc.qaSweepLastErr = "GetTargetParts: " .. tostring(r1) end
      return
    end
    local parts = (type(r2) == "table" and r2) or (type(r1) == "table" and r1) or nil
    if type(parts) ~= "table" then return end

    local seen = {}
    for i = 1, #parts do
      local part = parts[i]
      local okComp, comp = pcall(function() return TS_TargetPartInfo.GetComponent(part) end)
      if (not okComp or not comp) and part then okComp, comp = pcall(function() return part:GetComponent() end) end
      local okEnt, go = false, nil
      if okComp and comp then
        okEnt, go = pcall(function() return comp:GetEntity() end)
      end
      local entKey = (okEnt and go) and entityIdKey(go) or nil
      if entKey and not seen[entKey] then
        seen[entKey] = true
        local isVeh = false
        pcall(function() isVeh = go:IsA("vehicleBaseObject") or go:IsA("VehicleObject") end)
        if isVeh then
          if not isProtectedQaVehicle(go, entKey, mountedKey, pss) then
            local vehID = go:GetEntityID()
            local occList, occSeen = {}, {}
            pcall(function()
              local _, p1, p2 = pcall(function() return VehicleComponent.GetAllPassengers(vehID, true) end)
              local plist = (type(p2) == "table" and p2) or (type(p1) == "table" and p1) or nil
              if plist then
                for j = 1, #plist do
                  local o = plist[j]
                  local okk = entityIdKey(o)
                  if o and okk and not occSeen[okk] then occSeen[okk] = true; table.insert(occList, o) end
                end
              end
            end)
            pcall(function()
              local drv = VehicleComponent.GetDriverMounted(vehID)
              local dk = entityIdKey(drv)
              if drv and dk and not occSeen[dk] then occSeen[dk] = true; table.insert(occList, drv) end
            end)

            local safeToClear = true
            for j = 1, #occList do
              local occ = occList[j]
              local isNpc = false
              pcall(function() isNpc = occ:IsA("NPCPuppet") end)
              if (not isNpc) or isProtectedQaNpc(occ, entityIdKey(occ), pss) then
                safeToClear = false
                break
              end
            end
            if safeToClear then
              pcall(function() go:ForceBrakesUntilStoppedOrFor(5.0); go:TurnEngineOn(false) end)
              for j = 1, #occList do
                local occ = occList[j]
                pcall(function()
                  if ws then ws:UnmountFromVehicle(go, occ, true); ws:StopNpcInWorkspot(occ) end
                  if mf then
                    local info = mf:GetMountingInfoSingleWithObjects(occ)
                    if info and IMountingFacility.InfoIsComplete(info) then
                      local ureq = UnmountingRequest.new()
                      ureq.lowLevelMountingInfo = info
                      local md = MountEventData.new()
                      md.isInstant = true; md.ignoreHLS = true
                      ureq.mountData = md
                      mf:Unmount(ureq)
                    end
                  end
                  EntityGameInterface.Destroy(occ:GetEntity())
                end)
              end
              local okDest, destErr = pcall(function() EntityGameInterface.Destroy(go:GetEntity()) end)
              if okDest then
                rpc.qaClearedVehicles = (rpc.qaClearedVehicles or 0) + 1
              elseif not rpc.qaSweepLastErr then
                rpc.qaSweepLastErr = "DestroyVeh: " .. tostring(destErr)
              end
            end
          end
        else
          local isNpc = false
          pcall(function() isNpc = go:IsA("NPCPuppet") end)
          if isNpc and not isProtectedQaNpc(go, entKey, pss) then
            local mounted = false
            pcall(function() mounted = (VehicleComponent.IsMountedToVehicle(go) == true) end)
            if not mounted then
              local okDest, destErr = pcall(function() EntityGameInterface.Destroy(go:GetEntity()) end)
              if okDest then
                rpc.qaClearedPeds = (rpc.qaClearedPeds or 0) + 1
              elseif not rpc.qaSweepLastErr then
                rpc.qaSweepLastErr = "DestroyPed: " .. tostring(destErr)
              end
            end
          end
        end
      end
    end
  end)
  if not okSweep then rpc.qaSweepLastErr = tostring(sweepErr) end
end

local function setTrafficSuppressedInternal(suppress)
  local rpc = Edgerunners2078Dev.rpc
  local want = (suppress == true)
  local wasActive = (rpc.qaTrafficSuppressed == true)
  rpc.qaTrafficSuppressed = want
  rpc.qaTrafficSweepAccum = 0.0
  rpc.qaLastSweepPos = nil
  if want then
    rpc.qaTrafficWasSuppressed = true
    pcall(function()
      local pl, gms = Game.GetPlayer(), Game.GetGodModeSystem()
      if pl and gms then gms:AddGodMode(pl:GetEntityID(), gameGodModeType.Invulnerable, CName.new("cb2078_qa_suppress")) end
    end)
    if not isPreGameNow() then
      clearQaWantedHeatIfActive(false)
      if not rpc.qaPreventionDisabled then setQaPreventionHold(true) end
      pcall(function()
        local p = Game.GetScriptableSystemsContainer():Get(CName.new("PreventionSystem"))
        if p then
          local r = TogglePreventionCrowdSpawns.new()
          r.toggle = false
          p:QueueRequest(r)
        end
      end)
    end
    if (not wasActive) and GameOptions and GameOptions.Get and GameOptions.SetBool then
      rpc.qaSavedGameOptions = {}
      for _, cand in ipairs(QA_GAMEOPTION_CANDIDATES) do
        pcall(function()
          local raw = GameOptions.Get(cand.grp, cand.opt)
          if raw == "true" or raw == "false" then
            table.insert(rpc.qaSavedGameOptions, { grp = cand.grp, opt = cand.opt, orig = (raw == "true") })
            table.insert(rpc.qaLastGameOptionsApplied, cand.grp .. "/" .. cand.opt .. ":" .. raw .. "->" .. tostring(cand.suppressVal))
            GameOptions.SetBool(cand.grp, cand.opt, cand.suppressVal)
          end
        end)
      end
    end
    sweepQaAmbientTrafficAndCrowds()
  elseif wasActive or rpc.qaPreventionDisabled then
    if wasActive then
      pcall(function()
        local pl, gms = Game.GetPlayer(), Game.GetGodModeSystem()
        if pl and gms then gms:RemoveGodMode(pl:GetEntityID(), gameGodModeType.Invulnerable, CName.new("cb2078_qa_suppress")) end
      end)
    end
    if not isPreGameNow() then
      clearQaWantedHeatIfActive(false)
      if rpc.qaPreventionDisabled then setQaPreventionHold(false) end
      if wasActive then
        pcall(function()
          local p = Game.GetScriptableSystemsContainer():Get(CName.new("PreventionSystem"))
          if p then
            local r = TogglePreventionCrowdSpawns.new()
            r.toggle = true
            p:QueueRequest(r)
          end
        end)
      end
    end
    rpc.qaPreventionDisabled = false
    if GameOptions and GameOptions.SetBool and type(rpc.qaSavedGameOptions) == "table" then
      for _, saved in ipairs(rpc.qaSavedGameOptions) do
        pcall(GameOptions.SetBool, saved.grp, saved.opt, saved.orig)
      end
    end
    rpc.qaSavedGameOptions = {}
  end
  return true
end

local function closePhoneContactsQuietly()
  local rpc = Edgerunners2078Dev.rpc
  pcall(function()
    if rpc.smsPopupCtrl then
      rpc.smsPopupCtrl:QueueEvent(RequestSmsMessagerCloseEvent.new())
      rpc.smsPopupCtrl:QueueEvent(CloseSmsMessengerEvent.new())
      rpc.smsPopupCtrl:QueueBroadcastEvent(CloseSmsMessengerEvent.new())
      pcall(function() rpc.smsPopupCtrl:ClosePopup() end)
    end
  end)
  pcall(function()
    if rpc.hudPhoneCtrl then
      rpc.hudPhoneCtrl:QueueEvent(CloseSmsMessengerEvent.new())
      rpc.hudPhoneCtrl:QueueBroadcastEvent(CloseSmsMessengerEvent.new())
      rpc.hudPhoneCtrl:CloseContactList()
    end
  end)
  pcall(function()
    local uiSys = Game.GetUISystem()
    if uiSys then
      uiSys:QueueEvent(RequestSmsMessagerCloseEvent.new())
      uiSys:QueueEvent(CloseSmsMessengerEvent.new())
    end
  end)
  pcall(function()
    local bbSys = Game.GetBlackboardSystem()
    local defs = Game.GetAllBlackboardDefs()
    if bbSys and defs and defs.UI_ComDevice then
      local bb = bbSys:Get(defs.UI_ComDevice)
      if bb then
        bb:SetBool(defs.UI_ComDevice.ContactsActive, false, true)
        bb:SetBool(defs.UI_ComDevice.isDisplayingMessage, false, true)
      end
    end
  end)
end

local function cleanupActiveTaskState()
  local rpc = Edgerunners2078Dev.rpc
  if rpc.hudForcedHidden then
    pcall(setHudHiddenInternal, false)
  else
    local sys = getSystems()
    if sys.feedback then
      pcall(function()
        if sys.feedback:IsHudForceHidden() then
          sys.feedback:SetForceHiddenForCapture(false)
        end
      end)
    end
  end
  if rpc.fppCameraDirty then
    pcall(resetFppCameraInternal)
  end
  if rpc.phoneOpenedByTask then
    rpc.phoneOpenedByTask = false
    closePhoneContactsQuietly()
  end
  if rpc.qaTrafficSuppressed or rpc.qaPreventionDisabled or (#(rpc.qaSavedGameOptions or {}) > 0) then
    pcall(setTrafficSuppressedInternal, false)
  end
  rpc.qaProtectedEntities = {}
  rpc.qaLastSweepPos = nil
end

-- ---------------------------------------------------------------------------
-- Save Resolution & Dispatch
-- ---------------------------------------------------------------------------

local function resolveSaveTarget(targetName)
  local rpc = Edgerunners2078Dev.rpc
  for idx, name in ipairs(rpc.savesList) do
    if name == targetName then
      local zeroIdx = idx - 1
      local meta = rpc.saveMetaByName[name] or rpc.saveMetaByIndex[zeroIdx]
      local isModded = (meta and meta.isModded == true) or false
      return zeroIdx, isModded, name
    end
  end
  return nil, false, ""
end

local function dispatchLoadSaveIndex(zeroIdx, isModded)
  local h = getLiveRequestsHandler()
  if not h then return false, "no_handler" end
  if isModded then
    local ok = pcall(function() h:LoadModdedSave(zeroIdx) end)
    if ok then return true, "LoadModdedSave" end
  end
  local ok2 = pcall(function() h:LoadSavedGame(zeroIdx) end)
  if ok2 then return true, "LoadSavedGame" end
  local ok3 = pcall(function() h:LoadSaveInGame(zeroIdx) end)
  if ok3 then return true, "LoadSaveInGame" end
  return false, "dispatch_failed"
end

-- ---------------------------------------------------------------------------
-- Async Task Runner + Screenshot & Extended Hardware Input Handshakes
-- ---------------------------------------------------------------------------

local function addCheck(ctx, name, ok, detail)
  table.insert(ctx.checks, {
    name = tostring(name),
    ok = (ok == true),
    detail = tostring(detail or "")
  })
end

local function finishActiveTask(ok, errMsg)
  local task = Edgerunners2078Dev.rpc.activeTask
  if not task then return end
  Edgerunners2078Dev.rpc.activeTask = nil
  pcall(cleanupActiveTaskState)
  local allChecksOk = true
  for _, c in ipairs(task.ctx.checks) do
    if not c.ok then
      allChecksOk = false
      break
    end
  end
  local finalOk = (ok == true) and allChecksOk
  writeJsonAtomic(Edgerunners2078Dev.rpc.resultFile, {
    id = task.id,
    ok = finalOk,
    scenario = task.name,
    durationSec = task.elapsedTotal,
    checks = task.ctx.checks,
    metrics = task.ctx.metrics,
    snapshot = buildSnapshot(),
    error = errMsg
  })
end

local function startAsyncTask(id, name, steps)
  Edgerunners2078Dev.rpc.activeTask = {
    id = id,
    name = name,
    steps = steps,
    stepIdx = 1,
    stepElapsed = 0.0,
    elapsedTotal = 0.0,
    ctx = {
      id = id,
      scenario = name,
      checks = {},
      metrics = {},
      data = {}
    }
  }
end

local function teleportPlayer(x, y, z, yaw, indoor)
  local rpc = Edgerunners2078Dev.rpc
  local sys = getSystems()
  if not sys.cast then return false end
  rpc.simAdvancingTicks = 0
  rpc.lastSimStamp = -1.0
  rpc.lastTeleportAt = os.clock()
  sys.cast:TeleportPlayerTo(x, y, z, yaw, indoor == true)
  return true
end

local function waitDelayStep(label, sec)
  local waitSec = tonumber(sec) or 1.0
  return {
    name = tostring(label or "wait_delay"),
    timeout = waitSec + 5.0,
    abortOnTimeout = false,
    run = function(_, elapsed)
      if elapsed >= waitSec then return "done" end
      return "wait", "waiting_delay"
    end
  }
end

local function waitGameplayReadyStep(label, minSec)
  local settleMin = tonumber(minSec) or 0.5
  return {
    name = tostring(label or "wait_gameplay_ready"),
    timeout = 25.0,
    abortOnTimeout = true,
    run = function(_, elapsed)
      if elapsed < settleMin then
        return "wait", "waiting_min_settle"
      end
      local sys = getSystems()
      local tpSettling = (sys.cast and sys.cast:IsTeleportSettling() == true) or false
      if isGameplayFullyReady() and (not tpSettling) then
        return "done"
      end
      return "wait", "waiting_gameplay_ready"
    end
  }
end

local function makeScreenshotStep(phase, opts)
  local requireCapture = (opts == true) or (type(opts) == "table" and opts.requireCapture == true)
  return {
    name = "screenshot_" .. tostring(phase),
    timeout = 28.0,
    abortOnTimeout = requireCapture,
    run = function(ctx, elapsed)
      if ctx.data._ssRetryNotBefore ~= nil and elapsed < ctx.data._ssRetryNotBefore then
        return "wait", "waiting_retry_settle"
      end
      if not ctx.data._ssSent then
        local rpc = Edgerunners2078Dev.rpc
        local sys = getSystems()
        local settling = (sys.cast and sys.cast:IsTeleportSettling() == true) or false
        local readyNow = isGameplayFullyReady() and (not rpc.inLoadingScreen) and (not settling) and (rpc.simAdvancingTicks >= 10)
        if not readyNow then
          ctx.data._ssStableSince = nil
          return "wait", "waiting_stable_render"
        end
        if ctx.data._ssStableSince == nil then
          ctx.data._ssStableSince = elapsed
          return "wait", "stabilizing_render"
        end
        if (elapsed - ctx.data._ssStableSince) < 1.2 then
          return "wait", "stabilizing_render"
        end
        ctx.data._ssSent = true
        os.remove(rpc.ssAckFile)
        writeJsonAtomic(rpc.ssReqFile, {
          id = ctx.id,
          scenario = ctx.scenario,
          phase = tostring(phase)
        })
        return "wait", "waiting_screenshot_ack"
      end
      local ack = consumeJsonFile(Edgerunners2078Dev.rpc.ssAckFile)
      if ack and tostring(ack.id) == tostring(ctx.id) then
        ctx.data._ssSent = nil
        ctx.data._ssStableSince = nil
        local retries = ctx.data._ssRetries or 0
        if ack.ok ~= true and retries < 2 then
          ctx.data._ssRetries = retries + 1
          ctx.data._ssRetryNotBefore = elapsed + 2.0
          return "wait", "retrying_near_black_screenshot_" .. tostring(ctx.data._ssRetries)
        end
        ctx.data._ssRetries = nil
        ctx.data._ssRetryNotBefore = nil
        addCheck(ctx, "screenshot_" .. tostring(phase), ack.ok == true, tostring(ack.detail or "captured"))
        if requireCapture and ack.ok ~= true then
          return "fail", "Required screenshot failed: " .. tostring(phase) .. " (" .. tostring(ack.detail or "") .. ")"
        end
        return "done"
      end
      return "wait", "waiting_screenshot_ack"
    end
  }
end

local function sendInputRequestPoll(ctx, payload, stateKey)
  local rpc = Edgerunners2078Dev.rpc
  local st = ctx.data[stateKey]
  if not st then
    st = { phase = "idle", reqId = "" }
    ctx.data[stateKey] = st
  end
  if st.phase == "idle" then
    rpc.inputSeq = rpc.inputSeq + 1
    st.reqId = tostring(ctx.id) .. "_in_" .. tostring(rpc.inputSeq)
    st.phase = "waiting"
    payload.id = st.reqId
    os.remove(rpc.inputAckFile)
    writeJsonAtomic(rpc.inputReqFile, payload)
    return false, false, "waiting_input_ack"
  end
  local ack = consumeJsonFile(rpc.inputAckFile)
  if ack and tostring(ack.id) == st.reqId then
    st.phase = "idle"
    st.reqId = ""
    return true, (ack.ok == true), tostring(ack.detail or "")
  end
  return false, false, "waiting_input_ack"
end

local function sendHardwareKeyStep(ctx, keyName, count, stateKey)
  return sendInputRequestPoll(ctx, {
    key = tostring(keyName),
    count = tonumber(count) or 1
  }, stateKey)
end

local function requestKeyHold(ctx, keyName, holdMs, stateKey)
  return sendInputRequestPoll(ctx, {
    key = tostring(keyName),
    holdMs = math.max(40, math.floor(tonumber(holdMs) or 300))
  }, stateKey)
end

local function requestChord(ctx, keysList, holdMs, staggerMs, stateKey)
  local list = type(keysList) == "table" and keysList or {}
  return sendInputRequestPoll(ctx, {
    key = table.concat(list, "+"),
    keys = list,
    holdMs = math.max(40, math.floor(tonumber(holdMs) or 300)),
    staggerMs = math.max(0, math.floor(tonumber(staggerMs) or 0))
  }, stateKey)
end

local function requestMouse(ctx, mouseSpec, stateKey)
  local sp = type(mouseSpec) == "table" and mouseSpec or {}
  local dx = math.floor(tonumber(sp.dx) or 0)
  local dy = math.floor(tonumber(sp.dy) or 0)
  local steps = math.max(1, math.floor(tonumber(sp.steps) or 1))
  local btn = tostring(sp.button or "")
  local holdMs = math.max(0, math.floor(tonumber(sp.holdMs) or 0))
  local clicks = math.max(1, math.min(8, math.floor(tonumber(sp.clicks) or 1)))
  return sendInputRequestPoll(ctx, {
    key = "MOUSE_" .. btn,
    dx = dx,
    dy = dy,
    steps = steps,
    button = btn,
    holdMs = holdMs,
    clicks = clicks
  }, stateKey)
end

local function makeKeyHoldStep(label, keyName, holdMs, opts)
  local reqAck = not (type(opts) == "table" and opts.requireAck == false)
  local holdNum = math.max(40, math.floor(tonumber(holdMs) or 300))
  local stKey = "_kh_" .. tostring(label or keyName)
  return {
    name = tostring(label or ("key_hold_" .. tostring(keyName))),
    timeout = 12.0 + (holdNum / 1000.0),
    abortOnTimeout = reqAck,
    run = function(ctx)
      local done, okSend, det = requestKeyHold(ctx, keyName, holdNum, stKey)
      if not done then return "wait", "holding_" .. tostring(keyName) end
      if reqAck and not okSend then return "fail", "key_hold_failed:" .. tostring(det) end
      return "done"
    end
  }
end

local function makeChordStep(label, keysList, holdMs, opts)
  local reqAck = not (type(opts) == "table" and opts.requireAck == false)
  local staggerNum = (type(opts) == "table" and tonumber(opts.staggerMs)) or 0
  local holdNum = math.max(40, math.floor(tonumber(holdMs) or 300))
  local stKey = "_ch_" .. tostring(label or "chord")
  return {
    name = tostring(label or "chord_hold"),
    timeout = 14.0 + (holdNum / 1000.0),
    abortOnTimeout = reqAck,
    run = function(ctx)
      local done, okSend, det = requestChord(ctx, keysList, holdNum, staggerNum, stKey)
      if not done then return "wait", "holding_chord" end
      if reqAck and not okSend then return "fail", "chord_failed:" .. tostring(det) end
      return "done"
    end
  }
end

local function makeMouseStep(label, mouseSpec, opts)
  local reqAck = not (type(opts) == "table" and opts.requireAck == false)
  local holdNum = (type(mouseSpec) == "table" and tonumber(mouseSpec.holdMs)) or 0
  local stKey = "_ms_" .. tostring(label or "mouse")
  return {
    name = tostring(label or "mouse_action"),
    timeout = 12.0 + (holdNum / 1000.0),
    abortOnTimeout = reqAck,
    run = function(ctx)
      local done, okSend, det = requestMouse(ctx, mouseSpec, stKey)
      if not done then return "wait", "sending_mouse" end
      if reqAck and not okSend then return "fail", "mouse_failed:" .. tostring(det) end
      return "done"
    end
  }
end

-- ---------------------------------------------------------------------------
-- Dialog Blackboard, Real Phone SMS UI, Real Weapon Combat & Physical Doorway Helpers
-- ---------------------------------------------------------------------------

local function getDialogBlackboardState()
  local ok, res = pcall(function()
    local bbSys = Game.GetBlackboardSystem()
    if not bbSys then return { activeHubId = -1, selectedIndex = -1, hubCount = 0 } end
    local defs = Game.GetAllBlackboardDefs()
    if not defs or not defs.UIInteractions then return { activeHubId = -1, selectedIndex = -1, hubCount = 0 } end
    local bb = bbSys:Get(defs.UIInteractions)
    if not bb then return { activeHubId = -1, selectedIndex = -1, hubCount = 0 } end
    local activeId = tonumber(bb:GetInt(defs.UIInteractions.ActiveChoiceHubID)) or -1
    local selIdx = tonumber(bb:GetInt(defs.UIInteractions.SelectedIndex)) or -1
    local hubs = bb:GetVariant(defs.UIInteractions.DialogChoiceHubs)
    local hubCount = 0
    if hubs and hubs.choiceHubs then
      hubCount = #hubs.choiceHubs
    end
    return { activeHubId = activeId, selectedIndex = selIdx, hubCount = hubCount }
  end)
  if ok and res then return res end
  return { activeHubId = -1, selectedIndex = -1, hubCount = 0 }
end

local function confirmDialogViaInput(ctx, expectedHubId, targetIndex, label)
  local sys = getSystems()
  local key = "_dlg_" .. tostring(label)
  local st = ctx.data[key]
  if not st then
    st = { phase = "wait_hub", phaseAt = os.clock(), retries = 0, foreignSince = nil, unstickSteps = 0 }
    ctx.data[key] = st
  end

  if st.phase == "wait_hub" then
    local curId = sys.encounter and tonumber(sys.encounter:GetActiveDialogHubId()) or 0
    if curId ~= expectedHubId then
      local pendId = sys.encounter and tonumber(sys.encounter:GetPendingDialogHubId()) or 0
      local bb = getDialogBlackboardState()
      local isForeignHub = (bb.activeHubId > 0 and (bb.activeHubId < 207801 or bb.activeHubId > 207899))
      if pendId == expectedHubId and isForeignHub then
        local now = os.clock()
        if not st.foreignSince then
          st.foreignSince = now
        elseif (now - st.foreignSince) >= 1.5 and (st.unstickSteps or 0) < 3 then
          st.unstickSteps = (st.unstickSteps or 0) + 1
          st.foreignSince = now
          local pl = Game.GetPlayer()
          local pos = pl and pl:GetWorldPosition() or nil
          if pos then
            local ang = (st.unstickSteps - 1) * 1.5708
            local nx = pos.x + math.cos(ang) * 1.8
            local ny = pos.y + math.sin(ang) * 1.8
            local yaw = 0.0
            pcall(function() yaw = pl:GetWorldYaw() end)
            teleportPlayer(nx, ny, pos.z, yaw, true)
            return "wait", string.format("unsticking_foreign_hub_%d_step_%d", bb.activeHubId, st.unstickSteps)
          end
        end
      else
        st.foreignSince = nil
      end
      return "wait", string.format("waiting_hub_%d_got_%d_pend_%d_bb_%d_cnt_%d", expectedHubId, curId, pendId, bb.activeHubId, bb.hubCount)
    end
    st.foreignSince = nil
    st.phaseAt = os.clock()
    if (tonumber(targetIndex) or 0) > 0 then
      st.phase = "scroll_down"
    else
      st.phase = "press_f"
    end
    return "wait", "hub_ready_" .. tostring(expectedHubId)
  end

  if st.phase == "scroll_down" then
    local done, okSend, det = sendHardwareKeyStep(ctx, "down", targetIndex, key .. "_down")
    if not done then
      return "wait", "sending_down_" .. tostring(targetIndex)
    end
    if not okSend then
      ctx.data[key] = nil
      return "fail", "send_down_failed:" .. tostring(det)
    end
    st.phase = "wait_selected"
    st.phaseAt = os.clock()
    return "wait", "waiting_selected_index"
  end

  if st.phase == "wait_selected" then
    local bb = getDialogBlackboardState()
    local encIdx = sys.encounter and tonumber(sys.encounter:GetActiveDialogSelectedIndex()) or -1
    if bb.selectedIndex == targetIndex or encIdx == targetIndex then
      st.phase = "press_f"
      st.phaseAt = os.clock()
      return "wait", "index_selected_" .. tostring(targetIndex)
    end
    if (os.clock() - st.phaseAt) >= 2.0 and st.retries < 1 then
      st.retries = st.retries + 1
      st.phase = "scroll_down"
      return "wait", "retrying_scroll_down"
    end
    return "wait", string.format("waiting_idx_%d_bb=%d_enc=%d", targetIndex, bb.selectedIndex, encIdx)
  end

  if st.phase == "press_f" then
    local done, okSend, det
    if (st.retries or 0) > 0 then
      done, okSend, det = requestKeyHold(ctx, "f", 90, key .. "_apply")
    else
      done, okSend, det = sendHardwareKeyStep(ctx, "f", 1, key .. "_apply")
    end
    if not done then
      return "wait", "sending_f_apply"
    end
    if not okSend then
      if (st.retries or 0) < 6 then
        st.retries = (st.retries or 0) + 1
        pcall(setHudHiddenInternal, false)
        st.phase = "wait_clear"
        st.phaseAt = os.clock()
        return "wait", "retrying_f_after_focus_blip:" .. tostring(det)
      end
      ctx.data[key] = nil
      return "fail", "send_f_failed:" .. tostring(det)
    end
    st.phase = "wait_clear"
    st.phaseAt = os.clock()
    return "wait", "waiting_hub_dispatch"
  end

  if st.phase == "wait_clear" then
    local curId = sys.encounter and tonumber(sys.encounter:GetActiveDialogHubId()) or 0
    if curId ~= expectedHubId then
      addCheck(ctx, label, true, string.format("hub=%d idx=%d via_SendInput", expectedHubId, targetIndex))
      ctx.data[key] = nil
      return "done"
    end
    if (os.clock() - st.phaseAt) >= 2.0 and st.retries < 6 then
      st.retries = st.retries + 1
      pcall(setHudHiddenInternal, false)
      st.phase = "press_f"
      return "wait", string.format("retrying_f_apply_%d", st.retries)
    end
    return "wait", "waiting_hub_clear_" .. tostring(expectedHubId)
  end

  return "wait", "dialog_input_unknown"
end

local function checkJournalEntryState(path, entryType, expectedState)
  local ok, matched, detail = pcall(function()
    local jm = Game.GetJournalManager()
    if not jm then return false, "no_jm" end
    local entry = jm:GetEntryByString(path, entryType)
    if not entry then return false, "not_found:" .. tostring(path) end
    local st = tostring(jm:GetEntryState(entry))
    if expectedState == nil or expectedState == "" then
      return true, st
    end
    local isMatch = (string.find(st, expectedState, 1, true) ~= nil)
    return isMatch, st
  end)
  if ok then return matched, detail end
  return false, "err:" .. tostring(matched)
end

-- Real MessengerDialogViewController.ActivateReply phone SMS selection helper.
-- Opens the live phone SMS UI via OpenSmsMessengerEvent, calls ShowThread(convEntry, true)
-- + SetFocus(true) once, reads active reply indices via public JournalManager:GetMessagesAndChoices,
-- navigates deterministically from index 0 via NavigateReplyOptions(false), and invokes
-- ActivateSelectedReplyOption() -> ActivateReply(target) (triggering @wrapMethod in DialogHub.reds).
local function findReplyIndexViaJournal(jm, convEntry, replyId)
  local ok, foundIdx, count = pcall(function()
    if not jm or not convEntry then return -1, 0 end
    local r1, r2, r3 = jm:GetMessagesAndChoices(convEntry)
    local replies = (type(r3) == "table" and r3) or (type(r2) == "table" and r2)
    if type(replies) ~= "table" then return -1, 0 end
    local cnt = #replies
    for i = 1, cnt do
      local ent = replies[i]
      if ent then
        local eid = tostring(ent:GetId() or "")
        if eid == replyId then
          return (i - 1), cnt
        end
      end
    end
    return -1, cnt
  end)
  if ok then return foundIdx, count end
  return -1, 0
end

local function makeSmsReplyViaUiStep(label, replyId, msgPath, opts)
  local o = type(opts) == "table" and opts or {}
  local contactPath = tostring(o.contactPath or "contacts/edgerunners2078_lucy")
  local convPath = tostring(o.convPath or (string.match(tostring(msgPath), "^(.*)/[^/]+$") or "contacts/edgerunners2078_lucy/conv_lucy_step1"))
  local choicePath = tostring(o.choicePath or "")
  local stepTimeout = tonumber(o.timeout) or 28.0
  local stKey = "_smsui_" .. tostring(label)

  return {
    name = tostring(label),
    timeout = stepTimeout,
    abortOnTimeout = true,
    run = function(ctx, elapsed)
      local rpc = Edgerunners2078Dev.rpc
      local st = ctx.data[stKey]
      if not st then
        st = { phase = "open_phone", phaseAt = elapsed, showCalled = false, showAt = 0.0, closeEventSent = false, closeSentAt = 0.0, lastEscAt = 0.0, escRetries = 0 }
        ctx.data[stKey] = st
      end

      if st.phase == "open_phone" then
        local msgOk, msgState = checkJournalEntryState(msgPath, "gameJournalPhoneMessage", "Active")
        if not msgOk then
          return "wait", string.format("waiting_sms_active:%s(%s)", tostring(msgPath), tostring(msgState))
        end
        if choicePath ~= "" then
          local cOk, cState = checkJournalEntryState(choicePath, "gameJournalPhoneChoiceEntry", "Active")
          if not cOk then
            ctx.data[stKey] = nil
            return "fail", string.format("sms_choice_not_active:%s(%s)", choicePath, tostring(cState))
          end
        end
        local okOpen, openErr = pcall(function()
          local jm = Game.GetJournalManager()
          if not jm then error("no_jm") end
          local convEntry = jm:GetEntryByString(convPath, "gameJournalPhoneConversation")
          local targetEntry = convEntry or jm:GetEntryByString(contactPath, "gameJournalContact")
          if not targetEntry then error("conv_and_contact_entry_nil") end
          rpc.messengerDialogCtrl = nil
          rpc.smsPopupCtrl = nil
          rpc.phoneOpenedByTask = true
          local evt = OpenSmsMessengerEvent.new()
          local data = JournalNotificationData.new()
          data.journalEntry = targetEntry
          data.mode = JournalNotificationMode.HUD
          data.openedFromPhone = false
          data.type = MessengerContactType.MultiThread
          evt.m_data = data
          local dispatched = false
          if rpc.hudPhoneCtrl then
            pcall(function() rpc.hudPhoneCtrl:QueueEvent(evt); dispatched = true end)
          end
          if not dispatched then
            local uiSys = Game.GetUISystem()
            if uiSys then
              pcall(function() uiSys:QueueEvent(evt); dispatched = true end)
            end
          end
          if not dispatched then
            local phoneSys = Game.GetScriptableSystemsContainer():Get(CName.new("PhoneSystem"))
            if not phoneSys then error("no_ui_or_phone_sys") end
            local req = UsePhoneRequest.new()
            req.MessageToOpen = targetEntry
            phoneSys:QueueRequest(req)
          end
        end)
        if not okOpen then
          ctx.data[stKey] = nil
          return "fail", "open_phone_failed:" .. tostring(openErr)
        end
        st.phase = "wait_ctrl"
        st.phaseAt = elapsed
        return "wait", "opening_phone_sms_ui"
      end

      if st.phase == "wait_ctrl" then
        local ctrl = rpc.messengerDialogCtrl
        if not ctrl and rpc.smsPopupCtrl then
          pcall(function() ctrl = rpc.smsPopupCtrl.m_dialogViewController end)
          if ctrl then rpc.messengerDialogCtrl = ctrl end
        end
        if not ctrl then
          if (elapsed - st.phaseAt) >= 2.5 and not st.reopened then
            st.reopened = true
            pcall(function()
              local jm = Game.GetJournalManager()
              local convEntry = jm and jm:GetEntryByString(convPath, "gameJournalPhoneConversation") or nil
              local phoneSys = Game.GetScriptableSystemsContainer():Get(CName.new("PhoneSystem"))
              if convEntry and phoneSys then
                local req = UsePhoneRequest.new()
                req.MessageToOpen = convEntry
                phoneSys:QueueRequest(req)
              end
            end)
          end
          return "wait", "waiting_messenger_dialog_ctrl"
        end

        local jm = Game.GetJournalManager()
        local convEntry = jm and jm:GetEntryByString(convPath, "gameJournalPhoneConversation") or nil
        if not convEntry then
          return "wait", "waiting_conv_entry"
        end

        if not st.showCalled then
          st.showCalled = true
          st.showAt = elapsed
          pcall(function()
            ctrl:ShowThread(convEntry, true)
            ctrl:SetFocus(true)
          end)
          return "wait", "loading_lucy_thread"
        end

        if (elapsed - st.showAt) < 0.25 then
          return "wait", "settling_thread_choices"
        end

        local hasRep = false
        pcall(function() hasRep = (ctrl:HasReplyOptions() == true) end)
        local idx, sz = findReplyIndexViaJournal(jm, convEntry, replyId)
        if (not hasRep) or idx < 0 then
          return "wait", string.format("waiting_reply_%s_idx=%d_choices=%d_hasRep=%s", tostring(replyId), idx, sz, tostring(hasRep))
        end

        local okAct, actErr = pcall(function()
          for _ = 1, idx do
            ctrl:NavigateReplyOptions(false)
          end
          ctrl:ActivateSelectedReplyOption()
        end)
        if not okAct then
          ctx.data[stKey] = nil
          return "fail", "activate_reply_failed:" .. tostring(actErr)
        end
        st.activatedIdx = idx
        st.choiceCount = sz
        st.phase = "close_phone"
        st.phaseAt = elapsed
        return "wait", "sms_reply_activated_closing_phone"
      end

      if st.phase == "close_phone" then
        if (elapsed - st.phaseAt) < 0.35 then
          return "wait", "settling_sms_activate"
        end
        if not st.closeEventSent then
          st.closeEventSent = true
          st.closeSentAt = elapsed
          closePhoneContactsQuietly()
          return "wait", "sent_close_sms_event"
        end
        if rpc.smsPopupCtrl == nil and (not isInMenuNow()) then
          rpc.phoneOpenedByTask = false
          addCheck(ctx, label, true, string.format("MessengerDialogViewController.ActivateReply reply=%s idx=%d/%d",
            tostring(replyId), tonumber(st.activatedIdx) or -1, tonumber(st.choiceCount) or 0))
          ctx.data[stKey] = nil
          return "done"
        end
        local waitRef = (st.escRetries > 0) and st.lastEscAt or st.closeSentAt
        if (elapsed - waitRef) < 0.65 then
          return "wait", "waiting_phone_popup_uninitialize"
        end
        if st.escRetries >= 5 then
          rpc.phoneOpenedByTask = false
          ctx.data[stKey] = nil
          return "fail", string.format("phone_popup_failed_to_close:popup=%s menu=%s",
            tostring(rpc.smsPopupCtrl ~= nil), tostring(isInMenuNow()))
        end
        if isInMenuNow() then
          local done, _, _ = sendHardwareKeyStep(ctx, "escape", 1, stKey .. "_esc")
          if not done then return "wait", "closing_menu_via_escape" end
          st.escRetries = st.escRetries + 1
          st.lastEscAt = elapsed
          return "wait", "verifying_menu_closed_" .. tostring(st.escRetries)
        end
        closePhoneContactsQuietly()
        st.escRetries = st.escRetries + 1
        st.lastEscAt = elapsed
        return "wait", "retrying_close_sms_event_" .. tostring(st.escRetries)
      end

      return "wait", "sms_ui_unknown"
    end
  }
end

local function triggerSmsReply(replyId, msgPath, choicePath)
  local sys = getSystems()
  local msgOk, msgState = checkJournalEntryState(msgPath, "gameJournalPhoneMessage", "Active")
  local choiceOk = true
  local choiceState = "not_checked"
  if choicePath and choicePath ~= "" then
    choiceOk, choiceState = checkJournalEntryState(choicePath, "gameJournalPhoneChoiceEntry", "")
  end
  if not msgOk then
    return false, string.format("sms_msg_not_active:%s(%s)", tostring(msgPath), tostring(msgState))
  end
  if not choiceOk then
    return false, string.format("sms_choice_missing:%s(%s)", tostring(choicePath), tostring(choiceState))
  end
  if not sys.encounter then
    return false, "no_encounter_sys"
  end
  sys.encounter:OnLucySmsReplySelected(tostring(replyId))
  return true, string.format("msg=%s choice=%s reply=%s", tostring(msgState), tostring(choiceState), tostring(replyId))
end

-- ---------------------------------------------------------------------------
-- Real Player Firearm Equip / Aim / Fire Combat Helper (Zero npc:Kill)
-- ---------------------------------------------------------------------------

local function getPlayerHandgunAmmoCount()
  local ok, qty = pcall(function()
    local pl = Game.GetPlayer()
    local ts = Game.GetTransactionSystem()
    if not pl or not ts then return 0 end
    local total = 0
    for _, tdb in ipairs({ "Ammo.HandgunAmmo", "Ammo.RifleAmmo", "Ammo.ShotgunAmmo", "Ammo.SniperRifleAmmo" }) do
      local q = tonumber(ts:GetItemQuantity(pl, ItemID.FromTDBID(TweakDBID.new(tdb)))) or 0
      total = total + q
    end
    return total
  end)
  if ok then return qty end
  return 0
end

local function ensurePlayerFirearmEquipped()
  local ok, slotIdx, wName, ammoCount = pcall(function()
    local pl = Game.GetPlayer()
    if not pl then error("no_player") end
    local eqData = EquipmentSystem.GetData(pl)
    local ts = Game.GetTransactionSystem()
    if not eqData or not ts then error("no_eq_or_ts") end

    -- Ensure ample ammo across all standard ranged ammo pools
    for _, tdb in ipairs({ "Ammo.HandgunAmmo", "Ammo.RifleAmmo", "Ammo.ShotgunAmmo", "Ammo.SniperRifleAmmo" }) do
      local aId = ItemID.FromTDBID(TweakDBID.new(tdb))
      local q = tonumber(ts:GetItemQuantity(pl, aId)) or 0
      if q < 300 then
        ts:GiveItem(pl, aId, 400)
      end
    end

    -- Score every equipped or inventory ranged firearm so high-tier player guns beat unscaled Preset_Ajax_Default.
    -- Exclude cyberware and hidden cutscene/dummy prop weapons (e.g. Items.Preset_V_Unity_Cutscene).
    local tagCyb = CName.new("Cyberware")
    local tagHide = CName.new("HideInBackpackUI")
    local tagDummy = CName.new("Dummy")
    local function scoreRangedCandidate(iid, itemData, equippedSlot)
      if not iid or not ItemID.IsValid(iid) then return nil end
      local isRanged = false
      pcall(function() isRanged = WeaponObject.IsRanged(iid) == true end)
      if not isRanged then return nil end
      local tdb = ItemID.GetTDBID(iid)
      local nm = tostring(TDBID.ToStringDEBUG(tdb))
      if string.find(nm, "Cyberware", 1, true) ~= nil or string.find(nm, "Strong_Arms", 1, true) ~= nil
        or string.find(nm, "Mantis", 1, true) ~= nil or string.find(nm, "Monowire", 1, true) ~= nil
        or string.find(nm, "Launcher", 1, true) ~= nil or string.find(nm, "Cutscene", 1, true) ~= nil
        or string.find(nm, "Dummy", 1, true) ~= nil or string.find(nm, "V_Unity", 1, true) ~= nil
        or string.find(nm, "Silverhand_Cutscene", 1, true) ~= nil then
        return nil
      end
      local data = itemData
      if not data then
        pcall(function() data = ts:GetItemData(pl, iid) end)
      end
      if data then
        local badTag = false
        pcall(function()
          badTag = (data:HasTag(tagCyb) == true) or (data:HasTag(tagHide) == true) or (data:HasTag(tagDummy) == true)
        end)
        if badTag then return nil end
      end
      local itemType, primMode = "", ""
      pcall(function()
        local rec = TweakDBInterface.GetWeaponItemRecord(tdb)
        if rec then
          local it = rec:ItemType()
          if it then itemType = tostring(it:Type()) end
          local pm = rec:PrimaryTriggerMode()
          if pm then primMode = tostring(pm:Type()) end
        end
      end)
      if string.find(itemType, "HeavyMachineGun", 1, true) ~= nil or string.find(itemType, "Cyb_", 1, true) ~= nil then
        return nil
      end
      local quality, dps, dmg, pwr = 0.0, 0.0, 0.0, 0.0
      if data then
        pcall(function() quality = tonumber(data:GetStatValueByType(gamedataStatType.Quality)) or 0.0 end)
        pcall(function() dps = tonumber(data:GetStatValueByType(gamedataStatType.EffectiveDPS)) or 0.0 end)
        if dps <= 0.0 then
          pcall(function() dps = tonumber(data:GetStatValueByType(gamedataStatType.DPS)) or 0.0 end)
        end
        pcall(function() dmg = tonumber(data:GetStatValueByType(gamedataStatType.DamagePerHit)) or 0.0 end)
        pcall(function() pwr = tonumber(data:GetStatValueByType(gamedataStatType.PowerLevel)) or 0.0 end)
      end
      local score = (quality * 1500.0) + (pwr * 20.0) + (math.min(dps, 4000.0) * 0.5) + (math.min(dmg, 1500.0) * 0.5)
      if string.find(primMode, "FullAuto", 1, true) ~= nil then
        score = score + 600.0
      elseif string.find(primMode, "Burst", 1, true) ~= nil then
        score = score + 350.0
      elseif string.find(primMode, "SemiAuto", 1, true) ~= nil then
        score = score + 250.0
      elseif string.find(primMode, "Charge", 1, true) ~= nil then
        score = score - 400.0
      end
      if string.find(itemType, "SniperRifle", 1, true) ~= nil then
        score = score - 500.0
      end
      if string.find(nm, "Preset_Ajax_Default", 1, true) ~= nil and quality <= 0.5 then
        score = score - 500.0
      end
      if equippedSlot ~= nil and equippedSlot >= 0 then
        score = score + 250.0
      end
      return {
        id = iid,
        name = nm,
        slot = equippedSlot or -1,
        score = score,
        quality = quality,
        dps = dps,
        primMode = primMode
      }
    end

    local bestEquipped = nil
    for s = 0, 2 do
      local wId = eqData:GetItemInEquipSlot(gamedataEquipmentArea.Weapon, s)
      if wId and ItemID.IsValid(wId) then
        local c = scoreRangedCandidate(wId, nil, s)
        if c and (bestEquipped == nil or c.score > bestEquipped.score) then
          bestEquipped = c
        end
      end
    end

    local best = bestEquipped
    -- Only scan inventory if no high-tier non-default firearm is already equipped in slots 0..2
    if best == nil or best.quality < 2.0 then
      local okList, okFlag, itemList = pcall(function() return ts:GetItemList(pl) end)
      local list = (type(itemList) == "table" and itemList) or (type(okFlag) == "table" and okFlag) or nil
      if okList and type(list) == "table" then
        for i = 1, #list do
          local it = list[i]
          if it then
            local iid = it:GetID()
            if iid and ItemID.IsValid(iid) then
              local c = scoreRangedCandidate(iid, it, -1)
              if c and (best == nil or c.score > best.score) then
                best = c
              end
            end
          end
        end
      end
    end

    local chosenSlot = -1
    local chosenName = ""
    if best ~= nil then
      if best.slot >= 0 then
        chosenSlot = best.slot
      else
        eqData:EquipItem(best.id, 0, false, true)
        chosenSlot = 0
      end
      chosenName = string.format("%s(Q%.0f,DPS%.0f,%s)", best.name, best.quality, best.dps, best.primMode ~= "" and best.primMode or "?")
    else
      local ajaxTdbStr = "Items.Preset_Ajax_Default"
      local ajaxTdb = TweakDBID.new(ajaxTdbStr)
      local function findAjaxInInventory()
        local okL2, f2, l2 = pcall(function() return ts:GetItemList(pl) end)
        local arr = (type(l2) == "table" and l2) or (type(f2) == "table" and f2) or nil
        if okL2 and type(arr) == "table" then
          for i = #arr, 1, -1 do
            local it = arr[i]
            if it then
              local iid = it:GetID()
              if iid and ItemID.GetTDBID(iid) == ajaxTdb then return iid end
            end
          end
        end
        return nil
      end
      local realId = findAjaxInInventory()
      if not realId then
        pcall(function() Game.AddToInventory(ajaxTdbStr, 1) end)
        realId = findAjaxInInventory()
      end
      if not realId then
        local fallbackId = ItemID.FromTDBID(ajaxTdb)
        ts:GiveItem(pl, fallbackId, 1)
        realId = findAjaxInInventory() or fallbackId
      end
      eqData:EquipItem(realId, 0, false, true)
      chosenSlot = 0
      chosenName = ajaxTdbStr
    end

    return chosenSlot, chosenName, getPlayerHandgunAmmoCount()
  end)
  if ok then
    return true, slotIdx, wName, ammoCount
  end
  return false, -1, tostring(slotIdx), 0
end

local function computeYawToTarget(fromPos, toPos)
  local dx = toPos.x - fromPos.x
  local dy = toPos.y - fromPos.y
  return math.deg(math.atan2(-dx, dy))
end

local function getActiveCameraPitchDeg()
  local ok, deg = pcall(function()
    local cs = Game.GetCameraSystem()
    if not cs then return 0.0 end
    local fwd = cs:GetActiveCameraForward()
    if not fwd then return 0.0 end
    local zc = math.max(-1.0, math.min(1.0, tonumber(fwd.z) or 0.0))
    return math.deg(math.asin(zc))
  end)
  return ok and deg or 0.0
end

local function getActiveCameraEyeZ(pl)
  local pPos = pl and pl:GetWorldPosition() or nil
  local fallbackZ = pPos and (pPos.z + 1.55) or 1.55
  local ok, ez = pcall(function()
    local cam = pl and pl:GetFPPCameraComponent() or nil
    if not cam then return fallbackZ end
    local mat = cam:GetLocalToWorld()
    if not mat then return fallbackZ end
    local tr = mat:GetTranslation()
    if tr and math.abs(tr.z - fallbackZ) < 2.5 then
      return tr.z
    end
    return fallbackZ
  end)
  return ok and ez or fallbackZ
end

local function getNpcAimWorldPosition(npc, isDowned, noDeltaBursts)
  local basePos = npc and npc:GetWorldPosition() or nil
  if not basePos then return nil end
  local slotNames = isDowned and { "Chest", "Head" } or { "Chest", "Head" }
  local okSlot, slotPos = pcall(function()
    local sc = npc:GetSlotComponent()
    if not sc then return nil end
    for _, sn in ipairs(slotNames) do
      local got, wt = sc:GetSlotTransform(CName.new(sn))
      if got and wt then
        local wp = WorldPosition.ToVector4(WorldTransform.GetWorldPosition(wt))
        if wp then
          local ddx = wp.x - basePos.x
          local ddy = wp.y - basePos.y
          local ddz = wp.z - basePos.z
          if (ddx * ddx + ddy * ddy + ddz * ddz) <= 12.25 and (math.abs(wp.x) > 0.01 or math.abs(wp.y) > 0.01) then
            return wp
          end
        end
      end
    end
    return nil
  end)
  if okSlot and slotPos then
    return slotPos
  end
  local zOff = isDowned and 0.20 or ((noDeltaBursts or 0) >= 1 and 0.85 or 1.20)
  return Vector4.new(basePos.x, basePos.y, basePos.z + zOff, 1.0)
end

local function aimPlayerAtPosition(targetPos, opts)
  local pitchDeg = 0.0
  local eyeZ = 0.0
  local okAim = pcall(function()
    local pl = Game.GetPlayer()
    if not pl or not targetPos then return end
    local pPos = pl:GetWorldPosition()
    local dx = targetPos.x - pPos.x
    local dy = targetPos.y - pPos.y
    local yaw = math.deg(math.atan2(-dx, dy))

    Game.GetTeleportationFacility():Teleport(pl, pPos, EulerAngles.new(0.0, 0.0, yaw))
    local cam = pl:GetFPPCameraComponent()
    if cam then
      pcall(function() cam:ResetPitch() end)
    end
    eyeZ = getActiveCameraEyeZ(pl)
    local horiz = math.max(0.25, math.sqrt(dx * dx + dy * dy))
    local targetZ = targetPos.z
    if type(opts) == "table" and opts.zOffset ~= nil then
      targetZ = targetPos.z + tonumber(opts.zOffset)
    end
    pitchDeg = math.max(-65.0, math.min(30.0, math.deg(math.atan2(targetZ - eyeZ, horiz))))
  end)
  return okAim, pitchDeg, eyeZ
end

local function isSafeForFreeRoamTierClear(pl)
  if not pl then return false end
  local okPos, pos = pcall(function() return pl:GetWorldPosition() end)
  if not okPos or not pos then return false end
  local dxQ = pos.x - (-2477.21)
  local dyQ = pos.y - (-2440.08)
  if (dxQ * dxQ + dyQ * dyQ) <= (120.0 * 120.0) then return false end
  local dxJ = pos.x - (-895.13)
  local dyJ = pos.y - (1859.91)
  if (dxJ * dxJ + dyJ * dyJ) <= (35.0 * 35.0) then return false end
  return true
end

local function getNpcHealthPct(npc)
  local ok, hp = pcall(function()
    if not npc then return -1.0 end
    local sps = Game.GetStatPoolsSystem()
    if not sps then return -1.0 end
    return tonumber(sps:GetStatPoolValue(npc:GetEntityID(), gamedataStatPoolType.Health, true)) or -1.0
  end)
  return ok and hp or -1.0
end

local function isWeaponFullAuto(weaponObj)
  if not weaponObj then return true end
  local ok, isAuto = pcall(function()
    local tm = weaponObj:GetCurrentTriggerMode()
    if tm then
      local ts = tostring(tm:Type())
      return string.find(ts, "FullAuto", 1, true) ~= nil
    end
    local rec = weaponObj:GetWeaponRecord()
    if rec and rec:PrimaryTriggerMode() then
      local ts = tostring(rec:PrimaryTriggerMode():Type())
      return string.find(ts, "FullAuto", 1, true) ~= nil
    end
    return true
  end)
  return ok and isAuto or false
end

local setFreeRoamSceneTier1
local dealPlayerHitDamage

local function makeFirearmCombatStep(label, targetSpec, opts)
  local o = type(opts) == "table" and opts or {}
  local maxKills = tonumber(o.maxKills) or 12
  local maxBurstsPerTarget = tonumber(o.maxBurstsPerTarget) or 16
  local burstHoldMs = tonumber(o.burstHoldMs) or 650
  local idealRangeM = tonumber(o.idealRangeM) or 3.2
  local indoor = (o.indoor == true)
  local stepTimeout = tonumber(o.timeout) or 75.0
  local stKey = "_fcombat_" .. tostring(label)

  local function resolveTarget(ctx)
    if type(targetSpec) == "function" then
      return targetSpec(ctx)
    elseif type(targetSpec) == "number" then
      local sys = getSystems()
      if sys.cast then
        return sys.cast:GetFirstAlivePuppetByRoleInt(targetSpec)
      end
    end
    return nil
  end

  local function requestDrawSlot(pl, slotIdx)
    pcall(function()
      local es = Game.GetScriptableSystemsContainer():Get(CName.new("EquipmentSystem"))
      if not es or not pl then return end
      local req = EquipmentSystemWeaponManipulationRequest.new()
      req.owner = pl
      if slotIdx == 1 then req.requestType = EquipmentManipulationAction.RequestWeaponSlot2
      elseif slotIdx == 2 then req.requestType = EquipmentManipulationAction.RequestWeaponSlot3
      else req.requestType = EquipmentManipulationAction.RequestWeaponSlot1 end
      es:QueueRequest(req)
    end)
  end

  return {
    name = tostring(label),
    timeout = stepTimeout,
    abortOnTimeout = true,
    run = function(ctx, elapsed)
      local st = ctx.data[stKey]
      if not st then
        st = {
          phase = "equip",
          phaseAt = elapsed,
          slotIdx = 0,
          weaponName = "",
          ammoBefore = 0,
          bursts = 0,
          targetBursts = 0,
          noDeltaBursts = 0,
          lastHp = -1.0,
          preBurstHp = -1.0,
          kills = 0,
          drawRetries = 0,
          clearedRestrOnce = false,
          desiredPitchDeg = 0.0,
          countsPerDeg = 14.0,
          pitchAdjusts = 0,
          pitchWaiting = false,
          justRepositioned = false,
          targetRepositions = 0,
          lastDefeated = false,
          aimPosZ = 0.0,
          eyeZ = 0.0,
          lastTargetKey = nil,
          targetLiveHit = false,
          liveHitCount = 0,
          firstHitHpBefore = -1.0,
          firstHitHpAfter = -1.0,
          finishHits = 0,
          finishMethod = "",
          lastFinishHitAt = -1.0
        }
        ctx.data[stKey] = st
      end

      if st.phase == "equip" then
        local pl = Game.GetPlayer()
        if pl and (not st.clearedRestrOnce) and isSafeForFreeRoamTierClear(pl) then
          local noW = StatusEffectSystem.ObjectHasStatusEffect(pl, TweakDBID.new("GameplayRestriction.NoWeapons")) == true
          local noC = StatusEffectSystem.ObjectHasStatusEffect(pl, TweakDBID.new("GameplayRestriction.NoCombat")) == true
          if noW or noC then
            st.clearedRestrOnce = true
            setFreeRoamSceneTier1()
            return "wait", "clearing_epilogue_restrictions"
          end
        end
        local okEq, slotIdx, wName, ammoBefore = ensurePlayerFirearmEquipped()
        if not okEq then
          ctx.data[stKey] = nil
          return "fail", "firearm_equip_failed:" .. tostring(wName)
        end
        st.slotIdx = slotIdx
        st.weaponName = wName
        st.ammoBefore = ammoBefore
        st.phase = "draw"
        st.phaseAt = elapsed
        return "wait", "drawing_firearm_slot_" .. tostring(slotIdx + 1)
      end

      if st.phase == "draw" then
        local pl = Game.GetPlayer()
        local activeW = pl and Game.GetActiveWeapon(pl) or nil
        if activeW then
          st.phase = "engage"
          st.phaseAt = elapsed
          return "wait", "weapon_drawn"
        end
        requestDrawSlot(pl, st.slotIdx)
        local drawKey = tostring((st.slotIdx or 0) + 1)
        local done, okSend, det = sendHardwareKeyStep(ctx, drawKey, 1, stKey .. "_draw")
        if not done then return "wait", "sending_draw_key_" .. drawKey end
        if not okSend then
          ctx.data[stKey] = nil
          return "fail", "draw_key_failed:" .. tostring(det)
        end
        st.phase = "wait_draw"
        st.phaseAt = elapsed
        return "wait", "waiting_weapon_draw"
      end

      if st.phase == "wait_draw" then
        local pl = Game.GetPlayer()
        local activeW = pl and Game.GetActiveWeapon(pl) or nil
        if activeW then
          st.phase = "engage"
          st.phaseAt = elapsed
          return "wait", "weapon_ready_engaging"
        end
        if (elapsed - st.phaseAt) >= 1.2 then
          st.drawRetries = st.drawRetries + 1
          if st.drawRetries <= 2 then
            if pl and isSafeForFreeRoamTierClear(pl) then
              local noW = StatusEffectSystem.ObjectHasStatusEffect(pl, TweakDBID.new("GameplayRestriction.NoWeapons")) == true
              local noC = StatusEffectSystem.ObjectHasStatusEffect(pl, TweakDBID.new("GameplayRestriction.NoCombat")) == true
              if noW or noC then setFreeRoamSceneTier1() end
            end
            st.phase = "draw"
            st.phaseAt = elapsed
            return "wait", "retrying_weapon_draw_" .. tostring(st.drawRetries)
          end
          local noW = pl and (StatusEffectSystem.ObjectHasStatusEffect(pl, TweakDBID.new("GameplayRestriction.NoWeapons")) == true) or false
          local noC = pl and (StatusEffectSystem.ObjectHasStatusEffect(pl, TweakDBID.new("GameplayRestriction.NoCombat")) == true) or false
          local tier = pl and PlayerPuppet.GetSceneTier(pl) or -1
          ctx.data[stKey] = nil
          return "fail", string.format("weapon_not_drawn:slot=%d w=%s noW=%s noC=%s tier=%d", st.slotIdx, tostring(st.weaponName), tostring(noW), tostring(noC), tier)
        end
        return "wait", "settling_weapon_draw"
      end

      if st.phase == "engage" then
        local npc = resolveTarget(ctx)
        if not npc then
          resetFppCameraInternal()
          local ammoAfter = getPlayerHandgunAmmoCount()
          local pass = (st.bursts > 0) and ((not o.finishWithPlayerHitAfterFirstHit) or ((st.liveHitCount or 0) > 0))
          local detail = o.finishWithPlayerHitAfterFirstHit
            and string.format("weapon=%s bursts=%d liveHits=%d hp=%.1f->%.1f finishHits=%d(%s) kills=%d ammo=%d->%d",
              tostring(st.weaponName), st.bursts, st.liveHitCount or 0, st.firstHitHpBefore or -1.0, st.firstHitHpAfter or -1.0,
              st.finishHits or 0, tostring(st.finishMethod or ""), st.kills, st.ammoBefore, ammoAfter)
            or string.format("weapon=%s bursts=%d kills=%d ammo=%d->%d",
              tostring(st.weaponName), st.bursts, st.kills, st.ammoBefore, ammoAfter)
          addCheck(ctx, label, pass, detail)
          ctx.data[stKey] = nil
          if not pass then return "fail", "no_target_engaged_zero_shots" end
          return "done"
        end
        if st.kills >= maxKills then
          resetFppCameraInternal()
          local ammoAfter = getPlayerHandgunAmmoCount()
          local pass = (st.bursts > 0)
          addCheck(ctx, label, pass, string.format("maxKills weapon=%s bursts=%d kills=%d ammo=%d->%d",
            tostring(st.weaponName), st.bursts, st.kills, st.ammoBefore, ammoAfter))
          ctx.data[stKey] = nil
          if not pass then return "fail", "maxKills_zero_shots" end
          return "done"
        end
        local pl = Game.GetPlayer()
        if pl and not Game.GetActiveWeapon(pl) then
          st.phase = "draw"
          st.phaseAt = elapsed
          return "wait", "redrawing_weapon"
        end
        local tKey = entityIdKey(npc)
        local hpNow = getNpcHealthPct(npc)
        if tKey ~= st.lastTargetKey then
          if st.lastTargetKey ~= nil then st.kills = st.kills + 1 end
          st.lastTargetKey = tKey
          st.targetBursts = 0
          st.noDeltaBursts = 0
          st.targetRepositions = 0
          st.justRepositioned = false
          st.targetLiveHit = false
          st.targetHp0 = hpNow
          st.lastHp = hpNow
        end
        local isDefeated, invulnDefeat = false, false
        pcall(function() isDefeated = ScriptedPuppet.IsDefeated(npc) == true end)
        pcall(function() invulnDefeat = StatusEffectSystem.ObjectHasStatusEffect(npc, TweakDBID.new("BaseStatusEffect.InvulnerableAfterDefeated")) == true end)
        st.lastDefeated = isDefeated
        if invulnDefeat then
          return "wait", "waiting_invuln_after_defeated"
        end
        if st.targetBursts >= maxBurstsPerTarget then
          local ammoAfter = getPlayerHandgunAmmoCount()
          local activeW = pl and Game.GetActiveWeapon(pl) or nil
          local activeWName = activeW and tostring(TDBID.ToStringDEBUG(ItemID.GetTDBID(activeW:GetItemID()))) or "nil"
          local curPitch = getActiveCameraPitchDeg()
          resetFppCameraInternal()
          ctx.data[stKey] = nil
          return "fail", string.format("target_survived_%d_bursts:w=%s activeW=%s ammo=%d->%d hp=%.1f->%.1f def=%s noDelta=%d aimZ=%.2f eyeZ=%.2f pitch=%.1f/%.1f",
            st.targetBursts, tostring(st.weaponName), activeWName, st.ammoBefore, ammoAfter, st.targetHp0 or -1.0, hpNow,
            tostring(isDefeated), st.noDeltaBursts or 0, st.aimPosZ or 0.0, st.eyeZ or 0.0, curPitch, st.desiredPitchDeg or 0.0)
        end

        local pPos = pl and pl:GetWorldPosition() or nil
        local isDowned = isDefeated or (hpNow >= 0.0 and hpNow <= 0.5) or ((st.noDeltaBursts or 0) >= 2)
        local aimPos = getNpcAimWorldPosition(npc, isDowned, st.noDeltaBursts)
        if not pPos or not aimPos then return "wait", "waiting_positions" end

        local effRange = isDowned and 2.0 or ((st.noDeltaBursts or 0) >= 1 and 2.2 or idealRangeM)
        local maxRange = isDowned and 2.8 or ((st.noDeltaBursts or 0) >= 1 and 3.2 or (idealRangeM + 2.5))
        local minRange = isDowned and 1.2 or ((st.noDeltaBursts or 0) >= 1 and 1.3 or 1.4)

        local dx = aimPos.x - pPos.x
        local dy = aimPos.y - pPos.y
        local dist = math.sqrt(dx * dx + dy * dy)
        local npcPos = npc:GetWorldPosition()
        local npcZ = (npcPos and npcPos.z) or pPos.z
        local zDelta = math.abs((pPos.z or 0) - npcZ)
        local needFlank = ((st.noDeltaBursts or 0) >= 2 and (st.lastFlankNoDelta or 0) ~= st.noDeltaBursts and ((st.noDeltaBursts % 2) == 0))
        local wantReposition = (dist > maxRange or dist < minRange or zDelta > 3.2 or needFlank)
        local allowReposition = wantReposition and (dist > 14.0 or ((not st.justRepositioned) and ((st.targetRepositions or 0) < 10)))
        if allowReposition then
          local ux = dist > 0.01 and (dx / dist) or 1.0
          local uy = dist > 0.01 and (dy / dist) or 0.0
          local repoIdx = st.targetRepositions or 0
          if needFlank then
            st.lastFlankNoDelta = st.noDeltaBursts
          end
          if repoIdx > 0 or needFlank then
            local steps90 = (repoIdx > 0) and repoIdx or math.max(1, math.floor((st.noDeltaBursts or 2) / 2))
            local ang = math.atan2(-uy, -ux) + (steps90 * 1.5708)
            ux = -math.cos(ang)
            uy = -math.sin(ang)
          end
          local standX = aimPos.x - ux * effRange
          local standY = aimPos.y - uy * effRange
          local standZ = npcZ
          local yaw = math.deg(math.atan2(-ux, uy))
          st.targetRepositions = repoIdx + 1
          st.justRepositioned = true
          teleportPlayer(standX, standY, standZ, yaw, indoor)
          st.phase = "reposition_settle"
          st.phaseAt = elapsed
          return "wait", needFlank and "flanking_around_cover" or "closing_to_firing_range"
        end

        local _, pitchDeg, eyeZ = aimPlayerAtPosition(aimPos, nil)
        if (st.noDeltaBursts or 0) >= 2 then
          local sweepOffset = (((st.noDeltaBursts - 2) % 3) - 1) * 5.0
          pitchDeg = math.max(-68.0, math.min(25.0, pitchDeg - math.abs(sweepOffset)))
        end
        st.desiredPitchDeg = pitchDeg or 0.0
        st.aimPosZ = aimPos.z
        st.eyeZ = eyeZ or (pPos.z + 1.55)
        st.pitchAdjusts = 0
        if type(o.onBeforeShot) == "function" then
          pcall(o.onBeforeShot, ctx, npc, st)
        end
        if math.abs(st.desiredPitchDeg) > 4.0 then
          st.phase = "aim_pitch"
        else
          st.phase = "fire_burst"
        end
        st.phaseAt = elapsed
        return "wait", "aimed_engaging"
      end

      if st.phase == "aim_pitch" then
        if not st.pitchWaiting then
          local curPitch = getActiveCameraPitchDeg()
          local errDeg = (st.desiredPitchDeg or 0.0) - curPitch
          if math.abs(errDeg) <= 3.5 or (st.pitchAdjusts or 0) >= 2 then
            st.phase = "fire_burst"
            st.phaseAt = elapsed
            return "wait", "pitch_locked_firing"
          end
          local cpd = math.max(4.0, math.min(40.0, tonumber(st.countsPerDeg) or 14.0))
          local dy = math.floor(math.max(-1200, math.min(1200, -errDeg * cpd)))
          if math.abs(dy) < 4 then
            st.phase = "fire_burst"
            st.phaseAt = elapsed
            return "wait", "pitch_close_enough"
          end
          st.pitchBeforeMove = curPitch
          st.lastDySent = dy
          st.pitchWaiting = true
          ctx.data[stKey .. "_pitch"] = nil
        end
        local done, okSend, _ = requestMouse(ctx, { dx = 0, dy = st.lastDySent or 0, steps = 5 }, stKey .. "_pitch")
        if not done then return "wait", "adjusting_aim_pitch" end
        st.pitchWaiting = false
        if not okSend then
          st.phase = "fire_burst"
          st.phaseAt = elapsed
          return "wait", "pitch_send_fallback_fire"
        end
        st.pitchAdjusts = (st.pitchAdjusts or 0) + 1
        st.phase = "aim_pitch_settle"
        st.phaseAt = elapsed
        return "wait", "settling_aim_pitch"
      end

      if st.phase == "aim_pitch_settle" then
        if (elapsed - st.phaseAt) >= 0.08 then
          local afterPitch = getActiveCameraPitchDeg()
          local dPitch = afterPitch - (st.pitchBeforeMove or 0.0)
          if math.abs(dPitch) >= 1.5 and math.abs(st.lastDySent or 0) >= 10 then
            local measured = math.abs((st.lastDySent or 0) / dPitch)
            if measured >= 3.0 and measured <= 45.0 then
              st.countsPerDeg = measured
            end
          end
          st.phase = "aim_pitch"
          st.phaseAt = elapsed
        end
        return "wait", "calibrating_pitch"
      end

      if st.phase == "reposition_settle" then
        local sys = getSystems()
        local settling = (sys.cast and sys.cast:IsTeleportSettling() == true) or false
        if (not settling) and (elapsed - st.phaseAt) >= 0.45 then
          st.phase = "engage"
          st.phaseAt = elapsed
        end
        return "wait", "settling_firing_stance"
      end

      if st.phase == "fire_burst" then
        local pl = Game.GetPlayer()
        local activeW = pl and Game.GetActiveWeapon(pl) or nil
        local npcNow = resolveTarget(ctx)
        st.preBurstHp = npcNow and getNpcHealthPct(npcNow) or st.lastHp
        local mSpec
        if isWeaponFullAuto(activeW) then
          mSpec = { button = "left", holdMs = burstHoldMs, clicks = 1 }
        else
          mSpec = { button = "left", holdMs = 70, clicks = 4 }
        end
        local done, okSend, det = requestMouse(ctx, mSpec, stKey .. "_fire")
        if not done then return "wait", "firing_lmb_burst" end
        if not okSend then
          resetFppCameraInternal()
          ctx.data[stKey] = nil
          return "fail", "mouse_fire_failed:" .. tostring(det)
        end
        st.bursts = st.bursts + 1
        st.targetBursts = st.targetBursts + 1
        st.justRepositioned = false
        if type(o.onAfterBurst) == "function" then
          pcall(o.onAfterBurst, ctx, st)
        end
        st.phase = "post_burst_settle"
        st.phaseAt = elapsed
        return "wait", "checking_target_status"
      end

      if st.phase == "reload" then
        local done, _, _ = sendHardwareKeyStep(ctx, "r", 1, stKey .. "_reload")
        if not done then return "wait", "sending_reload_r" end
        st.phase = "post_reload_settle"
        st.phaseAt = elapsed
        return "wait", "waiting_reload_anim"
      end

      if st.phase == "post_reload_settle" then
        if (elapsed - st.phaseAt) >= 1.6 then
          st.phase = "engage"
          st.phaseAt = elapsed
        end
        return "wait", "settling_reload"
      end

      if st.phase == "post_burst_settle" then
        if (elapsed - st.phaseAt) >= 0.25 then
          local npc = resolveTarget(ctx)
          if not npc then
            st.liveHitCount = (st.liveHitCount or 0) + 1
            if (st.firstHitHpBefore or -1.0) < 0.0 then st.firstHitHpBefore = st.preBurstHp or 100.0 end
            if (st.firstHitHpAfter or -1.0) < 0.0 then st.firstHitHpAfter = 0.0 end
            st.kills = st.kills + 1
            st.lastTargetKey = nil
            st.targetLiveHit = false
            st.noDeltaBursts = 0
            st.targetRepositions = 0
            st.justRepositioned = false
            st.phase = "engage"
          else
            local hpAfter = getNpcHealthPct(npc)
            if (st.preBurstHp ~= nil) and (st.preBurstHp >= 0.0) and (hpAfter >= 0.0) and (hpAfter < (st.preBurstHp - 0.05)) then
              st.noDeltaBursts = 0
              st.targetLiveHit = true
              st.liveHitCount = (st.liveHitCount or 0) + 1
              if (st.firstHitHpBefore or -1.0) < 0.0 then st.firstHitHpBefore = st.preBurstHp end
              if (st.firstHitHpAfter or -1.0) < 0.0 then st.firstHitHpAfter = hpAfter end
            else
              st.noDeltaBursts = (st.noDeltaBursts or 0) + 1
            end
            st.lastHp = hpAfter
            if o.finishWithPlayerHitAfterFirstHit and st.targetLiveHit then
              st.phase = "finish_player_hit"
            elseif (st.bursts % 4) == 0 then
              st.phase = "reload"
            else
              st.phase = "engage"
            end
          end
          st.phaseAt = elapsed
        end
        return "wait", "post_burst_check"
      end

      if st.phase == "finish_player_hit" then
        local npc = resolveTarget(ctx)
        if not npc then
          st.kills = st.kills + 1
          st.lastTargetKey = nil
          st.targetLiveHit = false
          st.noDeltaBursts = 0
          st.targetRepositions = 0
          st.justRepositioned = false
          st.phase = "engage"
          st.phaseAt = elapsed
          return "wait", "boss_finished_via_player_hit"
        end
        local invulnDefeat = false
        pcall(function() invulnDefeat = StatusEffectSystem.ObjectHasStatusEffect(npc, TweakDBID.new("BaseStatusEffect.InvulnerableAfterDefeated")) == true end)
        if invulnDefeat then
          return "wait", "waiting_invuln_after_defeated"
        end
        if (st.finishHits or 0) >= 15 then
          resetFppCameraInternal()
          ctx.data[stKey] = nil
          return "fail", string.format("boss_survived_%d_player_hits:hp=%.1f", st.finishHits or 0, getNpcHealthPct(npc))
        end
        if (elapsed - (st.lastFinishHitAt or -1.0)) >= 0.30 then
          local _, meth = dealPlayerHitDamage(npc, 99999.0)
          st.finishMethod = tostring(meth or "QueueHitEvent")
          st.finishHits = (st.finishHits or 0) + 1
          st.lastFinishHitAt = elapsed
        end
        return "wait", string.format("finishing_boss_via_player_hit_hits=%d", st.finishHits or 0)
      end

      return "wait", "firearm_combat_unknown"
    end
  }
end

-- ---------------------------------------------------------------------------
-- Physical Doorway Walk-Through Helper (SendInput W Across Door Plane)
-- ---------------------------------------------------------------------------

local function makeWalkThroughDoorwayStep(label, opts)
  local o = type(opts) == "table" and opts or {}
  local holdMs = math.max(500, math.floor(tonumber(o.holdMs) or 2000))
  local minProgressM = tonumber(o.minProgressM) or 2.0
  local maxAttempts = math.max(1, math.floor(tonumber(o.maxAttempts) or 2))
  local indoor = (o.indoor ~= false)
  local stepTimeout = tonumber(o.timeout) or 28.0
  local stKey = "_doorwalk_" .. tostring(label)

  return {
    name = tostring(label),
    timeout = stepTimeout,
    abortOnTimeout = true,
    run = function(ctx, elapsed)
      local st = ctx.data[stKey]
      if not st then
        st = { phase = "setup", phaseAt = elapsed, attempt = 0 }
        ctx.data[stKey] = st
      end

      if st.phase == "setup" then
        local tgt = o.targetPos
        if not tgt then
          ctx.data[stKey] = nil
          return "fail", "doorway_missing_targetPos"
        end
        if o.startPos then
          local sp = o.startPos
          local yaw = tonumber(o.yaw) or computeYawToTarget(sp, tgt)
          teleportPlayer(sp.x, sp.y, sp.z, yaw, indoor)
          st.phase = "settle"
          st.phaseAt = elapsed
          return "wait", "positioning_at_doorway_start"
        end
        local pl = Game.GetPlayer()
        local pPos = pl and pl:GetWorldPosition() or nil
        if not pPos then return "wait", "waiting_player_pos" end
        local yaw = tonumber(o.yaw) or computeYawToTarget(pPos, tgt)
        Game.GetTeleportationFacility():Teleport(pl, pPos, EulerAngles.new(0.0, 0.0, yaw))
        st.phase = "settle"
        st.phaseAt = elapsed
        return "wait", "facing_doorway"
      end

      if st.phase == "settle" then
        local sys = getSystems()
        local settling = (sys.cast and sys.cast:IsTeleportSettling() == true) or false
        if settling or (elapsed - st.phaseAt) < 0.75 or not isGameplayFullyReady() then
          return "wait", "settling_before_door_walk"
        end
        local pl = Game.GetPlayer()
        local pPos = pl and pl:GetWorldPosition() or nil
        if not pPos then return "wait", "waiting_start_pos" end
        if st.originPos == nil then
          st.originPos = { x = pPos.x, y = pPos.y, z = pPos.z }
        end
        local tgt = o.targetPos
        local yaw = tonumber(o.yaw) or computeYawToTarget(pPos, tgt)
        Game.GetTeleportationFacility():Teleport(pl, pPos, EulerAngles.new(0.0, 0.0, yaw))
        st.phase = "walk"
        st.phaseAt = elapsed
        return "wait", "starting_w_hold"
      end

      if st.phase == "walk" then
        local done, okSend, det = requestKeyHold(ctx, "w", holdMs, stKey .. "_w")
        if not done then return "wait", "walking_through_doorway" end
        if not okSend then
          ctx.data[stKey] = nil
          return "fail", "door_walk_w_failed:" .. tostring(det)
        end
        st.attempt = st.attempt + 1
        st.phase = "verify"
        st.phaseAt = elapsed
        return "wait", "verifying_door_crossing"
      end

      if st.phase == "verify" then
        if (elapsed - st.phaseAt) < 0.25 then return "wait", "settling_post_walk" end
        local pl = Game.GetPlayer()
        local afterPos = pl and pl:GetWorldPosition() or nil
        if not afterPos then return "wait", "waiting_after_pos" end
        local orig = st.originPos
        local tgt = o.targetPos
        local mdx = afterPos.x - orig.x
        local mdy = afterPos.y - orig.y
        local movedDist = math.sqrt(mdx * mdx + mdy * mdy)
        local dirX = tgt.x - orig.x
        local dirY = tgt.y - orig.y
        local dirLen = math.max(0.01, math.sqrt(dirX * dirX + dirY * dirY))
        local planeProgress = (mdx * dirX + mdy * dirY) / dirLen
        local remX = tgt.x - afterPos.x
        local remY = tgt.y - afterPos.y
        local distToTarget = math.sqrt(remX * remX + remY * remY)

        local passed = (movedDist >= minProgressM) and (planeProgress >= (minProgressM * 0.7))
        if passed and o.maxDistToTargetM ~= nil then
          passed = (distToTarget <= tonumber(o.maxDistToTargetM))
        end
        if not passed and st.attempt < maxAttempts then
          st.phase = "settle"
          st.phaseAt = elapsed
          return "wait", string.format("retrying_door_walk_attempt_%d_prog=%.2f", st.attempt + 1, planeProgress)
        end
        local detail = string.format("moved=%.2fm planeProg=%.2fm distToTgt=%.2fm from=(%.2f,%.2f) to=(%.2f,%.2f)",
          movedDist, planeProgress, distToTarget, orig.x, orig.y, afterPos.x, afterPos.y)
        addCheck(ctx, label, passed, detail)
        ctx.data[stKey] = nil
        if not passed then return "fail", "door_walk_blocked:" .. detail end
        return "done"
      end

      return "wait", "door_walk_unknown"
    end
  }
end

-- ---------------------------------------------------------------------------
-- Time, Attitude, Safe-Zone, QuickSave & Save-Reload Helpers
-- ---------------------------------------------------------------------------

local function advanceGameTime(deltaSec)
  local ok, detail = pcall(function()
    local ts = Game.GetTimeSystem()
    if not ts then error("no_TimeSystem") end
    local now = ts:GetGameTime()
    local curSec = GameTime.GetSeconds(now)
    local nextSec = curSec + math.floor(tonumber(deltaSec) or 0)
    ts:SetGameTimeBySeconds(nextSec)
    return string.format("advanced_%ds", math.floor(tonumber(deltaSec) or 0))
  end)
  return ok, tostring(detail or "")
end

local function getNpcAttitude(npc)
  local ok, attStr, grpStr = pcall(function()
    if not npc then return "nil", "" end
    local p = Game.GetPlayer()
    if not p then return "no_player", "" end
    local a = npc:GetAttitudeAgent()
    local pa = p:GetAttitudeAgent()
    if not a or not pa then return "no_agent", "" end
    local att = tostring(a:GetAttitudeTowards(pa))
    local grp = tostring(NameToString(a:GetAttitudeGroup()))
    return att, grp
  end)
  if ok then return attStr, grpStr end
  return "err:" .. tostring(attStr), ""
end

local function checkSafeZoneWeaponUnlocked()
  local ok, unlocked, detail = pcall(function()
    local p = Game.GetPlayer()
    if not p then return false, "no_player" end
    local noCombat = StatusEffectSystem.ObjectHasStatusEffect(p, TweakDBID.new("GameplayRestriction.NoCombat")) == true
    local noWeapons = StatusEffectSystem.ObjectHasStatusEffect(p, TweakDBID.new("GameplayRestriction.NoWeapons")) == true
    local eqAllowed = true
    local eqDetail = "no_slotted_weapon"
    local eqData = EquipmentSystem.GetData(p)
    if eqData then
      local wId = eqData:GetActiveWeapon()
      if not wId or not ItemID.IsValid(wId) then
        wId = eqData:GetItemInEquipSlot(gamedataEquipmentArea.Weapon, 0)
      end
      if wId and ItemID.IsValid(wId) then
        eqAllowed = eqData:CheckWeaponAgainstGameplayRestrictions(wId) == true
        eqDetail = "weaponCheck=" .. tostring(eqAllowed)
      end
    end
    local pass = (not noWeapons) and eqAllowed
    return pass, string.format("noCombat=%s noWeapons=%s %s", tostring(noCombat), tostring(noWeapons), eqDetail)
  end)
  if ok then return unlocked, detail end
  return false, "err:" .. tostring(unlocked)
end

local function killNpcByPlayer(npc)
  if not npc then return false end
  local ok = pcall(function()
    npc:Kill(Game.GetPlayer(), false, false)
  end)
  return ok
end

local function damageNpcHealthPct(npc, deltaPct)
  if not npc then return false end
  local ok = pcall(function()
    local sps = Game.GetStatPoolsSystem()
    if sps then
      sps:RequestChangingStatPoolValue(npc:GetEntityID(), gamedataStatPoolType.Health, -(tonumber(deltaPct) or 1.0), Game.GetPlayer(), false, true)
    end
  end)
  return ok
end

local function hitNpcByPlayer(npc)
  if not npc then return false end
  local ok = pcall(function()
    local player = Game.GetPlayer()
    local hitEvt = gameHitEvent.new()
    local attackData = AttackData.new()
    attackData:SetInstigator(player)
    attackData:SetSource(player)
    attackData:SetAttackType(gamedataAttackType.Melee)
    hitEvt.attackData = attackData
    hitEvt.target = npc
    hitEvt.hitPosition = npc:GetWorldPosition()
    hitEvt.hitDirection = Vector4.new(0.0, 0.0, 1.0, 0.0)
    npc:QueueEvent(hitEvt)
  end)
  return ok
end

dealPlayerHitDamage = function(npc, damageVal)
  if not npc then return false, "no_npc" end
  local dmg = tonumber(damageVal) or 99999.0
  local okHit, errHit = pcall(function()
    local player = Game.GetPlayer()
    local ds = Game.GetDamageSystem()
    if not player or not ds then error("no_player_or_ds") end
    local weapon = Game.GetActiveWeapon(player)
    local actx = AttackInitContext.new()
    local rec = TweakDBInterface.GetAttackRecord(TweakDBID.new("Attacks.PhysicalBullet"))
      or TweakDBInterface.GetAttackRecord(TweakDBID.new("Attacks.Bullet_GameEffect"))
    if rec then actx.record = rec end
    actx.instigator = player
    actx.source = weapon or player
    if weapon then actx.weapon = weapon end
    local attack = rec and IAttack.Create(actx) or nil
    local hitEvt = gameHitEvent.new()
    hitEvt.target = npc
    hitEvt.hitPosition = npc:GetWorldPosition()
    hitEvt.hitDirection = Vector4.new(0.0, 1.0, 0.0, 0.0)
    local ad = AttackData.new()
    ad:SetInstigator(player)
    ad:SetSource(weapon or player)
    if weapon then pcall(function() ad:SetWeapon(weapon) end) end
    ad:SetAttackType(gamedataAttackType.Ranged)
    if attack then pcall(function() ad:SetAttackDefinition(attack) end) end
    pcall(function() ad:AddFlag(hitFlag.DeterministicDamage, CName.new("gitl_player_hit")) end)
    pcall(function() ad:AddFlag(hitFlag.CannotModifyDamage, CName.new("gitl_player_hit")) end)
    hitEvt.attackData = ad
    pcall(function()
      if hitEvt.attackComputed then
        hitEvt.attackComputed:SetAttackValue(dmg, gamedataDamageType.Physical)
      end
    end)
    ds:QueueHitEvent(hitEvt, npc)
  end)
  if not okHit then
    hitNpcByPlayer(npc)
  end
  damageNpcHealthPct(npc, 100.0)
  return true, okHit and "QueueHitEvent" or ("fallback_hit:" .. tostring(errHit))
end

local function pushForeignDialogHub(foreignId, title)
  local ok, err = pcall(function()
    local bbSys = Game.GetBlackboardSystem()
    local defs = Game.GetAllBlackboardDefs().UIInteractions
    local bb = bbSys:Get(defs)
    local c = ListChoiceData.new()
    c.localizedName = "Foreign Choice"
    local hub = ListChoiceHubData.new()
    hub.id = tonumber(foreignId) or 999901
    hub.title = tostring(title or "Foreign Hub")
    hub.activityState = EVisualizerActivityState.Active
    hub.choices = { c }
    local hubs = DialogChoiceHubs.new()
    hubs.choiceHubs = { hub }
    bb:SetInt(defs.ActiveChoiceHubID, hub.id, true)
    bb:SetInt(defs.SelectedIndex, 0, true)
    bb:SetVariant(defs.DialogChoiceHubs, ToVariant(hubs), true)
  end)
  return ok, tostring(err or "ok")
end

local function clearForeignDialogHub()
  local ok, err = pcall(function()
    local bbSys = Game.GetBlackboardSystem()
    local defs = Game.GetAllBlackboardDefs().UIInteractions
    local bb = bbSys:Get(defs)
    local emptyHubs = DialogChoiceHubs.new()
    bb:SetVariant(defs.DialogChoiceHubs, ToVariant(emptyHubs), true)
    bb:SetInt(defs.ActiveChoiceHubID, -1, true)
    bb:SetInt(defs.SelectedIndex, 0, true)
  end)
  return ok, tostring(err or "ok")
end

setFreeRoamSceneTier1 = function()
  local ok, err = pcall(function()
    local p = Game.GetPlayer()
    if not p then error("no_player") end
    local tierData = SceneTier1Data.new()
    tierData.emptyHands = false
    local tier = SceneTier.new()
    tier:SetTierData(tierData)
    local param = PSMPostponedParameterScriptable.new()
    param.id = CName.new("SceneTier")
    param.value = tier
    param.aspect = gamestateMachineParameterAspect.Permanent
    p:QueueEvent(param)

    local function queuePsmBool(idStr, val)
      local evt = PSMPostponedParameterBool.new()
      evt.id = CName.new(idStr)
      evt.value = (val == true)
      evt.aspect = gamestateMachineParameterAspect.Permanent
      p:QueueEvent(evt)
    end
    queuePsmBool("ForceEmptyHandsByZone", false)
    queuePsmBool("ForceSafeStateByZone", false)
    queuePsmBool("ForceSafeState", false)
    queuePsmBool("InPublicZone", true)

    -- Clear full-stack q204_reborn epilogue apartment restrictions (excluding Braindance/CyberspacePresence)
    if StatusEffectSystem.ObjectHasStatusEffect(p, TweakDBID.new("BaseStatusEffect.Braindance"))
      or StatusEffectSystem.ObjectHasStatusEffect(p, TweakDBID.new("BaseStatusEffect.CyberspacePresence")) then
      return
    end
    local ses = Game.GetStatusEffectSystem()
    local pid = p:GetEntityID()
    local restrIds = {
      "GameplayRestriction.NoCombat",
      "GameplayRestriction.NoWeapons",
      "GameplayRestriction.Tier2Locomotion",
      "GameplayRestriction.Tier2LocomotionSlow",
      "GameplayRestriction.Tier2LocomotionFast"
    }
    for _, rid in ipairs(restrIds) do
      local tdb = TweakDBID.new(rid)
      pcall(function() StatusEffectHelper.RemoveStatusEffect(p, tdb, 999) end)
      if ses then pcall(function() ses:RemoveStatusEffect(pid, tdb, 999) end) end
    end
    if ses then
      local okApp, applied = pcall(function() return ses:GetAppliedEffects(pid) end)
      if okApp and type(applied) == "table" then
        local bdId = TweakDBID.new("BaseStatusEffect.Braindance")
        local cpId = TweakDBID.new("BaseStatusEffect.CyberspacePresence")
        local tagGR = CName.new("GameplayRestriction")
        local tagNC = CName.new("NoCombat")
        local tagNW = CName.new("NoWeapons")
        local tagBerserk = CName.new("Berserk")
        local tagVehScene = CName.new("VehicleScene")
        for _, eff in ipairs(applied) do
          pcall(function()
            local rec = eff and eff:GetRecord() or nil
            if rec then
              local eid = rec:GetID()
              if eid ~= bdId and eid ~= cpId
                and (not rec:GameplayTagsContains(tagBerserk))
                and (not rec:GameplayTagsContains(tagVehScene))
                and rec:GameplayTagsContains(tagGR)
                and (rec:GameplayTagsContains(tagNC) or rec:GameplayTagsContains(tagNW)) then
                pcall(function() StatusEffectHelper.RemoveStatusEffect(p, eid, 999) end)
                pcall(function() ses:RemoveStatusEffect(pid, eid, 999) end)
              end
            end
          end)
        end
      end
    end
  end)
  return ok, tostring(err or "ok")
end

local function setVoicePackMode(modeName)
  local sys = getSystems()
  if not sys.feedback then return false, "no_feedback_sys" end
  local ok, applied = pcall(function() return sys.feedback:SetVoicePackModeByName(tostring(modeName)) == true end)
  return (ok and applied == true), tostring(sys.feedback:GetVoicePackModeName() or "")
end

local function requestQuickSave()
  local h = getLiveRequestsHandler()
  if not h then return false, "no_handler" end
  local inCombat = false
  local tier = -1
  local locked = false
  pcall(function()
    local p = Game.GetPlayer()
    if p then
      inCombat = p:IsInCombat() == true
      tier = PlayerPuppet.GetSceneTier(p)
    end
  end)
  pcall(function()
    local slm = Game.GetSaveLocksManager()
    if slm then locked = slm:IsSavingLocked() == true end
  end)
  local ok, err = pcall(function() h:QuickSave() end)
  return ok, string.format("ok=%s inCombat=%s tier=%d locked=%s err=%s", tostring(ok), tostring(inCombat), tier, tostring(locked), tostring(err or ""))
end

local function reloadLatestQuickSaveStep(ctx, elapsed, dt)
  local rpc = Edgerunners2078Dev.rpc
  local st = ctx.data._ql
  if not st then
    st = { phase = "goto_menu", requestedGen = rpc.savesGen, preLoadId = getPlayerEntityIdStr(), settleAccum = 0.0, readyTicks = 0 }
    ctx.data._ql = st
  end

  if st.phase == "goto_menu" then
    if not isPreGameNow() then
      if not st.sentMenu then
        st.sentMenu = true
        rpc.saveController = nil
        rpc.savesList = {}
        rpc.saveMetaByName = {}
        rpc.saveMetaByIndex = {}
        st.requestedGen = rpc.savesGen
        local hMenu = getLiveRequestsHandler()
        if not hMenu then return "fail", "no_requests_handler" end
        pcall(function() hMenu:GotoMainMenu() end)
      end
      return "wait", "ql_waiting_main_menu"
    end
    st.phase = "request_saves"
    return "wait", "ql_on_main_menu"
  end

  if st.phase == "request_saves" then
    if not rpc.saveController then
      return "wait", "ql_waiting_save_controller"
    end
    if not st.requestedSaves then
      st.requestedSaves = true
      rpc.savesList = {}
      rpc.saveMetaByName = {}
      rpc.saveMetaByIndex = {}
      st.requestedGen = rpc.savesGen
      local hSaves = getLiveRequestsHandler()
      if hSaves then
        pcall(function() hSaves:RequestSavesForLoad() end)
      end
      return "wait", "ql_requested_saves"
    end
    if rpc.savesGen <= st.requestedGen then
      return "wait", "ql_waiting_saves_list"
    end
    local bestIdx, bestModded, bestName = nil, false, ""
    for i, name in ipairs(rpc.savesList) do
      if string.find(name, "^QuickSave%-") then
        bestIdx = i - 1
        local meta = rpc.saveMetaByName[name] or rpc.saveMetaByIndex[bestIdx]
        bestModded = (meta and meta.isModded == true) or false
        bestName = name
        break
      end
    end
    local hLoad = getLiveRequestsHandler()
    local okDisp, method = false, ""
    -- Prefer native LoadLastCheckpoint(false) (same as Continue/QuickLoad) so 5-slot QuickSave-0..4 ring-buffer wraparound always loads the newest F5 save
    if hLoad and (not bestModded) then
      local hasCp = false
      pcall(function() hasCp = (hLoad:HasLastCheckpoint() == true) end)
      if hasCp then
        local okCp = pcall(function() hLoad:LoadLastCheckpoint(false) end)
        if okCp then
          okDisp = true
          method = "LoadLastCheckpoint"
        end
      end
    end
    if not okDisp then
      if bestIdx == nil then
        return "fail", "no_quicksave_found_in_list"
      end
      okDisp, method = dispatchLoadSaveIndex(bestIdx, bestModded)
    end
    if not okDisp then
      return "fail", "quicksave_dispatch_failed:" .. tostring(method)
    end
    rpc.simAdvancingTicks = 0
    rpc.lastSimStamp = -1.0
    local top3 = string.format("%s,%s,%s", tostring(rpc.savesList[1] or ""), tostring(rpc.savesList[2] or ""), tostring(rpc.savesList[3] or ""))
    addCheck(ctx, "quickload_dispatched", true, string.format("%s %s idx=%s saveGen=%d top3=[%s]", tostring(method), tostring(bestName), tostring(bestIdx), tonumber(rpc.saveCompleteGen) or 0, top3))
    st.phase = "wait_ready"
    return "wait", "ql_loading_" .. tostring(bestName)
  end

  if st.phase == "wait_ready" then
    if isGameplayFullyReady() then
      st.settleAccum = st.settleAccum + dt
      st.readyTicks = st.readyTicks + 1
      if st.settleAccum >= 1.5 and st.readyTicks >= 20 then
        ctx.data._ql = nil
        return "done"
      end
      return "wait", "ql_settling_gameplay"
    else
      st.settleAccum = 0.0
      st.readyTicks = 0
      return "wait", "ql_waiting_gameplay_ready"
    end
  end

  return "wait", "ql_unknown"
end

local function reloadNamedSaveStep(ctx, targetName, elapsed, dt)
  local rpc = Edgerunners2078Dev.rpc
  local st = ctx.data._nsl
  if not st then
    st = { phase = "goto_menu", requestedGen = rpc.savesGen, preLoadId = getPlayerEntityIdStr(), settleAccum = 0.0, readyTicks = 0 }
    ctx.data._nsl = st
  end

  if st.phase == "goto_menu" then
    if not isPreGameNow() then
      if not st.sentMenu then
        st.sentMenu = true
        rpc.saveController = nil
        rpc.savesList = {}
        rpc.saveMetaByName = {}
        rpc.saveMetaByIndex = {}
        st.requestedGen = rpc.savesGen
        local hMenu = getLiveRequestsHandler()
        if not hMenu then return "fail", "no_requests_handler" end
        pcall(function() hMenu:GotoMainMenu() end)
      end
      return "wait", "nsl_waiting_main_menu"
    end
    st.phase = "request_saves"
    return "wait", "nsl_on_main_menu"
  end

  if st.phase == "request_saves" then
    if not rpc.saveController then
      return "wait", "nsl_waiting_save_controller"
    end
    if not st.requestedSaves then
      st.requestedSaves = true
      rpc.savesList = {}
      rpc.saveMetaByName = {}
      rpc.saveMetaByIndex = {}
      st.requestedGen = rpc.savesGen
      local hSaves = getLiveRequestsHandler()
      if hSaves then
        pcall(function() hSaves:RequestSavesForLoad() end)
      end
      return "wait", "nsl_requested_saves"
    end
    if rpc.savesGen <= st.requestedGen then
      return "wait", "nsl_waiting_saves_list"
    end
    local idx, isModded, resolvedName = resolveSaveTarget(targetName)
    if idx == nil then
      return "fail", "named_save_not_found:" .. tostring(targetName)
    end
    local okDisp, method = dispatchLoadSaveIndex(idx, isModded)
    if not okDisp then
      return "fail", "named_save_dispatch_failed:" .. tostring(method)
    end
    rpc.simAdvancingTicks = 0
    rpc.lastSimStamp = -1.0
    addCheck(ctx, "named_save_reload_dispatched", true, string.format("%s %s idx=%d", tostring(method), tostring(resolvedName), idx))
    st.phase = "wait_ready"
    return "wait", "nsl_loading_" .. tostring(resolvedName)
  end

  if st.phase == "wait_ready" then
    if isGameplayFullyReady() then
      st.settleAccum = st.settleAccum + dt
      st.readyTicks = st.readyTicks + 1
      if st.settleAccum >= 1.5 and st.readyTicks >= 20 then
        ctx.data._nsl = nil
        return "done"
      end
      return "wait", "nsl_settling_gameplay"
    else
      st.settleAccum = 0.0
      st.readyTicks = 0
      return "wait", "nsl_waiting_gameplay_ready"
    end
  end

  return "wait", "nsl_unknown"
end

local scenarioHelpers = {
  getSystems = getSystems,
  addCheck = addCheck,
  isGameplayFullyReady = isGameplayFullyReady,
  getSimTimeSec = getSimTimeSec,
  waitDelayStep = waitDelayStep,
  waitGameplayReadyStep = waitGameplayReadyStep,
  makeScreenshotStep = makeScreenshotStep,
  buildSnapshot = buildSnapshot,
  teleportPlayer = teleportPlayer,
  sendHardwareKeyStep = sendHardwareKeyStep,
  requestKeyHold = requestKeyHold,
  requestChord = requestChord,
  requestMouse = requestMouse,
  makeKeyHoldStep = makeKeyHoldStep,
  makeChordStep = makeChordStep,
  makeMouseStep = makeMouseStep,
  getDialogBlackboardState = getDialogBlackboardState,
  confirmDialogViaInput = confirmDialogViaInput,
  advanceGameTime = advanceGameTime,
  getNpcAttitude = getNpcAttitude,
  checkSafeZoneWeaponUnlocked = checkSafeZoneWeaponUnlocked,
  checkJournalEntryState = checkJournalEntryState,
  makeSmsReplyViaUiStep = makeSmsReplyViaUiStep,
  triggerSmsReply = triggerSmsReply,
  ensurePlayerFirearmEquipped = ensurePlayerFirearmEquipped,
  aimPlayerAtPosition = aimPlayerAtPosition,
  makeFirearmCombatStep = makeFirearmCombatStep,
  makeWalkThroughDoorwayStep = makeWalkThroughDoorwayStep,
  setHudHidden = setHudHiddenInternal,
  setTrafficSuppressed = setTrafficSuppressedInternal,
  isTrafficSuppressed = function() return Edgerunners2078Dev.rpc.qaTrafficSuppressed == true end,
  protectEntity = protectQaEntity,
  resetFppCamera = resetFppCameraInternal,
  markFppCameraDirty = function() Edgerunners2078Dev.rpc.fppCameraDirty = true end,
  setVoicePackMode = setVoicePackMode,
  killNpcByPlayer = killNpcByPlayer,
  damageNpcHealthPct = damageNpcHealthPct,
  hitNpcByPlayer = hitNpcByPlayer,
  dealPlayerHitDamage = dealPlayerHitDamage,
  pushForeignDialogHub = pushForeignDialogHub,
  clearForeignDialogHub = clearForeignDialogHub,
  setFreeRoamSceneTier1 = setFreeRoamSceneTier1,
  requestQuickSave = requestQuickSave,
  getSaveCompleteState = function()
    local rpc = Edgerunners2078Dev.rpc
    return {
      gen = rpc.saveCompleteGen or 0,
      lastSaveSuccess = (rpc.lastSaveSuccess == true),
      locks = tostring(rpc.lastSaveLocks or ""),
      handleQuickSaveCount = rpc.handleQuickSaveCount or 0
    }
  end,
  reloadLatestQuickSaveStep = reloadLatestQuickSaveStep,
  reloadNamedSaveStep = reloadNamedSaveStep,
  getPlayerEntityIdStr = getPlayerEntityIdStr,
  isPreGameNow = isPreGameNow,
  isInMenuNow = isInMenuNow
}

-- ---------------------------------------------------------------------------
-- Ready Heartbeat & RPC Command Dispatch
-- ---------------------------------------------------------------------------

local function writeReadyStatus()
  local rpc = Edgerunners2078Dev.rpc
  writeJsonAtomic(rpc.readyFile, {
    ready = true,
    rpcVersion = rpc.version,
    scenariosLoaded = (Scenarios ~= nil),
    inEngagement = (rpc.inEngagement == true),
    inInitUser = (rpc.inInitUser == true),
    inInitialLoading = (rpc.inInitialLoading == true),
    inLoadingScreen = (rpc.inLoadingScreen == true),
    loadingSkipReady = (rpc.loadingSkipReady == true),
    onMainMenu = (rpc.onMainMenu == true),
    simAdvancing = (rpc.simAdvancingTicks >= 3),
    isPreGame = isPreGameNow(),
    inMenu = isInMenuNow(),
    activeTask = rpc.activeTask and rpc.activeTask.name or "",
    pidTime = os.time()
  })
end

local function handleRpcCommand(cmd)
  local id = tostring(cmd.id or "0")
  local action = tostring(cmd.cmd or cmd.action or "")
  local rpc = Edgerunners2078Dev.rpc

  if action == "ping" or action == "status" then
    writeJsonAtomic(rpc.resultFile, {
      id = id,
      ok = true,
      scenario = action,
      durationSec = 0.0,
      checks = { { name = "rpc_alive", ok = true, detail = rpc.version } },
      metrics = {
        activeTask = rpc.activeTask and rpc.activeTask.name or "",
        savesCount = #rpc.savesList,
        simAdvancingTicks = rpc.simAdvancingTicks,
        catalogCount = (Scenarios and type(Scenarios.catalog) == "table") and #Scenarios.catalog or 0
      },
      snapshot = buildSnapshot()
    })
    return
  end

  if action == "cancel" then
    if rpc.activeTask then
      finishActiveTask(false, "Cancelled by RPC")
    else
      pcall(cleanupActiveTaskState)
    end
    writeJsonAtomic(rpc.resultFile, { id = id, ok = true, scenario = "cancel", durationSec = 0.0, checks = {}, metrics = {}, snapshot = buildSnapshot() })
    return
  end

  if action == "list_saves" then
    writeJsonAtomic(rpc.resultFile, {
      id = id,
      ok = true,
      scenario = "list_saves",
      durationSec = 0.0,
      checks = {},
      metrics = { saves = rpc.savesList, savesGen = rpc.savesGen },
      snapshot = buildSnapshot()
    })
    return
  end

  if action == "set_facts" then
    local qs = Game.GetQuestsSystem()
    local applied = 0
    if qs and type(cmd.facts) == "table" then
      for k, v in pairs(cmd.facts) do
        qs:SetFact(CName.new(tostring(k)), tonumber(v) or 0)
        applied = applied + 1
      end
    end
    writeJsonAtomic(rpc.resultFile, {
      id = id,
      ok = true,
      scenario = "set_facts",
      durationSec = 0.0,
      checks = { { name = "facts_applied", ok = true, detail = tostring(applied) } },
      metrics = { applied = applied },
      snapshot = buildSnapshot()
    })
    return
  end

  if action == "set_voice_pack_mode" then
    local reqMode = tostring(cmd.mode or cmd.voicePackMode or "FrenchVanilla")
    local okMode, activeMode = setVoicePackMode(reqMode)
    writeJsonAtomic(rpc.resultFile, {
      id = id,
      ok = (okMode == true),
      scenario = "set_voice_pack_mode",
      durationSec = 0.0,
      checks = { { name = "voice_pack_mode_set", ok = (okMode == true), detail = string.format("req=%s active=%s", reqMode, tostring(activeMode)) } },
      metrics = { requestedMode = reqMode, activeMode = activeMode },
      snapshot = buildSnapshot(),
      error = (not okMode) and ("Failed to set voicePackMode: " .. reqMode) or nil
    })
    return
  end

  if action == "dump_live" then
    writeJsonAtomic(rpc.resultFile, {
      id = id,
      ok = true,
      scenario = "dump_live",
      durationSec = 0.0,
      checks = {},
      metrics = {},
      snapshot = buildSnapshot()
    })
    return
  end

  if action == "exit_game" then
    pcall(cleanupActiveTaskState)
    writeJsonAtomic(rpc.resultFile, {
      id = id,
      ok = true,
      scenario = "exit_game",
      durationSec = 0.0,
      checks = { { name = "exit_dispatched", ok = true, detail = "ExitGame" } },
      metrics = {},
      snapshot = {}
    })
    local h = getLiveRequestsHandler()
    if h then
      pcall(function() h:ExitGame() end)
    end
    return
  end

  if rpc.activeTask ~= nil then
    writeJsonAtomic(rpc.resultFile, {
      id = id,
      ok = false,
      scenario = action,
      durationSec = 0.0,
      checks = {},
      metrics = {},
      error = "Busy running active task: " .. tostring(rpc.activeTask.name)
    })
    return
  end

  if action == "teleport" then
    local tx = tonumber(cmd.x) or 0.0
    local ty = tonumber(cmd.y) or 0.0
    local tz = tonumber(cmd.z) or 0.0
    local tyaw = tonumber(cmd.yaw) or 0.0
    local indoor = (cmd.indoor == true)
    startAsyncTask(id, "teleport", {
      {
        name = "dispatch_teleport",
        timeout = 10.0,
        abortOnTimeout = true,
        run = function(ctx)
          local sys = getSystems()
          if not sys.cast then return "wait", "waiting_cast_sys" end
          teleportPlayer(tx, ty, tz, tyaw, indoor)
          addCheck(ctx, "teleport_dispatched", true, string.format("(%.2f,%.2f,%.2f) indoor=%s", tx, ty, tz, tostring(indoor)))
          return "done"
        end
      },
      {
        name = "settle_teleport",
        timeout = 12.0,
        abortOnTimeout = false,
        run = function(_, elapsed)
          if elapsed < 1.0 then return "wait", "settling" end
          local sys = getSystems()
          if sys.encounter and sys.encounter:IsGroundSnapActive() then
            return "wait", "ground_snap_active"
          end
          return "done"
        end
      }
    })
    return
  end

  if action == "load_save" then
    local targetName = tostring(cmd.saveName or "")
    if targetName == "" then
      writeJsonAtomic(rpc.resultFile, { id = id, ok = false, scenario = "load_save", error = "load_save requires saveName" })
      return
    end
    local readyTimeout = tonumber(cmd.timeoutSec) or 90.0
    local preLoadPlayerId = getPlayerEntityIdStr()
    rpc.savesList = {}
    rpc.saveMetaByName = {}
    rpc.saveMetaByIndex = {}
    local initialGen = rpc.savesGen
    startAsyncTask(id, "load_save", {
      {
        name = "request_and_dispatch_load",
        timeout = 45.0,
        abortOnTimeout = true,
        run = function(ctx)
          if ctx.data.requestedGen == nil then
            ctx.data.requestedGen = initialGen
          end
          if not isPreGameNow() then
            if not ctx.data.goingToMenu then
              ctx.data.goingToMenu = true
              ctx.data.requestedSaves = false
              rpc.saveController = nil
              rpc.savesList = {}
              rpc.saveMetaByName = {}
              rpc.saveMetaByIndex = {}
              ctx.data.requestedGen = rpc.savesGen
              local hMenu = getLiveRequestsHandler()
              if hMenu then
                pcall(function() hMenu:GotoMainMenu() end)
              end
            end
            return "wait", "waiting_main_menu_transition"
          end
          if not rpc.saveController then
            return "wait", "waiting_save_controller"
          end
          if not ctx.data.requestedSaves then
            ctx.data.requestedSaves = true
            rpc.savesList = {}
            rpc.saveMetaByName = {}
            rpc.saveMetaByIndex = {}
            ctx.data.requestedGen = rpc.savesGen
            local hSaves = getLiveRequestsHandler()
            if hSaves then
              pcall(function() hSaves:RequestSavesForLoad() end)
            end
            return "wait", "requested_fresh_save_list"
          end
          if rpc.savesGen <= ctx.data.requestedGen then
            return "wait", "waiting_fresh_save_list_gen"
          end
          local idx, isModded, resolvedName = resolveSaveTarget(targetName)
          if idx ~= nil then
            local okDisp, method = dispatchLoadSaveIndex(idx, isModded)
            if okDisp then
              rpc.simAdvancingTicks = 0
              rpc.lastSimStamp = -1.0
              ctx.data.preLoadPlayerId = preLoadPlayerId
              ctx.metrics.saveIndex = idx
              ctx.metrics.saveName = resolvedName
              ctx.metrics.isModded = isModded
              ctx.metrics.dispatchMethod = method
              addCheck(ctx, "load_dispatched", true, string.format("%s idx=%d modded=%s", method, idx, tostring(isModded)))
              return "done"
            end
          end
          return "wait", "waiting_for_save_name_in_fresh_list"
        end
      },
      {
        name = "require_session_transition",
        timeout = 20.0,
        abortOnTimeout = true,
        run = function(ctx)
          local curId = getPlayerEntityIdStr()
          if isPreGameNow() or isInMenuNow() or Game.GetPlayer() == nil or (ctx.data.preLoadPlayerId ~= "" and curId ~= ctx.data.preLoadPlayerId) then
            addCheck(ctx, "session_transition_observed", true, string.format("preGame=%s inMenu=%s", tostring(isPreGameNow()), tostring(isInMenuNow())))
            return "done"
          end
          return "wait", "waiting_session_transition"
        end
      },
      {
        name = "post_load_readiness_barrier",
        timeout = readyTimeout,
        abortOnTimeout = true,
        run = function(ctx, _, dt)
          if isGameplayFullyReady() then
            ctx.data.settleAccum = (ctx.data.settleAccum or 0.0) + dt
            ctx.data.readyTicks = (ctx.data.readyTicks or 0) + 1
            if ctx.data.settleAccum >= 1.5 and ctx.data.readyTicks >= 30 then
              addCheck(ctx, "gameplay_ready_barrier", true, string.format("settled_%.2fs_%dticks", ctx.data.settleAccum, ctx.data.readyTicks))
              return "done"
            end
            return "wait", "settling_gameplay"
          else
            ctx.data.settleAccum = 0.0
            ctx.data.readyTicks = 0
            return "wait", "waiting_gameplay_ready"
          end
        end
      }
    })
    return
  end

  if action == "reload_scenarios" then
    local okRel, relErr = reloadScenarios()
    writeJsonAtomic(rpc.resultFile, {
      id = id,
      ok = (okRel == true),
      scenario = "reload_scenarios",
      durationSec = 0.0,
      checks = { { name = "scenarios_reloaded", ok = (okRel == true), detail = tostring(relErr or "ok") } },
      metrics = { scenariosLoaded = (Scenarios ~= nil) },
      error = (not okRel) and tostring(relErr) or nil
    })
    return
  end

  if action == "run_scenario" then
    local scName = tostring(cmd.scenario or "")
    local okRel, relErr = reloadScenarios()
    if not okRel or not Scenarios then
      writeJsonAtomic(rpc.resultFile, { id = id, ok = false, scenario = scName, error = "scenarios.lua reload failed: " .. tostring(relErr or lastScenarioLoadError or "unknown") })
      return
    end
    local params = type(cmd.params) == "table" and cmd.params or {}
    if type(params.voicePackMode) == "string" and params.voicePackMode ~= "" then
      pcall(setVoicePackMode, params.voicePackMode)
    end
    resetQaSuppressionCounters()
    local okBuild, stepsOrErr, buildErr = pcall(Scenarios.build, scName, scenarioHelpers, params)
    if not okBuild then
      writeJsonAtomic(rpc.resultFile, { id = id, ok = false, scenario = scName, error = "scenarios.lua build error: " .. tostring(stepsOrErr) })
      return
    end
    local steps = stepsOrErr
    if not steps then
      writeJsonAtomic(rpc.resultFile, { id = id, ok = false, scenario = scName, error = tostring(buildErr or ("Unknown scenario: " .. scName)) })
      return
    end
    startAsyncTask(id, scName, steps)
    if shouldAutoSuppressTraffic(scName, params) then
      pcall(setTrafficSuppressedInternal, true)
    end
    return
  end

  writeJsonAtomic(rpc.resultFile, { id = id, ok = false, scenario = action, error = "Unknown RPC cmd: " .. action })
end

-- ---------------------------------------------------------------------------
-- Menu, Save, Loading & MessengerDialogViewController Observers (Patch 2.51)
-- ---------------------------------------------------------------------------

local function registerSaveLoadObservers()
  local rpc = Edgerunners2078Dev.rpc

  local function captureHandler(self)
    local ok, h = pcall(function() return self:GetSystemRequestsHandler() end)
    if ok and h then rpc.requestsHandler = h end
  end

  local function captureSavesList(saves)
    local list = {}
    if saves then
      for i, s in ipairs(saves) do
        list[i] = tostring(s)
      end
    end
    rpc.savesList = list
    rpc.savesGen = rpc.savesGen + 1
  end

  local function captureSaveMeta(info)
    if not info then return end
    local ok, meta = pcall(function()
      return {
        saveIndex = tonumber(info.saveIndex) or -1,
        internalName = tostring(info.internalName or ""),
        isModded = (info.isModded == true),
        isValid = (info.isValid == true)
      }
    end)
    if ok and meta and meta.saveIndex >= 0 then
      if meta.internalName ~= "" then
        rpc.saveMetaByName[meta.internalName] = meta
      end
      rpc.saveMetaByIndex[meta.saveIndex] = meta
    end
  end

  ObserveAfter("SingleplayerMenuGameController", "OnInitialize", function(self)
    captureHandler(self)
    rpc.saveController = self
    rpc.onMainMenu = true
    rpc.inEngagement = false
    rpc.inInitUser = false
    rpc.inInitialLoading = false
    rpc.loadingSkipReady = false
    rpc.simAdvancingTicks = 0
    rpc.lastSimStamp = -1.0
    writeReadyStatus()
  end)
  Observe("SingleplayerMenuGameController", "OnUninitialize", function()
    rpc.saveController = nil
    rpc.onMainMenu = false
    writeReadyStatus()
  end)
  ObserveAfter("SingleplayerMenuGameController", "OnSavesForLoadReady", function(self, saves)
    captureHandler(self)
    rpc.saveController = self
    captureSavesList(saves)
  end)
  ObserveAfter("SingleplayerMenuGameController", "OnSaveMetadataReady", function(_, info)
    captureSaveMeta(info)
  end)

  ObserveAfter("LoadGameMenuGameController", "OnInitialize", function(self)
    captureHandler(self)
    rpc.saveController = self
  end)
  Observe("LoadGameMenuGameController", "OnUninitialize", function()
    rpc.saveController = nil
  end)
  ObserveAfter("LoadGameMenuGameController", "OnSavesForLoadReady", function(self, saves)
    captureHandler(self)
    rpc.saveController = self
    captureSavesList(saves)
  end)
  ObserveAfter("LoadGameMenuGameController", "OnSaveMetadataReady", function(_, info)
    captureSaveMeta(info)
  end)

  ObserveAfter("gameuiInGameMenuGameController", "OnInitialize", function(self)
    captureHandler(self)
  end)

  local function serializeSaveLocks(locks)
    local parts = {}
    pcall(function()
      if locks then
        for _, lk in ipairs(locks) do
          local r = ""
          pcall(function() r = tostring(lk.reason) end)
          if r == "" then r = tostring(lk) end
          parts[#parts + 1] = r
        end
      end
    end)
    return table.concat(parts, ",")
  end

  local function recordSavingComplete(success, locks)
    rpc.saveCompleteGen = (rpc.saveCompleteGen or 0) + 1
    rpc.lastSaveSuccess = (success == true)
    rpc.lastSaveLocks = serializeSaveLocks(locks)
  end

  pcall(function()
    ObserveAfter("gameuiInGameMenuGameController", "OnSavingComplete", function(_, success, locks)
      recordSavingComplete(success, locks)
    end)
  end)
  pcall(function()
    Observe("inkSystemRequestsHandler", "OnSavingComplete", function(_, success, locks)
      recordSavingComplete(success, locks)
    end)
  end)
  pcall(function()
    ObserveAfter("gameuiInGameMenuGameController", "HandleQuickSave", function()
      rpc.handleQuickSaveCount = (rpc.handleQuickSaveCount or 0) + 1
    end)
  end)

  ObserveAfter("NewHudPhoneGameController", "OnInitialize", function(self)
    rpc.hudPhoneCtrl = self
  end)
  ObserveAfter("NewHudPhoneGameController", "OnPlayerAttach", function(self)
    rpc.hudPhoneCtrl = self
  end)
  Observe("NewHudPhoneGameController", "OnUninitialize", function()
    rpc.hudPhoneCtrl = nil
  end)

  ObserveAfter("PhoneMessagePopupGameController", "OnInitialize", function(self)
    rpc.smsPopupCtrl = self
    pcall(function()
      if self.m_dialogViewController then rpc.messengerDialogCtrl = self.m_dialogViewController end
    end)
  end)
  ObserveAfter("PhoneMessagePopupGameController", "SetupData", function(self)
    rpc.smsPopupCtrl = self
    pcall(function()
      if self.m_dialogViewController then rpc.messengerDialogCtrl = self.m_dialogViewController end
    end)
  end)
  Observe("PhoneMessagePopupGameController", "OnUninitialize", function()
    rpc.smsPopupCtrl = nil
  end)

  ObserveAfter("MessengerDialogViewController", "OnInitialize", function(self)
    rpc.messengerDialogCtrl = self
  end)
  ObserveAfter("MessengerDialogViewController", "ShowDialog", function(self)
    rpc.messengerDialogCtrl = self
  end)
  ObserveAfter("MessengerDialogViewController", "ShowThread", function(self)
    rpc.messengerDialogCtrl = self
  end)
  ObserveAfter("MessengerDialogViewController", "UpdateData", function(self)
    rpc.messengerDialogCtrl = self
  end)
  Observe("MessengerDialogViewController", "OnUninitialize", function()
    rpc.messengerDialogCtrl = nil
  end)

  ObserveAfter("EngagementScreenGameController", "OnInitialize", function()
    rpc.inEngagement = true
    writeReadyStatus()
  end)
  ObserveAfter("EngagementScreenGameController", "OnUninitialize", function()
    rpc.inEngagement = false
    writeReadyStatus()
  end)

  ObserveAfter("InitializeUserScreenGameController", "OnInitialize", function()
    rpc.inInitUser = true
    writeReadyStatus()
  end)
  ObserveAfter("InitializeUserScreenGameController", "OnUninitialize", function()
    rpc.inInitUser = false
    writeReadyStatus()
  end)

  ObserveAfter("InitialLoadingScreenLogicController", "OnInitialize", function()
    rpc.inInitialLoading = true
    rpc.loadingSkipReady = false
    rpc.simAdvancingTicks = 0
    rpc.lastSimStamp = -1.0
    writeReadyStatus()
  end)
  ObserveAfter("InitialLoadingScreenLogicController", "OnAnimReadyForLoadingSkipEvent", function(self)
    rpc.loadingSkipReady = true
    writeReadyStatus()
    pcall(function() self:OnAnimReadyForLoadingSkip() end)
  end)

  ObserveAfter("PatchNotesGameController", "OnInitialize", function(self)
    pcall(function() self:Close() end)
  end)

  pcall(function()
    ObserveAfter("LoadingScreenProgressBarController", "OnInitialize", function()
      rpc.inLoadingScreen = true
      rpc.simAdvancingTicks = 0
      rpc.lastSimStamp = -1.0
      writeReadyStatus()
    end)
    ObserveAfter("LoadingScreenProgressBarController", "SetProgress", function(_, progress)
      if type(progress) == "number" and progress < 0.99 then
        rpc.inLoadingScreen = true
        rpc.simAdvancingTicks = 0
        rpc.lastSimStamp = -1.0
      end
    end)
    Observe("LoadingScreenProgressBarController", "OnUninitialize", function()
      rpc.inLoadingScreen = false
      writeReadyStatus()
    end)
  end)

  pcall(function()
    ObserveAfter("LoadingScreenLogicController", "OnInitialize", function()
      rpc.inLoadingScreen = true
      rpc.simAdvancingTicks = 0
      rpc.lastSimStamp = -1.0
      writeReadyStatus()
    end)
    Observe("LoadingScreenLogicController", "OnUninitialize", function()
      rpc.inLoadingScreen = false
      writeReadyStatus()
    end)
  end)
end

-- ---------------------------------------------------------------------------
-- CET Lifecycle Hooks
-- ---------------------------------------------------------------------------

registerForEvent("onInit", function()
  reloadScenarios()
  registerSaveLoadObservers()
  writeReadyStatus()
  print("[Edgerunners2078Dev] File-RPC v2.1 initialized (sharded scenarios.lua reload + pure in-RAM QA suppression).")
end)

registerForEvent("onShutdown", function()
  pcall(cleanupActiveTaskState)
end)

registerForEvent("onUpdate", function(rawDt)
  local dt = tonumber(rawDt) or 0.016
  if dt > 0.25 then dt = 0.25 end
  if dt < 0.0 then dt = 0.0 end

  local rpc = Edgerunners2078Dev.rpc

  -- Track EngineTime.ToFloat(Game.GetSimTime()) outside pre-game / menu
  if not isPreGameNow() and not isInMenuNow() and Game.GetPlayer() ~= nil then
    local simSec = getSimTimeSec()
    if simSec > (rpc.lastSimStamp + 0.001) then
      rpc.simAdvancingTicks = rpc.simAdvancingTicks + 1
      rpc.lastSimStamp = simSec
      if rpc.simAdvancingTicks >= 3 then
        rpc.inInitialLoading = false
        rpc.inLoadingScreen = false
        rpc.inEngagement = false
        rpc.inInitUser = false
      end
    end
  end

  -- Heartbeat gitl_ready.json (0.5s active/loading, 2.0s idle)
  rpc.readyAccum = rpc.readyAccum + dt
  local hbInterval = (rpc.inEngagement or rpc.inInitUser or rpc.inInitialLoading or rpc.inLoadingScreen or rpc.loadingSkipReady or rpc.activeTask ~= nil) and 0.5 or 2.0
  if rpc.readyAccum >= hbInterval then
    rpc.readyAccum = 0.0
    writeReadyStatus()
  end

  -- Poll gitl_cmd.json every 0.15s
  rpc.pollAccum = rpc.pollAccum + dt
  if rpc.pollAccum >= rpc.pollInterval then
    rpc.pollAccum = 0.0
    local cmd = consumeJsonFile(rpc.cmdFile)
    if cmd then
      local okRpc, errRpc = pcall(handleRpcCommand, cmd)
      if not okRpc then
        pcall(cleanupActiveTaskState)
        writeJsonAtomic(rpc.resultFile, {
          id = tostring(cmd.id or "error"),
          ok = false,
          scenario = tostring(cmd.cmd or cmd.action or "error"),
          error = "Unhandled RPC error: " .. tostring(errRpc)
        })
      end
    end
  end

  -- Pure in-RAM traffic/crowd/NCPD sweep (0.25s + >10m teleport)
  if rpc.qaTrafficSuppressed and not isPreGameNow() and not isInMenuNow() and not rpc.inInitialLoading and not rpc.inLoadingScreen then
    local forceSweep = false
    local okTp, vp = pcall(function()
      local pl = Game.GetPlayer()
      return pl and pl:GetWorldPosition() or nil
    end)
    if okTp and vp then
      if rpc.qaLastSweepPos == nil then
        forceSweep = true
      else
        local dx = vp.x - rpc.qaLastSweepPos.x
        local dy = vp.y - rpc.qaLastSweepPos.y
        local dz = vp.z - rpc.qaLastSweepPos.z
        if (dx * dx + dy * dy + dz * dz) > 100.0 then
          forceSweep = true
        end
      end
    end
    rpc.qaTrafficSweepAccum = rpc.qaTrafficSweepAccum + dt
    if forceSweep or rpc.qaTrafficSweepAccum >= 0.25 then
      rpc.qaTrafficSweepAccum = 0.0
      sweepQaAmbientTrafficAndCrowds()
    end
  end

  -- Advance active async task
  local task = rpc.activeTask
  if task then
    task.elapsedTotal = task.elapsedTotal + dt
    task.stepElapsed = task.stepElapsed + dt
    local step = task.steps[task.stepIdx]
    if not step then
      finishActiveTask(true, nil)
      return
    end
    local okRun, status, detail = pcall(step.run, task.ctx, task.stepElapsed, dt)
    if not okRun then
      addCheck(task.ctx, step.name, false, "lua_error: " .. tostring(status))
      finishActiveTask(false, tostring(status))
      return
    end
    if status == "done" then
      task.stepIdx = task.stepIdx + 1
      task.stepElapsed = 0.0
      if task.stepIdx > #task.steps then
        finishActiveTask(true, nil)
      end
    elseif status == "fail" or status == "abort" then
      addCheck(task.ctx, step.name, false, tostring(detail or "step_failed"))
      finishActiveTask(false, tostring(detail or "step_failed"))
    elseif task.stepElapsed >= (step.timeout or 30.0) then
      addCheck(task.ctx, step.name .. "_timeout", false, tostring(detail or "timeout"))
      if step.abortOnTimeout then
        finishActiveTask(false, "Timeout in step " .. tostring(step.name) .. ": " .. tostring(detail or ""))
      else
        task.stepIdx = task.stepIdx + 1
        task.stepElapsed = 0.0
        if task.stepIdx > #task.steps then
          finishActiveTask(true, nil)
        end
      end
    end
  end
end)

return Edgerunners2078Dev

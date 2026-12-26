-- Edgerunners 2078 - Dev-Only CET 1.39 File-RPC v2 Harness
-- Strictly dev-only for automated Game-in-the-Loop (GITL) testing.
-- Standalone cb2078 dev harness.

local Edgerunners2078Dev = {
  rpc = {
    version = "2.0.0",
    pollInterval = 0.15,
    pollAccum = 0.0,
    readyAccum = 0.0,
    cmdFile = "gitl_cmd.json",
    resultFile = "gitl_result.json",
    readyFile = "gitl_ready.json",
    ssReqFile = "gitl_screenshot_req.json",
    ssAckFile = "gitl_screenshot_ack.json",
    activeTask = nil,
    requestsHandler = nil,
    saveController = nil,
    savesList = {},
    savesGen = 0,
    saveMetaByName = {},
    saveMetaByIndex = {},
    inEngagement = false,
    inInitUser = false,
    inInitialLoading = false,
    loadingSkipReady = false,
    onMainMenu = false,
    simAdvancingTicks = 0,
    lastSimStamp = -1.0
  }
}

local Scenarios = nil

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
-- Engine / System Accessors (Edgerunners2078 Systems Only)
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
  if rpc.requestsHandler then
    return rpc.requestsHandler
  end
  local ok, h = pcall(function() return Game.GetSystemRequestsHandler() end)
  if ok and h then
    rpc.requestsHandler = h
    return h
  end
  return nil
end

local function isGameplayFullyReady()
  local rpc = Edgerunners2078Dev.rpc
  if rpc.inInitialLoading or rpc.inEngagement or rpc.inInitUser then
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

local function buildSnapshot()
  local sys = getSystems()
  local snap = {
    systems = {
      state = (sys.state ~= nil),
      cast = (sys.cast ~= nil),
      feedback = (sys.feedback ~= nil),
      encounter = (sys.encounter ~= nil)
    },
    isPreGame = isPreGameNow(),
    inMenu = isInMenuNow()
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
  return snap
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
-- Async Task Runner + Screenshot Handshake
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

local function makeScreenshotStep(phase)
  return {
    name = "screenshot_" .. tostring(phase),
    timeout = 18.0,
    abortOnTimeout = false,
    run = function(ctx, elapsed)
      if not ctx.data._ssSent then
        local sys = getSystems()
        local settling = (sys.cast and sys.cast:IsIndoorTeleportSettling() == true) or false
        local readyNow = isGameplayFullyReady() and (not settling) and (Edgerunners2078Dev.rpc.simAdvancingTicks >= 10)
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
        os.remove(Edgerunners2078Dev.rpc.ssAckFile)
        writeJsonAtomic(Edgerunners2078Dev.rpc.ssReqFile, {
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
        addCheck(ctx, "screenshot_" .. tostring(phase), ack.ok == true, tostring(ack.detail or "captured"))
        return "done"
      end
      return "wait", "waiting_screenshot_ack"
    end
  }
end

local scenarioHelpers = {
  getSystems = getSystems,
  addCheck = addCheck,
  isGameplayFullyReady = isGameplayFullyReady,
  makeScreenshotStep = makeScreenshotStep,
  buildSnapshot = buildSnapshot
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
    loadingSkipReady = (rpc.loadingSkipReady == true),
    onMainMenu = (rpc.onMainMenu == true),
    simAdvancing = (rpc.simAdvancingTicks >= 3),
    isPreGame = isPreGameNow(),
    inMenu = isInMenuNow(),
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
        simAdvancingTicks = rpc.simAdvancingTicks
      },
      snapshot = buildSnapshot()
    })
    return
  end

  if action == "cancel" then
    if rpc.activeTask then
      finishActiveTask(false, "Cancelled by RPC")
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
          sys.cast:TeleportPlayerTo(tx, ty, tz, tyaw, indoor)
          addCheck(ctx, "teleport_dispatched", true, string.format("(%.2f,%.2f,%.2f) indoor=%s", tx, ty, tz, tostring(indoor)))
          return "done"
        end
      },
      {
        name = "settle_teleport",
        timeout = 12.0,
        abortOnTimeout = false,
        run = function(ctx, elapsed)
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
        run = function(ctx, elapsed, dt)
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

  if action == "run_scenario" then
    local scName = tostring(cmd.scenario or "")
    if not Scenarios then
      writeJsonAtomic(rpc.resultFile, { id = id, ok = false, scenario = scName, error = "scenarios.lua failed to load" })
      return
    end
    local steps = Scenarios.build(scName, scenarioHelpers, cmd.params)
    if not steps then
      writeJsonAtomic(rpc.resultFile, { id = id, ok = false, scenario = scName, error = "Unknown scenario: " .. scName })
      return
    end
    startAsyncTask(id, scName, steps)
    return
  end

  writeJsonAtomic(rpc.resultFile, { id = id, ok = false, scenario = action, error = "Unknown RPC cmd: " .. action })
end

-- ---------------------------------------------------------------------------
-- Menu, Save & Loading Observers (CET 1.39 Patch 2.51 RTTI Names)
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
  Observe("SingleplayerMenuGameController", "OnUninitialize", function(self)
    rpc.saveController = nil
    rpc.onMainMenu = false
    writeReadyStatus()
  end)
  ObserveAfter("SingleplayerMenuGameController", "OnSavesForLoadReady", function(self, saves)
    captureHandler(self)
    rpc.saveController = self
    captureSavesList(saves)
  end)
  ObserveAfter("SingleplayerMenuGameController", "OnSaveMetadataReady", function(self, info)
    captureSaveMeta(info)
  end)

  ObserveAfter("LoadGameMenuGameController", "OnInitialize", function(self)
    captureHandler(self)
    rpc.saveController = self
  end)
  Observe("LoadGameMenuGameController", "OnUninitialize", function(self)
    rpc.saveController = nil
  end)
  ObserveAfter("LoadGameMenuGameController", "OnSavesForLoadReady", function(self, saves)
    captureHandler(self)
    rpc.saveController = self
    captureSavesList(saves)
  end)
  ObserveAfter("LoadGameMenuGameController", "OnSaveMetadataReady", function(self, info)
    captureSaveMeta(info)
  end)

  ObserveAfter("gameuiInGameMenuGameController", "OnInitialize", function(self)
    captureHandler(self)
  end)

  ObserveAfter("EngagementScreenGameController", "OnInitialize", function(self)
    rpc.inEngagement = true
    writeReadyStatus()
  end)
  ObserveAfter("EngagementScreenGameController", "OnUninitialize", function(self)
    rpc.inEngagement = false
    writeReadyStatus()
  end)

  ObserveAfter("InitializeUserScreenGameController", "OnInitialize", function(self)
    rpc.inInitUser = true
    writeReadyStatus()
  end)
  ObserveAfter("InitializeUserScreenGameController", "OnUninitialize", function(self)
    rpc.inInitUser = false
    writeReadyStatus()
  end)

  ObserveAfter("InitialLoadingScreenLogicController", "OnInitialize", function(self)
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
end

-- ---------------------------------------------------------------------------
-- CET Lifecycle Hooks
-- ---------------------------------------------------------------------------

registerForEvent("onInit", function()
  local okSc, modSc = pcall(require, "scenarios")
  if okSc then
    Scenarios = modSc
  else
    print("[Edgerunners2078Dev] Failed to load scenarios.lua: " .. tostring(modSc))
  end
  registerSaveLoadObservers()
  writeReadyStatus()
  print("[Edgerunners2078Dev] File-RPC v2 initialized.")
end)

registerForEvent("onUpdate", function(rawDt)
  local dt = tonumber(rawDt) or 0.016
  if dt > 0.25 then dt = 0.25 end
  if dt < 0.0 then dt = 0.0 end

  local rpc = Edgerunners2078Dev.rpc

  -- Track EngineTime.ToFloat(Game.GetSimTime()) outside pre-game / menu
  if not isPreGameNow() and not isInMenuNow() and Game.GetPlayer() ~= nil then
    local okSim, simSec = pcall(function() return EngineTime.ToFloat(Game.GetSimTime()) end)
    if okSim and type(simSec) == "number" then
      if simSec > (rpc.lastSimStamp + 0.001) then
        rpc.simAdvancingTicks = rpc.simAdvancingTicks + 1
        rpc.lastSimStamp = simSec
        if rpc.simAdvancingTicks >= 3 then
          rpc.inInitialLoading = false
          rpc.inEngagement = false
          rpc.inInitUser = false
        end
      end
    end
  end

  -- Heartbeat gitl_ready.json every 0.5s
  rpc.readyAccum = rpc.readyAccum + dt
  if rpc.readyAccum >= 0.5 then
    rpc.readyAccum = 0.0
    writeReadyStatus()
  end

  -- Poll gitl_cmd.json every 0.15s
  rpc.pollAccum = rpc.pollAccum + dt
  if rpc.pollAccum >= rpc.pollInterval then
    rpc.pollAccum = 0.0
    local cmd = consumeJsonFile(rpc.cmdFile)
    if cmd then
      handleRpcCommand(cmd)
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
    elseif status == "fail" then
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

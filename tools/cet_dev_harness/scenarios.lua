-- Edgerunners 2078 - Sharded GITL Scenario Router (Dev-Only CET 1.39)
-- Uses pure loadfile("scenarios/<mod>.lua") + pcall (strictly CET sandbox-safe).
-- Fail-closed duplicate-registration and catalog completeness validation.

local Scenarios = {}

Scenarios.catalog = {
  "s0_q204_gate_and_boot",
  "step1_lucy_wait1_vik_wakeup",
  "step2_prep_and_lucy_wait2",
  "step3_branch2_flathead_penthouse_murder",
  "step3_branch1_king_dead_metal_detector",
  "step3_branch3_no_flathead_loud",
  "step4_notell_motel_and_traps",
  "step4_kiwi_alive_verdict_revoke_and_burnout",
  "step4_kiwi_dead_branch_complete",
  -- F4 (audio_vo_probes):
  "vo_manifest_43_durations_and_packs",
  "vo_playback_cutoff_pause_and_gender",
  "vo_hud_subtitle_lifecycle",
  -- F5 (act1_organic_probes, act2_prep_probes):
  "freeroam_organic_kickoff",
  "gp_q204_and_cb2076_coinstall_gates",
  "gp_act1_warmups_real_combat",
  "gp_act1_lucy_wait1_time_and_hub",
  "gp_act2_sms_ui_and_spatial_ignores",
  "gp_act2_allfoods_and_meredith_escape",
  "gp_act2_judy_safezone_and_retreat",
  -- F6 (act3_konpeki_probes, act4_motel_kiwi_reload_probes, onrestored_reload_probes):
  "gp_act3_konpeki_doors_branch2_and_escape",
  "gp_act3_konpeki_branch1_and_branch3",
  "gp_act4_notell_door_bosses_and_corridor",
  "gp_act4_real_lethal_flatline",
  "gp_act4_kiwi_verdict_and_kiwi_dead",
  "gp_onrestored_save_reload_matrix",
  -- F7 (visual_qa_probes):
  "vqa_act1_act2_cast_and_encounters",
  "vqa_act3_act4_konpeki_notell_and_subtitles"
}

Scenarios.isDestructive = {
  s0_q204_gate_and_boot = false,
  step1_lucy_wait1_vik_wakeup = false,
  step2_prep_and_lucy_wait2 = false,
  step3_branch2_flathead_penthouse_murder = false,
  step3_branch1_king_dead_metal_detector = false,
  step3_branch3_no_flathead_loud = false,
  step4_notell_motel_and_traps = false,
  step4_kiwi_alive_verdict_revoke_and_burnout = false,
  step4_kiwi_dead_branch_complete = false,
  vo_manifest_43_durations_and_packs = false,
  vo_playback_cutoff_pause_and_gender = false,
  vo_hud_subtitle_lifecycle = false,
  freeroam_organic_kickoff = false,
  gp_q204_and_cb2076_coinstall_gates = false,
  gp_act1_warmups_real_combat = false,
  gp_act1_lucy_wait1_time_and_hub = false,
  gp_act2_sms_ui_and_spatial_ignores = false,
  gp_act2_allfoods_and_meredith_escape = false,
  gp_act2_judy_safezone_and_retreat = false,
  gp_act3_konpeki_doors_branch2_and_escape = false,
  gp_act3_konpeki_branch1_and_branch3 = false,
  gp_act4_notell_door_bosses_and_corridor = false,
  gp_act4_real_lethal_flatline = false,
  gp_act4_kiwi_verdict_and_kiwi_dead = false,
  gp_onrestored_save_reload_matrix = false,
  vqa_act1_act2_cast_and_encounters = false,
  vqa_act3_act4_konpeki_notell_and_subtitles = false
}

Scenarios.metadata = {
  s0_q204_gate_and_boot = { suite = "smoke", desc = "Verify 4 ScriptableSystems, Codeware/Audioware readiness, q204 120m gate, and Watson kickoff" },
  step1_lucy_wait1_vik_wakeup = { suite = "smoke", desc = "Fast director smoke: Warm-Up 1 cast, Lucy Wait #1 hub 207801 disagree -> Vik Clinic indoor wakeup" },
  step2_prep_and_lucy_wait2 = { suite = "smoke", desc = "Fast director smoke: All Foods Flathead, Meredith ambush, Judy retreat de-aggro, and Wait #2 ignore" },
  step3_branch2_flathead_penthouse_murder = { suite = "step3", desc = "Fast director smoke: Konpeki Branch 2 EMP alarm, Z=308 penthouse murder, and hard escape" },
  step3_branch1_king_dead_metal_detector = { suite = "step3", desc = "Fast director smoke: Konpeki Branch 1 king-dead metal detector -> pre-dead Hanako -> escape" },
  step3_branch3_no_flathead_loud = { suite = "step3", desc = "Fast director smoke: Konpeki Branch 3 no-Flathead loud push -> pre-dead Hanako -> escape" },
  step4_notell_motel_and_traps = { suite = "step4", desc = "Fast director smoke: No-Tell Room 204 floor/safe-zone, Rebecca, Takemura door trap & corridor trap" },
  step4_kiwi_alive_verdict_revoke_and_burnout = { suite = "step4", desc = "Fast director smoke: North Pier Kiwi verdict, Mysterious Stranger revoke, burnout trap, and QuestComplete" },
  step4_kiwi_dead_branch_complete = { suite = "step4", desc = "Fast director smoke: cb2076 edgerunners_kiwi_dead carry-over skips stage 13 -> 15" },
  vo_manifest_43_durations_and_packs = { suite = "voice", desc = "Verify Codeware Loc + Audioware attached, 43/43 clip durations & subtitles across FrenchVanilla/Chatterbox, unknown < 0, and None silent mode" },
  vo_playback_cutoff_pause_and_gender = { suite = "voice", desc = "Verify live Position() advancement, spatial cast RegisterEmitter vs 2D V/holo, StopActiveVoiceLine cutoff, ESC pause freeze/resume, and Female/Male V routing" },
  vo_hud_subtitle_lifecycle = { suite = "voice", desc = "Verify Codeware inkHUDLayer Edgerunners2078SubtitleRoot inkText visibility, opacity, modes, generation-guarded overwrite, and auto-hide timeout" },
  freeroam_organic_kickoff = { suite = "freeroam", desc = "Organic free-roam stage 0 -> 1 kickoff and ArchiveXL objective/pin activation on S1_FreeRoam_Base" },
  gp_q204_and_cb2076_coinstall_gates = { suite = "q204", desc = "Verify q204 120m Pacifica gate, cb2076 active story/mortality guards, and Viktor mortality VO suppression (S0_PostEnding_Base)" },
  gp_act1_warmups_real_combat = { suite = "gameplay", desc = "Clear Warm-Up 1 & Warm-Up 2 via real player firearm SendInput combat with live rebecca_001..005 VO Position() checks" },
  gp_act1_lucy_wait1_time_and_hub = { suite = "gameplay", desc = "Real TimeSystem Wait #1 expiry + SendInput scroll/apply on hub 207801 ([Accept] call-off & [Disagree] Vik Clinic wakeup)" },
  gp_act2_sms_ui_and_spatial_ignores = { suite = "gameplay", desc = "Real MessengerDialogViewController.ActivateReply phone SMS UI, spatial ignores (AllFoods <=50m, Konpeki <=12m), and Wait #2 hub 207806" },
  gp_act2_allfoods_and_meredith_escape = { suite = "gameplay", desc = "All Foods 207803 Grab (real firearm combat) & Skip, plus Meredith 207804 ambush, meredith_001 VO Position(), and >65m escape" },
  gp_act2_judy_safezone_and_retreat = { suite = "gameplay", desc = "Kabuki Judy indoor spawn, 207805 Leave peacefully & Refuse -> scoped safe-zone firearm unlock + >18m retreat de-aggro" },
  gp_act3_konpeki_doors_branch2_and_escape = { suite = "gameplay", desc = "Konpeki 207809 SendInput, physical W doorway walk-through, Branch 2 EMP + king_001 VO, Z=308 murder setpiece, real escape combat & 207813 exit" },
  gp_act3_konpeki_branch1_and_branch3 = { suite = "gameplay", desc = "Real Warm-Up WeakKing mortality -> Konpeki Branch 1 (rebecca_010/012) & Branch 3 (rebecca_011/012), pre-dead Hanako, real escape combat & 207813 exit" },
  gp_act4_notell_door_bosses_and_corridor = { suite = "gameplay", desc = "Physical W walk-through into Room 204, 207814 Quiet & Tease Rebecca boss fight, x heal, Takemura boss fight, corridor trap & 30m TimeSystem wait" },
  gp_act4_real_lethal_flatline = { suite = "gameplay", desc = "Real-trigger Room 204 Takemura knock 207815 [Open door] with unsuppressed lethal kill (IsDead, flatline_reason==1) + clean load_save recovery" },
  gp_act4_kiwi_verdict_and_kiwi_dead = { suite = "gameplay", desc = "North Pier 207816 Kiwi verdict (revoke, kiwi_001/002 VO, [Attack Kiwi] burnout & [Let leave] stage 15) + edgerunners_kiwi_dead 13->15 skip" },
  gp_onrestored_save_reload_matrix = { suite = "gameplay", desc = "Real F5 QuickSave + OnRestored reload matrix: mid-Warm-Up cast, Penthouse Z=308 cast/director, knockout restriction sanitize & active wait clock" },
  vqa_act1_act2_cast_and_encounters = { suite = "visual", desc = "HUD-hidden & traffic-suppressed framed captures of Warm-Up 1/2 casts, All Foods Royce, Meredith ambush, and Judy Kabuki apartment" },
  vqa_act3_act4_konpeki_notell_and_subtitles = { suite = "visual", desc = "HUD-hidden Konpeki B1/B3 & No-Tell Room 204/corridor captures, then HUD-restored bottom-center subtitles across FrenchVanilla, Chatterbox, and None modes" }
}

local function assertTrue(cond, msg)
  if not cond then
    return false, msg
  end
  return true, nil
end

local SHARED = {
  assertTrue = assertTrue
}

-- Active submodules loaded unconditionally (fail-closed if missing/invalid).
-- Future modules (F4..F7) add their name here alongside catalog/isDestructive/metadata entries:
--   F4: "audio_vo_probes"
--   F5: "act1_organic_probes", "act2_prep_probes"
--   F6: "act3_konpeki_probes", "act4_motel_kiwi_reload_probes", "onrestored_reload_probes"
--   F7: "visual_qa_probes"
local SUBMODULES = {
  "fast_smoke",
  "audio_vo_probes",
  "act1_organic_probes",
  "act2_prep_probes",
  "act3_konpeki_probes",
  "act4_motel_kiwi_reload_probes",
  "onrestored_reload_probes",
  "visual_qa_probes"
}

local BUILDERS = {}

local function registerScenario(scName, fn)
  if type(scName) ~= "string" or scName == "" then
    error("scenarios.lua: invalid scenario name in register()")
  end
  if type(fn) ~= "function" then
    error("scenarios.lua: builder for '" .. scName .. "' must be a function")
  end
  if BUILDERS[scName] ~= nil then
    error("scenarios.lua: duplicate scenario builder '" .. scName .. "'")
  end
  BUILDERS[scName] = fn
end

for _, modName in ipairs(SUBMODULES) do
  local relPath = "scenarios/" .. modName .. ".lua"
  local chunk, loadErr = loadfile(relPath)
  if not chunk then
    error("scenarios.lua: failed to loadfile('" .. relPath .. "'): " .. tostring(loadErr))
  end
  local okExec, regFnOrErr = pcall(chunk)
  if not okExec then
    error("scenarios.lua: runtime error executing '" .. relPath .. "': " .. tostring(regFnOrErr))
  end
  if type(regFnOrErr) ~= "function" then
    error("scenarios.lua: '" .. relPath .. "' must return a register(registerFn, shared) function")
  end
  local okReg, regErr = pcall(regFnOrErr, registerScenario, SHARED)
  if not okReg then
    error("scenarios.lua: registration error in '" .. relPath .. "': " .. tostring(regErr))
  end
end

-- Fail-closed completeness validation: 1-to-1 match between catalog and registered builders
local catalogSet = {}
for _, scName in ipairs(Scenarios.catalog) do
  if catalogSet[scName] then
    error("scenarios.lua: duplicate entry in Scenarios.catalog: '" .. tostring(scName) .. "'")
  end
  catalogSet[scName] = true
  if BUILDERS[scName] == nil then
    error("scenarios.lua: missing builder for catalog scenario '" .. tostring(scName) .. "'")
  end
  if Scenarios.isDestructive[scName] == nil then
    error("scenarios.lua: missing Scenarios.isDestructive entry for '" .. tostring(scName) .. "'")
  end
  if type(Scenarios.metadata[scName]) ~= "table" then
    error("scenarios.lua: missing Scenarios.metadata entry for '" .. tostring(scName) .. "'")
  end
end

for scName, _ in pairs(BUILDERS) do
  if not catalogSet[scName] then
    error("scenarios.lua: registered builder '" .. tostring(scName) .. "' is missing from Scenarios.catalog")
  end
end

function Scenarios.build(name, helpers, params)
  params = params or {}
  local builder = BUILDERS[name]
  if type(builder) == "function" then
    return builder(helpers, params)
  end
  return nil, "Unknown scenario: " .. tostring(name)
end

return Scenarios

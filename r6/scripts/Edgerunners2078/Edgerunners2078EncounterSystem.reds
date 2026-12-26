module Edgerunners2078

public class Edgerunners2078DirectorTickCallback extends DelayCallback {
  public let encSys: wref<Edgerunners2078EncounterSystem>;
  public let gen: Int32;

  public static func Create(sys: ref<Edgerunners2078EncounterSystem>, generation: Int32) -> ref<Edgerunners2078DirectorTickCallback> {
    let cb: ref<Edgerunners2078DirectorTickCallback> = new Edgerunners2078DirectorTickCallback();
    cb.encSys = sys;
    cb.gen = generation;
    return cb;
  }

  public func Call() -> Void {
    let sys: ref<Edgerunners2078EncounterSystem> = this.encSys;
    if IsDefined(sys) {
      sys.OnDirectorTick(this.gen);
    }
  }
}

public class Edgerunners2078EncounterSystem extends ScriptableSystem {
  private let m_tickGen: Int32;
  private let m_tickDelayID: DelayID;
  private let m_warmup1Spawned: Bool;
  private let m_warmup2Spawned: Bool;
  private let m_lucyConfrontationSpawned: Bool;
  private let m_allFoodsSpawned: Bool;
  private let m_allFoodsFighting: Bool;
  private let m_meredithSpawned: Bool;
  private let m_judySpawned: Bool;
  private let m_judySafeZoneBypassActive: Bool;
  private let m_lucyWait2ConfrontationSpawned: Bool;
  private let m_testKickoffBypass: Bool;

  // DialogChoiceHubs state
  private let m_activeDialogHubID: Int32;
  private let m_activeDialogHubs: DialogChoiceHubs;
  private let m_dialogChoiceCount: Int32;
  private let m_dialogSelectedIndex: Int32;
  private let m_dialogInputRegistered: Bool;

  public static func GetInstance(gi: GameInstance) -> ref<Edgerunners2078EncounterSystem> {
    let sc: ref<ScriptableSystemsContainer> = GameInstance.GetScriptableSystemsContainer(gi);
    if !IsDefined(sc) {
      return null;
    }
    return sc.Get(n"Edgerunners2078.Edgerunners2078EncounterSystem") as Edgerunners2078EncounterSystem;
  }

  public func OnAttach() -> Void {
    this.m_tickDelayID = GetInvalidDelayID();
    this.RestartDirectorLoop();
  }

  public func OnRestored(saveVersion: Int32, gameVersion: Int32) -> Void {
    this.m_warmup1Spawned = false;
    this.m_warmup2Spawned = false;
    this.m_lucyConfrontationSpawned = false;
    this.m_allFoodsSpawned = false;
    this.m_allFoodsFighting = false;
    this.m_meredithSpawned = false;
    this.m_judySpawned = false;
    this.m_judySafeZoneBypassActive = false;
    this.m_lucyWait2ConfrontationSpawned = false;
    this.ClearScrollableDialogHub(0);
    this.RestartDirectorLoop();
  }

  public func OnDetach() -> Void {
    this.m_tickGen += 1;
    this.m_judySafeZoneBypassActive = false;
    let ds: ref<DelaySystem> = GameInstance.GetDelaySystem(this.GetGameInstance());
    if IsDefined(ds) && this.m_tickDelayID != GetInvalidDelayID() {
      ds.CancelDelay(this.m_tickDelayID);
      this.m_tickDelayID = GetInvalidDelayID();
    }
    this.ClearScrollableDialogHub(0);
  }

  private func RestartDirectorLoop() -> Void {
    this.m_tickGen += 1;
    let gen: Int32 = this.m_tickGen;
    let ds: ref<DelaySystem> = GameInstance.GetDelaySystem(this.GetGameInstance());
    if IsDefined(ds) {
      if this.m_tickDelayID != GetInvalidDelayID() {
        ds.CancelDelay(this.m_tickDelayID);
      }
      this.m_tickDelayID = ds.DelayCallback(
        Edgerunners2078DirectorTickCallback.Create(this, gen),
        Edgerunners2078Config.DirectorTickSeconds(),
        false
      );
    }
  }

  private func GetLocalPlayer() -> ref<PlayerPuppet> {
    let ps: ref<PlayerSystem> = GameInstance.GetPlayerSystem(this.GetGameInstance());
    if !IsDefined(ps) {
      return null;
    }
    return ps.GetLocalPlayerControlledGameObject() as PlayerPuppet;
  }

  private func IsInUiMenu() -> Bool {
    let bbSys: ref<BlackboardSystem> = GameInstance.GetBlackboardSystem(this.GetGameInstance());
    if !IsDefined(bbSys) {
      return false;
    }
    let defs: ref<UI_SystemDef> = GetAllBlackboardDefs().UI_System;
    let bb: ref<IBlackboard> = bbSys.Get(defs);
    if !IsDefined(bb) {
      return false;
    }
    return bb.GetBool(defs.IsInMenu);
  }

  // q204_reborn non-interference gate: never hijack epilogue, replacer, scenes, or menu
  private func IsFreeRoamSafeForKickoff(player: ref<PlayerPuppet>) -> Bool {
    if !IsDefined(player) || player.IsDead() {
      return false;
    }
    if this.IsInUiMenu() {
      return false;
    }
    if this.m_testKickoffBypass {
      return true;
    }
    if player.IsReplacer() {
      return false;
    }
    if PlayerPuppet.GetSceneTier(player) > 1 {
      return false;
    }
    let distToQ204: Float = Vector4.Distance(player.GetWorldPosition(), Edgerunners2078Config.Q204PacificaApartmentPosition());
    if distToQ204 < Edgerunners2078Config.Q204ExclusionRadius() {
      return false;
    }
    return true;
  }

  private func UpdateJudySafeZoneBypassCache(player: ref<PlayerPuppet>, stateSys: ref<Edgerunners2078StateSystem>) -> Void {
    if !IsDefined(player) || !IsDefined(stateSys) {
      this.m_judySafeZoneBypassActive = false;
      return;
    }
    let stage: Int32 = stateSys.GetStageInt();
    let judyState: Int32 = stateSys.GetJudyWarned();
    let isStep2Stage: Bool = stage == EnumInt(Edgerunners2078Stage.Step2PrepReady) || stage == EnumInt(Edgerunners2078Stage.LucyWait2);
    let judyBeatActive: Bool = isStep2Stage && (judyState == 0 || judyState == 2);
    if !judyBeatActive || stateSys.IsKnockoutPending() || PlayerPuppet.GetSceneTier(player) > 2 {
      this.m_judySafeZoneBypassActive = false;
      return;
    }
    let distJudy: Float = Vector4.Distance(player.GetWorldPosition(), Edgerunners2078Config.JudyApartmentPosition());
    this.m_judySafeZoneBypassActive = distJudy < Edgerunners2078Config.JudySafeZoneBypassRadius();
  }

  // ---------------------------------------------------------------------------
  // Master Step 1 Tick Director
  // ---------------------------------------------------------------------------

  public func OnDirectorTick(gen: Int32) -> Void {
    if gen != this.m_tickGen {
      return;
    }
    let ds: ref<DelaySystem> = GameInstance.GetDelaySystem(this.GetGameInstance());
    if IsDefined(ds) {
      this.m_tickDelayID = ds.DelayCallback(
        Edgerunners2078DirectorTickCallback.Create(this, gen),
        Edgerunners2078Config.DirectorTickSeconds(),
        false
      );
    }

    let player: ref<PlayerPuppet> = this.GetLocalPlayer();
    if !IsDefined(player) || player.IsDead() || this.IsInUiMenu() {
      return;
    }

    let gi: GameInstance = this.GetGameInstance();
    let stateSys: ref<Edgerunners2078StateSystem> = Edgerunners2078StateSystem.GetInstance(gi);
    let castSys: ref<Edgerunners2078CastSystem> = Edgerunners2078CastSystem.GetInstance(gi);
    let fbSys: ref<Edgerunners2078FeedbackSystem> = Edgerunners2078FeedbackSystem.GetInstance(gi);
    if !IsDefined(stateSys) || !IsDefined(castSys) || !IsDefined(fbSys) {
      return;
    }

    let stage: Int32 = stateSys.GetStageInt();
    let playerPos: Vector4 = player.GetWorldPosition();
    this.UpdateJudySafeZoneBypassCache(player, stateSys);

    // Stage 0 -> 1: Free-roam kickoff once outside q204_reborn exclusion bubble
    if stage == EnumInt(Edgerunners2078Stage.Idle) {
      if this.IsFreeRoamSafeForKickoff(player) {
        stateSys.SetStageInt(EnumInt(Edgerunners2078Stage.Warmup1));
        fbSys.ActivateQuestObjective("01_warmup_little_china", "pin_warmup_little_china", true);
      }
      return;
    }

    // Stage 1: Warm-Up Heist 1 (Watson / Little China)
    if stage == EnumInt(Edgerunners2078Stage.Warmup1) {
      let anchor1: Vector4 = Edgerunners2078Config.Warmup1AnchorPosition();
      if !this.m_warmup1Spawned {
        if Vector4.Distance(playerPos, anchor1) <= Edgerunners2078Config.EncounterTriggerRadius() {
          this.SpawnWarmup1Encounter(castSys, fbSys, stateSys, anchor1);
        }
      } else if castSys.CountAliveByRole(Edgerunners2078CastRole.WarmupEnemy) == 0 {
        this.m_warmup1Spawned = false;
        stateSys.SetWarmupCount(1);
        stateSys.SetStageInt(EnumInt(Edgerunners2078Stage.Warmup2));
        fbSys.CompleteQuestObjective("01_warmup_little_china", "pin_warmup_little_china");
        fbSys.ActivateQuestObjective("02_warmup_crane_dockyard", "pin_warmup_crane_dockyard", true);
        fbSys.ShowSubtitle("Rebecca", n"Edgerunners2078_Sub_Warmup1_Clear", "Clean sweep! Next warm-up is up at the Northside Crane Dockyard.", 5.0);
      }
      return;
    }

    // Stage 2: Warm-Up Heist 2 (Northside / Crane Dockyard)
    if stage == EnumInt(Edgerunners2078Stage.Warmup2) {
      let anchor2: Vector4 = Edgerunners2078Config.Warmup2AnchorPosition();
      if !this.m_warmup2Spawned {
        if Vector4.Distance(playerPos, anchor2) <= Edgerunners2078Config.EncounterTriggerRadius() {
          this.SpawnWarmup2Encounter(castSys, fbSys, stateSys, anchor2);
        }
      } else if castSys.CountAliveByRole(Edgerunners2078CastRole.WarmupEnemy) == 0 {
        this.m_warmup2Spawned = false;
        stateSys.SetWarmupCount(2);
        stateSys.SetStageInt(EnumInt(Edgerunners2078Stage.LucyWait1));
        stateSys.StartWaitClock(1, Edgerunners2078Config.WaitDurationSeconds());
        fbSys.CompleteQuestObjective("02_warmup_crane_dockyard", "pin_warmup_crane_dockyard");
        fbSys.ActivateQuestObjective("03_lucy_wait1", "pin_lucy_wait1", true);
        fbSys.SendLucySms("msg_lucy_wait1", true);
        fbSys.ShowSubtitle("Rebecca", n"Edgerunners2078_Sub_Warmup2_Clear", "Two for two! Wait -- Lucy's blowing up your holo.", 5.0);
      }
      return;
    }

    // Stage 3: Lucy's First Text (30m In-Game Wait vs Ignore-Wait -> All Foods)
    if stage == EnumInt(Edgerunners2078Stage.LucyWait1) {
      if stateSys.GetWaitActive() == 1 {
        let allFoodsPos: Vector4 = Edgerunners2078Config.AllFoodsApronPosition();
        if Vector4.Distance(playerPos, allFoodsPos) <= Edgerunners2078Config.AllFoodsIgnoreTriggerRadius() {
          this.TriggerIgnoreLucyWait1();
          return;
        }
        if stateSys.IsWaitClockExpired() && !this.m_lucyConfrontationSpawned {
          this.SpawnLucyWait1Confrontation(player, castSys, fbSys);
        }
      }
      return;
    }

    // Stage 4: Step 2 Prep Ready (All Foods Flathead, optional Meredith & Judy, Konpeki approach -> Lucy Wait #2)
    if stage == EnumInt(Edgerunners2078Stage.Step2PrepReady) {
      this.TickStep2PrepEncounters(player, playerPos, stateSys, castSys, fbSys);
      let konpekiPos: Vector4 = Edgerunners2078Config.KonpekiWaterfrontPosition();
      if Vector4.Distance(playerPos, konpekiPos) <= Edgerunners2078Config.EncounterTriggerRadius() {
        this.EnterLucyWait2Stage(stateSys, fbSys);
      }
      return;
    }

    // Stage 5: Lucy's Second Angry Text (Pre-Konpeki 30m Wait vs Ignore -> KonpekiReady)
    if stage == EnumInt(Edgerunners2078Stage.LucyWait2) {
      this.TickOptionalMeredithAndJudy(player, playerPos, stateSys, castSys, fbSys);
      if stateSys.GetWaitActive() == 2 {
        let konpekiPos2: Vector4 = Edgerunners2078Config.KonpekiWaterfrontPosition();
        if Vector4.Distance(playerPos, konpekiPos2) <= Edgerunners2078Config.KonpekiIgnorePushRadius() {
          this.TriggerIgnoreLucyWait2();
          return;
        }
        if stateSys.IsWaitClockExpired() && !this.m_lucyWait2ConfrontationSpawned {
          this.SpawnLucyWait2Confrontation(player, castSys, fbSys);
        }
      }
      return;
    }
  }

  private func SpawnWarmup1Encounter(castSys: ref<Edgerunners2078CastSystem>, fbSys: ref<Edgerunners2078FeedbackSystem>, stateSys: ref<Edgerunners2078StateSystem>, anchor: Vector4) -> Void {
    this.m_warmup1Spawned = true;
    castSys.DespawnAllActiveCast();

    let rebPos: Vector4 = anchor;
    rebPos.X -= 3.0;
    castSys.SpawnMemberAt(Edgerunners2078CastRole.Rebecca, Edgerunners2078Config.RecordRebecca(), rebPos, 0.0, false, false, t"Items.Preset_Carnage_Edgerunners");

    if !stateSys.IsKingDead() {
      let kingPos: Vector4 = anchor;
      kingPos.X += 3.0;
      castSys.SpawnMemberAt(Edgerunners2078CastRole.WeakKing, Edgerunners2078Config.RecordWeakKing(), kingPos, 0.0, false, false);
    }

    let e1: Vector4 = anchor; e1.Y += 12.0; e1.X -= 4.0;
    let e2: Vector4 = anchor; e2.Y += 14.0;
    let e3: Vector4 = anchor; e3.Y += 12.0; e3.X += 4.0;
    castSys.SpawnMemberAt(Edgerunners2078CastRole.WarmupEnemy, Edgerunners2078Config.RecordWarmupGruntMA(), e1, 180.0, true, false);
    castSys.SpawnMemberAt(Edgerunners2078CastRole.WarmupEnemy, Edgerunners2078Config.RecordWarmupGruntWA(), e2, 180.0, true, false);
    castSys.SpawnMemberAt(Edgerunners2078CastRole.WarmupEnemy, Edgerunners2078Config.RecordWarmupGruntMA(), e3, 180.0, true, false);

    fbSys.ShowSubtitle("Rebecca", n"Edgerunners2078_Sub_Warmup1_Start", "Alright V, King's got our flank -- let's clear these gonks fast!", 4.5);
  }

  private func SpawnWarmup2Encounter(castSys: ref<Edgerunners2078CastSystem>, fbSys: ref<Edgerunners2078FeedbackSystem>, stateSys: ref<Edgerunners2078StateSystem>, anchor: Vector4) -> Void {
    this.m_warmup2Spawned = true;
    castSys.DespawnAllActiveCast();

    let rebPos: Vector4 = anchor;
    rebPos.X -= 3.5;
    castSys.SpawnMemberAt(Edgerunners2078CastRole.Rebecca, Edgerunners2078Config.RecordRebecca(), rebPos, Edgerunners2078Config.Warmup2ApproachYaw(), false, false, t"Items.Preset_Carnage_Edgerunners");

    if !stateSys.IsKingDead() {
      let kingPos: Vector4 = anchor;
      kingPos.X += 3.5;
      castSys.SpawnMemberAt(Edgerunners2078CastRole.WeakKing, Edgerunners2078Config.RecordWeakKing(), kingPos, Edgerunners2078Config.Warmup2ApproachYaw(), false, false);
    }

    let e1: Vector4 = anchor; e1.Y += 11.0; e1.X -= 5.0;
    let e2: Vector4 = anchor; e2.Y += 13.0; e2.X -= 1.5;
    let e3: Vector4 = anchor; e3.Y += 13.0; e3.X += 2.0;
    let e4: Vector4 = anchor; e4.Y += 11.0; e4.X += 5.0;
    castSys.SpawnMemberAt(Edgerunners2078CastRole.WarmupEnemy, Edgerunners2078Config.RecordWarmupGruntMA(), e1, 180.0, true, false);
    castSys.SpawnMemberAt(Edgerunners2078CastRole.WarmupEnemy, Edgerunners2078Config.RecordWarmupGruntWA(), e2, 180.0, true, false);
    castSys.SpawnMemberAt(Edgerunners2078CastRole.WarmupEnemy, Edgerunners2078Config.RecordWarmupGruntMA(), e3, 180.0, true, false);
    castSys.SpawnMemberAt(Edgerunners2078CastRole.WarmupEnemy, Edgerunners2078Config.RecordWarmupGruntWA(), e4, 180.0, true, false);

    fbSys.ShowSubtitle("Rebecca", n"Edgerunners2078_Sub_Warmup2_Start", "Dockyard's crawling with mercs. Stay sharp, King -- don't eat lead!", 4.5);
  }

  public func OnWeakKingCombatDeath() -> Void {
    let fbSys: ref<Edgerunners2078FeedbackSystem> = Edgerunners2078FeedbackSystem.GetInstance(this.GetGameInstance());
    if IsDefined(fbSys) {
      fbSys.ShowSubtitle("Rebecca", n"Edgerunners2078_Sub_KingDown", "Shit! King's flatlined! We're finishing this without him!", 5.0);
    }
  }

  // ---------------------------------------------------------------------------
  // Branch A: V Waits 30 Minutes -> Lucy Arrives + DialogChoiceHubs (207801)
  // ---------------------------------------------------------------------------

  private func SpawnLucyWait1Confrontation(player: ref<PlayerPuppet>, castSys: ref<Edgerunners2078CastSystem>, fbSys: ref<Edgerunners2078FeedbackSystem>) -> Void {
    this.m_lucyConfrontationSpawned = true;
    let pPos: Vector4 = player.GetWorldPosition();
    let fwd: Vector4 = player.GetWorldForward();
    let lucyPos: Vector4;
    lucyPos.X = pPos.X + fwd.X * 4.0;
    lucyPos.Y = pPos.Y + fwd.Y * 4.0;
    lucyPos.Z = pPos.Z;
    lucyPos.W = 1.0;

    castSys.SpawnMemberAt(Edgerunners2078CastRole.Lucy, Edgerunners2078Config.RecordLucy(), lucyPos, player.GetWorldYaw() + 180.0, false, true);
    fbSys.ShowSubtitle("Lucy", n"Edgerunners2078_Sub_LucyArrive", "I told you to wait, V. Call off Konpeki 2.0 right now.", 5.0);
    this.OpenLucyWait1DialogHub(fbSys);
  }

  private func OpenLucyWait1DialogHub(fbSys: ref<Edgerunners2078FeedbackSystem>) -> Void {
    let title: String = fbSys.ResolveLoc(n"Edgerunners2078_Dlg_LucyWait1_Title", "Lucy");

    let cAccept: ListChoiceData;
    cAccept.inputActionName = n"None";
    cAccept.localizedName = fbSys.ResolveLoc(n"Edgerunners2078_Dlg_LucyWait1_Accept", "[Accept] Call off Konpeki 2.0.");
    ChoiceTypeWrapper.SetType(cAccept.type, gameinteractionsChoiceType.QuestImportant);

    let cDisagree: ListChoiceData;
    cDisagree.inputActionName = n"None";
    cDisagree.localizedName = fbSys.ResolveLoc(n"Edgerunners2078_Dlg_LucyWait1_Disagree", "[Disagree] We're doing the heist anyway.");
    ChoiceTypeWrapper.SetType(cDisagree.type, gameinteractionsChoiceType.QuestImportant);

    let choices: array<ListChoiceData>;
    ArrayPush(choices, cAccept);
    ArrayPush(choices, cDisagree);

    this.ShowScrollableDialogHub(Edgerunners2078Config.DialogHubLucyWait1(), title, choices, 0);
  }

  private func ResolveLucyWait1Choice(choiceIndex: Int32) -> Void {
    let gi: GameInstance = this.GetGameInstance();
    let stateSys: ref<Edgerunners2078StateSystem> = Edgerunners2078StateSystem.GetInstance(gi);
    let fbSys: ref<Edgerunners2078FeedbackSystem> = Edgerunners2078FeedbackSystem.GetInstance(gi);
    if !IsDefined(stateSys) || !IsDefined(fbSys) {
      return;
    }

    this.ClearScrollableDialogHub(Edgerunners2078Config.DialogHubLucyWait1());
    stateSys.ClearWaitClock();
    stateSys.SetHeistCalledOff(1);
    stateSys.SetStageInt(EnumInt(Edgerunners2078Stage.HeistCalledOffEnd));

    fbSys.CompleteQuestObjective("03_lucy_wait1", "pin_lucy_wait1");
    fbSys.ActivateQuestObjective("05_heist_called_off", "pin_heist_called_off", false);
    fbSys.CompleteQuestObjective("05_heist_called_off", "pin_heist_called_off");
    fbSys.CompleteQuestLine();

    if choiceIndex == 0 {
      stateSys.SetDisagreedLucyWait1(false);
      fbSys.SendLucySms("msg_lucy_called_off_accept", false);
      fbSys.ShowSubtitle("Lucy", n"Edgerunners2078_Sub_LucyAccept", "Smartest choice you've made all week. Stay out of Konpeki.", 5.0);
      fbSys.ShowWarningBanner(n"Edgerunners2078_Banner_HeistCalledOff", "KONPEKI 2.0 CALLED OFF", 4.0, SimpleMessageType.Neutral, true);
    } else {
      stateSys.SetDisagreedLucyWait1(true);
      fbSys.ShowSubtitle("Lucy", n"Edgerunners2078_Sub_LucyDisagree", "Then you leave me no choice. Sleep it off at Vik's.", 3.0);
      fbSys.StartSystemCollapseKnockoutEffects();
    }
  }

  // ---------------------------------------------------------------------------
  // Branch B: V Ignores Lucy's Wait -> Step 2 Prep Ready (All Foods / Konpeki)
  // ---------------------------------------------------------------------------

  public func TriggerIgnoreLucyWait1() -> Void {
    let gi: GameInstance = this.GetGameInstance();
    let stateSys: ref<Edgerunners2078StateSystem> = Edgerunners2078StateSystem.GetInstance(gi);
    let fbSys: ref<Edgerunners2078FeedbackSystem> = Edgerunners2078FeedbackSystem.GetInstance(gi);
    if !IsDefined(stateSys) || !IsDefined(fbSys) {
      return;
    }
    if stateSys.GetStageInt() != EnumInt(Edgerunners2078Stage.LucyWait1) {
      return;
    }

    this.ClearScrollableDialogHub(0);
    stateSys.ClearWaitClock();
    stateSys.SetLucyWait1Ignored(true);
    stateSys.SetStageInt(EnumInt(Edgerunners2078Stage.Step2PrepReady));

    fbSys.CompleteQuestObjective("03_lucy_wait1", "pin_lucy_wait1");
    fbSys.ActivateQuestObjective("04_step2_prep_handoff", "pin_step2_prep_handoff", true);
    fbSys.ShowSubtitle("Rebecca", n"Edgerunners2078_Sub_IgnoreWait", "Screw waiting around -- let's roll on All Foods and prep Konpeki 2.0!", 5.0);
    fbSys.ShowWarningBanner(n"Edgerunners2078_Banner_Step2Ready", "KONPEKI 2.0 PREP UNLOCKED", 4.0, SimpleMessageType.Neutral, true);
  }

  public func OnLucySmsReplySelected(replyId: String) -> Void {
    if Equals(replyId, "choice_lucy_ignore") {
      this.TriggerIgnoreLucyWait1();
    } else if Equals(replyId, "choice_lucy_wait2_ignore") {
      this.TriggerIgnoreLucyWait2();
    }
  }

  // ---------------------------------------------------------------------------
  // Step 2 Prep Encounters: All Foods (Royce/Flathead), Meredith, Judy
  // ---------------------------------------------------------------------------

  private func TickStep2PrepEncounters(player: ref<PlayerPuppet>, playerPos: Vector4, stateSys: ref<Edgerunners2078StateSystem>, castSys: ref<Edgerunners2078CastSystem>, fbSys: ref<Edgerunners2078FeedbackSystem>) -> Void {
    // 1. All Foods Royce + Flathead (gated on King alive; auto-skip if King dead)
    let afState: Int32 = stateSys.GetAllFoodsResolved();
    if afState == 0 {
      if stateSys.IsKingDead() {
        stateSys.SetHasFlathead(false);
        stateSys.SetAllFoodsResolved(2);
      } else {
        let afAnchor: Vector4 = Edgerunners2078Config.AllFoodsApronPosition();
        if !this.m_allFoodsSpawned {
          if Vector4.Distance(playerPos, afAnchor) <= Edgerunners2078Config.EncounterTriggerRadius() {
            this.SpawnAllFoodsEncounter(castSys, fbSys, afAnchor);
          }
        } else if !this.m_allFoodsFighting && this.m_activeDialogHubID == 0 {
          if Vector4.Distance(playerPos, afAnchor) <= 25.0 {
            this.OpenAllFoodsDialogHub(fbSys);
          }
        } else if this.m_allFoodsFighting {
          let aliveRoyce: Int32 = castSys.CountAliveByRole(Edgerunners2078CastRole.Royce);
          let aliveGuards: Int32 = castSys.CountAliveByRole(Edgerunners2078CastRole.MaelstromGuard);
          if aliveRoyce == 0 && aliveGuards == 0 {
            this.m_allFoodsFighting = false;
            this.CompleteAllFoodsGrab(stateSys, fbSys);
          }
        }
      }
    }

    this.TickOptionalMeredithAndJudy(player, playerPos, stateSys, castSys, fbSys);
  }

  private func TickOptionalMeredithAndJudy(player: ref<PlayerPuppet>, playerPos: Vector4, stateSys: ref<Edgerunners2078StateSystem>, castSys: ref<Edgerunners2078CastSystem>, fbSys: ref<Edgerunners2078FeedbackSystem>) -> Void {
    // 2. Optional Meredith Stout Convoy Ambush (Northside Lot)
    let merState: Int32 = stateSys.GetMeredithAmbushed();
    let merAnchor: Vector4 = Edgerunners2078Config.MeredithConvoyPosition();
    let distMer: Float = Vector4.Distance(playerPos, merAnchor);
    if merState == 0 {
      if !this.m_meredithSpawned && distMer <= Edgerunners2078Config.EncounterTriggerRadius() {
        this.SpawnMeredithEncounter(castSys, fbSys, merAnchor);
      } else if this.m_meredithSpawned && distMer <= Edgerunners2078Config.MeredithAmbushRadius() {
        this.TriggerMeredithAmbush(stateSys, castSys, fbSys);
      }
    } else if merState == 1 {
      let aliveMer: Int32 = castSys.CountAliveByRole(Edgerunners2078CastRole.Meredith) + castSys.CountAliveByRole(Edgerunners2078CastRole.MilitechEscort);
      if aliveMer == 0 || distMer > Edgerunners2078Config.MeredithEscapeRadius() {
        stateSys.SetMeredithAmbushed(2);
        castSys.DeaggroAndDespawnRole(Edgerunners2078CastRole.Meredith);
        castSys.DeaggroAndDespawnRole(Edgerunners2078CastRole.MilitechEscort);
        fbSys.CompleteQuestObjective("04b_optional_meredith", "pin_optional_meredith");
      }
    }

    // 3. Optional Judy Alvarez Intel Visit (Kabuki Apartment - indoor-safe only)
    let judyState: Int32 = stateSys.GetJudyWarned();
    let judyAnchor: Vector4 = Edgerunners2078Config.JudyApartmentPosition();
    let distJudy: Float = Vector4.Distance(playerPos, judyAnchor);
    if judyState == 0 {
      if !this.m_judySpawned && distJudy <= Edgerunners2078Config.JudySafeZoneBypassRadius() {
        this.SpawnJudyEncounter(castSys, fbSys, judyAnchor);
      }
    } else if judyState == 2 {
      // Judy does not chase if V runs away (> 18m retreat -> clean de-aggro & bypass clear)
      if distJudy > Edgerunners2078Config.JudyRetreatDeaggroRadius() {
        this.ResolveJudyRetreat(stateSys, castSys, fbSys);
      }
    }
  }

  private func SpawnAllFoodsEncounter(castSys: ref<Edgerunners2078CastSystem>, fbSys: ref<Edgerunners2078FeedbackSystem>, anchor: Vector4) -> Void {
    this.m_allFoodsSpawned = true;
    let rPos: Vector4 = anchor;
    let g1: Vector4 = anchor; g1.X -= 3.5; g1.Y += 2.0;
    let g2: Vector4 = anchor; g2.X += 3.5; g2.Y += 2.0;
    castSys.SpawnMemberAt(Edgerunners2078CastRole.Royce, Edgerunners2078Config.RecordRoyce(), rPos, Edgerunners2078Config.AllFoodsApproachYaw(), false, true);
    castSys.SpawnMemberAt(Edgerunners2078CastRole.MaelstromGuard, Edgerunners2078Config.RecordMaelstromGruntMA(), g1, Edgerunners2078Config.AllFoodsApproachYaw(), false, true);
    castSys.SpawnMemberAt(Edgerunners2078CastRole.MaelstromGuard, Edgerunners2078Config.RecordMaelstromGruntWA(), g2, Edgerunners2078Config.AllFoodsApproachYaw(), false, true);

    fbSys.ActivateQuestObjective("04a_allfoods_flathead", "pin_allfoods_flathead", false);
    fbSys.ShowSubtitle("Royce", n"Edgerunners2078_Sub_AllFoods_Start", "Another Flathead?! You've got balls walking back onto my turf, V!", 5.0);
    this.OpenAllFoodsDialogHub(fbSys);
  }

  private func OpenAllFoodsDialogHub(fbSys: ref<Edgerunners2078FeedbackSystem>) -> Void {
    let title: String = fbSys.ResolveLoc(n"Edgerunners2078_Dlg_AllFoods_Title", "Royce (All Foods)");
    let cGrab: ListChoiceData;
    cGrab.inputActionName = n"None";
    cGrab.localizedName = fbSys.ResolveLoc(n"Edgerunners2078_Dlg_AllFoods_Grab", "[Grab Flathead] Take the bot by force.");
    ChoiceTypeWrapper.SetType(cGrab.type, gameinteractionsChoiceType.QuestImportant);

    let cSkip: ListChoiceData;
    cSkip.inputActionName = n"None";
    cSkip.localizedName = fbSys.ResolveLoc(n"Edgerunners2078_Dlg_AllFoods_Skip", "[Skip Flathead] Leave it and head for Konpeki.");
    ChoiceTypeWrapper.SetType(cSkip.type, gameinteractionsChoiceType.QuestImportant);

    let choices: array<ListChoiceData>;
    ArrayPush(choices, cGrab);
    ArrayPush(choices, cSkip);
    this.ShowScrollableDialogHub(Edgerunners2078Config.DialogHubAllFoods(), title, choices, 0);
  }

  private func ResolveAllFoodsChoice(choiceIndex: Int32) -> Void {
    let gi: GameInstance = this.GetGameInstance();
    let stateSys: ref<Edgerunners2078StateSystem> = Edgerunners2078StateSystem.GetInstance(gi);
    let castSys: ref<Edgerunners2078CastSystem> = Edgerunners2078CastSystem.GetInstance(gi);
    let fbSys: ref<Edgerunners2078FeedbackSystem> = Edgerunners2078FeedbackSystem.GetInstance(gi);
    if !IsDefined(stateSys) || !IsDefined(castSys) || !IsDefined(fbSys) {
      return;
    }
    this.ClearScrollableDialogHub(Edgerunners2078Config.DialogHubAllFoods());
    if choiceIndex == 0 {
      this.m_allFoodsFighting = true;
      castSys.FlipRoleHostile(Edgerunners2078CastRole.Royce);
      castSys.FlipRoleHostile(Edgerunners2078CastRole.MaelstromGuard);
      // If no live enemies remain (e.g. instant resolve), award Flathead cleanly
      if castSys.CountAliveByRole(Edgerunners2078CastRole.Royce) == 0 && castSys.CountAliveByRole(Edgerunners2078CastRole.MaelstromGuard) == 0 {
        this.m_allFoodsFighting = false;
        this.CompleteAllFoodsGrab(stateSys, fbSys);
      }
    } else {
      stateSys.SetHasFlathead(false);
      stateSys.SetAllFoodsResolved(2);
      castSys.DeaggroAndDespawnRole(Edgerunners2078CastRole.Royce);
      castSys.DeaggroAndDespawnRole(Edgerunners2078CastRole.MaelstromGuard);
      fbSys.CompleteQuestObjective("04a_allfoods_flathead", "pin_allfoods_flathead");
      fbSys.ShowSubtitle("Rebecca", n"Edgerunners2078_Sub_AllFoods_Skipped", "No Flathead? Fine, we shoot our way in!", 4.5);
    }
  }

  private func CompleteAllFoodsGrab(stateSys: ref<Edgerunners2078StateSystem>, fbSys: ref<Edgerunners2078FeedbackSystem>) -> Void {
    stateSys.SetHasFlathead(true);
    stateSys.SetAllFoodsResolved(1);
    fbSys.CompleteQuestObjective("04a_allfoods_flathead", "pin_allfoods_flathead");
    fbSys.ShowSubtitle("Rebecca", n"Edgerunners2078_Sub_AllFoods_Grabbed", "Got the Flathead! Let's move on Konpeki Plaza!", 4.5);
    fbSys.ShowWarningBanner(n"Edgerunners2078_Banner_FlatheadAcquired", "FLATHEAD ACQUIRED", 3.5, SimpleMessageType.Neutral, true);
  }

  private func SpawnMeredithEncounter(castSys: ref<Edgerunners2078CastSystem>, fbSys: ref<Edgerunners2078FeedbackSystem>, anchor: Vector4) -> Void {
    this.m_meredithSpawned = true;
    let mPos: Vector4 = anchor;
    let e1: Vector4 = anchor; e1.X -= 3.0; e1.Y += 1.5;
    let e2: Vector4 = anchor; e2.X += 3.0; e2.Y += 1.5;
    castSys.SpawnMemberAt(Edgerunners2078CastRole.Meredith, Edgerunners2078Config.RecordMeredith(), mPos, 180.0, false, true);
    castSys.SpawnMemberAt(Edgerunners2078CastRole.MilitechEscort, Edgerunners2078Config.RecordMilitechEscort(), e1, 180.0, false, true);
    castSys.SpawnMemberAt(Edgerunners2078CastRole.MilitechEscort, Edgerunners2078Config.RecordMilitechEscort(), e2, 180.0, false, true);
    fbSys.SendContactSms("edgerunners2078_meredith", "conv_meredith_step2", "msg_meredith_meet");
    fbSys.ActivateQuestObjective("04b_optional_meredith", "pin_optional_meredith", false);
    this.OpenMeredithDialogHub(fbSys);
  }

  private func OpenMeredithDialogHub(fbSys: ref<Edgerunners2078FeedbackSystem>) -> Void {
    let title: String = fbSys.ResolveLoc(n"Edgerunners2078_Dlg_Meredith_Title", "Meredith Stout");
    let cAsk: ListChoiceData;
    cAsk.inputActionName = n"None";
    cAsk.localizedName = fbSys.ResolveLoc(n"Edgerunners2078_Dlg_Meredith_Ask", "[Ask about the lost convoy]");
    ChoiceTypeWrapper.SetType(cAsk.type, gameinteractionsChoiceType.QuestImportant);
    let choices: array<ListChoiceData>;
    ArrayPush(choices, cAsk);
    this.ShowScrollableDialogHub(Edgerunners2078Config.DialogHubMeredith(), title, choices, 0);
  }

  private func TriggerMeredithAmbush(stateSys: ref<Edgerunners2078StateSystem>, castSys: ref<Edgerunners2078CastSystem>, fbSys: ref<Edgerunners2078FeedbackSystem>) -> Void {
    if stateSys.GetMeredithAmbushed() >= 1 {
      return;
    }
    this.ClearScrollableDialogHub(Edgerunners2078Config.DialogHubMeredith());
    stateSys.SetMeredithAmbushed(1);
    castSys.FlipRoleHostile(Edgerunners2078CastRole.Meredith);
    castSys.FlipRoleHostile(Edgerunners2078CastRole.MilitechEscort);
    fbSys.ShowSubtitle("Meredith Stout", n"Edgerunners2078_Sub_Meredith_Ambush", "Losing another convoy? Open fire -- waste this merc!", 4.5);
  }

  private func SpawnJudyEncounter(castSys: ref<Edgerunners2078CastSystem>, fbSys: ref<Edgerunners2078FeedbackSystem>, anchor: Vector4) -> Void {
    this.m_judySpawned = true;
    castSys.SpawnMemberAt(Edgerunners2078CastRole.Judy, Edgerunners2078Config.RecordJudy(), anchor, 90.0, false, true, t"Items.Preset_Lexington_Default");
    fbSys.SendContactSms("edgerunners2078_judy", "conv_judy_step2", "msg_judy_warn");
    fbSys.ActivateQuestObjective("04c_optional_judy", "pin_optional_judy", false);
    fbSys.ShowSubtitle("Judy", n"Edgerunners2078_Sub_Judy_Warn", "Get out of my apartment, V. Now. I'm not helping you do Konpeki again.", 5.0);
    this.OpenJudyDialogHub(fbSys);
  }

  private func OpenJudyDialogHub(fbSys: ref<Edgerunners2078FeedbackSystem>) -> Void {
    let title: String = fbSys.ResolveLoc(n"Edgerunners2078_Dlg_Judy_Title", "Judy Alvarez");
    let cLeave: ListChoiceData;
    cLeave.inputActionName = n"None";
    cLeave.localizedName = fbSys.ResolveLoc(n"Edgerunners2078_Dlg_Judy_Leave", "[Leave peacefully] Sorry to bother you, Judy.");
    ChoiceTypeWrapper.SetType(cLeave.type, gameinteractionsChoiceType.QuestImportant);

    let cRefuse: ListChoiceData;
    cRefuse.inputActionName = n"None";
    cRefuse.localizedName = fbSys.ResolveLoc(n"Edgerunners2078_Dlg_Judy_Refuse", "[Refuse to leave] I need Konpeki intel, Judy.");
    ChoiceTypeWrapper.SetType(cRefuse.type, gameinteractionsChoiceType.QuestImportant);

    let choices: array<ListChoiceData>;
    ArrayPush(choices, cLeave);
    ArrayPush(choices, cRefuse);
    this.ShowScrollableDialogHub(Edgerunners2078Config.DialogHubJudy(), title, choices, 0);
  }

  private func ResolveJudyChoice(choiceIndex: Int32) -> Void {
    let gi: GameInstance = this.GetGameInstance();
    let stateSys: ref<Edgerunners2078StateSystem> = Edgerunners2078StateSystem.GetInstance(gi);
    let castSys: ref<Edgerunners2078CastSystem> = Edgerunners2078CastSystem.GetInstance(gi);
    let fbSys: ref<Edgerunners2078FeedbackSystem> = Edgerunners2078FeedbackSystem.GetInstance(gi);
    if !IsDefined(stateSys) || !IsDefined(castSys) || !IsDefined(fbSys) {
      return;
    }
    this.ClearScrollableDialogHub(Edgerunners2078Config.DialogHubJudy());
    if choiceIndex == 0 {
      stateSys.SetJudyWarned(1);
      this.m_judySafeZoneBypassActive = false;
      castSys.DeaggroAndDespawnRole(Edgerunners2078CastRole.Judy);
      fbSys.CompleteQuestObjective("04c_optional_judy", "pin_optional_judy");
      fbSys.ShowSubtitle("Judy", n"Edgerunners2078_Sub_Judy_Leave", "Good. Stay out of trouble, V.", 4.0);
    } else {
      stateSys.SetJudyWarned(2);
      castSys.FlipRoleHostile(Edgerunners2078CastRole.Judy);
      fbSys.ShowSubtitle("Judy", n"Edgerunners2078_Sub_Judy_Shoot", "I told you to leave! Take the hint!", 4.5);
    }
  }

  private func ResolveJudyRetreat(stateSys: ref<Edgerunners2078StateSystem>, castSys: ref<Edgerunners2078CastSystem>, fbSys: ref<Edgerunners2078FeedbackSystem>) -> Void {
    stateSys.SetJudyWarned(3);
    this.m_judySafeZoneBypassActive = false;
    castSys.DeaggroAndDespawnRole(Edgerunners2078CastRole.Judy);
    fbSys.CompleteQuestObjective("04c_optional_judy", "pin_optional_judy");
    fbSys.ShowSubtitle("Judy", n"Edgerunners2078_Sub_Judy_Retreat", "And stay out!", 3.5);
  }

  // ---------------------------------------------------------------------------
  // Lucy's Second Angry Text (Stage 4 -> 5 -> 6 KonpekiReady or 10 CalledOff)
  // ---------------------------------------------------------------------------

  private func EnterLucyWait2Stage(stateSys: ref<Edgerunners2078StateSystem>, fbSys: ref<Edgerunners2078FeedbackSystem>) -> Void {
    stateSys.SetStageInt(EnumInt(Edgerunners2078Stage.LucyWait2));
    stateSys.StartWaitClock(2, Edgerunners2078Config.WaitDurationSeconds());
    fbSys.CompleteQuestObjective("04_step2_prep_handoff", "pin_step2_prep_handoff");
    fbSys.ActivateQuestObjective("06_lucy_wait2", "pin_lucy_wait2", true);
    fbSys.SendLucyWait2Sms(true);
    this.OpenIgnoreWait2DialogHub(fbSys);
  }

  private func OpenIgnoreWait2DialogHub(fbSys: ref<Edgerunners2078FeedbackSystem>) -> Void {
    let title: String = fbSys.ResolveLoc(n"Edgerunners2078_Dlg_IgnoreWait2_Title", "Konpeki Plaza Approach");
    let cPush: ListChoiceData;
    cPush.inputActionName = n"None";
    cPush.localizedName = fbSys.ResolveLoc(n"Edgerunners2078_Dlg_IgnoreWait2_Push", "[Ignore Lucy] Head straight into Konpeki Plaza.");
    ChoiceTypeWrapper.SetType(cPush.type, gameinteractionsChoiceType.QuestImportant);
    let choices: array<ListChoiceData>;
    ArrayPush(choices, cPush);
    this.ShowScrollableDialogHub(Edgerunners2078Config.DialogHubIgnoreWait2(), title, choices, 0);
  }

  private func SpawnLucyWait2Confrontation(player: ref<PlayerPuppet>, castSys: ref<Edgerunners2078CastSystem>, fbSys: ref<Edgerunners2078FeedbackSystem>) -> Void {
    this.m_lucyWait2ConfrontationSpawned = true;
    this.ClearScrollableDialogHub(Edgerunners2078Config.DialogHubIgnoreWait2());
    let pPos: Vector4 = player.GetWorldPosition();
    let fwd: Vector4 = player.GetWorldForward();
    let lucyPos: Vector4;
    lucyPos.X = pPos.X + fwd.X * 4.0;
    lucyPos.Y = pPos.Y + fwd.Y * 4.0;
    lucyPos.Z = pPos.Z;
    lucyPos.W = 1.0;

    castSys.SpawnMemberAt(Edgerunners2078CastRole.Lucy, Edgerunners2078Config.RecordLucy(), lucyPos, player.GetWorldYaw() + 180.0, false, true);
    fbSys.ShowSubtitle("Lucy", n"Edgerunners2078_Sub_LucyWait2_Arrive", "You actually came to Konpeki?! Are you trying to get everyone killed?! Call it off right now!", 5.0);
    this.OpenLucyWait2DialogHub(fbSys);
  }

  private func OpenLucyWait2DialogHub(fbSys: ref<Edgerunners2078FeedbackSystem>) -> Void {
    let title: String = fbSys.ResolveLoc(n"Edgerunners2078_Dlg_LucyWait2_Title", "Lucy (Pre-Konpeki)");
    let cAccept: ListChoiceData;
    cAccept.inputActionName = n"None";
    cAccept.localizedName = fbSys.ResolveLoc(n"Edgerunners2078_Dlg_LucyWait2_Accept", "[Back down] Call off Konpeki 2.0.");
    ChoiceTypeWrapper.SetType(cAccept.type, gameinteractionsChoiceType.QuestImportant);

    let cRefuse: ListChoiceData;
    cRefuse.inputActionName = n"None";
    cRefuse.localizedName = fbSys.ResolveLoc(n"Edgerunners2078_Dlg_LucyWait2_Refuse", "[Refuse] Push into Konpeki anyway.");
    ChoiceTypeWrapper.SetType(cRefuse.type, gameinteractionsChoiceType.QuestImportant);

    let choices: array<ListChoiceData>;
    ArrayPush(choices, cAccept);
    ArrayPush(choices, cRefuse);
    this.ShowScrollableDialogHub(Edgerunners2078Config.DialogHubLucyWait2(), title, choices, 0);
  }

  private func ResolveLucyWait2Choice(choiceIndex: Int32) -> Void {
    let gi: GameInstance = this.GetGameInstance();
    let stateSys: ref<Edgerunners2078StateSystem> = Edgerunners2078StateSystem.GetInstance(gi);
    let fbSys: ref<Edgerunners2078FeedbackSystem> = Edgerunners2078FeedbackSystem.GetInstance(gi);
    if !IsDefined(stateSys) || !IsDefined(fbSys) {
      return;
    }
    this.ClearScrollableDialogHub(Edgerunners2078Config.DialogHubLucyWait2());
    stateSys.ClearWaitClock();
    stateSys.SetHeistCalledOff(2);
    stateSys.SetStageInt(EnumInt(Edgerunners2078Stage.HeistCalledOffEnd));

    fbSys.CompleteQuestObjective("06_lucy_wait2", "pin_lucy_wait2");
    fbSys.ActivateQuestObjective("05_heist_called_off", "pin_heist_called_off", false);
    fbSys.CompleteQuestObjective("05_heist_called_off", "pin_heist_called_off");
    fbSys.CompleteQuestLine();

    if choiceIndex == 0 {
      fbSys.SendLucySms("msg_lucy_wait2_called_off", false);
      fbSys.ShowSubtitle("Lucy", n"Edgerunners2078_Sub_LucyWait2_Accept", "Good. Go home before Arasaka buries you.", 5.0);
      fbSys.ShowWarningBanner(n"Edgerunners2078_Banner_HeistCalledOff", "KONPEKI 2.0 CALLED OFF", 4.0, SimpleMessageType.Neutral, true);
    } else {
      fbSys.ShowSubtitle("Lucy", n"Edgerunners2078_Sub_LucyWait2_Refuse", "I warned you twice, V. Shutting you down.", 3.0);
      fbSys.StartSystemCollapseKnockoutEffects();
    }
  }

  public func TriggerIgnoreLucyWait2() -> Void {
    let gi: GameInstance = this.GetGameInstance();
    let stateSys: ref<Edgerunners2078StateSystem> = Edgerunners2078StateSystem.GetInstance(gi);
    let fbSys: ref<Edgerunners2078FeedbackSystem> = Edgerunners2078FeedbackSystem.GetInstance(gi);
    if !IsDefined(stateSys) || !IsDefined(fbSys) {
      return;
    }
    if stateSys.GetStageInt() != EnumInt(Edgerunners2078Stage.LucyWait2) {
      return;
    }
    this.ClearScrollableDialogHub(0);
    stateSys.ClearWaitClock();
    stateSys.SetLucyWait2Ignored(true);
    stateSys.SetStageInt(EnumInt(Edgerunners2078Stage.KonpekiReady));

    fbSys.CompleteQuestObjective("06_lucy_wait2", "pin_lucy_wait2");
    fbSys.ActivateQuestObjective("07_konpeki_ready", "pin_konpeki_ready", true);
    fbSys.ShowSubtitle("Rebecca", n"Edgerunners2078_Sub_LucyWait2_Ignored", "Lucy can yell all she wants -- Konpeki 2.0 is a go!", 5.0);
    fbSys.ShowWarningBanner(n"Edgerunners2078_Banner_KonpekiReady", "KONPEKI PLAZA 2.0 READY", 4.0, SimpleMessageType.Neutral, true);
  }

  // ---------------------------------------------------------------------------
  // Scoped Safe-Zone Firearm Unlock Static Helpers (Judy's Apartment Beat Only)
  // ---------------------------------------------------------------------------

  public static func IsPlayerInSafeZoneBypassAreaCached(gi: GameInstance, owner: ref<GameObject>) -> Bool {
    let encSys: ref<Edgerunners2078EncounterSystem> = Edgerunners2078EncounterSystem.GetInstance(gi);
    if !IsDefined(encSys) || !encSys.IsSafeZoneBypassActive() {
      return false;
    }
    let player: ref<PlayerPuppet> = owner as PlayerPuppet;
    if !IsDefined(player) || PlayerPuppet.GetSceneTier(player) > 2 {
      return false;
    }
    return true;
  }

  public static func IsModWeaponLockoutActive(gi: GameInstance) -> Bool {
    let stateSys: ref<Edgerunners2078StateSystem> = Edgerunners2078StateSystem.GetInstance(gi);
    if IsDefined(stateSys) && stateSys.IsKnockoutPending() {
      return true;
    }
    return false;
  }

  public static func ClearSafeZoneRestrictions(gi: GameInstance, player: ref<GameObject>) -> Void {
    if !IsDefined(player) {
      return;
    }
    if StatusEffectSystem.ObjectHasStatusEffect(player, t"BaseStatusEffect.Braindance")
      || StatusEffectSystem.ObjectHasStatusEffect(player, t"BaseStatusEffect.CyberspacePresence") {
      return;
    }
    StatusEffectHelper.RemoveStatusEffect(player, t"GameplayRestriction.NoCombat", 999u);
    StatusEffectHelper.RemoveStatusEffect(player, t"GameplayRestriction.NoWeapons", 999u);
    StatusEffectHelper.RemoveStatusEffect(player, t"GameplayRestriction.Tier2Locomotion", 999u);
    StatusEffectHelper.RemoveStatusEffect(player, t"GameplayRestriction.Tier2LocomotionSlow", 999u);
    StatusEffectHelper.RemoveStatusEffect(player, t"GameplayRestriction.Tier2LocomotionFast", 999u);

    let pEmpty: ref<PSMPostponedParameterBool> = new PSMPostponedParameterBool();
    pEmpty.id = n"ForceEmptyHandsByZone";
    pEmpty.value = false;
    pEmpty.aspect = gamestateMachineParameterAspect.Permanent;
    player.QueueEvent(pEmpty);

    let pSafeZone: ref<PSMPostponedParameterBool> = new PSMPostponedParameterBool();
    pSafeZone.id = n"ForceSafeStateByZone";
    pSafeZone.value = false;
    pSafeZone.aspect = gamestateMachineParameterAspect.Permanent;
    player.QueueEvent(pSafeZone);

    let pSafe: ref<PSMPostponedParameterBool> = new PSMPostponedParameterBool();
    pSafe.id = n"ForceSafeState";
    pSafe.value = false;
    pSafe.aspect = gamestateMachineParameterAspect.Permanent;
    player.QueueEvent(pSafe);

    let pPub: ref<PSMPostponedParameterBool> = new PSMPostponedParameterBool();
    pPub.id = n"InPublicZone";
    pPub.value = true;
    pPub.aspect = gamestateMachineParameterAspect.Permanent;
    player.QueueEvent(pPub);
  }

  // ---------------------------------------------------------------------------
  // CET 1.39 Lua Interop Surface (Instance Methods Only, Primitive Types Only)
  // ---------------------------------------------------------------------------

  public func GetDiagnosticSummary() -> String {
    let gi: GameInstance = this.GetGameInstance();
    let stateSys: ref<Edgerunners2078StateSystem> = Edgerunners2078StateSystem.GetInstance(gi);
    let castSys: ref<Edgerunners2078CastSystem> = Edgerunners2078CastSystem.GetInstance(gi);
    if !IsDefined(stateSys) || !IsDefined(castSys) {
      return "systems_unavailable";
    }
    return s"stage=\(stateSys.GetStageInt()) warmups=\(stateSys.GetWarmupCount()) kingDead=\(stateSys.IsKingDead()) flathead=\(stateSys.HasFlathead()) af=\(stateSys.GetAllFoodsResolved()) mer=\(stateSys.GetMeredithAmbushed()) judy=\(stateSys.GetJudyWarned()) wait=\(stateSys.GetWaitActive()) calledOff=\(stateSys.GetFactValue(Edgerunners2078Facts.HeistCalledOff())) cast=\(castSys.GetActiveCastCount()) hub=\(this.m_activeDialogHubID) szBypass=\(this.m_judySafeZoneBypassActive)";
  }

  public func IsFreeRoamKickoffBlocked() -> Bool {
    let player: ref<PlayerPuppet> = this.GetLocalPlayer();
    return !this.IsFreeRoamSafeForKickoff(player);
  }

  public func IsSafeZoneBypassActive() -> Bool {
    return this.m_judySafeZoneBypassActive;
  }

  public func GetActiveDialogHubId() -> Int32 {
    return this.m_activeDialogHubID;
  }

  public func IsGroundSnapActive() -> Bool {
    let castSys: ref<Edgerunners2078CastSystem> = Edgerunners2078CastSystem.GetInstance(this.GetGameInstance());
    if IsDefined(castSys) {
      return castSys.IsIndoorTeleportSettling();
    }
    return false;
  }

  public func DebugSetTestKickoffBypass(allow: Bool) -> Void {
    this.m_testKickoffBypass = allow;
  }

  public func DebugResetRuntimeState() -> Void {
    this.m_warmup1Spawned = false;
    this.m_warmup2Spawned = false;
    this.m_lucyConfrontationSpawned = false;
    this.m_allFoodsSpawned = false;
    this.m_allFoodsFighting = false;
    this.m_meredithSpawned = false;
    this.m_judySpawned = false;
    this.m_judySafeZoneBypassActive = false;
    this.m_lucyWait2ConfrontationSpawned = false;
    this.ClearScrollableDialogHub(0);
    let castSys: ref<Edgerunners2078CastSystem> = Edgerunners2078CastSystem.GetInstance(this.GetGameInstance());
    if IsDefined(castSys) {
      castSys.DespawnAllActiveCast();
    }
  }

  public func DebugExpireActiveWaitClock() -> Bool {
    let stateSys: ref<Edgerunners2078StateSystem> = Edgerunners2078StateSystem.GetInstance(this.GetGameInstance());
    if !IsDefined(stateSys) || stateSys.GetWaitActive() <= 0 {
      return false;
    }
    stateSys.SetFactValue(Edgerunners2078Facts.WaitTargetDay(), 0);
    stateSys.SetFactValue(Edgerunners2078Facts.WaitTargetSec(), 0);
    return true;
  }

  public func DebugSelectDialogChoice(hubId: Int32, choiceIdx: Int32) -> Bool {
    if this.m_activeDialogHubID != hubId {
      return false;
    }
    return this.DispatchDialogChoice(hubId, choiceIdx);
  }

  public func DebugTriggerStep2Beat(beatId: Int32) -> Bool {
    let gi: GameInstance = this.GetGameInstance();
    let player: ref<PlayerPuppet> = this.GetLocalPlayer();
    let stateSys: ref<Edgerunners2078StateSystem> = Edgerunners2078StateSystem.GetInstance(gi);
    let castSys: ref<Edgerunners2078CastSystem> = Edgerunners2078CastSystem.GetInstance(gi);
    let fbSys: ref<Edgerunners2078FeedbackSystem> = Edgerunners2078FeedbackSystem.GetInstance(gi);
    if !IsDefined(player) || !IsDefined(stateSys) || !IsDefined(castSys) || !IsDefined(fbSys) {
      return false;
    }
    if beatId == 1 {
      this.SpawnAllFoodsEncounter(castSys, fbSys, Edgerunners2078Config.AllFoodsApronPosition());
      return true;
    }
    if beatId == 2 {
      this.SpawnMeredithEncounter(castSys, fbSys, Edgerunners2078Config.MeredithConvoyPosition());
      this.TriggerMeredithAmbush(stateSys, castSys, fbSys);
      return true;
    }
    if beatId == 3 {
      this.SpawnJudyEncounter(castSys, fbSys, Edgerunners2078Config.JudyApartmentPosition());
      return true;
    }
    if beatId == 4 {
      this.EnterLucyWait2Stage(stateSys, fbSys);
      return true;
    }
    if beatId == 5 {
      this.TriggerIgnoreLucyWait2();
      return true;
    }
    return false;
  }

  private func DispatchDialogChoice(hubId: Int32, choiceIdx: Int32) -> Bool {
    if hubId == Edgerunners2078Config.DialogHubLucyWait1() {
      this.ResolveLucyWait1Choice(choiceIdx);
      return true;
    }
    if hubId == Edgerunners2078Config.DialogHubAllFoods() {
      this.ResolveAllFoodsChoice(choiceIdx);
      return true;
    }
    if hubId == Edgerunners2078Config.DialogHubMeredith() {
      let gi: GameInstance = this.GetGameInstance();
      let stateSys: ref<Edgerunners2078StateSystem> = Edgerunners2078StateSystem.GetInstance(gi);
      let castSys: ref<Edgerunners2078CastSystem> = Edgerunners2078CastSystem.GetInstance(gi);
      let fbSys: ref<Edgerunners2078FeedbackSystem> = Edgerunners2078FeedbackSystem.GetInstance(gi);
      if IsDefined(stateSys) && IsDefined(castSys) && IsDefined(fbSys) {
        this.TriggerMeredithAmbush(stateSys, castSys, fbSys);
      }
      return true;
    }
    if hubId == Edgerunners2078Config.DialogHubJudy() {
      this.ResolveJudyChoice(choiceIdx);
      return true;
    }
    if hubId == Edgerunners2078Config.DialogHubLucyWait2() {
      this.ResolveLucyWait2Choice(choiceIdx);
      return true;
    }
    if hubId == Edgerunners2078Config.DialogHubIgnoreWait2() {
      this.TriggerIgnoreLucyWait2();
      return true;
    }
    return false;
  }

  // ---------------------------------------------------------------------------
  // Native DialogChoiceHubs Plumbing & Anti-Wipe Accessors
  // ---------------------------------------------------------------------------

  public func HasActiveCustomDialogHub() -> Bool {
    return this.m_activeDialogHubID != 0 && ArraySize(this.m_activeDialogHubs.choiceHubs) > 0;
  }

  public func GetActiveCustomDialogHubs() -> DialogChoiceHubs {
    return this.m_activeDialogHubs;
  }

  public func GetActiveDialogHubID() -> Int32 {
    return this.m_activeDialogHubID;
  }

  public func GetActiveDialogSelectedIndex() -> Int32 {
    return this.m_dialogSelectedIndex;
  }

  private func ShowScrollableDialogHub(hubId: Int32, title: String, choices: array<ListChoiceData>, initialIndex: Int32) -> Bool {
    let gi: GameInstance = this.GetGameInstance();
    let player: ref<PlayerPuppet> = this.GetLocalPlayer();
    let bbSys: ref<BlackboardSystem> = GameInstance.GetBlackboardSystem(gi);
    if !IsDefined(player) || !IsDefined(bbSys) || ArraySize(choices) == 0 {
      return false;
    }

    let defs: ref<UIInteractionsDef> = GetAllBlackboardDefs().UIInteractions;
    let bb: ref<IBlackboard> = bbSys.Get(defs);
    if !IsDefined(bb) {
      return false;
    }

    let existing: DialogChoiceHubs = FromVariant<DialogChoiceHubs>(bb.GetVariant(defs.DialogChoiceHubs));
    if this.m_activeDialogHubID != hubId && ArraySize(existing.choiceHubs) > 0 && existing.choiceHubs[0].id != hubId {
      return false;
    }

    if !this.m_dialogInputRegistered {
      player.RegisterInputListener(this, n"ChoiceScrollUp");
      player.RegisterInputListener(this, n"ChoiceScrollDown");
      player.RegisterInputListener(this, n"ChoiceApply");
      this.m_dialogInputRegistered = true;
    }

    let clampedIdx: Int32 = Clamp(initialIndex, 0, ArraySize(choices) - 1);
    let hub: ListChoiceHubData;
    hub.id = hubId;
    hub.activityState = EVisualizerActivityState.Active;
    hub.flags = EVisualizerDefinitionFlags.None;
    hub.isPhoneLockActive = false;
    hub.title = title;
    hub.choices = choices;

    let hubs: DialogChoiceHubs;
    ArrayPush(hubs.choiceHubs, hub);

    this.m_activeDialogHubID = hubId;
    this.m_activeDialogHubs = hubs;
    this.m_dialogChoiceCount = ArraySize(choices);
    this.m_dialogSelectedIndex = clampedIdx;

    // Critical Patch 2.51 ordering: write ActiveChoiceHubID & SelectedIndex BEFORE DialogChoiceHubs
    bb.SetInt(defs.ActiveChoiceHubID, hubId, true);
    bb.SetInt(defs.SelectedIndex, this.m_dialogSelectedIndex, true);
    bb.SetVariant(defs.DialogChoiceHubs, ToVariant(hubs), true);
    return true;
  }

  public func ClearScrollableDialogHub(expectedHubId: Int32) -> Void {
    if expectedHubId != 0 && this.m_activeDialogHubID != expectedHubId {
      return;
    }
    let closingId: Int32 = this.m_activeDialogHubID;
    if this.m_dialogInputRegistered {
      let player: ref<PlayerPuppet> = this.GetLocalPlayer();
      if IsDefined(player) {
        player.UnregisterInputListener(this, n"ChoiceScrollUp");
        player.UnregisterInputListener(this, n"ChoiceScrollDown");
        player.UnregisterInputListener(this, n"ChoiceApply");
      }
      this.m_dialogInputRegistered = false;
    }
    if closingId != 0 {
      let emptyHubs: DialogChoiceHubs;
      this.m_activeDialogHubID = 0;
      this.m_activeDialogHubs = emptyHubs;
      this.m_dialogChoiceCount = 0;
      this.m_dialogSelectedIndex = 0;

      let bbSys: ref<BlackboardSystem> = GameInstance.GetBlackboardSystem(this.GetGameInstance());
      if IsDefined(bbSys) {
        let defs: ref<UIInteractionsDef> = GetAllBlackboardDefs().UIInteractions;
        let bb: ref<IBlackboard> = bbSys.Get(defs);
        if IsDefined(bb) {
          let existing: DialogChoiceHubs = FromVariant<DialogChoiceHubs>(bb.GetVariant(defs.DialogChoiceHubs));
          let bbActiveId: Int32 = bb.GetInt(defs.ActiveChoiceHubID);
          let hasForeignHub: Bool = ArraySize(existing.choiceHubs) > 0 && existing.choiceHubs[0].id != closingId && bbActiveId > 0 && bbActiveId != closingId;
          if !hasForeignHub {
            bb.SetVariant(defs.DialogChoiceHubs, ToVariant(emptyHubs), true);
            bb.SetInt(defs.ActiveChoiceHubID, -1, true);
            bb.SetInt(defs.SelectedIndex, 0, true);
            bb.SignalVariant(defs.DialogChoiceHubs);
            bb.SignalInt(defs.ActiveChoiceHubID);
          }
        }
      }
    }
  }

  protected cb func OnAction(action: ListenerAction, consumer: ListenerActionConsumer) -> Bool {
    if this.m_activeDialogHubID == 0 || this.m_dialogChoiceCount <= 0 {
      return false;
    }
    if !ListenerAction.IsButtonJustPressed(action) {
      return false;
    }

    let bbSys: ref<BlackboardSystem> = GameInstance.GetBlackboardSystem(this.GetGameInstance());
    let defs: ref<UIInteractionsDef> = GetAllBlackboardDefs().UIInteractions;
    let bb: ref<IBlackboard> = IsDefined(bbSys) ? bbSys.Get(defs) : null;

    if ListenerAction.IsAction(action, n"ChoiceScrollUp") {
      this.m_dialogSelectedIndex = (this.m_dialogSelectedIndex - 1 + this.m_dialogChoiceCount) % this.m_dialogChoiceCount;
      if IsDefined(bb) {
        bb.SetInt(defs.SelectedIndex, this.m_dialogSelectedIndex, true);
      }
      return true;
    }
    if ListenerAction.IsAction(action, n"ChoiceScrollDown") {
      this.m_dialogSelectedIndex = (this.m_dialogSelectedIndex + 1) % this.m_dialogChoiceCount;
      if IsDefined(bb) {
        bb.SetInt(defs.SelectedIndex, this.m_dialogSelectedIndex, true);
      }
      return true;
    }
    if ListenerAction.IsAction(action, n"ChoiceApply") {
      return this.DispatchDialogChoice(this.m_activeDialogHubID, this.m_dialogSelectedIndex);
    }
    return false;
  }
}

// -----------------------------------------------------------------------------
// Anti-Wipe DialogChoiceHubs Wraps & SMS Reply Hook
// -----------------------------------------------------------------------------

@wrapMethod(InteractionUIBase)
protected cb func OnDialogsData(value: Variant) -> Bool {
  let playerObj: ref<GameObject> = this.GetPlayerControlledObject();
  if IsDefined(playerObj) {
    let incoming: DialogChoiceHubs = FromVariant<DialogChoiceHubs>(value);
    let encSys: ref<Edgerunners2078EncounterSystem> = Edgerunners2078EncounterSystem.GetInstance(playerObj.GetGame());
    if IsDefined(encSys) && encSys.HasActiveCustomDialogHub() && ArraySize(incoming.choiceHubs) == 0 {
      let customHubs: DialogChoiceHubs = encSys.GetActiveCustomDialogHubs();
      value = ToVariant(customHubs);
    }
  }
  return wrappedMethod(value);
}

@wrapMethod(dialogWidgetGameController)
protected cb func OnDialogsActivateHub(activeHubId: Int32) -> Bool {
  if activeHubId <= 0 {
    let playerObj: ref<GameObject> = this.GetPlayerControlledObject();
    if IsDefined(playerObj) {
      let encSys: ref<Edgerunners2078EncounterSystem> = Edgerunners2078EncounterSystem.GetInstance(playerObj.GetGame());
      if IsDefined(encSys) && encSys.HasActiveCustomDialogHub() {
        let customId: Int32 = encSys.GetActiveDialogHubID();
        let hubCount: Int32 = ArraySize(this.m_data.choiceHubs);
        if hubCount == 0 || (hubCount == 1 && this.m_data.choiceHubs[0].id == customId) {
          activeHubId = customId;
        }
      }
    }
  }
  return wrappedMethod(activeHubId);
}

@wrapMethod(dialogWidgetGameController)
protected cb func OnDialogsSelectIndex(index: Int32) -> Bool {
  if index < 0 {
    let playerObj: ref<GameObject> = this.GetPlayerControlledObject();
    if IsDefined(playerObj) {
      let encSys: ref<Edgerunners2078EncounterSystem> = Edgerunners2078EncounterSystem.GetInstance(playerObj.GetGame());
      if IsDefined(encSys) && encSys.HasActiveCustomDialogHub() {
        let customId: Int32 = encSys.GetActiveDialogHubID();
        let hubCount: Int32 = ArraySize(this.m_data.choiceHubs);
        if hubCount == 0 || (hubCount == 1 && this.m_data.choiceHubs[0].id == customId) {
          index = encSys.GetActiveDialogSelectedIndex();
        }
      }
    }
  }
  return wrappedMethod(index);
}

@wrapMethod(MessengerDialogViewController)
private func ActivateReply(target: ref<ListItemController>) -> Void {
  let replyId: String = "";
  if IsDefined(target) {
    let data: ref<JournalEntryListItemData> = target.GetData() as JournalEntryListItemData;
    if IsDefined(data) && IsDefined(data.m_entry) {
      replyId = data.m_entry.GetId();
    }
  }
  wrappedMethod(target);
  if Equals(replyId, "choice_lucy_ignore") || Equals(replyId, "choice_lucy_wait") || Equals(replyId, "choice_lucy_wait2_ignore") || Equals(replyId, "choice_lucy_wait2_wait") {
    let playerObj: ref<GameObject> = this.m_playerObject;
    if IsDefined(playerObj) {
      let encSys: ref<Edgerunners2078EncounterSystem> = Edgerunners2078EncounterSystem.GetInstance(playerObj.GetGame());
      if IsDefined(encSys) {
        encSys.OnLucySmsReplySelected(replyId);
      }
    }
  }
}

// -----------------------------------------------------------------------------
// Scoped Safe-Zone Firearm Unlock Wraps (Judy's Apartment Step 2 Beat Only)
// Strictly excludes Braindance, CyberspacePresence, Berserk, VehicleScene.
// -----------------------------------------------------------------------------

@wrapMethod(PlayerPuppet)
public func OnZoneFactChanged(val: Int32) -> Void {
  let gi: GameInstance = this.GetGame();
  if Edgerunners2078EncounterSystem.IsPlayerInSafeZoneBypassAreaCached(gi, this)
    && Equals(this.GetCurrentZoneType(val), gameCityAreaType.SafeZone) {
    this.OnExitSafeZone();
    this.OnEnterPublicZone();
    Edgerunners2078EncounterSystem.ClearSafeZoneRestrictions(gi, this);
    return;
  }
  wrappedMethod(val);
}

@wrapMethod(PlayerPuppet)
private func OnEnterSafeZone() -> Void {
  let gi: GameInstance = this.GetGame();
  if Edgerunners2078EncounterSystem.IsPlayerInSafeZoneBypassAreaCached(gi, this) {
    this.OnExitSafeZone();
    this.OnEnterPublicZone();
    Edgerunners2078EncounterSystem.ClearSafeZoneRestrictions(gi, this);
    return;
  }
  wrappedMethod();
}

@wrapMethod(PlayerPuppet)
protected cb func OnStatusEffectApplied(evt: ref<ApplyStatusEffectEvent>) -> Bool {
  let result: Bool = wrappedMethod(evt);
  if IsDefined(evt) && IsDefined(evt.staticData) {
    let rec: ref<StatusEffect_Record> = evt.staticData;
    let effID: TweakDBID = rec.GetID();
    let gi: GameInstance = this.GetGame();
    let isExact: Bool = effID == t"GameplayRestriction.NoCombat" || effID == t"GameplayRestriction.NoWeapons";
    let isTaggedBlock: Bool = rec.GameplayTagsContains(n"GameplayRestriction")
      && (rec.GameplayTagsContains(n"NoWeapons") || rec.GameplayTagsContains(n"NoCombat"));
    if (isExact || isTaggedBlock)
      && effID != t"BaseStatusEffect.Braindance"
      && effID != t"BaseStatusEffect.CyberspacePresence"
      && !rec.GameplayTagsContains(n"Berserk")
      && !rec.GameplayTagsContains(n"VehicleScene")
      && !VehicleComponent.IsMountedToVehicle(gi, this)
      && !Edgerunners2078EncounterSystem.IsModWeaponLockoutActive(gi)
      && Edgerunners2078EncounterSystem.IsPlayerInSafeZoneBypassAreaCached(gi, this) {
      StatusEffectHelper.RemoveStatusEffect(this, effID, 999u);
    }
  }
  return result;
}

@wrapMethod(EquipmentSystemPlayerData)
public func CheckWeaponAgainstGameplayRestrictions(weaponItem: ItemID, opt suppressDriverWarnings: Bool, opt isLeftWeapon: Bool) -> Bool {
  let canBypass: Bool = false;
  if IsDefined(this.m_owner) {
    let gi: GameInstance = this.m_owner.GetGame();
    let inBypass: Bool = Edgerunners2078EncounterSystem.IsPlayerInSafeZoneBypassAreaCached(gi, this.m_owner);
    let lockout: Bool = Edgerunners2078EncounterSystem.IsModWeaponLockoutActive(gi);
    let mounted: Bool = VehicleComponent.IsMountedToVehicle(gi, this.m_owner);
    let hasBerserk: Bool = StatusEffectSystem.ObjectHasStatusEffectWithTag(this.m_owner, n"Berserk");
    let hasProtectedScene: Bool = StatusEffectSystem.ObjectHasStatusEffect(this.m_owner, t"BaseStatusEffect.Braindance")
      || StatusEffectSystem.ObjectHasStatusEffect(this.m_owner, t"BaseStatusEffect.CyberspacePresence")
      || StatusEffectSystem.ObjectHasStatusEffectWithTag(this.m_owner, n"VehicleScene");
    canBypass = inBypass && !lockout && !mounted && !hasBerserk && !hasProtectedScene;
    if canBypass {
      Edgerunners2078EncounterSystem.ClearSafeZoneRestrictions(gi, this.m_owner);
    }
  }
  let allowed: Bool = wrappedMethod(weaponItem, suppressDriverWarnings, isLeftWeapon);
  if !allowed && canBypass && !isLeftWeapon {
    return true;
  }
  return allowed;
}

@wrapMethod(UpperBodyEventsTransition)
protected func QueueActionBlocked(scriptInterface: ref<StateGameScriptInterface>) -> Void {
  if IsDefined(scriptInterface) && IsDefined(scriptInterface.executionOwner) {
    let owner: ref<GameObject> = scriptInterface.executionOwner;
    let gi: GameInstance = owner.GetGame();
    if Edgerunners2078EncounterSystem.IsPlayerInSafeZoneBypassAreaCached(gi, owner)
      && !Edgerunners2078EncounterSystem.IsModWeaponLockoutActive(gi)
      && !VehicleComponent.IsMountedToVehicle(gi, owner)
      && !StatusEffectSystem.ObjectHasStatusEffectWithTag(owner, n"Berserk")
      && !StatusEffectSystem.ObjectHasStatusEffect(owner, t"BaseStatusEffect.Braindance")
      && !StatusEffectSystem.ObjectHasStatusEffect(owner, t"BaseStatusEffect.CyberspacePresence")
      && !StatusEffectSystem.ObjectHasStatusEffectWithTag(owner, n"VehicleScene") {
      Edgerunners2078EncounterSystem.ClearSafeZoneRestrictions(gi, owner);
      return;
    }
  }
  wrappedMethod(scriptInterface);
}

@wrapMethod(DefaultTransition)
protected const func IsNoCombatActionsForced(const scriptInterface: ref<StateGameScriptInterface>) -> Bool {
  if IsDefined(scriptInterface) && IsDefined(scriptInterface.executionOwner) {
    let owner: ref<GameObject> = scriptInterface.executionOwner;
    if Edgerunners2078EncounterSystem.IsPlayerInSafeZoneBypassAreaCached(owner.GetGame(), owner) {
      if StatusEffectSystem.ObjectHasStatusEffect(owner, t"BaseStatusEffect.Braindance")
        || StatusEffectSystem.ObjectHasStatusEffect(owner, t"BaseStatusEffect.CyberspacePresence")
        || StatusEffectSystem.ObjectHasStatusEffectWithTag(owner, n"VehicleScene") {
        return wrappedMethod(scriptInterface);
      }
      return false;
    }
  }
  return wrappedMethod(scriptInterface);
}

@wrapMethod(WeaponReadyListenerTransition)
protected func UpdateWeaponReadyListenerReturnValue() -> Void {
  wrappedMethod();
  if !this.m_beingCreated && !this.m_weaponReadyListenerReturnValue && IsDefined(this.m_executionOwner) {
    let hasNonSafeBlocker: Bool = (this.m_isVaulting && !this.m_canWeaponShootWhileVaulting)
      || (this.m_isDodging && !this.m_canShootWhileDodging)
      || this.m_hasStatusEffectVehicleScene
      || this.m_hasStunnedStatusEffect
      || this.m_isInTakedown
      || this.m_isUsingCombatGadget
      || this.m_hasJamStatusEffect
      || (!this.m_canWeaponShootWhileSliding && this.m_isSliding);
    if !hasNonSafeBlocker {
      let gi: GameInstance = this.m_executionOwner.GetGame();
      let playerPuppet: ref<PlayerPuppet> = this.m_executionOwner as PlayerPuppet;
      if IsDefined(playerPuppet)
        && PlayerPuppet.GetSceneTier(playerPuppet) <= 2
        && Edgerunners2078EncounterSystem.IsPlayerInSafeZoneBypassAreaCached(gi, this.m_executionOwner)
        && !Edgerunners2078EncounterSystem.IsModWeaponLockoutActive(gi)
        && !StatusEffectSystem.ObjectHasStatusEffect(this.m_executionOwner, t"BaseStatusEffect.Braindance")
        && !StatusEffectSystem.ObjectHasStatusEffect(this.m_executionOwner, t"BaseStatusEffect.CyberspacePresence") {
        this.m_weaponReadyListenerReturnValue = true;
      }
    }
  }
}

@wrapMethod(DefaultTransition)
protected const func IsInSafeSceneTier(const scriptInterface: ref<StateGameScriptInterface>) -> Bool {
  if IsDefined(scriptInterface) && IsDefined(scriptInterface.executionOwner) {
    let owner: ref<GameObject> = scriptInterface.executionOwner;
    let gi: GameInstance = owner.GetGame();
    let playerPuppet: ref<PlayerPuppet> = owner as PlayerPuppet;
    if IsDefined(playerPuppet)
      && PlayerPuppet.GetSceneTier(playerPuppet) <= 2
      && Edgerunners2078EncounterSystem.IsPlayerInSafeZoneBypassAreaCached(gi, owner)
      && !Edgerunners2078EncounterSystem.IsModWeaponLockoutActive(gi)
      && !StatusEffectSystem.ObjectHasStatusEffect(owner, t"BaseStatusEffect.Braindance")
      && !StatusEffectSystem.ObjectHasStatusEffect(owner, t"BaseStatusEffect.CyberspacePresence")
      && !StatusEffectSystem.ObjectHasStatusEffectWithTag(owner, n"VehicleScene") {
      return false;
    }
  }
  return wrappedMethod(scriptInterface);
}

@wrapMethod(DefaultTransition)
public const func IsEmptyHandsForced(const stateContext: ref<StateContext>, const scriptInterface: ref<StateGameScriptInterface>) -> Bool {
  if IsDefined(scriptInterface) && IsDefined(scriptInterface.executionOwner) {
    let owner: ref<GameObject> = scriptInterface.executionOwner;
    if Edgerunners2078EncounterSystem.IsPlayerInSafeZoneBypassAreaCached(owner.GetGame(), owner)
      && !this.IsNoCombatActionsForced(scriptInterface) {
      return false;
    }
  }
  return wrappedMethod(stateContext, scriptInterface);
}

@wrapMethod(DefaultTransition)
public const func IsSafeStateForced(const stateContext: ref<StateContext>, const scriptInterface: ref<StateGameScriptInterface>) -> Bool {
  if IsDefined(scriptInterface) && IsDefined(scriptInterface.executionOwner) {
    let owner: ref<GameObject> = scriptInterface.executionOwner;
    if Edgerunners2078EncounterSystem.IsPlayerInSafeZoneBypassAreaCached(owner.GetGame(), owner) {
      return false;
    }
  }
  return wrappedMethod(stateContext, scriptInterface);
}

@wrapMethod(DefaultTransition)
protected const func IsInSafeZone(const scriptInterface: ref<StateGameScriptInterface>) -> Bool {
  if IsDefined(scriptInterface) && IsDefined(scriptInterface.executionOwner) {
    let owner: ref<GameObject> = scriptInterface.executionOwner;
    if Edgerunners2078EncounterSystem.IsPlayerInSafeZoneBypassAreaCached(owner.GetGame(), owner) {
      return false;
    }
  }
  return wrappedMethod(scriptInterface);
}

@wrapMethod(DefaultTransition)
protected const func ShouldIgnoreWeaponSafe(const scriptInterface: ref<StateGameScriptInterface>) -> Bool {
  if IsDefined(scriptInterface) && IsDefined(scriptInterface.executionOwner) {
    let owner: ref<GameObject> = scriptInterface.executionOwner;
    if Edgerunners2078EncounterSystem.IsPlayerInSafeZoneBypassAreaCached(owner.GetGame(), owner) {
      return true;
    }
  }
  return wrappedMethod(scriptInterface);
}

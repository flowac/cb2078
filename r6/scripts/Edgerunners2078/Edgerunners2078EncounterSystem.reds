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
    this.ClearScrollableDialogHub(0);
    this.RestartDirectorLoop();
  }

  public func OnDetach() -> Void {
    this.m_tickGen += 1;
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
    if player.IsReplacer() {
      return false;
    }
    if PlayerPuppet.GetSceneTier(player) > 1 {
      return false;
    }
    if this.IsInUiMenu() {
      return false;
    }
    let distToQ204: Float = Vector4.Distance(player.GetWorldPosition(), Edgerunners2078Config.Q204PacificaApartmentPosition());
    if distToQ204 < Edgerunners2078Config.Q204ExclusionRadius() {
      return false;
    }
    return true;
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
    }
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
      if this.m_activeDialogHubID == Edgerunners2078Config.DialogHubLucyWait1() {
        this.ResolveLucyWait1Choice(this.m_dialogSelectedIndex);
        return true;
      }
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
  if Equals(replyId, "choice_lucy_ignore") || Equals(replyId, "choice_lucy_wait") {
    let playerObj: ref<GameObject> = this.m_playerObject;
    if IsDefined(playerObj) {
      let encSys: ref<Edgerunners2078EncounterSystem> = Edgerunners2078EncounterSystem.GetInstance(playerObj.GetGame());
      if IsDefined(encSys) {
        encSys.OnLucySmsReplySelected(replyId);
      }
    }
  }
}

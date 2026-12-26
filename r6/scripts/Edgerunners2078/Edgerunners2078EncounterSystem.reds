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

public class Edgerunners2078PenthouseBeatCallback extends DelayCallback {
  public let encSys: wref<Edgerunners2078EncounterSystem>;
  public let gen: Int32;
  public let beat: Int32;

  public static func Create(sys: ref<Edgerunners2078EncounterSystem>, generation: Int32, beatIdx: Int32) -> ref<Edgerunners2078PenthouseBeatCallback> {
    let cb: ref<Edgerunners2078PenthouseBeatCallback> = new Edgerunners2078PenthouseBeatCallback();
    cb.encSys = sys;
    cb.gen = generation;
    cb.beat = beatIdx;
    return cb;
  }

  public func Call() -> Void {
    let sys: ref<Edgerunners2078EncounterSystem> = this.encSys;
    if IsDefined(sys) {
      sys.OnPenthouseConfrontationBeat(this.gen, this.beat);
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
  private let m_konpekiLobbySpawned: Bool;
  private let m_konpekiPenthouseSpawned: Bool;
  private let m_konpekiEscapeSpawned: Bool;
  private let m_motelRoomSpawned: Bool;
  private let m_rebeccaFighting: Bool;
  private let m_takemuraFighting: Bool;
  private let m_kiwiFinalSpawned: Bool;
  private let m_penthouseBeatGen: Int32;
  private let m_penthouseBeatDelayID: DelayID;
  private let m_testKickoffBypass: Bool;

  // DialogChoiceHubs state
  private let m_activeDialogHubID: Int32;
  private let m_activeDialogHubs: DialogChoiceHubs;
  private let m_dialogChoiceCount: Int32;
  private let m_dialogSelectedIndex: Int32;
  private let m_dialogInputRegistered: Bool;

  // Pending DialogChoiceHubs retry cache (when a foreign hub occupies UIInteractions)
  private let m_pendingDialogHubID: Int32;
  private let m_pendingDialogTitle: String;
  private let m_pendingDialogChoices: array<ListChoiceData>;
  private let m_pendingDialogInitialIndex: Int32;

  public static func GetInstance(gi: GameInstance) -> ref<Edgerunners2078EncounterSystem> {
    let sc: ref<ScriptableSystemsContainer> = GameInstance.GetScriptableSystemsContainer(gi);
    if !IsDefined(sc) {
      return null;
    }
    return sc.Get(n"Edgerunners2078.Edgerunners2078EncounterSystem") as Edgerunners2078EncounterSystem;
  }

  public func OnAttach() -> Void {
    this.m_tickDelayID = GetInvalidDelayID();
    this.m_penthouseBeatDelayID = GetInvalidDelayID();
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
    this.m_konpekiLobbySpawned = false;
    this.m_konpekiPenthouseSpawned = false;
    this.m_konpekiEscapeSpawned = false;
    this.m_motelRoomSpawned = false;
    this.m_rebeccaFighting = false;
    this.m_takemuraFighting = false;
    this.m_kiwiFinalSpawned = false;
    this.m_penthouseBeatGen += 1;
    this.ClearScrollableDialogHub(0);
    this.RestartDirectorLoop();
  }

  public func OnDetach() -> Void {
    this.m_tickGen += 1;
    this.m_penthouseBeatGen += 1;
    this.m_judySafeZoneBypassActive = false;
    let ds: ref<DelaySystem> = GameInstance.GetDelaySystem(this.GetGameInstance());
    if IsDefined(ds) {
      if this.m_tickDelayID != GetInvalidDelayID() {
        ds.CancelDelay(this.m_tickDelayID);
        this.m_tickDelayID = GetInvalidDelayID();
      }
      if this.m_penthouseBeatDelayID != GetInvalidDelayID() {
        ds.CancelDelay(this.m_penthouseBeatDelayID);
        this.m_penthouseBeatDelayID = GetInvalidDelayID();
      }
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
    if stateSys.IsKnockoutPending() || PlayerPuppet.GetSceneTier(player) > 2 {
      this.m_judySafeZoneBypassActive = false;
      return;
    }
    let stage: Int32 = stateSys.GetStageInt();
    let shouldBypass: Bool = false;
    // Extend scoped safe-zone firearm unlock to Konpeki Plaza 2.0 interior stages (7, 8, 9)
    if stage == EnumInt(Edgerunners2078Stage.KonpekiLobby)
      || stage == EnumInt(Edgerunners2078Stage.KonpekiPenthouse)
      || stage == EnumInt(Edgerunners2078Stage.KonpekiEscape) {
      shouldBypass = true;
    } else if stage == EnumInt(Edgerunners2078Stage.NoTellMotel) {
      // Extend scoped safe-zone combat bypass strictly to No-Tell Motel Room 204 during NoTellMotel (12)
      let distMotel: Float = Vector4.Distance(player.GetWorldPosition(), Edgerunners2078Config.NoTellRoom204CenterPosition());
      shouldBypass = distMotel < Edgerunners2078Config.NoTellSafeZoneBypassRadius();
    } else {
      let judyState: Int32 = stateSys.GetJudyWarned();
      let isStep2Stage: Bool = stage == EnumInt(Edgerunners2078Stage.Step2PrepReady) || stage == EnumInt(Edgerunners2078Stage.LucyWait2);
      let judyBeatActive: Bool = isStep2Stage && (judyState == 0 || judyState == 2);
      if judyBeatActive {
        let distJudy: Float = Vector4.Distance(player.GetWorldPosition(), Edgerunners2078Config.JudyApartmentPosition());
        shouldBypass = distJudy < Edgerunners2078Config.JudySafeZoneBypassRadius();
      }
    }
    this.m_judySafeZoneBypassActive = shouldBypass;
    if shouldBypass {
      let gi: GameInstance = this.GetGameInstance();
      if Edgerunners2078EncounterSystem.IsPlayerInSafeZoneBypassAreaCached(gi, player)
        && (StatusEffectSystem.ObjectHasStatusEffect(player, t"GameplayRestriction.NoCombat")
          || StatusEffectSystem.ObjectHasStatusEffect(player, t"GameplayRestriction.NoWeapons")) {
        Edgerunners2078EncounterSystem.ClearSafeZoneRestrictions(gi, player);
      }
    }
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

    // Retry deferred DialogChoiceHub once any foreign hub clears UIInteractions
    if this.m_activeDialogHubID == 0 && this.m_pendingDialogHubID != 0 {
      let pId: Int32 = this.m_pendingDialogHubID;
      let pTitle: String = this.m_pendingDialogTitle;
      let pChoices: array<ListChoiceData> = this.m_pendingDialogChoices;
      let pIdx: Int32 = this.m_pendingDialogInitialIndex;
      this.ShowScrollableDialogHub(pId, pTitle, pChoices, pIdx);
    }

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
      } else if castSys.CountAliveByRole(Edgerunners2078CastRole.WarmupEnemy) == 0 && !castSys.HasPendingSpawnsForRole(Edgerunners2078CastRole.WarmupEnemy) {
        this.m_warmup1Spawned = false;
        stateSys.SetWarmupCount(1);
        stateSys.SetStageInt(EnumInt(Edgerunners2078Stage.Warmup2));
        fbSys.CompleteQuestObjective("01_warmup_little_china", "pin_warmup_little_china");
        fbSys.ActivateQuestObjective("02_warmup_crane_dockyard", "pin_warmup_crane_dockyard", true);
        fbSys.PlayVoiceLine("Rebecca", "rebecca_002", n"Edgerunners2078_Sub_Warmup1_Clear", "Clean sweep! Next warm-up is up at the Northside Crane Dockyard.", 5.0);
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
      } else if castSys.CountAliveByRole(Edgerunners2078CastRole.WarmupEnemy) == 0 && !castSys.HasPendingSpawnsForRole(Edgerunners2078CastRole.WarmupEnemy) {
        this.m_warmup2Spawned = false;
        stateSys.SetWarmupCount(2);
        stateSys.SetStageInt(EnumInt(Edgerunners2078Stage.LucyWait1));
        stateSys.StartWaitClock(1, Edgerunners2078Config.WaitDurationSeconds());
        fbSys.CompleteQuestObjective("02_warmup_crane_dockyard", "pin_warmup_crane_dockyard");
        fbSys.ActivateQuestObjective("03_lucy_wait1", "pin_lucy_wait1", true);
        fbSys.SendLucySms("msg_lucy_wait1", true);
        fbSys.PlayVoiceLine("Rebecca", "rebecca_005", n"Edgerunners2078_Sub_Warmup2_Clear", "Two for two! Wait -- Lucy's blowing up your holo.", 5.0);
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

    // Stage 6: KonpekiReady -> open Entrance Launch hub (207809) at Waterfront / Entrance
    if stage == EnumInt(Edgerunners2078Stage.KonpekiReady) {
      let distW: Float = Vector4.Distance(playerPos, Edgerunners2078Config.KonpekiWaterfrontPosition());
      let distE: Float = Vector4.Distance(playerPos, Edgerunners2078Config.KonpekiEntrancePosition());
      if (distW <= Edgerunners2078Config.EncounterTriggerRadius() || distE <= 35.0) && this.m_activeDialogHubID == 0 {
        this.OpenKonpekiEnterDialogHub(fbSys);
      }
      return;
    }

    // Stage 7: KonpekiLobby -> Metal Detector / Flathead Checkpoint -> Lift Override (207810)
    if stage == EnumInt(Edgerunners2078Stage.KonpekiLobby) {
      let liftPos: Vector4 = Edgerunners2078Config.KonpekiLobbyLiftPosition();
      if Vector4.Distance(playerPos, liftPos) <= 18.0 && this.m_activeDialogHubID == 0 {
        this.OpenKonpekiLobbyLiftDialogHub(fbSys);
      }
      return;
    }

    // Stage 8: KonpekiPenthouse (Z=308.0) -> Safe & Setpiece (207811) -> Escape Lift (207812)
    if stage == EnumInt(Edgerunners2078Stage.KonpekiPenthouse) {
      if stateSys.GetHanakoMurderSeen() == 0 {
        let safePos: Vector4 = Edgerunners2078Config.KonpekiPenthouseSafePosition();
        let murderPos: Vector4 = Edgerunners2078Config.KonpekiPenthouseMurderPosition();
        if (Vector4.Distance(playerPos, safePos) <= 22.0 || Vector4.Distance(playerPos, murderPos) <= 22.0) && this.m_activeDialogHubID == 0 {
          this.OpenKonpekiPenthouseDialogHub(stateSys, fbSys);
        }
      } else if stateSys.HasNetrunnerBailed() && this.m_activeDialogHubID == 0 {
        let pLift: Vector4 = Edgerunners2078Config.KonpekiPenthouseLiftPosition();
        if Vector4.Distance(playerPos, pLift) <= 24.0 {
          this.OpenKonpekiEscapeLiftDialogHub(fbSys);
        }
      }
      return;
    }

    // Stage 9: KonpekiEscape -> Hard Escape to Waterfront Exit -> NoTellReady (11)
    if stage == EnumInt(Edgerunners2078Stage.KonpekiEscape) {
      let exitPos: Vector4 = Edgerunners2078Config.KonpekiWaterfrontExitPosition();
      if Vector4.Distance(playerPos, exitPos) <= 22.0 {
        this.CompleteKonpekiEscape(stateSys, castSys, fbSys);
      } else if Vector4.Distance(playerPos, Edgerunners2078Config.KonpekiEntrancePosition()) <= 18.0 && this.m_activeDialogHubID == 0 {
        this.OpenKonpekiEscapeExitDialogHub(fbSys);
      }
      return;
    }

    // Stage 11: NoTellReady -> Approaching Room 204 enters NoTellMotel (12)
    if stage == EnumInt(Edgerunners2078Stage.NoTellReady) {
      let distR204: Float = Vector4.Distance(playerPos, Edgerunners2078Config.NoTellRoom204CenterPosition());
      if distR204 <= 20.0 {
        this.EnterNoTellRoom204(stateSys, castSys, fbSys);
      }
      return;
    }

    // Stage 12: NoTellMotel -> Rebecca mini-boss / Takemura boss defeat tracking + OnRestored recovery
    if stage == EnumInt(Edgerunners2078Stage.NoTellMotel) {
      if stateSys.HasTakemuraKnocked() && !stateSys.IsTakemuraDefeated() {
        if this.m_takemuraFighting {
          if castSys.CountAliveByRole(Edgerunners2078CastRole.Takemura) == 0 && !castSys.HasPendingSpawnsForRole(Edgerunners2078CastRole.Takemura) {
            this.OnTakemuraMotelDeath();
          }
        } else if castSys.CountAliveByRole(Edgerunners2078CastRole.Takemura) == 0
          && !castSys.HasPendingSpawnsForRole(Edgerunners2078CastRole.Takemura)
          && this.m_activeDialogHubID == 0
          && this.m_pendingDialogHubID == 0 {
          this.OpenMotelDoorDialogHub(fbSys);
        }
        return;
      }

      if !stateSys.HasTakemuraKnocked() && !this.m_motelRoomSpawned {
        let distR204Reload: Float = Vector4.Distance(playerPos, Edgerunners2078Config.NoTellRoom204CenterPosition());
        if distR204Reload <= 20.0 {
          this.m_motelRoomSpawned = true;
          if stateSys.IsRebeccaKilled() {
            this.StartTakemuraDoorKnock(stateSys, fbSys);
          } else {
            castSys.TryForceOpenDoorByNodeRef(gi, Edgerunners2078Config.NoTellDoorNodeRef());
            let rebPosReload: Vector4 = Edgerunners2078Config.NoTellRebeccaSpotPosition();
            let isTeasedReload: Bool = stateSys.IsRebeccaTeased();
            castSys.SpawnMemberAt(
              Edgerunners2078CastRole.Rebecca,
              Edgerunners2078Config.RecordRebecca(),
              rebPosReload,
              115.6,
              isTeasedReload,
              !isTeasedReload,
              t"Items.Preset_Carnage_Edgerunners"
            );
            if isTeasedReload {
              this.m_rebeccaFighting = true;
            } else {
              this.OpenMotelRebeccaDialogHub(fbSys);
            }
          }
        }
        return;
      }

      if this.m_rebeccaFighting && castSys.CountAliveByRole(Edgerunners2078CastRole.Rebecca) == 0 && !castSys.HasPendingSpawnsForRole(Edgerunners2078CastRole.Rebecca) {
        this.OnRebeccaMotelDeath();
      } else if !this.m_rebeccaFighting && !stateSys.HasTakemuraKnocked() && this.m_motelRoomSpawned
        && castSys.CountAliveByRole(Edgerunners2078CastRole.Rebecca) == 0
        && !castSys.HasPendingSpawnsForRole(Edgerunners2078CastRole.Rebecca) {
        this.OnRebeccaMotelDeath();
      }
      return;
    }

    // Stage 13: NoTellWait -> 30-min wait inside Room 204 + early-exit corridor camera trap
    if stage == EnumInt(Edgerunners2078Stage.NoTellWait) {
      if stateSys.GetWaitActive() == 3 {
        if stateSys.IsWaitClockExpired() {
          this.CompleteMotelWait(stateSys, castSys, fbSys);
        } else if this.IsPlayerOutsideRoom204Corridor(playerPos) && stateSys.GetFlatlineReason() != 2 {
          fbSys.TriggerInstantFlatline(2, true);
        }
      }
      return;
    }

    // Stage 14: FinalMeetKiwi -> North Pier verdict, Mysterious Stranger revocation, attack trap
    if stage == EnumInt(Edgerunners2078Stage.FinalMeetKiwi) {
      let kiwiAnchor: Vector4 = Edgerunners2078Config.KiwiFinalMeetPosition();
      if !this.m_kiwiFinalSpawned {
        if Vector4.Distance(playerPos, kiwiAnchor) <= 35.0 {
          this.StartKiwiFinalVerdict(stateSys, castSys, fbSys);
        }
      } else {
        let kiwiNpc: ref<NPCPuppet> = castSys.GetFirstAliveByRole(Edgerunners2078CastRole.Kiwi);
        if IsDefined(kiwiNpc) {
          let sps: ref<StatPoolsSystem> = GameInstance.GetStatPoolsSystem(gi);
          if IsDefined(sps) {
            let hpPct: Float = sps.GetStatPoolValue(Cast<StatsObjectID>(kiwiNpc.GetEntityID()), gamedataStatPoolType.Health, true);
            if hpPct < 95.0 && stateSys.GetFlatlineReason() != 3 {
              this.OnKiwiAttackedOrKilled();
            }
          }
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

    fbSys.PlayVoiceLine("Rebecca", "rebecca_001", n"Edgerunners2078_Sub_Warmup1_Start", "Alright V, King's got our flank -- let's clear these gonks fast!", 4.5);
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

    fbSys.PlayVoiceLine("Rebecca", "rebecca_003", n"Edgerunners2078_Sub_Warmup2_Start", "Dockyard's crawling with mercs. Stay sharp, King -- don't eat lead!", 4.5);
  }

  public func OnWeakKingCombatDeath() -> Void {
    let fbSys: ref<Edgerunners2078FeedbackSystem> = Edgerunners2078FeedbackSystem.GetInstance(this.GetGameInstance());
    if IsDefined(fbSys) {
      fbSys.PlayVoiceLine("Rebecca", "rebecca_004", n"Edgerunners2078_Sub_KingDown", "Shit! King's flatlined! We're finishing this without him!", 5.0);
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
    fbSys.PlayVoiceLine("Lucy", "lucy_001", n"Edgerunners2078_Sub_LucyArrive", "I told you to wait, V. Call off Konpeki 2.0 right now.", 5.0);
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
    let castSys: ref<Edgerunners2078CastSystem> = Edgerunners2078CastSystem.GetInstance(gi);
    let fbSys: ref<Edgerunners2078FeedbackSystem> = Edgerunners2078FeedbackSystem.GetInstance(gi);
    if !IsDefined(stateSys) || !IsDefined(fbSys) {
      return;
    }

    this.ClearScrollableDialogHub(Edgerunners2078Config.DialogHubLucyWait1());
    if IsDefined(castSys) {
      castSys.DeaggroAndDespawnRole(Edgerunners2078CastRole.Lucy);
    }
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
      fbSys.PlayVoiceLine("Lucy", "lucy_002", n"Edgerunners2078_Sub_LucyAccept", "Smartest choice you've made all week. Stay out of Konpeki.", 5.0);
      fbSys.ShowWarningBanner(n"Edgerunners2078_Banner_HeistCalledOff", "KONPEKI 2.0 CALLED OFF", 4.0, SimpleMessageType.Neutral, true);
    } else {
      stateSys.SetDisagreedLucyWait1(true);
      fbSys.PlayVoiceLine("Lucy", "lucy_003", n"Edgerunners2078_Sub_LucyDisagree", "Then you leave me no choice. Sleep it off at Vik's.", 3.0);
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
    fbSys.PlayVoiceLine("Rebecca", "rebecca_006", n"Edgerunners2078_Sub_IgnoreWait", "Screw waiting around -- let's roll on All Foods and prep Konpeki 2.0!", 5.0);
    fbSys.ShowWarningBanner(n"Edgerunners2078_Banner_Step2Ready", "KONPEKI 2.0 PREP UNLOCKED", 4.0, SimpleMessageType.Neutral, true);
  }

  public func OnLucySmsReplySelected(replyId: String) -> Void {
    let gi: GameInstance = this.GetGameInstance();
    let fbSys: ref<Edgerunners2078FeedbackSystem> = Edgerunners2078FeedbackSystem.GetInstance(gi);
    if Equals(replyId, "choice_lucy_ignore") {
      this.TriggerIgnoreLucyWait1();
    } else if Equals(replyId, "choice_lucy_wait") {
      this.ClearScrollableDialogHub(Edgerunners2078Config.DialogHubIgnoreWait());
      if IsDefined(fbSys) {
        fbSys.PlayVVoiceLine("v_001", n"Edgerunners2078_Journal_Reply_LucyWait", "Fine. I'll wait 30 minutes.", 4.0);
      }
    } else if Equals(replyId, "choice_lucy_wait2_ignore") {
      this.TriggerIgnoreLucyWait2();
    } else if Equals(replyId, "choice_lucy_wait2_wait") {
      this.ClearScrollableDialogHub(Edgerunners2078Config.DialogHubIgnoreWait2());
      if IsDefined(fbSys) {
        fbSys.PlayVVoiceLine("v_002", n"Edgerunners2078_Journal_Reply_LucyWait2_Wait", "Alright, alright -- holding outside Konpeki for 30 minutes.", 4.0);
      }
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
        } else if !this.m_allFoodsFighting {
          let afCombat: Bool = castSys.IsAnyMemberOfRoleInCombat(Edgerunners2078CastRole.Royce)
            || castSys.IsAnyMemberOfRoleInCombat(Edgerunners2078CastRole.MaelstromGuard);
          let afDeadNoPending: Bool = castSys.CountAliveByRole(Edgerunners2078CastRole.Royce) == 0
            && !castSys.HasPendingSpawnsForRole(Edgerunners2078CastRole.Royce);
          if afCombat || afDeadNoPending {
            this.OnAllFoodsMemberDamagedOrKilled();
          } else if this.m_activeDialogHubID == 0 && this.m_pendingDialogHubID == 0 && Vector4.Distance(playerPos, afAnchor) <= 25.0 {
            this.OpenAllFoodsDialogHub(fbSys);
          }
        } else if this.m_allFoodsFighting {
          let aliveRoyce: Int32 = castSys.CountAliveByRole(Edgerunners2078CastRole.Royce);
          let aliveGuards: Int32 = castSys.CountAliveByRole(Edgerunners2078CastRole.MaelstromGuard);
          let pendingAf: Bool = castSys.HasPendingSpawnsForRole(Edgerunners2078CastRole.Royce)
            || castSys.HasPendingSpawnsForRole(Edgerunners2078CastRole.MaelstromGuard);
          if aliveRoyce == 0 && aliveGuards == 0 && !pendingAf {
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
      let pendingMer: Bool = castSys.HasPendingSpawnsForRole(Edgerunners2078CastRole.Meredith)
        || castSys.HasPendingSpawnsForRole(Edgerunners2078CastRole.MilitechEscort);
      if (aliveMer == 0 && !pendingMer) || distMer > Edgerunners2078Config.MeredithEscapeRadius() {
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
      if !this.m_judySpawned && !castSys.IsTeleportSettling() && distJudy <= Edgerunners2078Config.JudySafeZoneBypassRadius() {
        this.SpawnJudyEncounter(castSys, fbSys, judyAnchor);
      } else if this.m_judySpawned && this.m_activeDialogHubID == 0 && this.m_pendingDialogHubID == 0 && distJudy <= 12.0 {
        this.OpenJudyDialogHub(fbSys);
      }
    } else if judyState == 2 {
      if castSys.CountAliveByRole(Edgerunners2078CastRole.Judy) == 0 && !castSys.HasPendingSpawnsForRole(Edgerunners2078CastRole.Judy) {
        this.OnJudyDeath();
      } else if distJudy > Edgerunners2078Config.JudyRetreatDeaggroRadius() {
        // Judy does not chase if V runs away (> 18m retreat -> clean de-aggro & bypass clear)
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
    fbSys.PlayVoiceLine("Royce", "royce_001", n"Edgerunners2078_Sub_AllFoods_Start", "Another Flathead?! You've got balls walking back onto my turf, V!", 5.0);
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
      // If no live or pending enemies remain, award Flathead cleanly
      if castSys.CountAliveByRole(Edgerunners2078CastRole.Royce) == 0
        && castSys.CountAliveByRole(Edgerunners2078CastRole.MaelstromGuard) == 0
        && !castSys.HasPendingSpawnsForRole(Edgerunners2078CastRole.Royce)
        && !castSys.HasPendingSpawnsForRole(Edgerunners2078CastRole.MaelstromGuard) {
        this.m_allFoodsFighting = false;
        this.CompleteAllFoodsGrab(stateSys, fbSys);
      }
    } else {
      stateSys.SetHasFlathead(false);
      stateSys.SetAllFoodsResolved(2);
      castSys.DeaggroAndDespawnRole(Edgerunners2078CastRole.Royce);
      castSys.DeaggroAndDespawnRole(Edgerunners2078CastRole.MaelstromGuard);
      fbSys.CompleteQuestObjective("04a_allfoods_flathead", "pin_allfoods_flathead");
      fbSys.PlayVoiceLine("Rebecca", "rebecca_008", n"Edgerunners2078_Sub_AllFoods_Skipped", "No Flathead? Fine, we shoot our way in!", 4.5);
    }
  }

  private func CompleteAllFoodsGrab(stateSys: ref<Edgerunners2078StateSystem>, fbSys: ref<Edgerunners2078FeedbackSystem>) -> Void {
    stateSys.SetHasFlathead(true);
    stateSys.SetAllFoodsResolved(1);
    fbSys.CompleteQuestObjective("04a_allfoods_flathead", "pin_allfoods_flathead");
    fbSys.PlayVoiceLine("Rebecca", "rebecca_007", n"Edgerunners2078_Sub_AllFoods_Grabbed", "Got the Flathead! Let's move on Konpeki Plaza!", 4.5);
    fbSys.ShowWarningBanner(n"Edgerunners2078_Banner_FlatheadAcquired", "FLATHEAD ACQUIRED", 3.5, SimpleMessageType.Neutral, true);
  }

  public func OnAllFoodsMemberDamagedOrKilled() -> Void {
    let gi: GameInstance = this.GetGameInstance();
    let stateSys: ref<Edgerunners2078StateSystem> = Edgerunners2078StateSystem.GetInstance(gi);
    let castSys: ref<Edgerunners2078CastSystem> = Edgerunners2078CastSystem.GetInstance(gi);
    let fbSys: ref<Edgerunners2078FeedbackSystem> = Edgerunners2078FeedbackSystem.GetInstance(gi);
    if !IsDefined(stateSys) || !IsDefined(castSys) || !IsDefined(fbSys) {
      return;
    }
    if !this.m_allFoodsSpawned || stateSys.GetAllFoodsResolved() != 0 {
      return;
    }
    if !this.m_allFoodsFighting {
      this.ClearScrollableDialogHub(Edgerunners2078Config.DialogHubAllFoods());
      this.m_allFoodsFighting = true;
      castSys.FlipRoleHostile(Edgerunners2078CastRole.Royce);
      castSys.FlipRoleHostile(Edgerunners2078CastRole.MaelstromGuard);
    }
    if castSys.CountAliveByRole(Edgerunners2078CastRole.Royce) == 0
      && castSys.CountAliveByRole(Edgerunners2078CastRole.MaelstromGuard) == 0
      && !castSys.HasPendingSpawnsForRole(Edgerunners2078CastRole.Royce)
      && !castSys.HasPendingSpawnsForRole(Edgerunners2078CastRole.MaelstromGuard) {
      this.m_allFoodsFighting = false;
      this.CompleteAllFoodsGrab(stateSys, fbSys);
    }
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
    fbSys.PlayVoiceLine("Meredith Stout", "meredith_001", n"Edgerunners2078_Sub_Meredith_Ambush", "Losing another convoy? Open fire -- waste this merc!", 4.5);
  }

  private func SpawnJudyEncounter(castSys: ref<Edgerunners2078CastSystem>, fbSys: ref<Edgerunners2078FeedbackSystem>, anchor: Vector4) -> Void {
    this.m_judySpawned = true;
    castSys.SpawnMemberAt(Edgerunners2078CastRole.Judy, Edgerunners2078Config.RecordJudy(), anchor, 90.0, false, true, t"Items.Preset_Lexington_Default");
    fbSys.SendContactSms("edgerunners2078_judy", "conv_judy_step2", "msg_judy_warn");
    fbSys.ActivateQuestObjective("04c_optional_judy", "pin_optional_judy", false);
    fbSys.PlayVoiceLine("Judy", "judy_001", n"Edgerunners2078_Sub_Judy_Warn", "Get out of my apartment, V. Now. I'm not helping you do Konpeki again.", 5.0);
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
      fbSys.PlayVoiceLine("Judy", "judy_002", n"Edgerunners2078_Sub_Judy_Leave", "Good. Stay out of trouble, V.", 4.0);
    } else {
      stateSys.SetJudyWarned(2);
      castSys.FlipRoleHostile(Edgerunners2078CastRole.Judy);
      fbSys.PlayVoiceLine("Judy", "judy_003", n"Edgerunners2078_Sub_Judy_Shoot", "I told you to leave! Take the hint!", 4.5);
    }
  }

  private func ResolveJudyRetreat(stateSys: ref<Edgerunners2078StateSystem>, castSys: ref<Edgerunners2078CastSystem>, fbSys: ref<Edgerunners2078FeedbackSystem>) -> Void {
    stateSys.SetJudyWarned(3);
    this.m_judySafeZoneBypassActive = false;
    castSys.DeaggroAndDespawnRole(Edgerunners2078CastRole.Judy);
    fbSys.CompleteQuestObjective("04c_optional_judy", "pin_optional_judy");
    fbSys.PlayVoiceLine("Judy", "judy_004", n"Edgerunners2078_Sub_Judy_Retreat", "And stay out!", 3.5);
  }

  public func OnJudyDeath() -> Void {
    let gi: GameInstance = this.GetGameInstance();
    let stateSys: ref<Edgerunners2078StateSystem> = Edgerunners2078StateSystem.GetInstance(gi);
    let fbSys: ref<Edgerunners2078FeedbackSystem> = Edgerunners2078FeedbackSystem.GetInstance(gi);
    if !IsDefined(stateSys) || !IsDefined(fbSys) {
      return;
    }
    let judyState: Int32 = stateSys.GetJudyWarned();
    if judyState == 0 || judyState == 2 {
      this.ClearScrollableDialogHub(Edgerunners2078Config.DialogHubJudy());
      stateSys.SetJudyWarned(3);
      this.m_judySafeZoneBypassActive = false;
      fbSys.CompleteQuestObjective("04c_optional_judy", "pin_optional_judy");
    }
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
    fbSys.PlayVoiceLine("Lucy", "lucy_004", n"Edgerunners2078_Sub_LucyWait2_Arrive", "You actually came to Konpeki?! Are you trying to get everyone killed?! Call it off right now!", 5.0);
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
    let castSys: ref<Edgerunners2078CastSystem> = Edgerunners2078CastSystem.GetInstance(gi);
    let fbSys: ref<Edgerunners2078FeedbackSystem> = Edgerunners2078FeedbackSystem.GetInstance(gi);
    if !IsDefined(stateSys) || !IsDefined(fbSys) {
      return;
    }
    this.ClearScrollableDialogHub(Edgerunners2078Config.DialogHubLucyWait2());
    if IsDefined(castSys) {
      castSys.DeaggroAndDespawnRole(Edgerunners2078CastRole.Lucy);
    }
    stateSys.ClearWaitClock();
    stateSys.SetHeistCalledOff(2);
    stateSys.SetStageInt(EnumInt(Edgerunners2078Stage.HeistCalledOffEnd));

    fbSys.CompleteQuestObjective("06_lucy_wait2", "pin_lucy_wait2");
    fbSys.ActivateQuestObjective("05_heist_called_off", "pin_heist_called_off", false);
    fbSys.CompleteQuestObjective("05_heist_called_off", "pin_heist_called_off");
    fbSys.CompleteQuestLine();

    if choiceIndex == 0 {
      fbSys.SendLucySms("msg_lucy_wait2_called_off", false);
      fbSys.PlayVoiceLine("Lucy", "lucy_005", n"Edgerunners2078_Sub_LucyWait2_Accept", "Good. Go home before Arasaka buries you.", 5.0);
      fbSys.ShowWarningBanner(n"Edgerunners2078_Banner_HeistCalledOff", "KONPEKI 2.0 CALLED OFF", 4.0, SimpleMessageType.Neutral, true);
    } else {
      fbSys.PlayVoiceLine("Lucy", "lucy_006", n"Edgerunners2078_Sub_LucyWait2_Refuse", "I warned you twice, V. Shutting you down.", 3.0);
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
    fbSys.PlayVoiceLine("Rebecca", "rebecca_009", n"Edgerunners2078_Sub_LucyWait2_Ignored", "Lucy can yell all she wants -- Konpeki 2.0 is a go!", 5.0);
    fbSys.ShowWarningBanner(n"Edgerunners2078_Banner_KonpekiReady", "KONPEKI PLAZA 2.0 READY", 4.0, SimpleMessageType.Neutral, true);
  }

  // ---------------------------------------------------------------------------
  // Step 3: Konpeki Plaza 2.0 (3 Branches, Z=308 Penthouse, Hard Escape)
  // Indoor-only raycasts (+2.0m..-3.0m) & PSS ~65m despawn discipline enforced.
  // ---------------------------------------------------------------------------

  private func ResolveActiveKonpekiBranch(stateSys: ref<Edgerunners2078StateSystem>) -> Int32 {
    if stateSys.IsKingDead() {
      return 1;
    }
    if stateSys.HasFlathead() {
      return 2;
    }
    return 3;
  }

  private func TryOpenKonpekiLobbyDoors(castSys: ref<Edgerunners2078CastSystem>) -> Void {
    let gi: GameInstance = this.GetGameInstance();
    castSys.TryForceOpenDoorByNodeRef(gi, "#konpeki_plaza_entrance_door");
    castSys.TryForceOpenDoorByNodeRef(gi, "#q005_dvc_konpeki_front_door_shutter");
    castSys.TryForceOpenDoorByNodeRef(gi, "#konpeki_gate");
  }

  private func OpenKonpekiEnterDialogHub(fbSys: ref<Edgerunners2078FeedbackSystem>) -> Void {
    let title: String = fbSys.ResolveLoc(n"Edgerunners2078_Dlg_KonpekiEnter_Title", "Konpeki Plaza Entrance");
    let cGo: ListChoiceData;
    cGo.inputActionName = n"None";
    cGo.localizedName = fbSys.ResolveLoc(n"Edgerunners2078_Dlg_KonpekiEnter_Go", "[Enter Konpeki Plaza] Start the infiltration.");
    ChoiceTypeWrapper.SetType(cGo.type, gameinteractionsChoiceType.QuestImportant);
    let choices: array<ListChoiceData>;
    ArrayPush(choices, cGo);
    this.ShowScrollableDialogHub(Edgerunners2078Config.DialogHubKonpekiEnter(), title, choices, 0);
  }

  private func EnterKonpekiLobby(stateSys: ref<Edgerunners2078StateSystem>, castSys: ref<Edgerunners2078CastSystem>, fbSys: ref<Edgerunners2078FeedbackSystem>) -> Void {
    this.ClearScrollableDialogHub(0);
    castSys.DespawnAllActiveCast();

    let branch: Int32 = this.ResolveActiveKonpekiBranch(stateSys);
    stateSys.SetKonpekiBranch(branch);
    stateSys.SetKonpekiAlarm(true);
    stateSys.SetFlatheadFried(branch == 2);
    stateSys.SetStageInt(EnumInt(Edgerunners2078Stage.KonpekiLobby));
    this.m_konpekiLobbySpawned = true;

    this.TryOpenKonpekiLobbyDoors(castSys);

    let mdPos: Vector4 = Edgerunners2078Config.KonpekiMetalDetectorPosition();
    castSys.TeleportToIndoorSafe(mdPos.X, mdPos.Y, mdPos.Z, 45.0);

    // Spawn branch-specific crew + hostile Arasaka lobby security (open lobby interior)
    let allyPos: Vector4 = mdPos;
    allyPos.X += 2.0;
    allyPos.Y += 2.5;
    if branch == 2 {
      castSys.SpawnMemberAt(Edgerunners2078CastRole.WeakKing, Edgerunners2078Config.RecordWeakKing(), allyPos, 45.0, false, false);
      let botPos: Vector4 = mdPos;
      botPos.X += 1.0;
      botPos.Y += 3.0;
      castSys.SpawnMemberAt(Edgerunners2078CastRole.FlatheadProxy, Edgerunners2078Config.RecordFlatheadProxy(), botPos, 45.0, false, true);
    } else {
      castSys.SpawnMemberAt(Edgerunners2078CastRole.Rebecca, Edgerunners2078Config.RecordRebecca(), allyPos, 45.0, false, false, t"Items.Preset_Carnage_Edgerunners");
    }

    let g1: Vector4 = mdPos; g1.X += 7.0; g1.Y += 8.0;
    let g2: Vector4 = mdPos; g2.X += 10.0; g2.Y += 12.0;
    let g3: Vector4 = Edgerunners2078Config.KonpekiLobbyLiftPosition(); g3.Y -= 6.0;
    castSys.SpawnMemberAt(Edgerunners2078CastRole.ArasakaGuard, Edgerunners2078Config.RecordArasakaGuard(), g1, 225.0, true, false);
    castSys.SpawnMemberAt(Edgerunners2078CastRole.ArasakaGuard, Edgerunners2078Config.RecordArasakaGuard(), g2, 225.0, true, false);
    castSys.SpawnMemberAt(Edgerunners2078CastRole.ArasakaElite, Edgerunners2078Config.RecordArasakaElite(), g3, 180.0, true, false);

    fbSys.CompleteQuestObjective("07_konpeki_ready", "pin_konpeki_ready");
    fbSys.ActivateQuestObjective("08_konpeki_lobby", "pin_konpeki_lobby", true);
    fbSys.ShowWarningBanner(n"Edgerunners2078_Banner_KonpekiAlarm", "KONPEKI LOCKDOWN - ALARM ACTIVE", 4.0, SimpleMessageType.Negative, true);

    if branch == 1 {
      fbSys.PlayVoiceLine("Rebecca", "rebecca_010", n"Edgerunners2078_Sub_Konpeki_MetalDetector", "Whoops! Metal detector tripped -- guns hot, V!", 5.0);
    } else if branch == 2 {
      castSys.SilentKillRole(Edgerunners2078CastRole.FlatheadProxy, false);
      fbSys.PlayVoiceLine("King", "king_001", n"Edgerunners2078_Sub_Konpeki_FlatheadFried", "Security EMP'd the Flathead! Alarm's live -- push for the penthouse lift!", 5.0);
    } else {
      fbSys.PlayVoiceLine("Rebecca", "rebecca_011", n"Edgerunners2078_Sub_Konpeki_LoudPush", "No Flathead, no subtlety -- blast straight to the lift, V!", 5.0);
    }
  }

  private func OpenKonpekiLobbyLiftDialogHub(fbSys: ref<Edgerunners2078FeedbackSystem>) -> Void {
    let title: String = fbSys.ResolveLoc(n"Edgerunners2078_Dlg_LobbyLift_Title", "Konpeki Lobby Lift");
    let cGo: ListChoiceData;
    cGo.inputActionName = n"None";
    cGo.localizedName = fbSys.ResolveLoc(n"Edgerunners2078_Dlg_LobbyLift_Go", "[Override Lift] Head up to Yorinobu's Penthouse (Z=308).");
    ChoiceTypeWrapper.SetType(cGo.type, gameinteractionsChoiceType.QuestImportant);
    let choices: array<ListChoiceData>;
    ArrayPush(choices, cGo);
    this.ShowScrollableDialogHub(Edgerunners2078Config.DialogHubKonpekiLobbyLift(), title, choices, 0);
  }

  private func EnterKonpekiPenthouse(stateSys: ref<Edgerunners2078StateSystem>, castSys: ref<Edgerunners2078CastSystem>, fbSys: ref<Edgerunners2078FeedbackSystem>) -> Void {
    this.ClearScrollableDialogHub(0);
    // PSS ~65m despawn envelope: despawn ALL lobby cast BEFORE lifting up to Z=308.0
    castSys.DespawnAllActiveCast();

    stateSys.SetStageInt(EnumInt(Edgerunners2078Stage.KonpekiPenthouse));
    this.m_konpekiPenthouseSpawned = true;

    let liftTop: Vector4 = Edgerunners2078Config.KonpekiPenthouseLiftPosition();
    castSys.TeleportToIndoorSafe(liftTop.X, liftTop.Y, liftTop.Z, 135.0);

    // Spawn penthouse cast AFTER arriving at Z=308.0
    let branch: Int32 = stateSys.GetKonpekiBranch();
    let allyPos: Vector4 = liftTop;
    allyPos.X += 2.0;
    if branch == 2 && !stateSys.IsKingDead() {
      castSys.SpawnMemberAt(Edgerunners2078CastRole.WeakKing, Edgerunners2078Config.RecordWeakKing(), allyPos, 135.0, false, false);
    } else {
      castSys.SpawnMemberAt(Edgerunners2078CastRole.Rebecca, Edgerunners2078Config.RecordRebecca(), allyPos, 135.0, false, false, t"Items.Preset_Carnage_Edgerunners");
    }

    let murderPos: Vector4 = Edgerunners2078Config.KonpekiPenthouseMurderPosition();
    castSys.SpawnMemberAt(Edgerunners2078CastRole.Hanako, Edgerunners2078Config.RecordHanako(), murderPos, 0.0, false, true);
    if branch == 2 {
      let yoriPos: Vector4 = murderPos;
      yoriPos.X += 1.5;
      castSys.SpawnMemberAt(Edgerunners2078CastRole.Yorinobu, Edgerunners2078Config.RecordYorinobu(), yoriPos, 180.0, false, true);
    }

    fbSys.CompleteQuestObjective("08_konpeki_lobby", "pin_konpeki_lobby");
    fbSys.ActivateQuestObjective("09_konpeki_penthouse", "pin_konpeki_penthouse", true);
    this.OpenKonpekiPenthouseDialogHub(stateSys, fbSys);
  }

  private func OpenKonpekiPenthouseDialogHub(stateSys: ref<Edgerunners2078StateSystem>, fbSys: ref<Edgerunners2078FeedbackSystem>) -> Void {
    let title: String = fbSys.ResolveLoc(n"Edgerunners2078_Dlg_Penthouse_Title", "Yorinobu's Penthouse Safe");
    let cAct: ListChoiceData;
    cAct.inputActionName = n"None";
    if stateSys.GetKonpekiBranch() == 2 {
      cAct.localizedName = fbSys.ResolveLoc(n"Edgerunners2078_Dlg_Penthouse_Hide", "[Check Safe & Hide Behind Screen]");
    } else {
      cAct.localizedName = fbSys.ResolveLoc(n"Edgerunners2078_Dlg_Penthouse_Inspect", "[Check Safe & Inspect Body]");
    }
    ChoiceTypeWrapper.SetType(cAct.type, gameinteractionsChoiceType.QuestImportant);
    let choices: array<ListChoiceData>;
    ArrayPush(choices, cAct);
    this.ShowScrollableDialogHub(Edgerunners2078Config.DialogHubKonpekiPenthouse(), title, choices, 0);
  }

  private func TriggerKonpekiPenthouseSetpiece(stateSys: ref<Edgerunners2078StateSystem>, castSys: ref<Edgerunners2078CastSystem>, fbSys: ref<Edgerunners2078FeedbackSystem>) -> Void {
    this.ClearScrollableDialogHub(Edgerunners2078Config.DialogHubKonpekiPenthouse());
    let branch: Int32 = stateSys.GetKonpekiBranch();

    if branch == 2 {
      let alcovePos: Vector4 = Edgerunners2078Config.KonpekiPenthouseAlcovePosition();
      castSys.TeleportToIndoorSafe(alcovePos.X, alcovePos.Y, alcovePos.Z, -66.0);
      fbSys.PlayVoiceLine("King", "king_002", n"Edgerunners2078_Sub_Penthouse_Hide", "Safe's completely empty! Shh -- someone's coming, behind the screen!", 3.5);

      this.m_penthouseBeatGen += 1;
      let gen: Int32 = this.m_penthouseBeatGen;
      let ds: ref<DelaySystem> = GameInstance.GetDelaySystem(this.GetGameInstance());
      if IsDefined(ds) {
        if this.m_penthouseBeatDelayID != GetInvalidDelayID() {
          ds.CancelDelay(this.m_penthouseBeatDelayID);
        }
        this.m_penthouseBeatDelayID = ds.DelayCallback(
          Edgerunners2078PenthouseBeatCallback.Create(this, gen, 1),
          4.5,
          false
        );
      }
    } else {
      // Branches 1 & 3: Hanako is already dead; netrunner bails immediately
      castSys.SilentKillRole(Edgerunners2078CastRole.Hanako, false);
      stateSys.SetHanakoMurderSeen(2);
      stateSys.SetNetrunnerBailed(true);
      fbSys.PlayVoiceLine("Rebecca", "rebecca_012", n"Edgerunners2078_Sub_Penthouse_AlreadyDead", "Safe's bone dry and Hanako's already flatlined! Whole tower's locking down!", 4.5);
      fbSys.ShowWarningBanner(n"Edgerunners2078_Banner_NetrunnerBailed", "NETRUNNER BAILED - HARD ESCAPE", 4.0, SimpleMessageType.Negative, true);
      this.OpenKonpekiEscapeLiftDialogHub(fbSys);
    }
  }

  public func OnPenthouseConfrontationBeat(gen: Int32, beat: Int32) -> Void {
    if gen != this.m_penthouseBeatGen {
      return;
    }
    this.m_penthouseBeatDelayID = GetInvalidDelayID();
    let gi: GameInstance = this.GetGameInstance();
    let stateSys: ref<Edgerunners2078StateSystem> = Edgerunners2078StateSystem.GetInstance(gi);
    let castSys: ref<Edgerunners2078CastSystem> = Edgerunners2078CastSystem.GetInstance(gi);
    let fbSys: ref<Edgerunners2078FeedbackSystem> = Edgerunners2078FeedbackSystem.GetInstance(gi);
    let ds: ref<DelaySystem> = GameInstance.GetDelaySystem(gi);
    if !IsDefined(stateSys) || !IsDefined(castSys) || !IsDefined(fbSys) {
      return;
    }

    if beat == 1 {
      fbSys.PlayVoiceLine("Yorinobu", "yorinobu_001", n"Edgerunners2078_Sub_Yorinobu_Confront", "You clung to Father's ghosts too long, sister. Arasaka dies with you.", 3.0);
      if IsDefined(ds) {
        this.m_penthouseBeatDelayID = ds.DelayCallback(Edgerunners2078PenthouseBeatCallback.Create(this, gen, 2), 3.4, false);
      }
      return;
    }

    if beat == 2 {
      fbSys.PlayVoiceLine("Hanako", "hanako_001", n"Edgerunners2078_Sub_Hanako_Plea", "Yorinobu -- stop! What have you done?!", 2.5);
      castSys.SilentKillRole(Edgerunners2078CastRole.Hanako, false);
      if IsDefined(ds) {
        this.m_penthouseBeatDelayID = ds.DelayCallback(Edgerunners2078PenthouseBeatCallback.Create(this, gen, 3), 3.2, false);
      }
      return;
    }

    // Beat 3: Yorinobu withdraws, netrunner bails -> hard escape
    castSys.DeaggroAndDespawnRole(Edgerunners2078CastRole.Yorinobu);
    stateSys.SetHanakoMurderSeen(1);
    stateSys.SetNetrunnerBailed(true);
    fbSys.PlayVoiceLine("Netrunner", "netrunner_001", n"Edgerunners2078_Sub_Netrunner_Bailed", "Code Red! Arasaka ICE is burning my deck -- I'm jacking out! You're on your own!", 5.0);
    fbSys.ShowWarningBanner(n"Edgerunners2078_Banner_NetrunnerBailed", "NETRUNNER BAILED - HARD ESCAPE", 4.0, SimpleMessageType.Negative, true);
    this.OpenKonpekiEscapeLiftDialogHub(fbSys);
  }

  private func OpenKonpekiEscapeLiftDialogHub(fbSys: ref<Edgerunners2078FeedbackSystem>) -> Void {
    let title: String = fbSys.ResolveLoc(n"Edgerunners2078_Dlg_EscapeLift_Title", "Penthouse Escape Lift");
    let cGo: ListChoiceData;
    cGo.inputActionName = n"None";
    cGo.localizedName = fbSys.ResolveLoc(n"Edgerunners2078_Dlg_EscapeLift_Go", "[Take Lift Down to Lobby] Hard escape!");
    ChoiceTypeWrapper.SetType(cGo.type, gameinteractionsChoiceType.QuestImportant);
    let choices: array<ListChoiceData>;
    ArrayPush(choices, cGo);
    this.ShowScrollableDialogHub(Edgerunners2078Config.DialogHubKonpekiEscapeLift(), title, choices, 0);
  }

  private func StartKonpekiHardEscape(stateSys: ref<Edgerunners2078StateSystem>, castSys: ref<Edgerunners2078CastSystem>, fbSys: ref<Edgerunners2078FeedbackSystem>) -> Void {
    this.ClearScrollableDialogHub(0);
    // PSS ~65m despawn envelope: despawn ALL penthouse cast BEFORE returning to Lobby Z=20.0
    castSys.DespawnAllActiveCast();

    stateSys.SetStageInt(EnumInt(Edgerunners2078Stage.KonpekiEscape));
    this.m_konpekiEscapeSpawned = true;
    this.TryOpenKonpekiLobbyDoors(castSys);

    let escPos: Vector4 = Edgerunners2078Config.KonpekiEscapeLobbyPosition();
    castSys.TeleportToIndoorSafe(escPos.X, escPos.Y, escPos.Z, 225.0);

    // Spawn surviving ally + Arasaka kill-squad gauntlet AFTER arriving at Z=20.0
    let allyPos: Vector4 = escPos;
    allyPos.X += 2.0;
    if stateSys.GetKonpekiBranch() == 2 && !stateSys.IsKingDead() {
      castSys.SpawnMemberAt(Edgerunners2078CastRole.WeakKing, Edgerunners2078Config.RecordWeakKing(), allyPos, 225.0, false, false);
    } else {
      castSys.SpawnMemberAt(Edgerunners2078CastRole.Rebecca, Edgerunners2078Config.RecordRebecca(), allyPos, 225.0, false, false, t"Items.Preset_Carnage_Edgerunners");
    }

    let k1: Vector4 = Edgerunners2078Config.KonpekiMetalDetectorPosition();
    let k2: Vector4 = Edgerunners2078Config.KonpekiEntrancePosition();
    castSys.SpawnMemberAt(Edgerunners2078CastRole.ArasakaElite, Edgerunners2078Config.RecordArasakaElite(), k1, 45.0, true, false);
    castSys.SpawnMemberAt(Edgerunners2078CastRole.ArasakaGuard, Edgerunners2078Config.RecordArasakaGuard(), k2, 45.0, true, false);

    fbSys.CompleteQuestObjective("09_konpeki_penthouse", "pin_konpeki_penthouse");
    fbSys.ActivateQuestObjective("10_konpeki_escape", "pin_konpeki_escape", true);
  }

  private func OpenKonpekiEscapeExitDialogHub(fbSys: ref<Edgerunners2078FeedbackSystem>) -> Void {
    let title: String = fbSys.ResolveLoc(n"Edgerunners2078_Dlg_EscapeExit_Title", "Konpeki Lobby Exit");
    let cGo: ListChoiceData;
    cGo.inputActionName = n"None";
    cGo.localizedName = fbSys.ResolveLoc(n"Edgerunners2078_Dlg_EscapeExit_Go", "[Breach Exit to Waterfront] Escape Konpeki Plaza.");
    ChoiceTypeWrapper.SetType(cGo.type, gameinteractionsChoiceType.QuestImportant);
    let choices: array<ListChoiceData>;
    ArrayPush(choices, cGo);
    this.ShowScrollableDialogHub(Edgerunners2078Config.DialogHubKonpekiEscapeExit(), title, choices, 0);
  }

  private func CompleteKonpekiEscape(stateSys: ref<Edgerunners2078StateSystem>, castSys: ref<Edgerunners2078CastSystem>, fbSys: ref<Edgerunners2078FeedbackSystem>) -> Void {
    this.ClearScrollableDialogHub(0);
    castSys.DespawnAllActiveCast();
    stateSys.SetKonpekiAlarm(false);
    stateSys.SetKonpekiEscaped(true);
    stateSys.SetStageInt(EnumInt(Edgerunners2078Stage.NoTellReady));
    this.m_judySafeZoneBypassActive = false;

    let exitPos: Vector4 = Edgerunners2078Config.KonpekiWaterfrontExitPosition();
    castSys.TeleportPlayerTo(exitPos.X, exitPos.Y, exitPos.Z, 225.0, false);

    fbSys.CompleteQuestObjective("10_konpeki_escape", "pin_konpeki_escape");
    fbSys.ActivateQuestObjective("11_notell_ready", "pin_notell_ready", true);
    fbSys.PlayVoiceLine("Rebecca", "rebecca_013", n"Edgerunners2078_Sub_Konpeki_Escaped", "Made it out! Zero eddies, zero loot -- regroup at the No-Tell Motel!", 5.0);
    fbSys.ShowWarningBanner(n"Edgerunners2078_Banner_KonpekiEscaped", "ESCAPED KONPEKI - NO-TELL MOTEL NEXT", 4.0, SimpleMessageType.Neutral, true);
  }

  // ---------------------------------------------------------------------------
  // Step 4: No-Tell Motel Room 204 Fallout & Kiwi Finale
  // Strictly indoor-safe (+2.0m..-3.0m) in all Motel/Room functions.
  // ---------------------------------------------------------------------------

  private func IsPlayerOutsideRoom204Corridor(pos: Vector4) -> Bool {
    if pos.Y < 1321.1 {
      return true;
    }
    return Vector4.Distance(pos, Edgerunners2078Config.NoTellRoom204CenterPosition()) > Edgerunners2078Config.NoTellWaitInsideMaxRadius();
  }

  private func EnterNoTellRoom204(stateSys: ref<Edgerunners2078StateSystem>, castSys: ref<Edgerunners2078CastSystem>, fbSys: ref<Edgerunners2078FeedbackSystem>) -> Void {
    this.ClearScrollableDialogHub(0);
    castSys.DespawnAllActiveCast();
    stateSys.SetStageInt(EnumInt(Edgerunners2078Stage.NoTellMotel));
    this.m_motelRoomSpawned = true;
    this.m_rebeccaFighting = false;
    this.m_takemuraFighting = false;

    let gi: GameInstance = this.GetGameInstance();
    castSys.TryForceOpenDoorByNodeRef(gi, Edgerunners2078Config.NoTellDoorNodeRef());

    let rebPos: Vector4 = Edgerunners2078Config.NoTellRebeccaSpotPosition();
    castSys.SpawnMemberAt(Edgerunners2078CastRole.Rebecca, Edgerunners2078Config.RecordRebecca(), rebPos, 115.6, false, true, t"Items.Preset_Carnage_Edgerunners");

    fbSys.CompleteQuestObjective("11_notell_ready", "pin_notell_ready");
    fbSys.ActivateQuestObjective("12_notell_motel", "pin_notell_motel", true);
    fbSys.PlayVoiceLine("Rebecca", "rebecca_014", n"Edgerunners2078_Sub_Motel_RebeccaFuming", "Zero loot! Zero payout! We nearly got flatlined at Konpeki for NOTHING, V!", 5.0);
    this.OpenMotelRebeccaDialogHub(fbSys);
  }

  private func OpenMotelRebeccaDialogHub(fbSys: ref<Edgerunners2078FeedbackSystem>) -> Void {
    let title: String = fbSys.ResolveLoc(n"Edgerunners2078_Dlg_MotelRebecca_Title", "Rebecca (Room 204)");
    let cTease: ListChoiceData;
    cTease.inputActionName = n"None";
    cTease.localizedName = fbSys.ResolveLoc(n"Edgerunners2078_Dlg_MotelRebecca_Tease", "[Tease Rebecca] At least we didn't end up like David's last mission.");
    ChoiceTypeWrapper.SetType(cTease.type, gameinteractionsChoiceType.QuestImportant);

    let cQuiet: ListChoiceData;
    cQuiet.inputActionName = n"None";
    cQuiet.localizedName = fbSys.ResolveLoc(n"Edgerunners2078_Dlg_MotelRebecca_Quiet", "[Let her vent] Stay quiet and catch your breath.");
    ChoiceTypeWrapper.SetType(cQuiet.type, gameinteractionsChoiceType.QuestImportant);

    let choices: array<ListChoiceData>;
    ArrayPush(choices, cTease);
    ArrayPush(choices, cQuiet);
    this.ShowScrollableDialogHub(Edgerunners2078Config.DialogHubMotelRebecca(), title, choices, 0);
  }

  private func ResolveMotelRebeccaChoice(choiceIndex: Int32) -> Void {
    let gi: GameInstance = this.GetGameInstance();
    let stateSys: ref<Edgerunners2078StateSystem> = Edgerunners2078StateSystem.GetInstance(gi);
    let castSys: ref<Edgerunners2078CastSystem> = Edgerunners2078CastSystem.GetInstance(gi);
    let fbSys: ref<Edgerunners2078FeedbackSystem> = Edgerunners2078FeedbackSystem.GetInstance(gi);
    if !IsDefined(stateSys) || !IsDefined(castSys) || !IsDefined(fbSys) {
      return;
    }
    this.ClearScrollableDialogHub(Edgerunners2078Config.DialogHubMotelRebecca());
    if choiceIndex == 0 {
      stateSys.SetRebeccaTeased(true);
      this.m_rebeccaFighting = true;
      castSys.FlipRoleHostile(Edgerunners2078CastRole.Rebecca);
      fbSys.PlayVoiceLine("Rebecca", "rebecca_015", n"Edgerunners2078_Sub_Motel_RebeccaSnaps", "Don't you EVER bring up David's last mission! I'm gonna paint Room 204 with you!", 5.0);
    } else {
      this.StartTakemuraDoorKnock(stateSys, fbSys);
    }
  }

  public func OnRebeccaMotelDeath() -> Void {
    let gi: GameInstance = this.GetGameInstance();
    let stateSys: ref<Edgerunners2078StateSystem> = Edgerunners2078StateSystem.GetInstance(gi);
    let fbSys: ref<Edgerunners2078FeedbackSystem> = Edgerunners2078FeedbackSystem.GetInstance(gi);
    if !IsDefined(stateSys) || !IsDefined(fbSys) {
      return;
    }
    if stateSys.GetStageInt() != EnumInt(Edgerunners2078Stage.NoTellMotel) || stateSys.HasTakemuraKnocked() {
      return;
    }
    this.m_rebeccaFighting = false;
    this.ClearScrollableDialogHub(Edgerunners2078Config.DialogHubMotelRebecca());
    stateSys.SetRebeccaKilled(true);
    this.StartTakemuraDoorKnock(stateSys, fbSys);
  }

  private func StartTakemuraDoorKnock(stateSys: ref<Edgerunners2078StateSystem>, fbSys: ref<Edgerunners2078FeedbackSystem>) -> Void {
    if stateSys.HasTakemuraKnocked() {
      return;
    }
    stateSys.SetTakemuraKnocked(true);
    fbSys.SendLucySms("msg_lucy_motel_deadmeat", false);
    fbSys.PlayVoiceLine("Takemura", "takemura_001", n"Edgerunners2078_Sub_Motel_TakemuraKnock", "V! Open this door immediately! Arasaka knows you were in that penthouse!", 5.0);
    this.OpenMotelDoorDialogHub(fbSys);
  }

  private func OpenMotelDoorDialogHub(fbSys: ref<Edgerunners2078FeedbackSystem>) -> Void {
    let title: String = fbSys.ResolveLoc(n"Edgerunners2078_Dlg_MotelDoor_Title", "Room 204 Door (Takemura)");
    let cOpen: ListChoiceData;
    cOpen.inputActionName = n"None";
    cOpen.localizedName = fbSys.ResolveLoc(n"Edgerunners2078_Dlg_MotelDoor_Open", "[Open the door for Takemura]");
    ChoiceTypeWrapper.SetType(cOpen.type, gameinteractionsChoiceType.QuestImportant);

    let cBrace: ListChoiceData;
    cBrace.inputActionName = n"None";
    cBrace.localizedName = fbSys.ResolveLoc(n"Edgerunners2078_Dlg_MotelDoor_Brace", "[Don't open] Brace for breach!");
    ChoiceTypeWrapper.SetType(cBrace.type, gameinteractionsChoiceType.QuestImportant);

    let choices: array<ListChoiceData>;
    ArrayPush(choices, cOpen);
    ArrayPush(choices, cBrace);
    this.ShowScrollableDialogHub(Edgerunners2078Config.DialogHubMotelDoor(), title, choices, 0);
  }

  private func ResolveMotelDoorChoice(choiceIndex: Int32) -> Void {
    let gi: GameInstance = this.GetGameInstance();
    let stateSys: ref<Edgerunners2078StateSystem> = Edgerunners2078StateSystem.GetInstance(gi);
    let castSys: ref<Edgerunners2078CastSystem> = Edgerunners2078CastSystem.GetInstance(gi);
    let fbSys: ref<Edgerunners2078FeedbackSystem> = Edgerunners2078FeedbackSystem.GetInstance(gi);
    if !IsDefined(stateSys) || !IsDefined(castSys) || !IsDefined(fbSys) {
      return;
    }
    this.ClearScrollableDialogHub(Edgerunners2078Config.DialogHubMotelDoor());
    if choiceIndex == 0 {
      fbSys.TriggerInstantFlatline(1, false);
      return;
    }
    // Don't open -> door breaches anyway -> Takemura boss fight
    castSys.TryForceOpenDoorByNodeRef(gi, Edgerunners2078Config.NoTellDoorNodeRef());
    let breachPos: Vector4 = Edgerunners2078Config.NoTellTakemuraBreachPosition();
    castSys.SpawnMemberAt(Edgerunners2078CastRole.Takemura, Edgerunners2078Config.RecordTakemura(), breachPos, -140.3, true, false);
    this.m_takemuraFighting = true;
    fbSys.PlayVoiceLine("Takemura", "takemura_002", n"Edgerunners2078_Sub_Motel_TakemuraBreach", "Foolish merc. You should have stayed dead the first time.", 4.5);
  }

  public func OnTakemuraMotelDeath() -> Void {
    if !this.m_takemuraFighting {
      return;
    }
    this.m_takemuraFighting = false;
    let gi: GameInstance = this.GetGameInstance();
    let stateSys: ref<Edgerunners2078StateSystem> = Edgerunners2078StateSystem.GetInstance(gi);
    let castSys: ref<Edgerunners2078CastSystem> = Edgerunners2078CastSystem.GetInstance(gi);
    let fbSys: ref<Edgerunners2078FeedbackSystem> = Edgerunners2078FeedbackSystem.GetInstance(gi);
    if !IsDefined(stateSys) || !IsDefined(castSys) || !IsDefined(fbSys) {
      return;
    }
    stateSys.SetTakemuraDefeated(true);
    this.m_judySafeZoneBypassActive = false;
    castSys.DeaggroAndDespawnRole(Edgerunners2078CastRole.Takemura);

    // Enter Beat 3: Post-Fight 30-Min Wait Gate inside Room 204
    stateSys.SetStageInt(EnumInt(Edgerunners2078Stage.NoTellWait));
    stateSys.StartWaitClock(3, Edgerunners2078Config.WaitDurationSeconds());
    fbSys.CompleteQuestObjective("12_notell_motel", "pin_notell_motel");
    fbSys.ActivateQuestObjective("13_notell_wait", "pin_notell_wait", true);
    fbSys.PlayVVoiceLine("v_003", n"Edgerunners2078_Sub_Motel_WaitStart", "Takemura's down. Lay low in Room 204 for 30 minutes -- Lucy's watching the corridor cameras.", 5.0);
  }

  private func CompleteMotelWait(stateSys: ref<Edgerunners2078StateSystem>, castSys: ref<Edgerunners2078CastSystem>, fbSys: ref<Edgerunners2078FeedbackSystem>) -> Void {
    stateSys.ClearWaitClock();
    stateSys.SetMotelWaitDone(true);
    castSys.DespawnAllActiveCast();
    fbSys.CompleteQuestObjective("13_notell_wait", "pin_notell_wait");
    fbSys.SendLucySms("msg_lucy_motel_unhinged", false);

    if stateSys.IsKiwiDeadFrom2076() {
      stateSys.SetStageInt(EnumInt(Edgerunners2078Stage.QuestComplete));
      fbSys.ActivateQuestObjective("15_quest_complete", "pin_quest_complete", false);
      fbSys.CompleteQuestObjective("15_quest_complete", "pin_quest_complete");
      fbSys.CompleteQuestLine();
      fbSys.ShowWarningBanner(n"Edgerunners2078_Banner_QuestComplete", "EDGERUNNERS 2078 - COMPLETE", 4.5, SimpleMessageType.Neutral, true);
    } else {
      stateSys.SetStageInt(EnumInt(Edgerunners2078Stage.FinalMeetKiwi));
      fbSys.ActivateQuestObjective("14_final_meet_kiwi", "pin_final_meet_kiwi", true);
    }
  }

  private func StartKiwiFinalVerdict(stateSys: ref<Edgerunners2078StateSystem>, castSys: ref<Edgerunners2078CastSystem>, fbSys: ref<Edgerunners2078FeedbackSystem>) -> Void {
    this.m_kiwiFinalSpawned = true;
    let kiwiPos: Vector4 = Edgerunners2078Config.KiwiFinalMeetPosition();
    kiwiPos.X += 3.0;
    castSys.SpawnMemberAt(Edgerunners2078CastRole.Kiwi, Edgerunners2078Config.RecordKiwi(), kiwiPos, 270.0, false, true);

    // Revoke Mysterious Stranger perk from cb2076 bridge
    stateSys.RevokeKiwiTrackerFrom2076();
    stateSys.SetMysteriousStrangerRevoked(true);
    fbSys.ShowWarningBanner(n"Edgerunners2078_Banner_MysteriousStrangerRevoked", "MYSTERIOUS STRANGER PERK REVOKED", 4.5, SimpleMessageType.Negative, true);
    fbSys.PlayVoiceLine("Kiwi", "kiwi_001", n"Edgerunners2078_Sub_Kiwi_Verdict", "This message is from Lucy, though it goes for me as well. You are the most unprincipled, unrestrained merc I have ever met.", 5.5);
    this.OpenKiwiFinalDialogHub(fbSys);
  }

  private func OpenKiwiFinalDialogHub(fbSys: ref<Edgerunners2078FeedbackSystem>) -> Void {
    let title: String = fbSys.ResolveLoc(n"Edgerunners2078_Dlg_KiwiFinal_Title", "Kiwi (Final Verdict)");
    let cLeave: ListChoiceData;
    cLeave.inputActionName = n"None";
    cLeave.localizedName = fbSys.ResolveLoc(n"Edgerunners2078_Dlg_KiwiFinal_Leave", "[Let Kiwi leave] Say nothing and walk away.");
    ChoiceTypeWrapper.SetType(cLeave.type, gameinteractionsChoiceType.QuestImportant);

    let cAttack: ListChoiceData;
    cAttack.inputActionName = n"None";
    cAttack.localizedName = fbSys.ResolveLoc(n"Edgerunners2078_Dlg_KiwiFinal_Attack", "[Attack Kiwi] Draw on her.");
    ChoiceTypeWrapper.SetType(cAttack.type, gameinteractionsChoiceType.QuestImportant);

    let choices: array<ListChoiceData>;
    ArrayPush(choices, cLeave);
    ArrayPush(choices, cAttack);
    this.ShowScrollableDialogHub(Edgerunners2078Config.DialogHubKiwiFinal(), title, choices, 0);
  }

  private func ResolveKiwiFinalChoice(choiceIndex: Int32) -> Void {
    let gi: GameInstance = this.GetGameInstance();
    let stateSys: ref<Edgerunners2078StateSystem> = Edgerunners2078StateSystem.GetInstance(gi);
    let castSys: ref<Edgerunners2078CastSystem> = Edgerunners2078CastSystem.GetInstance(gi);
    let fbSys: ref<Edgerunners2078FeedbackSystem> = Edgerunners2078FeedbackSystem.GetInstance(gi);
    if !IsDefined(stateSys) || !IsDefined(castSys) || !IsDefined(fbSys) {
      return;
    }
    this.ClearScrollableDialogHub(Edgerunners2078Config.DialogHubKiwiFinal());
    if choiceIndex == 1 {
      this.OnKiwiAttackedOrKilled();
      return;
    }
    stateSys.SetKiwiVerdictDone(true);
    stateSys.SetStageInt(EnumInt(Edgerunners2078Stage.QuestComplete));
    castSys.DeaggroAndDespawnRole(Edgerunners2078CastRole.Kiwi);
    fbSys.PlayVoiceLine("Kiwi", "kiwi_002", n"Edgerunners2078_Sub_Kiwi_Insult", "Mysterious Stranger is revoked. Don't ever cross our path again, you reckless gonk.", 5.0);
    fbSys.CompleteQuestObjective("14_final_meet_kiwi", "pin_final_meet_kiwi");
    fbSys.ActivateQuestObjective("15_quest_complete", "pin_quest_complete", false);
    fbSys.CompleteQuestObjective("15_quest_complete", "pin_quest_complete");
    fbSys.CompleteQuestLine();
    fbSys.ShowWarningBanner(n"Edgerunners2078_Banner_QuestComplete", "EDGERUNNERS 2078 - COMPLETE", 4.5, SimpleMessageType.Neutral, true);
  }

  public func OnKiwiAttackedOrKilled() -> Void {
    let gi: GameInstance = this.GetGameInstance();
    let stateSys: ref<Edgerunners2078StateSystem> = Edgerunners2078StateSystem.GetInstance(gi);
    let fbSys: ref<Edgerunners2078FeedbackSystem> = Edgerunners2078FeedbackSystem.GetInstance(gi);
    if IsDefined(stateSys) && IsDefined(fbSys) && stateSys.GetStageInt() == EnumInt(Edgerunners2078Stage.FinalMeetKiwi) {
      fbSys.TriggerInstantFlatline(3, true);
    }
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
    if StatusEffectSystem.ObjectHasStatusEffect(player, t"BaseStatusEffect.Braindance")
      || StatusEffectSystem.ObjectHasStatusEffect(player, t"BaseStatusEffect.CyberspacePresence")
      || StatusEffectSystem.ObjectHasStatusEffect(player, t"GameplayRestriction.VehicleScene")
      || StatusEffectSystem.ObjectHasStatusEffectWithTag(player, n"VehicleScene")
      || StatusEffectSystem.ObjectHasStatusEffect(player, t"BaseStatusEffect.Berserk")
      || StatusEffectSystem.ObjectHasStatusEffectWithTag(player, n"Berserk") {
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
    return s"stage=\(stateSys.GetStageInt()) warmups=\(stateSys.GetWarmupCount()) kingDead=\(stateSys.IsKingDead()) flathead=\(stateSys.HasFlathead()) af=\(stateSys.GetAllFoodsResolved()) mer=\(stateSys.GetMeredithAmbushed()) judy=\(stateSys.GetJudyWarned()) wait=\(stateSys.GetWaitActive()) calledOff=\(stateSys.GetFactValue(Edgerunners2078Facts.HeistCalledOff())) kBranch=\(stateSys.GetKonpekiBranch()) kAlarm=\(stateSys.IsKonpekiAlarmActive()) fhFried=\(stateSys.IsFlatheadFried()) hSeen=\(stateSys.GetHanakoMurderSeen()) nrBail=\(stateSys.HasNetrunnerBailed()) kEsc=\(stateSys.HasKonpekiEscaped()) cast=\(castSys.GetActiveCastCount()) hub=\(this.m_activeDialogHubID) pendHub=\(this.m_pendingDialogHubID) szBypass=\(this.m_judySafeZoneBypassActive)";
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

  public func GetPendingDialogHubId() -> Int32 {
    return this.m_pendingDialogHubID;
  }

  public func IsGroundSnapActive() -> Bool {
    let castSys: ref<Edgerunners2078CastSystem> = Edgerunners2078CastSystem.GetInstance(this.GetGameInstance());
    if IsDefined(castSys) {
      return castSys.IsTeleportSettling();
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
    this.m_konpekiLobbySpawned = false;
    this.m_konpekiPenthouseSpawned = false;
    this.m_konpekiEscapeSpawned = false;
    this.m_motelRoomSpawned = false;
    this.m_rebeccaFighting = false;
    this.m_takemuraFighting = false;
    this.m_kiwiFinalSpawned = false;
    this.m_penthouseBeatGen += 1;
    let ds: ref<DelaySystem> = GameInstance.GetDelaySystem(this.GetGameInstance());
    if IsDefined(ds) && this.m_penthouseBeatDelayID != GetInvalidDelayID() {
      ds.CancelDelay(this.m_penthouseBeatDelayID);
      this.m_penthouseBeatDelayID = GetInvalidDelayID();
    }
    this.ClearScrollableDialogHub(0);
    let fbSys: ref<Edgerunners2078FeedbackSystem> = Edgerunners2078FeedbackSystem.GetInstance(this.GetGameInstance());
    if IsDefined(fbSys) {
      fbSys.ClearSubtitle();
      fbSys.DebugSetSuppressLethalKillForTest(false);
    }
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

  public func GetKonpekiBranchInt() -> Int32 {
    let stateSys: ref<Edgerunners2078StateSystem> = Edgerunners2078StateSystem.GetInstance(this.GetGameInstance());
    if IsDefined(stateSys) {
      return stateSys.GetKonpekiBranch();
    }
    return 0;
  }

  public func DebugTriggerStep3Beat(beatId: Int32) -> Bool {
    let gi: GameInstance = this.GetGameInstance();
    let stateSys: ref<Edgerunners2078StateSystem> = Edgerunners2078StateSystem.GetInstance(gi);
    let castSys: ref<Edgerunners2078CastSystem> = Edgerunners2078CastSystem.GetInstance(gi);
    let fbSys: ref<Edgerunners2078FeedbackSystem> = Edgerunners2078FeedbackSystem.GetInstance(gi);
    if !IsDefined(stateSys) || !IsDefined(castSys) || !IsDefined(fbSys) {
      return false;
    }
    if beatId == 1 {
      this.EnterKonpekiLobby(stateSys, castSys, fbSys);
      return true;
    }
    if beatId == 2 {
      this.EnterKonpekiPenthouse(stateSys, castSys, fbSys);
      return true;
    }
    if beatId == 3 {
      this.TriggerKonpekiPenthouseSetpiece(stateSys, castSys, fbSys);
      return true;
    }
    if beatId == 4 {
      this.StartKonpekiHardEscape(stateSys, castSys, fbSys);
      return true;
    }
    if beatId == 5 {
      this.CompleteKonpekiEscape(stateSys, castSys, fbSys);
      return true;
    }
    return false;
  }

  public func DebugTriggerStep4Beat(beatId: Int32) -> Bool {
    let gi: GameInstance = this.GetGameInstance();
    let stateSys: ref<Edgerunners2078StateSystem> = Edgerunners2078StateSystem.GetInstance(gi);
    let castSys: ref<Edgerunners2078CastSystem> = Edgerunners2078CastSystem.GetInstance(gi);
    let fbSys: ref<Edgerunners2078FeedbackSystem> = Edgerunners2078FeedbackSystem.GetInstance(gi);
    if !IsDefined(stateSys) || !IsDefined(castSys) || !IsDefined(fbSys) {
      return false;
    }
    if beatId == 1 {
      this.EnterNoTellRoom204(stateSys, castSys, fbSys);
      return true;
    }
    if beatId == 2 {
      this.StartTakemuraDoorKnock(stateSys, fbSys);
      return true;
    }
    if beatId == 3 {
      this.m_takemuraFighting = true;
      this.OnTakemuraMotelDeath();
      return true;
    }
    if beatId == 4 {
      let player: ref<PlayerPuppet> = this.GetLocalPlayer();
      if IsDefined(player) && this.IsPlayerOutsideRoom204Corridor(player.GetWorldPosition()) {
        fbSys.TriggerInstantFlatline(2, true);
        return true;
      }
      return false;
    }
    if beatId == 5 {
      this.CompleteMotelWait(stateSys, castSys, fbSys);
      return true;
    }
    if beatId == 6 {
      this.StartKiwiFinalVerdict(stateSys, castSys, fbSys);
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
    if hubId == Edgerunners2078Config.DialogHubKonpekiEnter() {
      let gi1: GameInstance = this.GetGameInstance();
      let st1: ref<Edgerunners2078StateSystem> = Edgerunners2078StateSystem.GetInstance(gi1);
      let cs1: ref<Edgerunners2078CastSystem> = Edgerunners2078CastSystem.GetInstance(gi1);
      let fb1: ref<Edgerunners2078FeedbackSystem> = Edgerunners2078FeedbackSystem.GetInstance(gi1);
      if IsDefined(st1) && IsDefined(cs1) && IsDefined(fb1) {
        this.EnterKonpekiLobby(st1, cs1, fb1);
        return true;
      }
      return false;
    }
    if hubId == Edgerunners2078Config.DialogHubKonpekiLobbyLift() {
      let gi2: GameInstance = this.GetGameInstance();
      let st2: ref<Edgerunners2078StateSystem> = Edgerunners2078StateSystem.GetInstance(gi2);
      let cs2: ref<Edgerunners2078CastSystem> = Edgerunners2078CastSystem.GetInstance(gi2);
      let fb2: ref<Edgerunners2078FeedbackSystem> = Edgerunners2078FeedbackSystem.GetInstance(gi2);
      if IsDefined(st2) && IsDefined(cs2) && IsDefined(fb2) {
        this.EnterKonpekiPenthouse(st2, cs2, fb2);
        return true;
      }
      return false;
    }
    if hubId == Edgerunners2078Config.DialogHubKonpekiPenthouse() {
      let gi3: GameInstance = this.GetGameInstance();
      let st3: ref<Edgerunners2078StateSystem> = Edgerunners2078StateSystem.GetInstance(gi3);
      let cs3: ref<Edgerunners2078CastSystem> = Edgerunners2078CastSystem.GetInstance(gi3);
      let fb3: ref<Edgerunners2078FeedbackSystem> = Edgerunners2078FeedbackSystem.GetInstance(gi3);
      if IsDefined(st3) && IsDefined(cs3) && IsDefined(fb3) {
        this.TriggerKonpekiPenthouseSetpiece(st3, cs3, fb3);
        return true;
      }
      return false;
    }
    if hubId == Edgerunners2078Config.DialogHubKonpekiEscapeLift() {
      let gi4: GameInstance = this.GetGameInstance();
      let st4: ref<Edgerunners2078StateSystem> = Edgerunners2078StateSystem.GetInstance(gi4);
      let cs4: ref<Edgerunners2078CastSystem> = Edgerunners2078CastSystem.GetInstance(gi4);
      let fb4: ref<Edgerunners2078FeedbackSystem> = Edgerunners2078FeedbackSystem.GetInstance(gi4);
      if IsDefined(st4) && IsDefined(cs4) && IsDefined(fb4) {
        this.StartKonpekiHardEscape(st4, cs4, fb4);
        return true;
      }
      return false;
    }
    if hubId == Edgerunners2078Config.DialogHubKonpekiEscapeExit() {
      let gi5: GameInstance = this.GetGameInstance();
      let st5: ref<Edgerunners2078StateSystem> = Edgerunners2078StateSystem.GetInstance(gi5);
      let cs5: ref<Edgerunners2078CastSystem> = Edgerunners2078CastSystem.GetInstance(gi5);
      let fb5: ref<Edgerunners2078FeedbackSystem> = Edgerunners2078FeedbackSystem.GetInstance(gi5);
      if IsDefined(st5) && IsDefined(cs5) && IsDefined(fb5) {
        this.CompleteKonpekiEscape(st5, cs5, fb5);
        return true;
      }
      return false;
    }
    if hubId == Edgerunners2078Config.DialogHubMotelRebecca() {
      this.ResolveMotelRebeccaChoice(choiceIdx);
      return true;
    }
    if hubId == Edgerunners2078Config.DialogHubMotelDoor() {
      this.ResolveMotelDoorChoice(choiceIdx);
      return true;
    }
    if hubId == Edgerunners2078Config.DialogHubKiwiFinal() {
      this.ResolveKiwiFinalChoice(choiceIdx);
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

  private func ClearPendingDialogHub() -> Void {
    this.m_pendingDialogHubID = 0;
    this.m_pendingDialogTitle = "";
    ArrayClear(this.m_pendingDialogChoices);
    this.m_pendingDialogInitialIndex = 0;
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
    let hasForeign: Bool = ArraySize(existing.choiceHubs) > 0
      && existing.choiceHubs[0].id != hubId
      && (existing.choiceHubs[0].id < 207801 || existing.choiceHubs[0].id > 207820);
    if this.m_activeDialogHubID != hubId && hasForeign {
      this.m_pendingDialogHubID = hubId;
      this.m_pendingDialogTitle = title;
      this.m_pendingDialogChoices = choices;
      this.m_pendingDialogInitialIndex = initialIndex;
      return false;
    }

    if this.m_pendingDialogHubID == hubId {
      this.ClearPendingDialogHub();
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
    if expectedHubId == 0 || this.m_pendingDialogHubID == expectedHubId {
      this.ClearPendingDialogHub();
    }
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
    if this.IsInUiMenu() {
      return false;
    }
    let player: ref<PlayerPuppet> = this.GetLocalPlayer();
    if !IsDefined(player) || player.IsDead() || PlayerPuppet.GetSceneTier(player) > 2 {
      return false;
    }
    if !ListenerAction.IsButtonJustPressed(action) {
      return false;
    }

    let bbSys: ref<BlackboardSystem> = GameInstance.GetBlackboardSystem(this.GetGameInstance());
    let defs: ref<UIInteractionsDef> = GetAllBlackboardDefs().UIInteractions;
    let bb: ref<IBlackboard> = IsDefined(bbSys) ? bbSys.Get(defs) : null;

    if ListenerAction.IsAction(action, n"ChoiceScrollUp") {
      ListenerActionConsumer.Consume(consumer);
      this.m_dialogSelectedIndex = (this.m_dialogSelectedIndex - 1 + this.m_dialogChoiceCount) % this.m_dialogChoiceCount;
      if IsDefined(bb) {
        bb.SetInt(defs.SelectedIndex, this.m_dialogSelectedIndex, true);
      }
      return true;
    }
    if ListenerAction.IsAction(action, n"ChoiceScrollDown") {
      ListenerActionConsumer.Consume(consumer);
      this.m_dialogSelectedIndex = (this.m_dialogSelectedIndex + 1) % this.m_dialogChoiceCount;
      if IsDefined(bb) {
        bb.SetInt(defs.SelectedIndex, this.m_dialogSelectedIndex, true);
      }
      return true;
    }
    if ListenerAction.IsAction(action, n"ChoiceApply") {
      ListenerActionConsumer.Consume(consumer);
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

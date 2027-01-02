module Edgerunners2078

public class Edgerunners2078PendingSpawn {
  public let requestID: Uint32;
  public let role: Edgerunners2078CastRole;
  public let targetPos: Vector4;
  public let targetRot: EulerAngles;
  public let isHostile: Bool;
  public let isIsolatedNeutral: Bool;
  public let deferredWeaponTdbid: TweakDBID;
  public let silentKillOnAttach: Bool;
  public let hideOnSilentKill: Bool;
}

public class Edgerunners2078SpawnedMember {
  public let entityID: EntityID;
  public let puppet: wref<NPCPuppet>;
  public let role: Edgerunners2078CastRole;
  public let isHostile: Bool;
  public let isIsolatedNeutral: Bool;
  public let spawnEngineTime: Float;
}

public class Edgerunners2078DeferredEquipCallback extends DelayCallback {
  public let castSys: wref<Edgerunners2078CastSystem>;
  public let puppet: wref<NPCPuppet>;
  public let weaponTdbid: TweakDBID;

  public static func Create(sys: ref<Edgerunners2078CastSystem>, npc: ref<NPCPuppet>, itemTdbid: TweakDBID) -> ref<Edgerunners2078DeferredEquipCallback> {
    let cb: ref<Edgerunners2078DeferredEquipCallback> = new Edgerunners2078DeferredEquipCallback();
    cb.castSys = sys;
    cb.puppet = npc;
    cb.weaponTdbid = itemTdbid;
    return cb;
  }

  public func Call() -> Void {
    let sys: ref<Edgerunners2078CastSystem> = this.castSys;
    let npc: ref<NPCPuppet> = this.puppet;
    if IsDefined(sys) && IsDefined(npc) {
      sys.ExecuteDeferredEquip(npc, this.weaponTdbid);
    }
  }
}

public class Edgerunners2078WeakKingGraceCallback extends DelayCallback {
  public let castSys: wref<Edgerunners2078CastSystem>;
  public let puppet: wref<NPCPuppet>;

  public static func Create(sys: ref<Edgerunners2078CastSystem>, npc: ref<NPCPuppet>) -> ref<Edgerunners2078WeakKingGraceCallback> {
    let cb: ref<Edgerunners2078WeakKingGraceCallback> = new Edgerunners2078WeakKingGraceCallback();
    cb.castSys = sys;
    cb.puppet = npc;
    return cb;
  }

  public func Call() -> Void {
    let sys: ref<Edgerunners2078CastSystem> = this.castSys;
    let npc: ref<NPCPuppet> = this.puppet;
    if IsDefined(sys) && IsDefined(npc) {
      sys.EndWeakKingSpawnGrace(npc);
    }
  }
}

public class Edgerunners2078IndoorSettleCallback extends DelayCallback {
  public let castSys: wref<Edgerunners2078CastSystem>;
  public let gen: Int32;
  public let x: Float;
  public let y: Float;
  public let approxZ: Float;
  public let yaw: Float;
  public let attempt: Int32;

  public static func Create(sys: ref<Edgerunners2078CastSystem>, generation: Int32, px: Float, py: Float, pz: Float, pyaw: Float, step: Int32) -> ref<Edgerunners2078IndoorSettleCallback> {
    let cb: ref<Edgerunners2078IndoorSettleCallback> = new Edgerunners2078IndoorSettleCallback();
    cb.castSys = sys;
    cb.gen = generation;
    cb.x = px;
    cb.y = py;
    cb.approxZ = pz;
    cb.yaw = pyaw;
    cb.attempt = step;
    return cb;
  }

  public func Call() -> Void {
    let sys: ref<Edgerunners2078CastSystem> = this.castSys;
    if IsDefined(sys) {
      sys.StepIndoorTeleportSettle(this.gen, this.x, this.y, this.approxZ, this.yaw, this.attempt);
    }
  }
}

public class Edgerunners2078OutdoorSettleCallback extends DelayCallback {
  public let castSys: wref<Edgerunners2078CastSystem>;
  public let gen: Int32;

  public static func Create(sys: ref<Edgerunners2078CastSystem>, generation: Int32) -> ref<Edgerunners2078OutdoorSettleCallback> {
    let cb: ref<Edgerunners2078OutdoorSettleCallback> = new Edgerunners2078OutdoorSettleCallback();
    cb.castSys = sys;
    cb.gen = generation;
    return cb;
  }

  public func Call() -> Void {
    let sys: ref<Edgerunners2078CastSystem> = this.castSys;
    if IsDefined(sys) {
      sys.FinishOutdoorTeleportSettle(this.gen);
    }
  }
}

public class Edgerunners2078CastSystem extends ScriptableSystem {
  private let m_pendingSpawns: array<ref<Edgerunners2078PendingSpawn>>;
  private let m_spawnedCast: array<ref<Edgerunners2078SpawnedMember>>;
  private let m_silentKilledRoles: array<Int32>;
  private let m_trackedDelays: array<DelayID>;
  private let m_indoorTeleportGen: Int32;
  private let m_indoorSettleDelayID: DelayID;
  private let m_outdoorTeleportGen: Int32;
  private let m_outdoorSettleDelayID: DelayID;

  public static func GetInstance(gi: GameInstance) -> ref<Edgerunners2078CastSystem> {
    let sc: ref<ScriptableSystemsContainer> = GameInstance.GetScriptableSystemsContainer(gi);
    if !IsDefined(sc) {
      return null;
    }
    return sc.Get(n"Edgerunners2078.Edgerunners2078CastSystem") as Edgerunners2078CastSystem;
  }

  public func OnAttach() -> Void {
    this.m_indoorSettleDelayID = GetInvalidDelayID();
    this.m_outdoorSettleDelayID = GetInvalidDelayID();
  }

  public func OnDetach() -> Void {
    // Patch 2.51 teardown safety: NEVER call PreventionSpawnSystem.RequestDespawn*,
    // CancelSpawnRequest, TogglePreventionActive, or VehicleSystem.ResetChaseManager here.
    this.CancelTrackedDelays();
    this.ClearAllTrackingWithoutDespawn();
  }

  private func CancelTrackedDelays() -> Void {
    let ds: ref<DelaySystem> = GameInstance.GetDelaySystem(this.GetGameInstance());
    if !IsDefined(ds) {
      ArrayClear(this.m_trackedDelays);
      this.m_indoorSettleDelayID = GetInvalidDelayID();
      this.m_outdoorSettleDelayID = GetInvalidDelayID();
      return;
    }
    if this.m_indoorSettleDelayID != GetInvalidDelayID() {
      ds.CancelDelay(this.m_indoorSettleDelayID);
      this.m_indoorSettleDelayID = GetInvalidDelayID();
    }
    if this.m_outdoorSettleDelayID != GetInvalidDelayID() {
      ds.CancelDelay(this.m_outdoorSettleDelayID);
      this.m_outdoorSettleDelayID = GetInvalidDelayID();
    }
    let i: Int32 = 0;
    while i < ArraySize(this.m_trackedDelays) {
      if this.m_trackedDelays[i] != GetInvalidDelayID() {
        ds.CancelDelay(this.m_trackedDelays[i]);
      }
      i += 1;
    }
    ArrayClear(this.m_trackedDelays);
  }

  public func ClearAllTrackingWithoutDespawn() -> Void {
    ArrayClear(this.m_pendingSpawns);
    ArrayClear(this.m_spawnedCast);
    ArrayClear(this.m_silentKilledRoles);
  }

  private func GetLocalPlayer() -> ref<GameObject> {
    let ps: ref<PlayerSystem> = GameInstance.GetPlayerSystem(this.GetGameInstance());
    if !IsDefined(ps) {
      return null;
    }
    return ps.GetLocalPlayerControlledGameObject();
  }

  // ---------------------------------------------------------------------------
  // Main-Thread Handlers for Global-Namespace ScriptableSystemRequests
  // ---------------------------------------------------------------------------

  private final func OnEdgerunners2078KiwiHitRequest(request: ref<Edgerunners2078KiwiHitRequest>) -> Void {
    if !IsDefined(request) {
      return;
    }
    let idx: Int32 = this.FindSpawnedIndexByEntityID(request.entityID);
    if idx < 0 {
      return;
    }
    let member: ref<Edgerunners2078SpawnedMember> = this.m_spawnedCast[idx];
    if IsDefined(member) && Equals(member.role, Edgerunners2078CastRole.Kiwi) {
      let encSys: ref<Edgerunners2078EncounterSystem> = Edgerunners2078EncounterSystem.GetInstance(this.GetGameInstance());
      if IsDefined(encSys) {
        encSys.OnKiwiAttackedOrKilled();
      }
    }
  }

  private final func OnEdgerunners2078PuppetDeathRequest(request: ref<Edgerunners2078PuppetDeathRequest>) -> Void {
    if !IsDefined(request) {
      return;
    }
    let entID: EntityID = request.entityID;
    let idx: Int32 = this.FindSpawnedIndexByEntityID(entID);
    if idx < 0 {
      return;
    }
    let member: ref<Edgerunners2078SpawnedMember> = this.m_spawnedCast[idx];
    if !IsDefined(member) {
      return;
    }
    let gi: GameInstance = this.GetGameInstance();
    let stateSys: ref<Edgerunners2078StateSystem> = Edgerunners2078StateSystem.GetInstance(gi);
    let encSys: ref<Edgerunners2078EncounterSystem> = Edgerunners2078EncounterSystem.GetInstance(gi);
    if Equals(member.role, Edgerunners2078CastRole.WeakKing) {
      let nowTime: Float = EngineTime.ToFloat(GameInstance.GetSimTime(gi));
      if (nowTime - member.spawnEngineTime) >= Edgerunners2078Config.WeakKingSpawnGraceSeconds() {
        if IsDefined(stateSys) && !stateSys.IsKingDead() {
          stateSys.SetKingDead(true);
          if IsDefined(encSys) {
            encSys.OnWeakKingCombatDeath();
          }
        }
      }
    } else if Equals(member.role, Edgerunners2078CastRole.Rebecca) {
      if IsDefined(encSys) {
        encSys.OnRebeccaMotelDeath();
      }
    } else if Equals(member.role, Edgerunners2078CastRole.Takemura) {
      if IsDefined(encSys) {
        encSys.OnTakemuraMotelDeath();
      }
    } else if Equals(member.role, Edgerunners2078CastRole.Kiwi) {
      if IsDefined(encSys) {
        encSys.OnKiwiAttackedOrKilled();
      }
    } else if Equals(member.role, Edgerunners2078CastRole.Royce) || Equals(member.role, Edgerunners2078CastRole.MaelstromGuard) {
      if IsDefined(encSys) {
        encSys.OnAllFoodsMemberDamagedOrKilled();
      }
    } else if Equals(member.role, Edgerunners2078CastRole.Judy) {
      if IsDefined(encSys) {
        encSys.OnJudyDeath();
      }
    }
  }

  // ---------------------------------------------------------------------------
  // Spawning via PreventionSpawnSystem.RequestUnitSpawn
  // ---------------------------------------------------------------------------

  public func SpawnMemberAt(role: Edgerunners2078CastRole, recordID: TweakDBID, pos: Vector4, yaw: Float, isHostile: Bool, isIsolatedNeutral: Bool, opt deferredWeapon: TweakDBID) -> Bool {
    let pss: ref<PreventionSpawnSystem> = GameInstance.GetPreventionSpawnSystem(this.GetGameInstance());
    if !IsDefined(pss) {
      return false;
    }
    let euler: EulerAngles;
    euler.Roll = 0.0;
    euler.Pitch = 0.0;
    euler.Yaw = yaw;

    let xform: WorldTransform;
    WorldTransform.SetPosition(xform, pos);
    WorldTransform.SetOrientationEuler(xform, euler);

    let reqID: Uint32 = pss.RequestUnitSpawn(recordID, xform);
    if reqID == 0u {
      return false;
    }

    let pending: ref<Edgerunners2078PendingSpawn> = new Edgerunners2078PendingSpawn();
    pending.requestID = reqID;
    pending.role = role;
    pending.targetPos = pos;
    pending.targetRot = euler;
    pending.isHostile = isHostile;
    pending.isIsolatedNeutral = isIsolatedNeutral;
    pending.deferredWeaponTdbid = deferredWeapon;
    ArrayPush(this.m_pendingSpawns, pending);
    return true;
  }

  private func FindPendingSpawnIndex(reqID: Uint32) -> Int32 {
    let i: Int32 = 0;
    while i < ArraySize(this.m_pendingSpawns) {
      if IsDefined(this.m_pendingSpawns[i]) && this.m_pendingSpawns[i].requestID == reqID {
        return i;
      }
      i += 1;
    }
    return -1;
  }

  private func FindSpawnedIndexByEntityID(entID: EntityID) -> Int32 {
    let i: Int32 = 0;
    while i < ArraySize(this.m_spawnedCast) {
      if IsDefined(this.m_spawnedCast[i]) && this.m_spawnedCast[i].entityID == entID {
        return i;
      }
      i += 1;
    }
    return -1;
  }

  public func TryHandleSpawnFinished(requestResult: SpawnRequestResult) -> Bool {
    let idx: Int32 = this.FindPendingSpawnIndex(requestResult.requestID);
    if idx < 0 {
      return false;
    }
    let pending: ref<Edgerunners2078PendingSpawn> = this.m_pendingSpawns[idx];
    ArrayErase(this.m_pendingSpawns, idx);
    if !IsDefined(pending) || !requestResult.success || ArraySize(requestResult.spawnedObjects) == 0 {
      return true;
    }

    let gi: GameInstance = this.GetGameInstance();
    let player: ref<GameObject> = this.GetLocalPlayer();
    let tp: ref<TeleportationFacility> = GameInstance.GetTeleportationFacility(gi);
    let ds: ref<DelaySystem> = GameInstance.GetDelaySystem(gi);
    let gms: ref<GodModeSystem> = GameInstance.GetGodModeSystem(gi);
    let nowTime: Float = EngineTime.ToFloat(GameInstance.GetSimTime(gi));

    let i: Int32 = 0;
    while i < ArraySize(requestResult.spawnedObjects) {
      let npc: ref<NPCPuppet> = requestResult.spawnedObjects[i] as NPCPuppet;
      if IsDefined(npc) {
        if IsDefined(tp) {
          let spawnPos: Vector4 = pending.targetPos;
          let isOutdoorConvoyRole: Bool = Equals(pending.role, Edgerunners2078CastRole.Meredith)
            || Equals(pending.role, Edgerunners2078CastRole.MilitechEscort);
          let rTop: Vector4 = spawnPos;
          let rBot: Vector4 = spawnPos;
          let minHitZ: Float;
          let maxHitZ: Float;
          if isOutdoorConvoyRole {
            rTop.Z = spawnPos.Z + 0.5;
            rBot.Z = spawnPos.Z - 15.0;
            minHitZ = spawnPos.Z - 14.95;
            maxHitZ = spawnPos.Z + 0.5;
          } else {
            rTop.Z = spawnPos.Z + 2.0;
            rBot.Z = spawnPos.Z - 3.0;
            minHitZ = spawnPos.Z - 2.95;
            maxHitZ = spawnPos.Z + 1.5;
          }
          let floorTrace: TraceResult;
          if this.RaycastIndoorGround(rTop, rBot, floorTrace) {
            let hitZ: Float = floorTrace.position.Z;
            if hitZ >= minHitZ && hitZ <= maxHitZ {
              spawnPos.Z = hitZ + 0.05;
            }
          }
          tp.Teleport(npc, spawnPos, pending.targetRot);
        }

        let agent: ref<AttitudeAgent> = npc.GetAttitudeAgent();
        if IsDefined(agent) && IsDefined(player) {
          let playerAgent: ref<AttitudeAgent> = player.GetAttitudeAgent();
          if pending.isIsolatedNeutral {
            agent.SetAttitudeGroupUnsavable(n"neutral");
            AISquadHelper.LeaveAllSquads(npc);
            if IsDefined(playerAgent) {
              agent.SetAttitudeTowards(playerAgent, EAIAttitude.AIA_Neutral);
            }
          } else if pending.isHostile {
            agent.SetAttitudeGroupUnsavable(n"enemyHostile");
            AISquadHelper.LeaveAllSquads(npc);
            if IsDefined(playerAgent) {
              agent.SetAttitudeTowards(playerAgent, EAIAttitude.AIA_Hostile);
            }
          } else {
            agent.SetAttitudeGroupUnsavable(n"follower");
            if IsDefined(playerAgent) {
              agent.SetAttitudeTowards(playerAgent, EAIAttitude.AIA_Friendly);
              playerAgent.SetAttitudeTowards(agent, EAIAttitude.AIA_Friendly);
            }
            SenseComponent.RequestMainPresetChange(npc, "FollowerCombat");
          }
        }

        let member: ref<Edgerunners2078SpawnedMember> = new Edgerunners2078SpawnedMember();
        member.entityID = npc.GetEntityID();
        member.puppet = npc;
        member.role = pending.role;
        member.isHostile = pending.isHostile;
        member.isIsolatedNeutral = pending.isIsolatedNeutral;
        member.spawnEngineTime = nowTime;
        ArrayPush(this.m_spawnedCast, member);

        // WeakKing 1.5s spawn-drop physics guard + 0.45x max HP scaling before enabling combat mortality
        if Equals(pending.role, Edgerunners2078CastRole.WeakKing) {
          let statsSys: ref<StatsSystem> = GameInstance.GetStatsSystem(gi);
          if IsDefined(statsSys) {
            let hpMod: ref<gameStatModifierData> = RPGManager.CreateStatModifier(
              gamedataStatType.Health,
              gameStatModifierType.Multiplier,
              Edgerunners2078Config.WeakKingHealthMultiplier()
            );
            statsSys.AddModifier(Cast<StatsObjectID>(npc.GetEntityID()), hpMod);
          }
          let sps: ref<StatPoolsSystem> = GameInstance.GetStatPoolsSystem(gi);
          if IsDefined(sps) {
            sps.RequestSettingStatPoolMaxValue(Cast<StatsObjectID>(npc.GetEntityID()), gamedataStatPoolType.Health, null);
          }
          if IsDefined(gms) && IsDefined(ds) {
            gms.AddGodMode(npc.GetEntityID(), gameGodModeType.Invulnerable, n"Edgerunners2078_SpawnGrace");
            let graceId: DelayID = ds.DelayCallback(
              Edgerunners2078WeakKingGraceCallback.Create(this, npc),
              Edgerunners2078Config.WeakKingSpawnGraceSeconds(),
              false
            );
            this.PruneTrackedDelays();
            ArrayPush(this.m_trackedDelays, graceId);
          }
        }

        // Deferred silent-corpse kill (e.g. EMP'd FlatheadProxy or pre-dead Hanako)
        if pending.silentKillOnAttach && !npc.IsDead() {
          this.ApplySilentKill(npc, pending.role, pending.hideOnSilentKill);
        }

        // Defer TransactionSystem weapon grants by 0.35s (avoids gameInventory+0xF0 NULL crash)
        if TDBID.IsValid(pending.deferredWeaponTdbid) && IsDefined(ds) {
          let equipId: DelayID = ds.DelayCallback(
            Edgerunners2078DeferredEquipCallback.Create(this, npc, pending.deferredWeaponTdbid),
            Edgerunners2078Config.EquipmentGrantDelaySeconds(),
            false
          );
          this.PruneTrackedDelays();
          ArrayPush(this.m_trackedDelays, equipId);
        }
      }
      i += 1;
    }
    return true;
  }

  public func TryHandleDespawnCallback(entityID: EntityID) -> Bool {
    let idx: Int32 = this.FindSpawnedIndexByEntityID(entityID);
    if idx < 0 {
      return false;
    }
    let fbSys: ref<Edgerunners2078FeedbackSystem> = Edgerunners2078FeedbackSystem.GetInstance(this.GetGameInstance());
    if IsDefined(fbSys) {
      fbSys.StopVoiceForEntity(entityID);
    }
    ArrayErase(this.m_spawnedCast, idx);
    return true;
  }

  private func PruneTrackedDelays() -> Void {
    let ds: ref<DelaySystem> = GameInstance.GetDelaySystem(this.GetGameInstance());
    if !IsDefined(ds) {
      return;
    }
    let idx: Int32 = ArraySize(this.m_trackedDelays) - 1;
    while idx >= 0 {
      let did: DelayID = this.m_trackedDelays[idx];
      if did == GetInvalidDelayID() || ds.GetRemainingDelayTime(did) <= 0.0 {
        ArrayErase(this.m_trackedDelays, idx);
      }
      idx -= 1;
    }
  }

  public func ExecuteDeferredEquip(npc: ref<NPCPuppet>, weaponTdbid: TweakDBID) -> Void {
    this.PruneTrackedDelays();
    if !IsDefined(npc) || !npc.IsAttached() || npc.IsDead() || !TDBID.IsValid(weaponTdbid) {
      return;
    }
    let ts: ref<TransactionSystem> = GameInstance.GetTransactionSystem(this.GetGameInstance());
    if !IsDefined(ts) {
      return;
    }
    let itemID: ItemID = ItemID.FromTDBID(weaponTdbid);
    if !ts.HasItem(npc, itemID) {
      ts.GiveItem(npc, itemID, 1);
    }
    ts.AddItemToSlot(npc, t"AttachmentSlots.WeaponRight", itemID);
  }

  public func EndWeakKingSpawnGrace(npc: ref<NPCPuppet>) -> Void {
    this.PruneTrackedDelays();
    if !IsDefined(npc) || !npc.IsAttached() {
      return;
    }
    let gms: ref<GodModeSystem> = GameInstance.GetGodModeSystem(this.GetGameInstance());
    if IsDefined(gms) {
      gms.RemoveGodMode(npc.GetEntityID(), gameGodModeType.Invulnerable, n"Edgerunners2078_SpawnGrace");
    }
  }

  public func HasPendingSpawnsForRole(role: Edgerunners2078CastRole) -> Bool {
    let i: Int32 = 0;
    while i < ArraySize(this.m_pendingSpawns) {
      let p: ref<Edgerunners2078PendingSpawn> = this.m_pendingSpawns[i];
      if IsDefined(p) && Equals(p.role, role) {
        return true;
      }
      i += 1;
    }
    return false;
  }

  public func MarkPendingSilentKill(role: Edgerunners2078CastRole, hideVisible: Bool) -> Int32 {
    let marked: Int32 = 0;
    let i: Int32 = 0;
    while i < ArraySize(this.m_pendingSpawns) {
      let p: ref<Edgerunners2078PendingSpawn> = this.m_pendingSpawns[i];
      if IsDefined(p) && Equals(p.role, role) {
        p.silentKillOnAttach = true;
        p.hideOnSilentKill = hideVisible;
        marked += 1;
      }
      i += 1;
    }
    return marked;
  }

  public func IsAnyMemberOfRoleInCombat(role: Edgerunners2078CastRole) -> Bool {
    let i: Int32 = 0;
    while i < ArraySize(this.m_spawnedCast) {
      let member: ref<Edgerunners2078SpawnedMember> = this.m_spawnedCast[i];
      if IsDefined(member) && Equals(member.role, role) {
        let npc: ref<NPCPuppet> = member.puppet;
        if IsDefined(npc) && npc.IsAttached() && !npc.IsDead() && Equals(npc.GetHighLevelStateFromBlackboard(), gamedataNPCHighLevelState.Combat) {
          return true;
        }
      }
      i += 1;
    }
    return false;
  }

  public func CountAliveByRole(role: Edgerunners2078CastRole) -> Int32 {
    let alive: Int32 = 0;
    let i: Int32 = 0;
    while i < ArraySize(this.m_spawnedCast) {
      let member: ref<Edgerunners2078SpawnedMember> = this.m_spawnedCast[i];
      if IsDefined(member) && Equals(member.role, role) {
        let npc: ref<NPCPuppet> = member.puppet;
        if IsDefined(npc) && npc.IsAttached() && !npc.IsDead() {
          alive += 1;
        }
      }
      i += 1;
    }
    return alive;
  }

  public func IsRoleCleared(role: Edgerunners2078CastRole) -> Bool {
    return this.CountAliveByRole(role) == 0 && !this.HasPendingSpawnsForRole(role);
  }

  public func DespawnAllActiveCast() -> Void {
    let gi: GameInstance = this.GetGameInstance();
    let fbSys: ref<Edgerunners2078FeedbackSystem> = Edgerunners2078FeedbackSystem.GetInstance(gi);
    let pss: ref<PreventionSpawnSystem> = GameInstance.GetPreventionSpawnSystem(gi);
    let i: Int32 = 0;
    while i < ArraySize(this.m_spawnedCast) {
      let member: ref<Edgerunners2078SpawnedMember> = this.m_spawnedCast[i];
      if IsDefined(member) && EntityID.IsDefined(member.entityID) {
        if IsDefined(fbSys) {
          fbSys.StopVoiceForEntity(member.entityID);
        }
        if IsDefined(pss) {
          pss.RequestDespawn(member.entityID);
        }
      }
      i += 1;
    }
    if IsDefined(pss) {
      let pIdx: Int32 = 0;
      while pIdx < ArraySize(this.m_pendingSpawns) {
        let pending: ref<Edgerunners2078PendingSpawn> = this.m_pendingSpawns[pIdx];
        if IsDefined(pending) && pending.requestID != 0u {
          pss.CancelSpawnRequest(pending.requestID);
        }
        pIdx += 1;
      }
    }
    ArrayClear(this.m_spawnedCast);
    ArrayClear(this.m_pendingSpawns);
    ArrayClear(this.m_silentKilledRoles);
    let ds: ref<DelaySystem> = GameInstance.GetDelaySystem(this.GetGameInstance());
    if IsDefined(ds) {
      let d: Int32 = 0;
      while d < ArraySize(this.m_trackedDelays) {
        if this.m_trackedDelays[d] != GetInvalidDelayID() {
          ds.CancelDelay(this.m_trackedDelays[d]);
        }
        d += 1;
      }
    }
    ArrayClear(this.m_trackedDelays);
  }

  // ---------------------------------------------------------------------------
  // Indoor-Safe Teleport (Vik's Clinic Basement Wakeup: +2.0m..-3.0m ONLY)
  // ---------------------------------------------------------------------------

  private func RaycastIndoorGround(top: Vector4, bottom: Vector4, out trace: TraceResult) -> Bool {
    let sqs: ref<SpatialQueriesSystem> = GameInstance.GetSpatialQueriesSystem(this.GetGameInstance());
    if !IsDefined(sqs) {
      return false;
    }
    let filter: QueryFilter;
    QueryFilter.AddGroup(filter, n"Static");
    QueryFilter.AddGroup(filter, n"Terrain");
    QueryFilter.AddGroup(filter, n"PlayerBlocker");
    QueryFilter.AddGroup(filter, n"Collider");
    if sqs.SyncRaycastByQueryFilter(top, bottom, filter, trace, false, false) && TraceResult.IsValid(trace) {
      return true;
    }
    return false;
  }

  public func TeleportToIndoorSafe(x: Float, y: Float, approxZ: Float, yaw: Float) -> Void {
    let gi: GameInstance = this.GetGameInstance();
    let player: ref<GameObject> = this.GetLocalPlayer();
    let tp: ref<TeleportationFacility> = GameInstance.GetTeleportationFacility(gi);
    let gms: ref<GodModeSystem> = GameInstance.GetGodModeSystem(gi);
    let ds: ref<DelaySystem> = GameInstance.GetDelaySystem(gi);
    if !IsDefined(player) || !IsDefined(tp) {
      return;
    }

    this.m_indoorTeleportGen += 1;
    let gen: Int32 = this.m_indoorTeleportGen;

    if IsDefined(gms) {
      gms.AddGodMode(player.GetEntityID(), gameGodModeType.Invulnerable, n"Edgerunners2078_TeleportGuard");
    }

    let pos: Vector4;
    pos.X = x;
    pos.Y = y;
    pos.Z = approxZ;
    pos.W = 1.0;

    let euler: EulerAngles;
    euler.Roll = 0.0;
    euler.Pitch = 0.0;
    euler.Yaw = yaw;

    tp.Teleport(player, pos, euler);

    if IsDefined(ds) {
      if this.m_indoorSettleDelayID != GetInvalidDelayID() {
        ds.CancelDelay(this.m_indoorSettleDelayID);
      }
      this.m_indoorSettleDelayID = ds.DelayCallback(
        Edgerunners2078IndoorSettleCallback.Create(this, gen, x, y, approxZ, yaw, 0),
        1.0,
        false
      );
    }
  }

  public func StepIndoorTeleportSettle(gen: Int32, x: Float, y: Float, approxZ: Float, yaw: Float, attempt: Int32) -> Void {
    if gen != this.m_indoorTeleportGen {
      return;
    }
    let gi: GameInstance = this.GetGameInstance();
    let player: ref<GameObject> = this.GetLocalPlayer();
    let gms: ref<GodModeSystem> = GameInstance.GetGodModeSystem(gi);
    let tp: ref<TeleportationFacility> = GameInstance.GetTeleportationFacility(gi);
    let ds: ref<DelaySystem> = GameInstance.GetDelaySystem(gi);
    if !IsDefined(player) {
      return;
    }

    let top: Vector4;
    top.X = x;
    top.Y = y;
    top.Z = approxZ + 2.0;
    top.W = 1.0;

    let bottom: Vector4;
    bottom.X = x;
    bottom.Y = y;
    bottom.Z = approxZ - 3.0;
    bottom.W = 1.0;

    let trace: TraceResult;
    if this.RaycastIndoorGround(top, bottom, trace) {
      let curPos: Vector4 = player.GetWorldPosition();
      let hitZ: Float = trace.position.Z;
      if AbsF(hitZ - curPos.Z) > 1.2 && IsDefined(tp) {
        let snapPos: Vector4;
        snapPos.X = x;
        snapPos.Y = y;
        snapPos.Z = hitZ + 0.5;
        snapPos.W = 1.0;
        let euler: EulerAngles;
        euler.Yaw = yaw;
        tp.Teleport(player, snapPos, euler);
      }
      if IsDefined(gms) {
        gms.RemoveGodMode(player.GetEntityID(), gameGodModeType.Invulnerable, n"Edgerunners2078_TeleportGuard");
      }
      this.m_indoorSettleDelayID = GetInvalidDelayID();
      return;
    }

    if attempt < 24 && IsDefined(ds) {
      this.m_indoorSettleDelayID = ds.DelayCallback(
        Edgerunners2078IndoorSettleCallback.Create(this, gen, x, y, approxZ, yaw, attempt + 1),
        0.25,
        false
      );
      return;
    }

    if IsDefined(gms) {
      gms.RemoveGodMode(player.GetEntityID(), gameGodModeType.Invulnerable, n"Edgerunners2078_TeleportGuard");
    }
    this.m_indoorSettleDelayID = GetInvalidDelayID();
  }

  // ---------------------------------------------------------------------------
  // Step 2 Attitude Flip, Role De-Aggro, Door Force-Open & CET Interop Helpers
  // ---------------------------------------------------------------------------

  public func FlipRoleHostile(role: Edgerunners2078CastRole) -> Void {
    let player: ref<GameObject> = this.GetLocalPlayer();
    if !IsDefined(player) {
      return;
    }
    let playerAgent: ref<AttitudeAgent> = player.GetAttitudeAgent();
    let i: Int32 = 0;
    while i < ArraySize(this.m_spawnedCast) {
      let member: ref<Edgerunners2078SpawnedMember> = this.m_spawnedCast[i];
      if IsDefined(member) && Equals(member.role, role) {
        let npc: ref<NPCPuppet> = member.puppet;
        if IsDefined(npc) && npc.IsAttached() && !npc.IsDead() {
          member.isHostile = true;
          member.isIsolatedNeutral = false;
          let agent: ref<AttitudeAgent> = npc.GetAttitudeAgent();
          if IsDefined(agent) {
            agent.SetAttitudeGroupUnsavable(n"enemyHostile");
            AISquadHelper.LeaveAllSquads(npc);
            if IsDefined(playerAgent) {
              agent.SetAttitudeTowards(playerAgent, EAIAttitude.AIA_Hostile);
            }
          }
          TargetTrackingExtension.InjectThreat(npc, player, 1.0);
          NPCStatesComponent.AlertPuppet(npc);
        }
      }
      i += 1;
    }
  }

  public func DeaggroAndDespawnRole(role: Edgerunners2078CastRole) -> Void {
    let gi: GameInstance = this.GetGameInstance();
    let player: ref<GameObject> = this.GetLocalPlayer();
    let playerAgent: ref<AttitudeAgent> = IsDefined(player) ? player.GetAttitudeAgent() : null;
    let pss: ref<PreventionSpawnSystem> = GameInstance.GetPreventionSpawnSystem(gi);
    let fbSys: ref<Edgerunners2078FeedbackSystem> = Edgerunners2078FeedbackSystem.GetInstance(gi);

    let i: Int32 = ArraySize(this.m_spawnedCast) - 1;
    while i >= 0 {
      let member: ref<Edgerunners2078SpawnedMember> = this.m_spawnedCast[i];
      if IsDefined(member) && Equals(member.role, role) {
        if IsDefined(fbSys) && EntityID.IsDefined(member.entityID) {
          fbSys.StopVoiceForEntity(member.entityID);
        }
        let npc: ref<NPCPuppet> = member.puppet;
        if IsDefined(npc) && npc.IsAttached() {
          let agent: ref<AttitudeAgent> = npc.GetAttitudeAgent();
          if IsDefined(agent) {
            agent.SetAttitudeGroupUnsavable(n"neutral");
            AISquadHelper.LeaveAllSquads(npc);
            if IsDefined(playerAgent) {
              agent.SetAttitudeTowards(playerAgent, EAIAttitude.AIA_Neutral);
            }
          }
        }
        if IsDefined(pss) && EntityID.IsDefined(member.entityID) {
          pss.RequestDespawn(member.entityID);
        }
        ArrayErase(this.m_spawnedCast, i);
      }
      i -= 1;
    }
    let j: Int32 = ArraySize(this.m_pendingSpawns) - 1;
    while j >= 0 {
      let p: ref<Edgerunners2078PendingSpawn> = this.m_pendingSpawns[j];
      if IsDefined(p) && Equals(p.role, role) {
        if IsDefined(pss) && p.requestID != 0u {
          pss.CancelSpawnRequest(p.requestID);
        }
        ArrayErase(this.m_pendingSpawns, j);
      }
      j -= 1;
    }
  }

  public func TryForceOpenDoorByNodeRef(gi: GameInstance, nodeRefStr: String) -> Bool {
    if Equals(nodeRefStr, "") {
      return false;
    }
    let emptyNames: array<CName>;
    let entRef: EntityReference = CreateEntityReference(nodeRefStr, emptyNames);
    let globalRef: GlobalNodeRef = ResolveNodeRef(entRef.reference, Cast<GlobalNodeRef>(GlobalNodeID.GetRoot()));
    if !GlobalNodeRef.IsDefined(globalRef) {
      return false;
    }
    let door: ref<Door> = GameInstance.FindEntityByID(gi, Cast<EntityID>(globalRef)) as Door;
    if !IsDefined(door) {
      return false;
    }
    this.ForceOpenDoorHard(gi, door, nodeRefStr);
    return true;
  }

  private func QueueDoorPSAction(psSys: ref<GamePersistencySystem>, doorPS: ref<DoorControllerPS>, evt: ref<ScriptableDeviceAction>) -> Void {
    evt.clearanceLevel = DefaultActionsParametersHolder.GetQuestClearance();
    evt.SetUp(doorPS);
    psSys.QueuePSDeviceEvent(evt);
  }

  public func ForceOpenDoorHard(gi: GameInstance, door: ref<Door>, label: String) -> Void {
    let doorPS: ref<DoorControllerPS> = door.GetDevicePS();
    if !IsDefined(doorPS) {
      return;
    }
    if doorPS.IsOpen() && !doorPS.IsSealed() && !doorPS.IsLocked() && !doorPS.IsDisabled() && !doorPS.IsUnpowered() {
      return;
    }
    let psSys: ref<GamePersistencySystem> = GameInstance.GetPersistencySystem(gi);
    if !IsDefined(psSys) {
      return;
    }

    let closeEvt: ref<SetCloseItself> = new SetCloseItself();
    closeEvt.automaticallyClosesItself = false;
    door.QueueEvent(closeEvt);

    let typeEvt: ref<SetDoorType> = new SetDoorType();
    typeEvt.doorTypeSideOne = EDoorType.AUTOMATIC;
    typeEvt.doorTypeSideTwo = EDoorType.AUTOMATIC;
    door.QueueEvent(typeEvt);

    if doorPS.IsDisabled() || doorPS.IsUnpowered() {
      let forceOnEvt: ref<QuestForceON> = new QuestForceON();
      forceOnEvt.SetProperties();
      this.QueueDoorPSAction(psSys, doorPS, forceOnEvt);

      let setOnEvt: ref<SetDeviceON> = new SetDeviceON();
      setOnEvt.SetProperties();
      this.QueueDoorPSAction(psSys, doorPS, setOnEvt);
    }

    let unsealEvt: ref<QuestForceUnseal> = new QuestForceUnseal();
    unsealEvt.SetProperties();
    this.QueueDoorPSAction(psSys, doorPS, unsealEvt);

    let unlockEvt: ref<QuestForceUnlock> = new QuestForceUnlock();
    unlockEvt.SetProperties();
    this.QueueDoorPSAction(psSys, doorPS, unlockEvt);

    let questOpenEvt: ref<QuestForceOpen> = new QuestForceOpen();
    questOpenEvt.SetProperties();
    this.QueueDoorPSAction(psSys, doorPS, questOpenEvt);

    let forceOpenEvt: ref<ForceOpen> = new ForceOpen();
    forceOpenEvt.SetProperties();
    this.QueueDoorPSAction(psSys, doorPS, forceOpenEvt);
  }

  // CET Lua interop instance methods (primitive types only)
  public func GetActiveCastCount() -> Int32 {
    let alive: Int32 = 0;
    let i: Int32 = 0;
    while i < ArraySize(this.m_spawnedCast) {
      let m: ref<Edgerunners2078SpawnedMember> = this.m_spawnedCast[i];
      if IsDefined(m) {
        let npc: ref<NPCPuppet> = m.puppet;
        if IsDefined(npc) && npc.IsAttached() && !npc.IsDead() {
          alive += 1;
        }
      }
      i += 1;
    }
    return alive;
  }

  public func GetActiveEnemyCount() -> Int32 {
    let alive: Int32 = 0;
    let i: Int32 = 0;
    while i < ArraySize(this.m_spawnedCast) {
      let m: ref<Edgerunners2078SpawnedMember> = this.m_spawnedCast[i];
      if IsDefined(m) && m.isHostile {
        let npc: ref<NPCPuppet> = m.puppet;
        if IsDefined(npc) && npc.IsAttached() && !npc.IsDead() {
          alive += 1;
        }
      }
      i += 1;
    }
    return alive;
  }

  public func GetFirstAlivePuppetByRoleInt(roleInt: Int32) -> ref<NPCPuppet> {
    let i: Int32 = 0;
    while i < ArraySize(this.m_spawnedCast) {
      let member: ref<Edgerunners2078SpawnedMember> = this.m_spawnedCast[i];
      if IsDefined(member) && EnumInt(member.role) == roleInt {
        let npc: ref<NPCPuppet> = member.puppet;
        if IsDefined(npc) && npc.IsAttached() && !npc.IsDead() {
          return npc;
        }
      }
      i += 1;
    }
    return null;
  }

  public func GetFirstPuppetByRoleInt(roleInt: Int32) -> ref<NPCPuppet> {
    let i: Int32 = 0;
    while i < ArraySize(this.m_spawnedCast) {
      let member: ref<Edgerunners2078SpawnedMember> = this.m_spawnedCast[i];
      if IsDefined(member) && EnumInt(member.role) == roleInt {
        let npc: ref<NPCPuppet> = member.puppet;
        if IsDefined(npc) && npc.IsAttached() {
          return npc;
        }
      }
      i += 1;
    }
    return null;
  }

  public func GetRoleMaxHealth(roleInt: Int32) -> Float {
    let npc: ref<NPCPuppet> = this.GetFirstAlivePuppetByRoleInt(roleInt);
    if !IsDefined(npc) {
      return -1.0;
    }
    let statsSys: ref<StatsSystem> = GameInstance.GetStatsSystem(this.GetGameInstance());
    if !IsDefined(statsSys) {
      return -1.0;
    }
    return statsSys.GetStatValue(Cast<StatsObjectID>(npc.GetEntityID()), gamedataStatType.Health);
  }

  public func GetSilentKillCountByRoleInt(roleInt: Int32) -> Int32 {
    let count: Int32 = 0;
    let i: Int32 = 0;
    while i < ArraySize(this.m_silentKilledRoles) {
      if this.m_silentKilledRoles[i] == roleInt {
        count += 1;
      }
      i += 1;
    }
    return count;
  }

  public func HasRoleGodMode(roleInt: Int32) -> Bool {
    let npc: ref<NPCPuppet> = this.GetFirstAlivePuppetByRoleInt(roleInt);
    if !IsDefined(npc) {
      return false;
    }
    let gms: ref<GodModeSystem> = GameInstance.GetGodModeSystem(this.GetGameInstance());
    if !IsDefined(gms) {
      return false;
    }
    return gms.HasGodMode(npc.GetEntityID(), gameGodModeType.Invulnerable);
  }

  public func IsIndoorTeleportSettling() -> Bool {
    return this.m_indoorSettleDelayID != GetInvalidDelayID();
  }

  public func IsTeleportSettling() -> Bool {
    return this.m_indoorSettleDelayID != GetInvalidDelayID() || this.m_outdoorSettleDelayID != GetInvalidDelayID();
  }

  public func FinishOutdoorTeleportSettle(gen: Int32) -> Void {
    if gen != this.m_outdoorTeleportGen {
      return;
    }
    this.m_outdoorSettleDelayID = GetInvalidDelayID();
  }

  public func TeleportPlayerTo(x: Float, y: Float, z: Float, yaw: Float, indoor: Bool) -> Void {
    let gi: GameInstance = this.GetGameInstance();
    let ds: ref<DelaySystem> = GameInstance.GetDelaySystem(gi);
    // Cancel any in-flight outdoor settle timer
    this.m_outdoorTeleportGen += 1;
    if IsDefined(ds) && this.m_outdoorSettleDelayID != GetInvalidDelayID() {
      ds.CancelDelay(this.m_outdoorSettleDelayID);
      this.m_outdoorSettleDelayID = GetInvalidDelayID();
    }
    if indoor {
      this.TeleportToIndoorSafe(x, y, z, yaw);
      return;
    }
    // Cancel any in-flight indoor settle timer so a prior indoor teleport never snaps the player back
    this.m_indoorTeleportGen += 1;
    if IsDefined(ds) && this.m_indoorSettleDelayID != GetInvalidDelayID() {
      ds.CancelDelay(this.m_indoorSettleDelayID);
      this.m_indoorSettleDelayID = GetInvalidDelayID();
    }
    let player: ref<GameObject> = this.GetLocalPlayer();
    let gms: ref<GodModeSystem> = GameInstance.GetGodModeSystem(gi);
    if IsDefined(player) && IsDefined(gms) {
      gms.RemoveGodMode(player.GetEntityID(), gameGodModeType.Invulnerable, n"Edgerunners2078_TeleportGuard");
    }
    let tp: ref<TeleportationFacility> = GameInstance.GetTeleportationFacility(gi);
    if !IsDefined(player) || !IsDefined(tp) {
      return;
    }
    let pos: Vector4;
    pos.X = x;
    pos.Y = y;
    pos.Z = z;
    pos.W = 1.0;
    let dist: Float = Vector4.Distance(player.GetWorldPosition(), pos);
    let euler: EulerAngles;
    euler.Yaw = yaw;
    tp.Teleport(player, pos, euler);
    if dist >= 150.0 && IsDefined(ds) {
      this.m_outdoorSettleDelayID = ds.DelayCallback(
        Edgerunners2078OutdoorSettleCallback.Create(this, this.m_outdoorTeleportGen),
        2.0,
        false
      );
    }
  }

  // Tight indoor-only (+2.0m..-3.0m) floor probe returning AbsF(hitZ - approxZ), or -1.0 if no hit
  public func ProbeIndoorFloorDelta(x: Float, y: Float, approxZ: Float) -> Float {
    let top: Vector4;
    top.X = x;
    top.Y = y;
    top.Z = approxZ + 2.0;
    top.W = 1.0;

    let bottom: Vector4;
    bottom.X = x;
    bottom.Y = y;
    bottom.Z = approxZ - 3.0;
    bottom.W = 1.0;

    let trace: TraceResult;
    if this.RaycastIndoorGround(top, bottom, trace) {
      return AbsF(trace.position.Z - approxZ);
    }
    return -1.0;
  }

  private func ApplySilentKill(npc: ref<NPCPuppet>, role: Edgerunners2078CastRole, hideVisible: Bool) -> Void {
    let fbSys: ref<Edgerunners2078FeedbackSystem> = Edgerunners2078FeedbackSystem.GetInstance(this.GetGameInstance());
    if IsDefined(fbSys) {
      fbSys.StopVoiceForEntity(npc.GetEntityID());
    }
    npc.DisableKillReward(true);
    npc.SetIsDefeatMechanicActive(false);
    npc.Kill(null, true, false);
    if hideVisible {
      let vis: ref<VisibleObjectComponent> = npc.GetVisibleObjectComponent();
      if IsDefined(vis) {
        vis.Toggle(false);
      }
    }
    ArrayPush(this.m_silentKilledRoles, EnumInt(role));
  }

  // Patch 2.51 Silent Corpse transition (zero XP, zero wanted stars, zero civilian panic)
  public func SilentKillRole(role: Edgerunners2078CastRole, hideVisible: Bool) -> Int32 {
    let killed: Int32 = 0;
    let i: Int32 = 0;
    while i < ArraySize(this.m_spawnedCast) {
      let member: ref<Edgerunners2078SpawnedMember> = this.m_spawnedCast[i];
      if IsDefined(member) && Equals(member.role, role) {
        let npc: ref<NPCPuppet> = member.puppet;
        if IsDefined(npc) && npc.IsAttached() && !npc.IsDead() {
          this.ApplySilentKill(npc, role, hideVisible);
          killed += 1;
        }
      }
      i += 1;
    }
    let markedPending: Int32 = this.MarkPendingSilentKill(role, hideVisible);
    return killed + markedPending;
  }
}

// -----------------------------------------------------------------------------
// Worker-Thread-Safe NPCPuppet Hooks & PreventionSpawnSystem Wraps
// -----------------------------------------------------------------------------

@wrapMethod(NPCPuppet)
protected cb func OnDeath(evt: ref<gameDeathEvent>) -> Bool {
  let res: Bool = wrappedMethod(evt);
  let recID: TweakDBID = this.GetRecordID();
  if recID == Edgerunners2078Config.RecordWeakKing()
    || recID == Edgerunners2078Config.RecordRebecca()
    || recID == Edgerunners2078Config.RecordTakemura()
    || recID == Edgerunners2078Config.RecordKiwi()
    || recID == Edgerunners2078Config.RecordRoyce()
    || recID == Edgerunners2078Config.RecordMaelstromGruntMA()
    || recID == Edgerunners2078Config.RecordMaelstromGruntWA()
    || recID == Edgerunners2078Config.RecordJudy() {
    let castSys: ref<Edgerunners2078CastSystem> = Edgerunners2078CastSystem.GetInstance(this.GetGame());
    if IsDefined(castSys) {
      let req: ref<Edgerunners2078PuppetDeathRequest> = new Edgerunners2078PuppetDeathRequest();
      req.puppet = this;
      req.entityID = this.GetEntityID();
      castSys.QueueRequest(req);
    }
  }
  return res;
}

@wrapMethod(NPCPuppet)
protected cb func OnHit(evt: ref<gameHitEvent>) -> Bool {
  let res: Bool = wrappedMethod(evt);
  if this.GetRecordID() == Edgerunners2078Config.RecordKiwi() && IsDefined(evt) && IsDefined(evt.attackData) {
    let instigator: ref<GameObject> = evt.attackData.GetInstigator();
    if IsDefined(instigator) && instigator.IsPlayer() {
      let castSys: ref<Edgerunners2078CastSystem> = Edgerunners2078CastSystem.GetInstance(this.GetGame());
      if IsDefined(castSys) {
        let req: ref<Edgerunners2078KiwiHitRequest> = new Edgerunners2078KiwiHitRequest();
        req.puppet = this;
        req.entityID = this.GetEntityID();
        castSys.QueueRequest(req);
      }
    }
  }
  return res;
}

@wrapMethod(PreventionSpawnSystem)
protected func SpawnRequestFinished(requestResult: SpawnRequestResult) -> Void {
  let gi: GameInstance = GetGameInstance();
  let castSys: ref<Edgerunners2078CastSystem> = Edgerunners2078CastSystem.GetInstance(gi);
  if IsDefined(castSys) && castSys.TryHandleSpawnFinished(requestResult) {
    return;
  }
  wrappedMethod(requestResult);
}

@wrapMethod(PreventionSpawnSystem)
protected func DespawnCallback(entityID: EntityID) -> Void {
  let gi: GameInstance = GetGameInstance();
  let castSys: ref<Edgerunners2078CastSystem> = Edgerunners2078CastSystem.GetInstance(gi);
  if IsDefined(castSys) && castSys.TryHandleDespawnCallback(entityID) {
    return;
  }
  wrappedMethod(entityID);
}

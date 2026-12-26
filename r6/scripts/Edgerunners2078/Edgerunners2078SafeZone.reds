module Edgerunners2078

// -----------------------------------------------------------------------------
// Scoped Safe-Zone Firearm Unlock Helpers & Wraps
// Strictly excludes Braindance, CyberspacePresence, Berserk, VehicleScene.
// -----------------------------------------------------------------------------

public abstract class Edgerunners2078SafeZone {
  public static func IsPlayerInSafeZoneBypassAreaCached(gi: GameInstance, owner: ref<GameObject>) -> Bool {
    let player: ref<PlayerPuppet> = owner as PlayerPuppet;
    if !IsDefined(player) {
      return false;
    }
    if PlayerPuppet.GetSceneTier(player) > 2
      || StatusEffectSystem.ObjectHasStatusEffect(player, t"BaseStatusEffect.Braindance")
      || StatusEffectSystem.ObjectHasStatusEffect(player, t"BaseStatusEffect.CyberspacePresence") {
      return false;
    }
    let qs: ref<QuestsSystem> = GameInstance.GetQuestsSystem(gi);
    if IsDefined(qs) {
      if qs.GetFact(n"edgerunners_relic_seizure_active") == 1
        || qs.GetFact(n"edgerunners_faraday_trace_lock_active") == 1
        || qs.GetFact(n"edgerunners_spiked_bd_lock_active") == 1 {
        return false;
      }
    }
    let encSys: ref<Edgerunners2078EncounterSystem> = Edgerunners2078EncounterSystem.GetInstance(gi);
    return IsDefined(encSys) && encSys.IsSafeZoneBypassActive();
  }

  private static func QueueSafeZoneParamBool(player: ref<GameObject>, id: CName, value: Bool) -> Void {
    let evt: ref<PSMPostponedParameterBool> = new PSMPostponedParameterBool();
    evt.id = id;
    evt.value = value;
    evt.aspect = gamestateMachineParameterAspect.Permanent;
    player.QueueEvent(evt);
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

    Edgerunners2078SafeZone.QueueSafeZoneParamBool(player, n"ForceEmptyHandsByZone", false);
    Edgerunners2078SafeZone.QueueSafeZoneParamBool(player, n"ForceSafeStateByZone", false);
    Edgerunners2078SafeZone.QueueSafeZoneParamBool(player, n"ForceSafeState", false);
    Edgerunners2078SafeZone.QueueSafeZoneParamBool(player, n"InPublicZone", true);
  }
}

@wrapMethod(PlayerPuppet)
public func OnZoneFactChanged(val: Int32) -> Void {
  wrappedMethod(val);
  let gi: GameInstance = this.GetGame();
  if Edgerunners2078SafeZone.IsPlayerInSafeZoneBypassAreaCached(gi, this)
    && Equals(this.GetCurrentZoneType(val), gameCityAreaType.SafeZone) {
    this.OnExitSafeZone();
    this.OnEnterPublicZone();
    Edgerunners2078SafeZone.ClearSafeZoneRestrictions(gi, this);
  }
}

@wrapMethod(PlayerPuppet)
private func OnEnterSafeZone() -> Void {
  wrappedMethod();
  let gi: GameInstance = this.GetGame();
  if Edgerunners2078SafeZone.IsPlayerInSafeZoneBypassAreaCached(gi, this) {
    this.OnExitSafeZone();
    this.OnEnterPublicZone();
    Edgerunners2078SafeZone.ClearSafeZoneRestrictions(gi, this);
  }
}

@wrapMethod(PlayerPuppet)
protected cb func OnStatusEffectApplied(evt: ref<ApplyStatusEffectEvent>) -> Bool {
  let result: Bool = wrappedMethod(evt);
  if IsDefined(evt) && IsDefined(evt.staticData)
    && Edgerunners2078SafeZone.IsPlayerInSafeZoneBypassAreaCached(this.GetGame(), this) {
    let rec: ref<StatusEffect_Record> = evt.staticData;
    let effID: TweakDBID = rec.GetID();
    let isExact: Bool = effID == t"GameplayRestriction.NoCombat" || effID == t"GameplayRestriction.NoWeapons";
    let isTaggedBlock: Bool = rec.GameplayTagsContains(n"GameplayRestriction")
      && (rec.GameplayTagsContains(n"NoWeapons") || rec.GameplayTagsContains(n"NoCombat"));
    if (isExact || isTaggedBlock)
      && effID != t"BaseStatusEffect.Braindance"
      && effID != t"BaseStatusEffect.CyberspacePresence"
      && !rec.GameplayTagsContains(n"Berserk")
      && !rec.GameplayTagsContains(n"VehicleScene") {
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
    if Edgerunners2078SafeZone.IsPlayerInSafeZoneBypassAreaCached(gi, this.m_owner) {
      canBypass = true;
      if StatusEffectSystem.ObjectHasStatusEffect(this.m_owner, t"GameplayRestriction.NoCombat")
        || StatusEffectSystem.ObjectHasStatusEffect(this.m_owner, t"GameplayRestriction.NoWeapons") {
        Edgerunners2078SafeZone.ClearSafeZoneRestrictions(gi, this.m_owner);
      }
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
    if Edgerunners2078SafeZone.IsPlayerInSafeZoneBypassAreaCached(gi, owner) {
      if StatusEffectSystem.ObjectHasStatusEffect(owner, t"GameplayRestriction.NoCombat")
        || StatusEffectSystem.ObjectHasStatusEffect(owner, t"GameplayRestriction.NoWeapons") {
        Edgerunners2078SafeZone.ClearSafeZoneRestrictions(gi, owner);
      }
      return;
    }
  }
  wrappedMethod(scriptInterface);
}

@wrapMethod(DefaultTransition)
protected const func IsNoCombatActionsForced(const scriptInterface: ref<StateGameScriptInterface>) -> Bool {
  if IsDefined(scriptInterface) && IsDefined(scriptInterface.executionOwner) {
    let owner: ref<GameObject> = scriptInterface.executionOwner;
    if Edgerunners2078SafeZone.IsPlayerInSafeZoneBypassAreaCached(owner.GetGame(), owner) {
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
    if !hasNonSafeBlocker
      && Edgerunners2078SafeZone.IsPlayerInSafeZoneBypassAreaCached(this.m_executionOwner.GetGame(), this.m_executionOwner) {
      this.m_weaponReadyListenerReturnValue = true;
    }
  }
}

@wrapMethod(DefaultTransition)
protected const func IsInSafeSceneTier(const scriptInterface: ref<StateGameScriptInterface>) -> Bool {
  if IsDefined(scriptInterface) && IsDefined(scriptInterface.executionOwner) {
    let owner: ref<GameObject> = scriptInterface.executionOwner;
    if Edgerunners2078SafeZone.IsPlayerInSafeZoneBypassAreaCached(owner.GetGame(), owner) {
      return false;
    }
  }
  return wrappedMethod(scriptInterface);
}

@wrapMethod(DefaultTransition)
public const func IsEmptyHandsForced(const stateContext: ref<StateContext>, const scriptInterface: ref<StateGameScriptInterface>) -> Bool {
  if IsDefined(scriptInterface) && IsDefined(scriptInterface.executionOwner) {
    let owner: ref<GameObject> = scriptInterface.executionOwner;
    if Edgerunners2078SafeZone.IsPlayerInSafeZoneBypassAreaCached(owner.GetGame(), owner) {
      return false;
    }
  }
  return wrappedMethod(stateContext, scriptInterface);
}

@wrapMethod(DefaultTransition)
public const func IsSafeStateForced(const stateContext: ref<StateContext>, const scriptInterface: ref<StateGameScriptInterface>) -> Bool {
  if IsDefined(scriptInterface) && IsDefined(scriptInterface.executionOwner) {
    let owner: ref<GameObject> = scriptInterface.executionOwner;
    if Edgerunners2078SafeZone.IsPlayerInSafeZoneBypassAreaCached(owner.GetGame(), owner) {
      return false;
    }
  }
  return wrappedMethod(stateContext, scriptInterface);
}

@wrapMethod(DefaultTransition)
protected const func IsInSafeZone(const scriptInterface: ref<StateGameScriptInterface>) -> Bool {
  if IsDefined(scriptInterface) && IsDefined(scriptInterface.executionOwner) {
    let owner: ref<GameObject> = scriptInterface.executionOwner;
    if Edgerunners2078SafeZone.IsPlayerInSafeZoneBypassAreaCached(owner.GetGame(), owner) {
      return false;
    }
  }
  return wrappedMethod(scriptInterface);
}

@wrapMethod(DefaultTransition)
protected const func ShouldIgnoreWeaponSafe(const scriptInterface: ref<StateGameScriptInterface>) -> Bool {
  if IsDefined(scriptInterface) && IsDefined(scriptInterface.executionOwner) {
    let owner: ref<GameObject> = scriptInterface.executionOwner;
    if Edgerunners2078SafeZone.IsPlayerInSafeZoneBypassAreaCached(owner.GetGame(), owner) {
      return true;
    }
  }
  return wrappedMethod(scriptInterface);
}

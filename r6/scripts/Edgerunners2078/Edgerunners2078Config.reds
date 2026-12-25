module Edgerunners2078

public enum Edgerunners2078Stage {
  Idle = 0,
  Warmup1 = 1,
  Warmup2 = 2,
  LucyWait1 = 3,
  Step2PrepReady = 4,
  HeistCalledOffEnd = 10
}

public enum Edgerunners2078CastRole {
  WeakKing = 0,
  Rebecca = 1,
  Lucy = 2,
  Kiwi = 3,
  WarmupEnemy = 4
}

public abstract class Edgerunners2078Config {
  // ---------------------------------------------------------------------------
  // Verified Outdoor Watson / Northside Street Anchors (Patch 2.51)
  // ---------------------------------------------------------------------------

  // Warm-Up 1: Watson / Little China (311.4m from nearest ma_*, 95.1m from nearest POI)
  public static func Warmup1AnchorPosition() -> Vector4 {
    let v: Vector4;
    v.X = -1542.1;
    v.Y = 993.0;
    v.Z = 23.8;
    v.W = 1.0;
    return v;
  }

  // Warm-Up 2: Northside / Crane Dockyard (120.6m from nearest ma_*)
  public static func Warmup2AnchorPosition() -> Vector4 {
    let v: Vector4;
    v.X = -1115.0;
    v.Y = 2666.0;
    v.Z = 7.16;
    v.W = 1.0;
    return v;
  }

  public static func Warmup2ApproachPosition() -> Vector4 {
    let v: Vector4;
    v.X = -1134.0;
    v.Y = 2662.0;
    v.Z = 7.16;
    v.W = 1.0;
    return v;
  }

  public static func Warmup2ApproachYaw() -> Float {
    return -78.0;
  }

  // All Foods Exterior Apron: ignore-wait spatial trigger & Step 2 handoff anchor
  public static func AllFoodsApronPosition() -> Vector4 {
    let v: Vector4;
    v.X = -754.0;
    v.Y = 2168.0;
    v.Z = 52.85;
    v.W = 1.0;
    return v;
  }

  public static func AllFoodsApproachYaw() -> Float {
    return 67.0;
  }

  // Vik's Clinic Basement Wakeup (below Misty's at Z=16.90; indoor-safe raycast only)
  public static func VikClinicWakeupPosition() -> Vector4 {
    let v: Vector4;
    v.X = -1544.5;
    v.Y = 1231.0;
    v.Z = 11.65;
    v.W = 1.0;
    return v;
  }

  public static func VikClinicWakeupYaw() -> Float {
    return 45.0;
  }

  // q204_reborn Pacifica West Wind Estate Apartment Exclusion Anchor
  public static func Q204PacificaApartmentPosition() -> Vector4 {
    let v: Vector4;
    v.X = -2477.21;
    v.Y = -2440.08;
    v.Z = 17.59;
    v.W = 1.0;
    return v;
  }

  public static func Q204ExclusionRadius() -> Float {
    return 120.0;
  }

  // ---------------------------------------------------------------------------
  // Tunables & Radii (kept <= 55m to stay inside PSS ~65m despawn envelope)
  // ---------------------------------------------------------------------------

  public static func WaitDurationSeconds() -> Int32 {
    return 1800;
  }

  public static func EncounterTriggerRadius() -> Float {
    return 52.0;
  }

  public static func AllFoodsIgnoreTriggerRadius() -> Float {
    return 50.0;
  }

  public static func WeakKingSpawnGraceSeconds() -> Float {
    return 1.5;
  }

  public static func WeakKingHealthMultiplier() -> Float {
    return 0.45;
  }

  public static func EquipmentGrantDelaySeconds() -> Float {
    return 0.35;
  }

  public static func DirectorTickSeconds() -> Float {
    return 0.5;
  }

  public static func SystemCollapseTeleportDelaySeconds() -> Float {
    return 2.6;
  }

  // ---------------------------------------------------------------------------
  // Reserved DialogChoiceHubs IDs (207801..207820)
  // ---------------------------------------------------------------------------

  public static func DialogHubLucyWait1() -> Int32 {
    return 207801;
  }

  public static func DialogHubIgnoreWait() -> Int32 {
    return 207802;
  }

  // ---------------------------------------------------------------------------
  // Standalone TweakDB Character Record IDs
  // ---------------------------------------------------------------------------

  public static func RecordWeakKing() -> TweakDBID {
    return t"Character.Edgerunners2078_WeakKing";
  }

  public static func RecordRebecca() -> TweakDBID {
    return t"Character.Edgerunners2078_Rebecca";
  }

  public static func RecordLucy() -> TweakDBID {
    return t"Character.Edgerunners2078_Lucy";
  }

  public static func RecordKiwi() -> TweakDBID {
    return t"Character.Edgerunners2078_Kiwi";
  }

  public static func RecordWarmupGruntMA() -> TweakDBID {
    return t"Character.Edgerunners2078_Warmup_Grunt_MA";
  }

  public static func RecordWarmupGruntWA() -> TweakDBID {
    return t"Character.Edgerunners2078_Warmup_Grunt_WA";
  }
}

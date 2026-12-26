module Edgerunners2078

public enum Edgerunners2078Stage {
  Idle = 0,
  Warmup1 = 1,
  Warmup2 = 2,
  LucyWait1 = 3,
  Step2PrepReady = 4,
  LucyWait2 = 5,
  KonpekiReady = 6,
  KonpekiLobby = 7,
  KonpekiPenthouse = 8,
  KonpekiEscape = 9,
  HeistCalledOffEnd = 10,
  NoTellReady = 11,
  NoTellMotel = 12,
  NoTellWait = 13,
  FinalMeetKiwi = 14,
  QuestComplete = 15
}

public enum Edgerunners2078CastRole {
  WeakKing = 0,
  Rebecca = 1,
  Lucy = 2,
  Kiwi = 3,
  WarmupEnemy = 4,
  Royce = 5,
  MaelstromGuard = 6,
  Meredith = 7,
  MilitechEscort = 8,
  Judy = 9,
  Yorinobu = 10,
  Hanako = 11,
  FlatheadProxy = 12,
  ArasakaGuard = 13,
  ArasakaElite = 14,
  Takemura = 15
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

  // Meredith Stout Convoy Meet (Northside POI-free lot)
  public static func MeredithConvoyPosition() -> Vector4 {
    let v: Vector4;
    v.X = -920.0;
    v.Y = 2180.0;
    v.Z = 53.0;
    v.W = 1.0;
    return v;
  }

  // Judy Alvarez Apartment (Kabuki vanilla safehouse POI)
  public static func JudyApartmentPosition() -> Vector4 {
    let v: Vector4;
    v.X = -895.13;
    v.Y = 1859.91;
    v.Z = 43.12;
    v.W = 1.0;
    return v;
  }

  // Konpeki Plaza Waterfront Courtyard Approach (open front courtyard, zero overpass occlusion)
  public static func KonpekiWaterfrontPosition() -> Vector4 {
    let v: Vector4;
    v.X = -2278.0;
    v.Y = 1696.0;
    v.Z = 18.4;
    v.W = 1.0;
    return v;
  }

  // Verified q005 Konpeki Plaza Anchors (Z=18..20 Lobby, Z=308.0 Penthouse)
  public static func KonpekiEntrancePosition() -> Vector4 {
    let v: Vector4;
    v.X = -2264.84;
    v.Y = 1703.43;
    v.Z = 18.64;
    v.W = 1.0;
    return v;
  }

  public static func KonpekiMetalDetectorPosition() -> Vector4 {
    let v: Vector4;
    v.X = -2249.72;
    v.Y = 1708.18;
    v.Z = 18.43;
    v.W = 1.0;
    return v;
  }

  public static func KonpekiLobbyLiftPosition() -> Vector4 {
    let v: Vector4;
    v.X = -2228.35;
    v.Y = 1769.23;
    v.Z = 20.00;
    v.W = 1.0;
    return v;
  }

  public static func KonpekiPenthouseLiftPosition() -> Vector4 {
    let v: Vector4;
    v.X = -2228.48;
    v.Y = 1768.08;
    v.Z = 308.00;
    v.W = 1.0;
    return v;
  }

  public static func KonpekiPenthouseSafePosition() -> Vector4 {
    let v: Vector4;
    v.X = -2202.11;
    v.Y = 1756.98;
    v.Z = 308.00;
    v.W = 1.0;
    return v;
  }

  public static func KonpekiPenthouseAlcovePosition() -> Vector4 {
    let v: Vector4;
    v.X = -2217.50;
    v.Y = 1756.50;
    v.Z = 307.75;
    v.W = 1.0;
    return v;
  }

  public static func KonpekiPenthouseMurderPosition() -> Vector4 {
    let v: Vector4;
    v.X = -2214.47;
    v.Y = 1757.85;
    v.Z = 307.61;
    v.W = 1.0;
    return v;
  }

  public static func KonpekiEscapeLobbyPosition() -> Vector4 {
    let v: Vector4;
    v.X = -2222.89;
    v.Y = 1727.86;
    v.Z = 20.00;
    v.W = 1.0;
    return v;
  }

  public static func KonpekiWaterfrontExitPosition() -> Vector4 {
    let v: Vector4;
    v.X = -2287.89;
    v.Y = 1690.35;
    v.Z = 18.34;
    v.W = 1.0;
    return v;
  }

  // Verified No-Tell Motel Room 204 (East Wing, Z=28.00) & Kiwi Final Meet Anchors
  public static func NoTellRoom204CenterPosition() -> Vector4 {
    let v: Vector4;
    v.X = -1129.58;
    v.Y = 1327.25;
    v.Z = 28.00;
    v.W = 1.0;
    return v;
  }

  public static func NoTellRoom204DoorPosition() -> Vector4 {
    let v: Vector4;
    v.X = -1126.69;
    v.Y = 1321.44;
    v.Z = 28.00;
    v.W = 1.0;
    return v;
  }

  public static func NoTellTakemuraBreachPosition() -> Vector4 {
    let v: Vector4;
    v.X = -1127.43;
    v.Y = 1321.99;
    v.Z = 27.99;
    v.W = 1.0;
    return v;
  }

  public static func NoTellRebeccaSpotPosition() -> Vector4 {
    let v: Vector4;
    v.X = -1126.59;
    v.Y = 1328.81;
    v.Z = 28.00;
    v.W = 1.0;
    return v;
  }

  public static func NoTellCorridorExitPosition() -> Vector4 {
    let v: Vector4;
    v.X = -1127.81;
    v.Y = 1320.02;
    v.Z = 27.73;
    v.W = 1.0;
    return v;
  }

  public static func NoTellDoorNodeRef() -> String {
    return "$/03_night_city/c_watson/kabuki/#loc_q005_notell_motel/loc_q005_notell_motel_gameplay_prefabTJS5RZQ/#loc_q005_notell_motel_devices/{q005_pr_notell_motel_room_door}_prefabHKCDKQI/#notell_motel_room_door";
  }

  public static func KiwiFinalMeetPosition() -> Vector4 {
    let v: Vector4;
    v.X = -1620.0;
    v.Y = 2960.0;
    v.Z = 7.5;
    v.W = 1.0;
    return v;
  }

  public static func NoTellSafeZoneBypassRadius() -> Float {
    return 18.0;
  }

  public static func NoTellWaitInsideMaxRadius() -> Float {
    return 9.5;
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

  public static func MeredithAmbushRadius() -> Float {
    return 18.0;
  }

  public static func MeredithEscapeRadius() -> Float {
    return 65.0;
  }

  public static func JudySafeZoneBypassRadius() -> Float {
    return 28.0;
  }

  public static func JudyRetreatDeaggroRadius() -> Float {
    return 18.0;
  }

  public static func KonpekiIgnorePushRadius() -> Float {
    return 28.0;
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

  public static func DialogHubAllFoods() -> Int32 {
    return 207803;
  }

  public static func DialogHubMeredith() -> Int32 {
    return 207804;
  }

  public static func DialogHubJudy() -> Int32 {
    return 207805;
  }

  public static func DialogHubLucyWait2() -> Int32 {
    return 207806;
  }

  public static func DialogHubIgnoreWait2() -> Int32 {
    return 207807;
  }

  public static func DialogHubStep2Routing() -> Int32 {
    return 207808;
  }

  public static func DialogHubKonpekiEnter() -> Int32 {
    return 207809;
  }

  public static func DialogHubKonpekiLobbyLift() -> Int32 {
    return 207810;
  }

  public static func DialogHubKonpekiPenthouse() -> Int32 {
    return 207811;
  }

  public static func DialogHubKonpekiEscapeLift() -> Int32 {
    return 207812;
  }

  public static func DialogHubKonpekiEscapeExit() -> Int32 {
    return 207813;
  }

  public static func DialogHubMotelRebecca() -> Int32 {
    return 207814;
  }

  public static func DialogHubMotelDoor() -> Int32 {
    return 207815;
  }

  public static func DialogHubKiwiFinal() -> Int32 {
    return 207816;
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

  public static func RecordRoyce() -> TweakDBID {
    return t"Character.Edgerunners2078_Royce";
  }

  public static func RecordMaelstromGruntMA() -> TweakDBID {
    return t"Character.Edgerunners2078_Maelstrom_Grunt_MA";
  }

  public static func RecordMaelstromGruntWA() -> TweakDBID {
    return t"Character.Edgerunners2078_Maelstrom_Grunt_WA";
  }

  public static func RecordMeredith() -> TweakDBID {
    return t"Character.Edgerunners2078_Meredith";
  }

  public static func RecordMilitechEscort() -> TweakDBID {
    return t"Character.Edgerunners2078_Militech_Escort";
  }

  public static func RecordJudy() -> TweakDBID {
    return t"Character.Edgerunners2078_Judy";
  }

  public static func RecordYorinobu() -> TweakDBID {
    return t"Character.Edgerunners2078_Yorinobu";
  }

  public static func RecordHanako() -> TweakDBID {
    return t"Character.Edgerunners2078_Hanako";
  }

  public static func RecordFlatheadProxy() -> TweakDBID {
    return t"Character.Edgerunners2078_FlatheadProxy";
  }

  public static func RecordArasakaGuard() -> TweakDBID {
    return t"Character.Edgerunners2078_Arasaka_Guard";
  }

  public static func RecordArasakaElite() -> TweakDBID {
    return t"Character.Edgerunners2078_Arasaka_Elite";
  }

  public static func RecordTakemura() -> TweakDBID {
    return t"Character.Edgerunners2078_Takemura";
  }
}

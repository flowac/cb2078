module Edgerunners2078

public class Edgerunners2078SubtitleHideCallback extends DelayCallback {
  public let feedbackSys: wref<Edgerunners2078FeedbackSystem>;
  public let gen: Int32;

  public static func Create(sys: ref<Edgerunners2078FeedbackSystem>, generation: Int32) -> ref<Edgerunners2078SubtitleHideCallback> {
    let cb: ref<Edgerunners2078SubtitleHideCallback> = new Edgerunners2078SubtitleHideCallback();
    cb.feedbackSys = sys;
    cb.gen = generation;
    return cb;
  }

  public func Call() -> Void {
    let sys: ref<Edgerunners2078FeedbackSystem> = this.feedbackSys;
    if IsDefined(sys) {
      sys.OnSubtitleHideTimeout(this.gen);
    }
  }
}

public class Edgerunners2078KnockoutWakeCallback extends DelayCallback {
  public let feedbackSys: wref<Edgerunners2078FeedbackSystem>;
  public let gen: Int32;

  public static func Create(sys: ref<Edgerunners2078FeedbackSystem>, generation: Int32) -> ref<Edgerunners2078KnockoutWakeCallback> {
    let cb: ref<Edgerunners2078KnockoutWakeCallback> = new Edgerunners2078KnockoutWakeCallback();
    cb.feedbackSys = sys;
    cb.gen = generation;
    return cb;
  }

  public func Call() -> Void {
    let sys: ref<Edgerunners2078FeedbackSystem> = this.feedbackSys;
    if IsDefined(sys) {
      sys.FinishSystemCollapseAtVikClinic(this.gen);
    }
  }
}

public struct Edgerunners2078VoiceMeta {
  public let locKey: CName;
  public let soundEvent: CName;
  public let rawDuration: Float;
  public let speaker: String;
}

public class Edgerunners2078FeedbackSystem extends ScriptableSystem {
  private let m_hudRoot: wref<inkCompoundWidget>;
  private let m_hudRootHops: Int32;
  private let m_subtitleRoot: wref<inkCompoundWidget>;
  private let m_subtitleGen: Int32;
  private let m_subtitleDelayID: DelayID;
  private let m_knockoutGen: Int32;
  private let m_knockoutDelayID: DelayID;
  private let m_suppressLethalKillForTest: Bool;
  private let m_lastVoiceEvent: CName;
  private let m_lastVoiceClip: String;
  private let m_lastVoiceText: String;
  private let m_lastVoiceCount: Int32;

  public static func GetInstance(gi: GameInstance) -> ref<Edgerunners2078FeedbackSystem> {
    let sc: ref<ScriptableSystemsContainer> = GameInstance.GetScriptableSystemsContainer(gi);
    if !IsDefined(sc) {
      return null;
    }
    return sc.Get(n"Edgerunners2078.Edgerunners2078FeedbackSystem") as Edgerunners2078FeedbackSystem;
  }

  public func OnAttach() -> Void {
    this.m_subtitleDelayID = GetInvalidDelayID();
    this.m_knockoutDelayID = GetInvalidDelayID();
    this.m_suppressLethalKillForTest = false;
    this.m_lastVoiceEvent = n"None";
    this.m_lastVoiceClip = "";
    this.m_lastVoiceText = "";
    this.m_lastVoiceCount = 0;
  }

  public func OnRestored(saveVersion: Int32, gameVersion: Int32) -> Void {
    this.m_suppressLethalKillForTest = false;
    this.StopActiveVoiceLine();
    this.SanitizePlayerRestrictionsOnLoad();
  }

  public func OnDetach() -> Void {
    let ds: ref<DelaySystem> = GameInstance.GetDelaySystem(this.GetGameInstance());
    if IsDefined(ds) {
      if this.m_subtitleDelayID != GetInvalidDelayID() {
        ds.CancelDelay(this.m_subtitleDelayID);
        this.m_subtitleDelayID = GetInvalidDelayID();
      }
      if this.m_knockoutDelayID != GetInvalidDelayID() {
        ds.CancelDelay(this.m_knockoutDelayID);
        this.m_knockoutDelayID = GetInvalidDelayID();
      }
    }
    this.m_subtitleGen += 1;
    this.m_knockoutGen += 1;
    this.m_subtitleRoot = null;
    this.m_hudRoot = null;
    this.m_hudRootHops = 0;
    this.m_lastVoiceEvent = n"None";
  }

  private func GetLocalPlayer() -> ref<GameObject> {
    let ps: ref<PlayerSystem> = GameInstance.GetPlayerSystem(this.GetGameInstance());
    if !IsDefined(ps) {
      return null;
    }
    return ps.GetLocalPlayerControlledGameObject();
  }

  // ---------------------------------------------------------------------------
  // Full-Screen HUD Root Registration (never overwrite valid root with hops==0)
  // ---------------------------------------------------------------------------

  public const func HasValidHudRoot() -> Bool {
    return IsDefined(this.m_hudRoot) && this.m_hudRootHops > 0;
  }

  public func RegisterHudRoot(candidate: wref<inkCompoundWidget>) -> Void {
    let current: ref<inkCompoundWidget> = candidate;
    if !IsDefined(current) {
      return;
    }
    let hops: Int32 = 0;
    while hops < 16 {
      let parent: ref<inkCompoundWidget> = current.GetParentWidget() as inkCompoundWidget;
      if !IsDefined(parent) {
        break;
      }
      current = parent;
      hops += 1;
    }
    let existing: ref<inkCompoundWidget> = this.m_hudRoot;
    if IsDefined(existing) && this.m_hudRootHops > 0 && hops <= this.m_hudRootHops {
      return;
    }
    this.m_hudRoot = current;
    this.m_hudRootHops = hops;
  }

  // ---------------------------------------------------------------------------
  // Localization Helper (resolves n"Edgerunners2078_*" via ArchiveXL)
  // ---------------------------------------------------------------------------

  public func ResolveLoc(key: CName, fallbackText: String) -> String {
    let resolved: String = GetLocalizedTextByKey(key);
    if Equals(resolved, "") || Equals(resolved, NameToString(key)) {
      return fallbackText;
    }
    return resolved;
  }

  // ---------------------------------------------------------------------------
  // Generation-Guarded Bottom-Center Subtitle Renderer
  // ---------------------------------------------------------------------------

  private func ShowSubtitleText(speaker: String, line: String, opt duration: Float) -> Void {
    this.ClearSubtitle();
    let hudRoot: ref<inkCompoundWidget> = this.m_hudRoot;
    if !IsDefined(hudRoot) || Equals(line, "") {
      return;
    }

    this.m_subtitleGen += 1;
    let gen: Int32 = this.m_subtitleGen;

    let root: ref<inkCanvas> = new inkCanvas();
    root.SetName(n"Edgerunners2078SubtitleRoot");
    root.SetAnchor(inkEAnchor.BottomCenter);
    let anchorPt: Vector2;
    anchorPt.X = 0.5;
    anchorPt.Y = 1.0;
    root.SetAnchorPoint(anchorPt);
    let rootMargin: inkMargin;
    rootMargin.bottom = 220.0;
    root.SetMargin(rootMargin);
    root.SetFitToContent(true);
    root.SetInteractive(false);

    let bg: ref<inkRectangle> = new inkRectangle();
    bg.SetAnchor(inkEAnchor.Fill);
    let bgCol: HDRColor;
    bgCol.Red = 0.02;
    bgCol.Green = 0.03;
    bgCol.Blue = 0.04;
    bgCol.Alpha = 0.78;
    bg.SetTintColor(bgCol);
    bg.SetInteractive(false);
    bg.Reparent(root);

    let row: ref<inkHorizontalPanel> = new inkHorizontalPanel();
    row.SetAnchor(inkEAnchor.Centered);
    let rowAnchor: Vector2;
    rowAnchor.X = 0.5;
    rowAnchor.Y = 0.5;
    row.SetAnchorPoint(rowAnchor);
    let rowPad: inkMargin;
    rowPad.left = 26.0;
    rowPad.top = 12.0;
    rowPad.right = 26.0;
    rowPad.bottom = 12.0;
    row.SetMargin(rowPad);
    row.SetFitToContent(true);
    row.SetInteractive(false);
    row.Reparent(root);

    if !Equals(speaker, "") {
      let spkText: ref<inkText> = new inkText();
      spkText.SetFontFamily("base\\gameplay\\gui\\fonts\\blender\\blender.inkfontfamily");
      spkText.SetFontStyle(n"Bold");
      spkText.SetFontSize(34);
      let spkCol: HDRColor;
      spkCol.Red = 0.36;
      spkCol.Green = 0.92;
      spkCol.Blue = 0.98;
      spkCol.Alpha = 1.0;
      spkText.SetTintColor(spkCol);
      spkText.SetText(s"\(speaker): ");
      spkText.SetInteractive(false);
      spkText.Reparent(row);
    }

    let lineText: ref<inkText> = new inkText();
    lineText.SetFontFamily("base\\gameplay\\gui\\fonts\\blender\\blender.inkfontfamily");
    lineText.SetFontStyle(n"Medium");
    lineText.SetFontSize(34);
    let lineCol: HDRColor;
    lineCol.Red = 0.96;
    lineCol.Green = 0.96;
    lineCol.Blue = 0.92;
    lineCol.Alpha = 1.0;
    lineText.SetTintColor(lineCol);
    lineText.SetText(line);
    lineText.SetWrapping(true, 1100.0);
    lineText.SetInteractive(false);
    lineText.Reparent(row);

    hudRoot.AddChildWidget(root);
    root.SetVisible(true);
    root.SetOpacity(1.0);
    this.m_subtitleRoot = root;

    let dur: Float = duration > 0.0 ? duration : 4.5;
    let ds: ref<DelaySystem> = GameInstance.GetDelaySystem(this.GetGameInstance());
    if IsDefined(ds) {
      if this.m_subtitleDelayID != GetInvalidDelayID() {
        ds.CancelDelay(this.m_subtitleDelayID);
      }
      this.m_subtitleDelayID = ds.DelayCallback(
        Edgerunners2078SubtitleHideCallback.Create(this, gen),
        dur,
        false
      );
    }
  }

  public func OnSubtitleHideTimeout(gen: Int32) -> Void {
    if gen != this.m_subtitleGen {
      return;
    }
    this.m_subtitleDelayID = GetInvalidDelayID();
    this.ClearSubtitle();
  }

  public func ClearSubtitle() -> Void {
    let sub: ref<inkCompoundWidget> = this.m_subtitleRoot;
    let hud: ref<inkCompoundWidget> = this.m_hudRoot;
    if IsDefined(sub) {
      sub.SetVisible(false);
      sub.SetOpacity(0.0);
      let actualParent: ref<inkCompoundWidget> = sub.GetParentWidget() as inkCompoundWidget;
      if IsDefined(actualParent) {
        actualParent.RemoveChild(sub);
      } else if IsDefined(hud) {
        hud.RemoveChild(sub);
      }
    }
    if IsDefined(hud) {
      hud.RemoveChildByName(n"Edgerunners2078SubtitleRoot");
    }
    this.m_subtitleRoot = null;
  }

  // ---------------------------------------------------------------------------
  // Pure-Wwise Voice Playback & Subtitle Parity (sfx_container.bnk, vo bus)
  // ---------------------------------------------------------------------------

  public func StopActiveVoiceLine() -> Void {
    if IsNameValid(this.m_lastVoiceEvent) && NotEquals(this.m_lastVoiceEvent, n"None") {
      let gi: GameInstance = this.GetGameInstance();
      if GameInstance.IsValid(gi) {
        let audioSys: ref<AudioSystem> = GameInstance.GetAudioSystem(gi);
        if IsDefined(audioSys) {
          audioSys.Stop(this.m_lastVoiceEvent);
        }
      }
      this.m_lastVoiceEvent = n"None";
    }
  }

  private static func MakeVoiceMeta(locKey: CName, soundEvent: CName, rawDuration: Float, speaker: String) -> Edgerunners2078VoiceMeta {
    let m: Edgerunners2078VoiceMeta;
    m.locKey = locKey;
    m.soundEvent = soundEvent;
    m.rawDuration = rawDuration;
    m.speaker = speaker;
    return m;
  }

  private func ResolveVoiceMeta(clipId: String) -> Edgerunners2078VoiceMeta {
    if Equals(clipId, "rebecca_001") { return Edgerunners2078FeedbackSystem.MakeVoiceMeta(n"Edgerunners2078_VO_rebecca_001", n"vo_test_ui_01", 4.90, "Rebecca"); }
    if Equals(clipId, "rebecca_002") { return Edgerunners2078FeedbackSystem.MakeVoiceMeta(n"Edgerunners2078_VO_rebecca_002", n"vo_test_ui_02", 4.68, "Rebecca"); }
    if Equals(clipId, "rebecca_003") { return Edgerunners2078FeedbackSystem.MakeVoiceMeta(n"Edgerunners2078_VO_rebecca_003", n"vo_test_ui_03", 4.94, "Rebecca"); }
    if Equals(clipId, "rebecca_004") { return Edgerunners2078FeedbackSystem.MakeVoiceMeta(n"Edgerunners2078_VO_rebecca_004", n"vo_test_ui_04", 3.90, "Rebecca"); }
    if Equals(clipId, "rebecca_005") { return Edgerunners2078FeedbackSystem.MakeVoiceMeta(n"Edgerunners2078_VO_rebecca_005", n"vo_test_ui_05", 4.00, "Rebecca"); }
    if Equals(clipId, "rebecca_006") { return Edgerunners2078FeedbackSystem.MakeVoiceMeta(n"Edgerunners2078_VO_rebecca_006", n"vo_test_ui_06", 6.16, "Rebecca"); }
    if Equals(clipId, "rebecca_007") { return Edgerunners2078FeedbackSystem.MakeVoiceMeta(n"Edgerunners2078_VO_rebecca_007", n"vo_test_ui_07", 5.34, "Rebecca"); }
    if Equals(clipId, "rebecca_008") { return Edgerunners2078FeedbackSystem.MakeVoiceMeta(n"Edgerunners2078_VO_rebecca_008", n"vo_test_ui_08", 3.40, "Rebecca"); }
    if Equals(clipId, "rebecca_009") { return Edgerunners2078FeedbackSystem.MakeVoiceMeta(n"Edgerunners2078_VO_rebecca_009", n"vo_test_ui_09", 6.17, "Rebecca"); }
    if Equals(clipId, "rebecca_010") { return Edgerunners2078FeedbackSystem.MakeVoiceMeta(n"Edgerunners2078_VO_rebecca_010", n"vo_test_ui_10", 5.37, "Rebecca"); }
    if Equals(clipId, "rebecca_011") { return Edgerunners2078FeedbackSystem.MakeVoiceMeta(n"Edgerunners2078_VO_rebecca_011", n"vo_test_ui_11", 3.92, "Rebecca"); }
    if Equals(clipId, "rebecca_012") { return Edgerunners2078FeedbackSystem.MakeVoiceMeta(n"Edgerunners2078_VO_rebecca_012", n"vo_test_ui_12", 6.78, "Rebecca"); }
    if Equals(clipId, "rebecca_013") { return Edgerunners2078FeedbackSystem.MakeVoiceMeta(n"Edgerunners2078_VO_rebecca_013", n"vo_test_ui_13", 6.21, "Rebecca"); }
    if Equals(clipId, "rebecca_014") { return Edgerunners2078FeedbackSystem.MakeVoiceMeta(n"Edgerunners2078_VO_rebecca_014", n"vo_test_ui_14", 7.16, "Rebecca"); }
    if Equals(clipId, "rebecca_015") { return Edgerunners2078FeedbackSystem.MakeVoiceMeta(n"Edgerunners2078_VO_rebecca_015", n"w_test_aim_enter", 6.97, "Rebecca"); }
    if Equals(clipId, "lucy_001") { return Edgerunners2078FeedbackSystem.MakeVoiceMeta(n"Edgerunners2078_VO_lucy_001", n"w_test_aim_exit", 4.30, "Lucy"); }
    if Equals(clipId, "lucy_002") { return Edgerunners2078FeedbackSystem.MakeVoiceMeta(n"Edgerunners2078_VO_lucy_002", n"w_test_auto_fire_start", 3.78, "Lucy"); }
    if Equals(clipId, "lucy_003") { return Edgerunners2078FeedbackSystem.MakeVoiceMeta(n"Edgerunners2078_VO_lucy_003", n"w_test_auto_fire_stop", 3.10, "Lucy"); }
    if Equals(clipId, "lucy_004") { return Edgerunners2078FeedbackSystem.MakeVoiceMeta(n"Edgerunners2078_VO_lucy_004", n"w_test_charge_ready", 6.67, "Lucy"); }
    if Equals(clipId, "lucy_005") { return Edgerunners2078FeedbackSystem.MakeVoiceMeta(n"Edgerunners2078_VO_lucy_005", n"w_test_charge_start", 3.69, "Lucy"); }
    if Equals(clipId, "lucy_006") { return Edgerunners2078FeedbackSystem.MakeVoiceMeta(n"Edgerunners2078_VO_lucy_006", n"w_test_discharge", 3.67, "Lucy"); }
    if Equals(clipId, "kiwi_001") { return Edgerunners2078FeedbackSystem.MakeVoiceMeta(n"Edgerunners2078_VO_kiwi_001", n"w_test_dry_fire", 7.90, "Kiwi"); }
    if Equals(clipId, "kiwi_002") { return Edgerunners2078FeedbackSystem.MakeVoiceMeta(n"Edgerunners2078_VO_kiwi_002", n"w_test_equip", 6.00, "Kiwi"); }
    if Equals(clipId, "king_001") { return Edgerunners2078FeedbackSystem.MakeVoiceMeta(n"Edgerunners2078_VO_king_001", n"w_test_fire", 5.60, "King"); }
    if Equals(clipId, "king_002") { return Edgerunners2078FeedbackSystem.MakeVoiceMeta(n"Edgerunners2078_VO_king_002", n"w_test_first_equip", 4.42, "King"); }
    if Equals(clipId, "netrunner_001") { return Edgerunners2078FeedbackSystem.MakeVoiceMeta(n"Edgerunners2078_VO_netrunner_001", n"w_test_hit", 5.03, "Netrunner"); }
    if Equals(clipId, "viktor_001") { return Edgerunners2078FeedbackSystem.MakeVoiceMeta(n"Edgerunners2078_VO_viktor_001", n"w_test_init_event", 5.26, "Viktor"); }
    if Equals(clipId, "royce_001") { return Edgerunners2078FeedbackSystem.MakeVoiceMeta(n"Edgerunners2078_VO_royce_001", n"w_test_overcharge", 5.63, "Royce"); }
    if Equals(clipId, "meredith_001") { return Edgerunners2078FeedbackSystem.MakeVoiceMeta(n"Edgerunners2078_VO_meredith_001", n"w_test_pre_fire", 4.44, "Meredith Stout"); }
    if Equals(clipId, "judy_001") { return Edgerunners2078FeedbackSystem.MakeVoiceMeta(n"Edgerunners2078_VO_judy_001", n"w_test_shutdown", 4.59, "Judy"); }
    if Equals(clipId, "judy_002") { return Edgerunners2078FeedbackSystem.MakeVoiceMeta(n"Edgerunners2078_VO_judy_002", n"w_test_unequip_start", 2.24, "Judy"); }
    if Equals(clipId, "judy_003") { return Edgerunners2078FeedbackSystem.MakeVoiceMeta(n"Edgerunners2078_VO_judy_003", n"w_test_unequipped", 2.90, "Judy"); }
    if Equals(clipId, "judy_004") { return Edgerunners2078FeedbackSystem.MakeVoiceMeta(n"Edgerunners2078_VO_judy_004", n"test_beep_01", 1.88, "Judy"); }
    if Equals(clipId, "yorinobu_001") { return Edgerunners2078FeedbackSystem.MakeVoiceMeta(n"Edgerunners2078_VO_yorinobu_001", n"test_beep_02", 6.18, "Yorinobu"); }
    if Equals(clipId, "hanako_001") { return Edgerunners2078FeedbackSystem.MakeVoiceMeta(n"Edgerunners2078_VO_hanako_001", n"test_beep_03", 2.89, "Hanako"); }
    if Equals(clipId, "takemura_001") { return Edgerunners2078FeedbackSystem.MakeVoiceMeta(n"Edgerunners2078_VO_takemura_001", n"test_env_sheep", 4.85, "Takemura"); }
    if Equals(clipId, "takemura_002") { return Edgerunners2078FeedbackSystem.MakeVoiceMeta(n"Edgerunners2078_VO_takemura_002", n"test_env_vo", 3.26, "Takemura"); }
    if Equals(clipId, "v_f_001") { return Edgerunners2078FeedbackSystem.MakeVoiceMeta(n"Edgerunners2078_VO_v_f_001", n"test_foliage_loop", 1.88, "V"); }
    if Equals(clipId, "v_m_001") { return Edgerunners2078FeedbackSystem.MakeVoiceMeta(n"Edgerunners2078_VO_v_m_001", n"test_grouping_loop_01", 1.90, "V"); }
    if Equals(clipId, "v_f_002") { return Edgerunners2078FeedbackSystem.MakeVoiceMeta(n"Edgerunners2078_VO_v_f_002", n"test_occlusion_debug_loop_Play", 2.27, "V"); }
    if Equals(clipId, "v_m_002") { return Edgerunners2078FeedbackSystem.MakeVoiceMeta(n"Edgerunners2078_VO_v_m_002", n"test_palmtree", 2.24, "V"); }
    if Equals(clipId, "v_f_003") { return Edgerunners2078FeedbackSystem.MakeVoiceMeta(n"Edgerunners2078_VO_v_f_003", n"test_sound_3d_loop_start", 6.61, "V"); }
    if Equals(clipId, "v_m_003") { return Edgerunners2078FeedbackSystem.MakeVoiceMeta(n"Edgerunners2078_VO_v_m_003", n"test_sound_3d_quad_1_loop_start", 6.58, "V"); }
    return Edgerunners2078FeedbackSystem.MakeVoiceMeta(n"None", n"None", 0.0, "");
  }

  public func PlayVoiceLine(speaker: String, clipId: String, fallbackLocKey: CName, fallbackLine: String, opt fallbackDuration: Float) -> Void {
    this.StopActiveVoiceLine();
    let meta: Edgerunners2078VoiceMeta = this.ResolveVoiceMeta(clipId);
    let voKey: CName = meta.locKey;
    let soundEvent: CName = meta.soundEvent;
    let dur: Float = fallbackDuration > 0.0 ? fallbackDuration : 4.5;
    if meta.rawDuration > 0.0 {
      let padded: Float = meta.rawDuration + 0.5;
      dur = padded >= 2.5 ? padded : 2.5;
    }

    let line: String = "";
    if IsNameValid(voKey) && NotEquals(voKey, n"None") {
      let voResolved: String = GetLocalizedTextByKey(voKey);
      if !Equals(voResolved, "") && !Equals(voResolved, NameToString(voKey)) {
        line = voResolved;
      }
    }
    if Equals(line, "") {
      line = this.ResolveLoc(fallbackLocKey, fallbackLine);
    }

    this.ShowSubtitleText(speaker, line, dur);

    let gi: GameInstance = this.GetGameInstance();
    if GameInstance.IsValid(gi) && IsNameValid(soundEvent) && NotEquals(soundEvent, n"None") {
      let audioSys: ref<AudioSystem> = GameInstance.GetAudioSystem(gi);
      if IsDefined(audioSys) {
        audioSys.Play(soundEvent);
      }
    }

    this.m_lastVoiceEvent = soundEvent;
    this.m_lastVoiceClip = clipId;
    this.m_lastVoiceText = line;
    this.m_lastVoiceCount += 1;
  }

  public func PlayVVoiceLine(clipBase: String, fallbackLocKey: CName, fallbackLine: String, opt fallbackDuration: Float) -> Void {
    let player: ref<GameObject> = this.GetLocalPlayer();
    let puppet: ref<PlayerPuppet> = player as PlayerPuppet;
    let isFemale: Bool = IsDefined(puppet) && Equals(puppet.GetResolvedGenderName(), n"Female");
    let suffix: String = clipBase;
    if StrBeginsWith(clipBase, "v_") {
      suffix = StrAfterFirst(clipBase, "v_");
    }
    let resolvedClip: String = isFemale ? s"v_f_\(suffix)" : s"v_m_\(suffix)";
    this.PlayVoiceLine("V", resolvedClip, fallbackLocKey, fallbackLine, fallbackDuration);
  }

  public const func GetLastPlayedVoiceClip() -> String {
    return this.m_lastVoiceClip;
  }

  public const func GetLastPlayedVoiceEvent() -> String {
    if IsNameValid(this.m_lastVoiceEvent) && NotEquals(this.m_lastVoiceEvent, n"None") {
      return NameToString(this.m_lastVoiceEvent);
    }
    return "";
  }

  public const func GetLastPlayedVoiceCount() -> Int32 {
    return this.m_lastVoiceCount;
  }

  public const func GetLoadedVoicePackId() -> String {
    let resolved: String = GetLocalizedTextByKey(n"Edgerunners2078_VO_pack_id");
    if Equals(resolved, "") || Equals(resolved, "Edgerunners2078_VO_pack_id") {
      return "";
    }
    return resolved;
  }

  public const func GetLastPlayedVoiceText() -> String {
    return this.m_lastVoiceText;
  }

  public func DebugPlayVoiceClip(clipId: String) -> Bool {
    if Equals(clipId, "v_001") {
      this.PlayVVoiceLine("v_001", n"Edgerunners2078_Journal_Reply_LucyWait", "Fine. I'll wait 30 minutes.", 4.0);
      return true;
    }
    if Equals(clipId, "v_002") {
      this.PlayVVoiceLine("v_002", n"Edgerunners2078_Journal_Reply_LucyWait2_Wait", "Fine. I'll wait here 30 minutes.", 4.0);
      return true;
    }
    if Equals(clipId, "v_003") {
      this.PlayVVoiceLine("v_003", n"Edgerunners2078_Sub_Motel_WaitStart", "Takemura's down. Lay low in Room 204 for 30 minutes -- Lucy's watching the corridor cameras.", 5.0);
      return true;
    }
    let meta: Edgerunners2078VoiceMeta = this.ResolveVoiceMeta(clipId);
    if !IsNameValid(meta.soundEvent) || Equals(meta.soundEvent, n"None") {
      return false;
    }
    this.PlayVoiceLine(meta.speaker, clipId, n"None", "", 4.5);
    return true;
  }

  // ---------------------------------------------------------------------------
  // Native Warning Banners (SimpleScreenMessage struct, zero new)
  // ---------------------------------------------------------------------------

  public func ShowWarningBanner(locKey: CName, fallbackText: String, duration: Float, msgType: SimpleMessageType, isInstant: Bool) -> Void {
    let bbSys: ref<BlackboardSystem> = GameInstance.GetBlackboardSystem(this.GetGameInstance());
    if !IsDefined(bbSys) {
      return;
    }
    let bb: ref<IBlackboard> = bbSys.Get(GetAllBlackboardDefs().UI_Notifications);
    if !IsDefined(bb) {
      return;
    }
    let msg: SimpleScreenMessage;
    msg.isShown = true;
    msg.duration = duration;
    msg.message = this.ResolveLoc(locKey, fallbackText);
    msg.isInstant = isInstant;
    msg.type = msgType;
    bb.SetVariant(GetAllBlackboardDefs().UI_Notifications.WarningMessage, ToVariant(msg), true);
  }

  // ---------------------------------------------------------------------------
  // Native ArchiveXL Journal & SMS Delivery
  // ---------------------------------------------------------------------------

  public func ActivateQuestObjective(objectiveId: String, pinId: String, trackObjective: Bool) -> Void {
    let jm: ref<JournalManager> = GameInstance.GetJournalManager(this.GetGameInstance());
    if !IsDefined(jm) {
      return;
    }
    jm.ChangeEntryState("quests/side_quest/edgerunners_2078", "gameJournalQuest", gameJournalEntryState.Active, JournalNotifyOption.DoNotNotify);
    jm.ChangeEntryState("quests/side_quest/edgerunners_2078/description", "gameJournalQuestDescription", gameJournalEntryState.Active, JournalNotifyOption.DoNotNotify);
    jm.ChangeEntryState("quests/side_quest/edgerunners_2078/phase_step1", "gameJournalQuestPhase", gameJournalEntryState.Active, JournalNotifyOption.DoNotNotify);

    let objPath: String = s"quests/side_quest/edgerunners_2078/phase_step1/\(objectiveId)";
    jm.ChangeEntryState(objPath, "gameJournalQuestObjective", gameJournalEntryState.Active, JournalNotifyOption.Notify);
    if !Equals(pinId, "") {
      let pinPath: String = s"\(objPath)/\(pinId)";
      jm.ChangeEntryState(pinPath, "gameJournalQuestMultiMapPin", gameJournalEntryState.Active, JournalNotifyOption.DoNotNotify);
    }
    if trackObjective {
      let tracked: wref<JournalEntry> = jm.GetTrackedEntry();
      let canTrack: Bool = !IsDefined(tracked);
      if !canTrack {
        let cur: wref<JournalEntry> = tracked;
        let hops: Int32 = 0;
        while IsDefined(cur) && hops < 6 {
          if Equals(cur.GetId(), "edgerunners_2078") {
            canTrack = true;
            break;
          }
          cur = jm.GetParentEntry(cur);
          hops += 1;
        }
      }
      if canTrack {
        let entry: wref<JournalEntry> = jm.GetEntryByString(objPath, "gameJournalQuestObjective");
        if IsDefined(entry) {
          jm.TrackEntry(entry);
        }
      }
    }
  }

  public func CompleteQuestObjective(objectiveId: String, pinId: String) -> Void {
    let jm: ref<JournalManager> = GameInstance.GetJournalManager(this.GetGameInstance());
    if !IsDefined(jm) {
      return;
    }
    let objPath: String = s"quests/side_quest/edgerunners_2078/phase_step1/\(objectiveId)";
    if !Equals(pinId, "") {
      let pinPath: String = s"\(objPath)/\(pinId)";
      jm.ChangeEntryState(pinPath, "gameJournalQuestMultiMapPin", gameJournalEntryState.Succeeded, JournalNotifyOption.DoNotNotify);
    }
    jm.ChangeEntryState(objPath, "gameJournalQuestObjective", gameJournalEntryState.Succeeded, JournalNotifyOption.DoNotNotify);
  }

  public func CompleteQuestLine() -> Void {
    let jm: ref<JournalManager> = GameInstance.GetJournalManager(this.GetGameInstance());
    if !IsDefined(jm) {
      return;
    }
    jm.ChangeEntryState("quests/side_quest/edgerunners_2078/phase_step1", "gameJournalQuestPhase", gameJournalEntryState.Succeeded, JournalNotifyOption.DoNotNotify);
    jm.ChangeEntryState("quests/side_quest/edgerunners_2078", "gameJournalQuest", gameJournalEntryState.Succeeded, JournalNotifyOption.Notify);
  }

  public func SendLucySmsWithChoiceGroup(messageId: String, choiceGroupId: String, choice0Id: String, choice1Id: String) -> Void {
    this.SendContactSms("edgerunners2078_lucy", "conv_lucy_step1", messageId);
    if !Equals(choiceGroupId, "") {
      let jm: ref<JournalManager> = GameInstance.GetJournalManager(this.GetGameInstance());
      if IsDefined(jm) {
        let groupPath: String = s"contacts/edgerunners2078_lucy/conv_lucy_step1/\(choiceGroupId)";
        jm.ChangeEntryState(groupPath, "gameJournalPhoneChoiceGroup", gameJournalEntryState.Active, JournalNotifyOption.DoNotNotify);
        jm.ChangeEntryState(s"\(groupPath)/\(choice0Id)", "gameJournalPhoneChoiceEntry", gameJournalEntryState.Active, JournalNotifyOption.DoNotNotify);
        jm.ChangeEntryState(s"\(groupPath)/\(choice1Id)", "gameJournalPhoneChoiceEntry", gameJournalEntryState.Active, JournalNotifyOption.DoNotNotify);
      }
    }
  }

  public func SendLucySms(messageId: String, enableChoices: Bool) -> Void {
    if enableChoices {
      this.SendLucySmsWithChoiceGroup(messageId, "ch_lucy_wait1", "choice_lucy_wait", "choice_lucy_ignore");
    } else {
      this.SendLucySmsWithChoiceGroup(messageId, "", "", "");
    }
  }

  public func SendContactSms(contactId: String, convId: String, msgId: String) -> Void {
    let jm: ref<JournalManager> = GameInstance.GetJournalManager(this.GetGameInstance());
    if !IsDefined(jm) {
      return;
    }
    let contactPath: String = s"contacts/\(contactId)";
    let convPath: String = s"\(contactPath)/\(convId)";
    jm.ChangeEntryState(contactPath, "gameJournalContact", gameJournalEntryState.Active, JournalNotifyOption.DoNotNotify);
    jm.ChangeEntryState(convPath, "gameJournalPhoneConversation", gameJournalEntryState.Active, JournalNotifyOption.DoNotNotify);
    jm.ChangeEntryState(s"\(convPath)/\(msgId)", "gameJournalPhoneMessage", gameJournalEntryState.Active, JournalNotifyOption.Notify);
    let player: ref<GameObject> = this.GetLocalPlayer();
    if IsDefined(player) {
      GameObject.PlaySoundEvent(player, n"ui_phone_sms");
    }
  }

  // ---------------------------------------------------------------------------
  // System Collapse -> Vik's Clinic Knockout Sequence (Reload-Safe)
  // ---------------------------------------------------------------------------

  public func StartSystemCollapseKnockoutEffects() -> Void {
    let gi: GameInstance = this.GetGameInstance();
    let player: ref<GameObject> = this.GetLocalPlayer();
    let ses: ref<StatusEffectSystem> = GameInstance.GetStatusEffectSystem(gi);
    let stateSys: ref<Edgerunners2078StateSystem> = Edgerunners2078StateSystem.GetInstance(gi);
    if !IsDefined(player) || !IsDefined(ses) {
      return;
    }
    if IsDefined(stateSys) {
      stateSys.SetKnockoutPending(true);
    }

    let pid: EntityID = player.GetEntityID();
    ses.ApplyStatusEffect(pid, t"BaseStatusEffect.JohnnySicknessHeavy");
    ses.ApplyStatusEffect(pid, t"GameplayRestriction.NoWeapons");
    ses.ApplyStatusEffect(pid, t"GameplayRestriction.NoMovement");
    GameObjectEffectHelper.StartEffectEvent(player, n"hacking_glitch_heavy");
    this.ShowWarningBanner(n"Edgerunners2078_Banner_SystemCollapse", "SYSTEM COLLAPSE - NEURAL SHUTDOWN", 2.5, SimpleMessageType.Negative, true);

    this.m_knockoutGen += 1;
    let gen: Int32 = this.m_knockoutGen;
    let ds: ref<DelaySystem> = GameInstance.GetDelaySystem(gi);
    if IsDefined(ds) {
      if this.m_knockoutDelayID != GetInvalidDelayID() {
        ds.CancelDelay(this.m_knockoutDelayID);
      }
      this.m_knockoutDelayID = ds.DelayCallback(
        Edgerunners2078KnockoutWakeCallback.Create(this, gen),
        Edgerunners2078Config.SystemCollapseTeleportDelaySeconds(),
        false
      );
    }
  }

  public func FinishSystemCollapseAtVikClinic(gen: Int32) -> Void {
    if gen != this.m_knockoutGen {
      return;
    }
    this.m_knockoutDelayID = GetInvalidDelayID();
    let gi: GameInstance = this.GetGameInstance();
    let castSys: ref<Edgerunners2078CastSystem> = Edgerunners2078CastSystem.GetInstance(gi);
    if IsDefined(castSys) {
      let vikPos: Vector4 = Edgerunners2078Config.VikClinicWakeupPosition();
      castSys.TeleportToIndoorSafe(vikPos.X, vikPos.Y, vikPos.Z, Edgerunners2078Config.VikClinicWakeupYaw());
    }
    this.ClearSystemCollapseKnockoutEffects();
    this.SendLucySms("msg_lucy_called_off_vik", false);
    let qs: ref<QuestsSystem> = GameInstance.GetQuestsSystem(gi);
    if !IsDefined(qs) || qs.GetFact(n"edgerunners_viktor_dead") == 0 {
      this.PlayVoiceLine("Viktor", "viktor_001", n"Edgerunners2078_Sub_VikWakeup", "Easy there, V... Lucy had you dropped off with a fried neural port. Heist's off.", 5.5);
    }
    this.ShowWarningBanner(n"Edgerunners2078_Banner_HeistCalledOff", "KONPEKI 2.0 CALLED OFF", 4.0, SimpleMessageType.Neutral, true);
  }

  public func ClearSystemCollapseKnockoutEffects() -> Void {
    let gi: GameInstance = this.GetGameInstance();
    let stateSys: ref<Edgerunners2078StateSystem> = Edgerunners2078StateSystem.GetInstance(gi);
    if IsDefined(stateSys) {
      stateSys.SetKnockoutPending(false);
    }
    let player: ref<GameObject> = this.GetLocalPlayer();
    let ses: ref<StatusEffectSystem> = GameInstance.GetStatusEffectSystem(gi);
    if !IsDefined(player) || !IsDefined(ses) {
      return;
    }
    let pid: EntityID = player.GetEntityID();
    ses.RemoveStatusEffect(pid, t"BaseStatusEffect.JohnnySicknessHeavy");
    ses.RemoveStatusEffect(pid, t"GameplayRestriction.NoWeapons");
    ses.RemoveStatusEffect(pid, t"GameplayRestriction.NoMovement");
    GameObjectEffectHelper.StopEffectEvent(player, n"hacking_glitch_heavy");
  }

  public func SanitizePlayerRestrictionsOnLoad() -> Void {
    let stateSys: ref<Edgerunners2078StateSystem> = Edgerunners2078StateSystem.GetInstance(this.GetGameInstance());
    if IsDefined(stateSys) && stateSys.IsKnockoutPending() {
      this.ClearSystemCollapseKnockoutEffects();
    }
  }

  // ---------------------------------------------------------------------------
  // Step 4 Instant Flatline / Synapse Burnout + Dev-Harness Test Capture
  // ---------------------------------------------------------------------------

  public func DebugSetSuppressLethalKillForTest(suppress: Bool) -> Void {
    this.m_suppressLethalKillForTest = suppress;
  }

  public func HasAnyModGameplayRestriction() -> Bool {
    let player: ref<GameObject> = this.GetLocalPlayer();
    if !IsDefined(player) {
      return false;
    }
    return StatusEffectSystem.ObjectHasStatusEffect(player, t"GameplayRestriction.NoWeapons")
      || StatusEffectSystem.ObjectHasStatusEffect(player, t"GameplayRestriction.NoMovement")
      || StatusEffectSystem.ObjectHasStatusEffect(player, t"BaseStatusEffect.JohnnySicknessHeavy");
  }

  public func TriggerInstantFlatline(reasonCode: Int32, isSynapseBurnout: Bool) -> Void {
    let gi: GameInstance = this.GetGameInstance();
    let stateSys: ref<Edgerunners2078StateSystem> = Edgerunners2078StateSystem.GetInstance(gi);
    if IsDefined(stateSys) {
      stateSys.SetFlatlineReason(reasonCode);
    }

    let player: ref<GameObject> = this.GetLocalPlayer();
    if isSynapseBurnout {
      this.ShowWarningBanner(n"Edgerunners2078_Banner_SynapseBurnout", "SYNAPSE BURNOUT - CRITICAL NEURAL FAILURE", 3.5, SimpleMessageType.Negative, true);
      if IsDefined(player) {
        GameObject.PlaySoundEvent(player, n"quickhack_synapse_burnout");
        GameObject.PlaySoundEvent(player, n"ui_death_hacked");
        GameObjectEffectHelper.StartEffectEvent(player, n"hacks_brain_bolt");
        GameObjectEffectHelper.StartEffectEvent(player, n"hacks_brain_bolt_kill");
        GameObjectEffectHelper.StartEffectEvent(player, n"hacking_interference_shot");
      }
    } else {
      this.ShowWarningBanner(n"Edgerunners2078_Banner_TakemuraFlatline", "TAKEMURA AMBUSH - FLATLINED", 3.5, SimpleMessageType.Negative, true);
      if IsDefined(player) {
        GameObject.PlaySoundEvent(player, n"ui_death_hacked");
      }
    }

    if this.m_suppressLethalKillForTest || !IsDefined(player) {
      return;
    }

    let pid: EntityID = player.GetEntityID();
    let gms: ref<GodModeSystem> = GameInstance.GetGodModeSystem(gi);
    if IsDefined(gms) {
      gms.RemoveGodMode(pid, gameGodModeType.Invulnerable, n"Edgerunners2078_TeleportGuard");
      gms.RemoveGodMode(pid, gameGodModeType.Immortal, n"Edgerunners2078_TeleportGuard");
      gms.ClearGodMode(pid, n"Edgerunners2078_TeleportGuard");
      gms.EnableOverride(pid, gameGodModeType.Mortal, n"Edgerunners2078_Flatline");
    }
    let ses: ref<StatusEffectSystem> = GameInstance.GetStatusEffectSystem(gi);
    if IsDefined(ses) {
      ses.RemoveStatusEffect(pid, t"BaseStatusEffect.Invulnerable");
      ses.ApplyStatusEffect(pid, t"BaseStatusEffect.ForceKill");
    }
    let sps: ref<StatPoolsSystem> = GameInstance.GetStatPoolsSystem(gi);
    if IsDefined(sps) {
      sps.RequestChangingStatPoolValue(Cast<StatsObjectID>(pid), gamedataStatPoolType.Health, -99999.0, null, false, false);
    }
    let pp: ref<PlayerPuppet> = player as PlayerPuppet;
    if IsDefined(pp) {
      pp.Kill(null, false, false);
    }
  }
}

// -----------------------------------------------------------------------------
// HUD Root Registration Wraps (Never Bare GetGameInstance() in OnInitialize)
// -----------------------------------------------------------------------------

@wrapMethod(BaseSubtitlesGameController)
protected cb func OnPlayerAttach(playerPuppet: ref<GameObject>) -> Bool {
  let res: Bool = wrappedMethod(playerPuppet);
  if IsDefined(playerPuppet) {
    let fb: ref<Edgerunners2078FeedbackSystem> = Edgerunners2078FeedbackSystem.GetInstance(playerPuppet.GetGame());
    if IsDefined(fb) {
      fb.RegisterHudRoot(this.GetRootCompoundWidget());
    }
  }
  return res;
}

@wrapMethod(healthbarWidgetGameController)
protected cb func OnUpdateHealthBarVisibility() -> Bool {
  let res: Bool = wrappedMethod();
  let playerObj: ref<GameObject> = this.GetPlayerControlledObject();
  if IsDefined(playerObj) {
    let fb: ref<Edgerunners2078FeedbackSystem> = Edgerunners2078FeedbackSystem.GetInstance(playerObj.GetGame());
    if IsDefined(fb) && !fb.HasValidHudRoot() {
      fb.RegisterHudRoot(this.GetRootCompoundWidget());
    }
  }
  return res;
}

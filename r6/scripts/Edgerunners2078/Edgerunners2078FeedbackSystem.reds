module Edgerunners2078

import Audioware.AudioSettingsExt
import Audioware.DynamicEmitterEvent
import Audioware.DynamicSoundEvent
import Audioware.EmitterSettings
import Audioware.Tween
import Codeware.Localization.LocalizationSystem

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
  public let clipId: String;
  public let speaker: String;
  public let castRoleInt: Int32;
  public let fvDuration: Float;
  public let cbDuration: Float;
  public let fallbackLocKey: CName;
}

public class Edgerunners2078FeedbackSystem extends ScriptableSystem {
  private let m_subtitleRoot: wref<inkCompoundWidget>;
  private let m_subtitleSpeakerText: wref<inkText>;
  private let m_subtitleLineText: wref<inkText>;
  private let m_forceHiddenForCapture: Bool;
  private let m_subtitleGen: Int32;
  private let m_subtitleDelayID: DelayID;
  private let m_knockoutGen: Int32;
  private let m_knockoutDelayID: DelayID;
  private let m_suppressLethalKillForTest: Bool;
  private let m_activeSoundHandle: ref<DynamicSoundEvent>;
  private let m_activeEmitterHandle: ref<DynamicEmitterEvent>;
  private let m_activeEmitterEntityId: EntityID;
  private let m_activeEmitterTag: CName;
  private let m_activeVoiceSpatial: Bool;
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

  public static func CastVoiceEmitterTag() -> CName {
    return n"cb2078_cast_vo";
  }

  private func ResetLocalVoiceStateOnly() -> Void {
    this.m_activeSoundHandle = null;
    this.m_activeEmitterHandle = null;
    let emptyEid: EntityID;
    this.m_activeEmitterEntityId = emptyEid;
    this.m_activeEmitterTag = n"None";
    this.m_activeVoiceSpatial = false;
    this.m_lastVoiceEvent = n"None";
  }

  public func OnAttach() -> Void {
    this.m_subtitleDelayID = GetInvalidDelayID();
    this.m_knockoutDelayID = GetInvalidDelayID();
    this.m_forceHiddenForCapture = false;
    this.m_suppressLethalKillForTest = false;
    this.ResetLocalVoiceStateOnly();
    this.m_lastVoiceClip = "";
    this.m_lastVoiceText = "";
    this.m_lastVoiceCount = 0;
  }

  public func OnRestored(saveVersion: Int32, gameVersion: Int32) -> Void {
    this.m_suppressLethalKillForTest = false;
    this.m_knockoutGen += 1;
    let ds: ref<DelaySystem> = GameInstance.GetDelaySystem(this.GetGameInstance());
    if IsDefined(ds) && this.m_knockoutDelayID != GetInvalidDelayID() {
      ds.CancelDelay(this.m_knockoutDelayID);
    }
    this.m_knockoutDelayID = GetInvalidDelayID();
    // Patch 2.51 + Audioware 1.12.3 save-reload safety: stale handles from a prior world
    // must never invoke native Audioware methods during OnRestored(); only clear local fields.
    this.ResetLocalVoiceStateOnly();
    if this.m_forceHiddenForCapture {
      this.SetForceHiddenForCapture(false);
    }
    this.ClearSubtitle();
    this.SanitizePlayerRestrictionsOnLoad();
  }

  public func OnDetach() -> Void {
    // Patch 2.51 + Audioware 1.12.3 teardown safety: never invoke native Audioware methods
    // (ev.Stop / StopOnEmitter / AudioSystemExt) or PreventionSpawnSystem/VehicleSystem
    // despawners here; only null local REDscript fields and restore pure in-RAM HUD opacity.
    this.ResetLocalVoiceStateOnly();
    if this.m_forceHiddenForCapture {
      let vwin: ref<inkCompoundWidget> = this.GetHudVirtualWindow();
      if IsDefined(vwin) {
        vwin.SetOpacity(1.0);
      }
      this.m_forceHiddenForCapture = false;
    }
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
    this.m_subtitleSpeakerText = null;
    this.m_subtitleLineText = null;
  }

  private func GetLocalPlayer() -> ref<GameObject> {
    let ps: ref<PlayerSystem> = GameInstance.GetPlayerSystem(this.GetGameInstance());
    if !IsDefined(ps) {
      return null;
    }
    return ps.GetLocalPlayerControlledGameObject();
  }

  // ---------------------------------------------------------------------------
  // Codeware 1.23.1 InkSystem (inkHUDLayer VirtualWindow) & Pure In-RAM Capture Hide
  // ---------------------------------------------------------------------------

  private func GetHudVirtualWindow() -> ref<inkCompoundWidget> {
    let inkSys: ref<inkSystem> = GameInstance.GetInkSystem();
    if !IsDefined(inkSys) {
      return null;
    }
    let hudLayer: ref<inkLayerWrapper> = inkSys.GetLayer(n"inkHUDLayer");
    if !IsDefined(hudLayer) {
      return null;
    }
    let vwin: ref<inkVirtualWindow> = hudLayer.GetVirtualWindow();
    return vwin;
  }

  public func HasValidHudRoot() -> Bool {
    return IsDefined(this.GetHudVirtualWindow());
  }

  public func SetForceHiddenForCapture(hidden: Bool) -> Bool {
    let vwin: ref<inkCompoundWidget> = this.GetHudVirtualWindow();
    if hidden {
      if !IsDefined(vwin) {
        return false;
      }
      this.m_forceHiddenForCapture = true;
      vwin.SetOpacity(0.0);
      return true;
    }
    this.m_forceHiddenForCapture = false;
    if !IsDefined(vwin) {
      return false;
    }
    vwin.SetOpacity(1.0);
    return true;
  }

  public func IsHudForceHidden() -> Bool {
    return this.m_forceHiddenForCapture;
  }

  public func GetHudVirtualWindowOpacity() -> Float {
    let vwin: ref<inkCompoundWidget> = this.GetHudVirtualWindow();
    if !IsDefined(vwin) {
      return -1.0;
    }
    return vwin.GetOpacity();
  }

  // ---------------------------------------------------------------------------
  // Codeware 1.23.1 LocalizationSystem Helper
  // ---------------------------------------------------------------------------

  public func IsCodewareLocalizationReady() -> Bool {
    let gi: GameInstance = this.GetGameInstance();
    if !GameInstance.IsValid(gi) {
      return false;
    }
    let locSys: ref<LocalizationSystem> = LocalizationSystem.GetInstance(gi);
    if !IsDefined(locSys) {
      return false;
    }
    return Equals(locSys.GetText("Edgerunners2078_VO_pack_fv"), "FrenchVanilla");
  }

  public func ResolveLoc(key: CName, fallbackText: String) -> String {
    if !IsNameValid(key) || Equals(key, n"None") {
      return fallbackText;
    }
    let keyStr: String = NameToString(key);
    let gi: GameInstance = this.GetGameInstance();
    if GameInstance.IsValid(gi) {
      let locSys: ref<LocalizationSystem> = LocalizationSystem.GetInstance(gi);
      if IsDefined(locSys) {
        let cwText: String = locSys.GetText(keyStr);
        if !Equals(cwText, "") && !Equals(cwText, keyStr) {
          return cwText;
        }
      }
    }
    let resolved: String = GetLocalizedTextByKey(key);
    if Equals(resolved, "") || Equals(resolved, keyStr) {
      return fallbackText;
    }
    return resolved;
  }

  public func ResolveLocByName(keyStr: String, fallbackText: String) -> String {
    if Equals(keyStr, "") {
      return fallbackText;
    }
    return this.ResolveLoc(StringToName(keyStr), fallbackText);
  }

  // ---------------------------------------------------------------------------
  // Generation-Guarded Bottom-Center Subtitle Renderer (inkHUDLayer VirtualWindow)
  // ---------------------------------------------------------------------------

  private func ShowSubtitleText(speaker: String, line: String, opt duration: Float) -> Void {
    this.ClearSubtitle();
    let hudRoot: ref<inkCompoundWidget> = this.GetHudVirtualWindow();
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

    let spkText: ref<inkText> = null;
    if !Equals(speaker, "") {
      spkText = new inkText();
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
    this.m_subtitleSpeakerText = spkText;
    this.m_subtitleLineText = lineText;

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
    let ds: ref<DelaySystem> = GameInstance.GetDelaySystem(this.GetGameInstance());
    if IsDefined(ds) && this.m_subtitleDelayID != GetInvalidDelayID() {
      ds.CancelDelay(this.m_subtitleDelayID);
    }
    this.m_subtitleDelayID = GetInvalidDelayID();
    let sub: ref<inkCompoundWidget> = this.m_subtitleRoot;
    let hud: ref<inkCompoundWidget> = this.GetHudVirtualWindow();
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
    this.m_subtitleSpeakerText = null;
    this.m_subtitleLineText = null;
  }

  public func IsSubtitleVisible() -> Bool {
    let sub: ref<inkCompoundWidget> = this.m_subtitleRoot;
    return IsDefined(sub) && sub.IsVisible() && sub.GetOpacity() > 0.01;
  }

  public func GetSubtitleOpacity() -> Float {
    let sub: ref<inkCompoundWidget> = this.m_subtitleRoot;
    if !IsDefined(sub) {
      return 0.0;
    }
    return sub.GetOpacity();
  }

  public func GetSubtitleSpeakerText() -> String {
    let spk: ref<inkText> = this.m_subtitleSpeakerText;
    if !IsDefined(spk) {
      return "";
    }
    return spk.GetText();
  }

  public func GetSubtitleLineText() -> String {
    let lt: ref<inkText> = this.m_subtitleLineText;
    if !IsDefined(lt) {
      return "";
    }
    return lt.GetText();
  }

  public func HasSubtitleDelayActive() -> Bool {
    return this.m_subtitleDelayID != GetInvalidDelayID();
  }

  // ---------------------------------------------------------------------------
  // Runtime Voice Pack Mode (0=FrenchVanilla, 1=Chatterbox, 2=None)
  // ---------------------------------------------------------------------------

  private static func ParseVoicePackModeName(modeName: String) -> Int32 {
    if Equals(modeName, "FrenchVanilla") || Equals(modeName, "frenchvanilla") || Equals(modeName, "french_vanilla") || Equals(modeName, "fv") || Equals(modeName, "0") {
      return 0;
    }
    if Equals(modeName, "Chatterbox") || Equals(modeName, "chatterbox") || Equals(modeName, "cb") || Equals(modeName, "1") {
      return 1;
    }
    if Equals(modeName, "None") || Equals(modeName, "none") || Equals(modeName, "silent") || Equals(modeName, "off") || Equals(modeName, "2") {
      return 2;
    }
    return -1;
  }

  public func GetVoicePackModeInt() -> Int32 {
    let stateSys: ref<Edgerunners2078StateSystem> = Edgerunners2078StateSystem.GetInstance(this.GetGameInstance());
    if !IsDefined(stateSys) {
      return 0;
    }
    return stateSys.GetVoicePackMode();
  }

  public func GetVoicePackModeName() -> String {
    let mode: Int32 = this.GetVoicePackModeInt();
    if mode == 1 {
      return "Chatterbox";
    }
    if mode == 2 {
      return "None";
    }
    return "FrenchVanilla";
  }

  public func SetVoicePackModeByInt(mode: Int32) -> Bool {
    if mode < 0 || mode > 2 {
      return false;
    }
    this.StopActiveVoiceLine();
    let stateSys: ref<Edgerunners2078StateSystem> = Edgerunners2078StateSystem.GetInstance(this.GetGameInstance());
    if !IsDefined(stateSys) {
      return false;
    }
    stateSys.SetVoicePackMode(mode);
    return true;
  }

  public func SetVoicePackModeByName(modeName: String) -> Bool {
    let parsed: Int32 = Edgerunners2078FeedbackSystem.ParseVoicePackModeName(modeName);
    if parsed < 0 {
      return false;
    }
    return this.SetVoicePackModeByInt(parsed);
  }

  public func GetLoadedVoicePackId() -> String {
    let mode: Int32 = this.GetVoicePackModeInt();
    if mode == 2 {
      return "";
    }
    let keyStr: String = mode == 1 ? "Edgerunners2078_VO_pack_cb" : "Edgerunners2078_VO_pack_fv";
    let fallback: String = mode == 1 ? "Chatterbox" : "FrenchVanilla";
    let gi: GameInstance = this.GetGameInstance();
    if GameInstance.IsValid(gi) {
      let locSys: ref<LocalizationSystem> = LocalizationSystem.GetInstance(gi);
      if IsDefined(locSys) {
        let resolved: String = locSys.GetText(keyStr);
        if !Equals(resolved, "") && !Equals(resolved, keyStr) {
          return resolved;
        }
      }
    }
    return fallback;
  }

  // ---------------------------------------------------------------------------
  // Audioware 1.12.3 Spatial Cast & 2D Holo/V Voice Playback
  // ---------------------------------------------------------------------------

  public func StopActiveVoiceLine() -> Void {
    let gi: GameInstance = this.GetGameInstance();
    let player: ref<GameObject> = GameInstance.IsValid(gi) ? this.GetLocalPlayer() : null;
    if IsDefined(player) && player.IsAttached() {
      let twStop: ref<Tween> = null;
      if IsDefined(this.m_activeSoundHandle) {
        this.m_activeSoundHandle.Stop(twStop);
      }
      if IsDefined(this.m_activeEmitterHandle) {
        this.m_activeEmitterHandle.Stop(twStop);
      }
      if this.m_activeVoiceSpatial && EntityID.IsDefined(this.m_activeEmitterEntityId) && IsNameValid(this.m_lastVoiceEvent) && NotEquals(this.m_lastVoiceEvent, n"None") {
        let ext: ref<AudioSystemExt> = GameInstance.GetAudioSystemExt(gi);
        if IsDefined(ext) && ext.IsRegisteredEmitter(this.m_activeEmitterEntityId, this.m_activeEmitterTag) {
          ext.StopOnEmitter(this.m_lastVoiceEvent, this.m_activeEmitterEntityId, this.m_activeEmitterTag, twStop);
        }
      }
    }
    this.ResetLocalVoiceStateOnly();
  }

  public func StopVoiceForEntity(entityID: EntityID) -> Void {
    if !EntityID.IsDefined(entityID) {
      return;
    }
    if this.m_activeVoiceSpatial && this.m_activeEmitterEntityId == entityID {
      this.StopActiveVoiceLine();
    }
    let gi: GameInstance = this.GetGameInstance();
    let player: ref<GameObject> = GameInstance.IsValid(gi) ? this.GetLocalPlayer() : null;
    if IsDefined(player) && player.IsAttached() {
      let ext: ref<AudioSystemExt> = GameInstance.GetAudioSystemExt(gi);
      let tag: CName = Edgerunners2078FeedbackSystem.CastVoiceEmitterTag();
      if IsDefined(ext) && ext.IsRegisteredEmitter(entityID, tag) {
        ext.UnregisterEmitter(entityID, tag);
      }
    }
  }

  private static func MakeVoiceMeta(clipId: String, speaker: String, castRoleInt: Int32, fvDur: Float, cbDur: Float, fallbackLocKey: CName) -> Edgerunners2078VoiceMeta {
    let m: Edgerunners2078VoiceMeta;
    m.clipId = clipId;
    m.speaker = speaker;
    m.castRoleInt = castRoleInt;
    m.fvDuration = fvDur;
    m.cbDuration = cbDur;
    m.fallbackLocKey = fallbackLocKey;
    return m;
  }

  private func ResolveVoiceMetaEdgerunners(clipId: String) -> Edgerunners2078VoiceMeta {
    if Equals(clipId, "rebecca_001") { return Edgerunners2078FeedbackSystem.MakeVoiceMeta(clipId, "Rebecca", EnumInt(Edgerunners2078CastRole.Rebecca), 4.90, 4.03, n"Edgerunners2078_Sub_Warmup1_Start"); }
    if Equals(clipId, "rebecca_002") { return Edgerunners2078FeedbackSystem.MakeVoiceMeta(clipId, "Rebecca", EnumInt(Edgerunners2078CastRole.Rebecca), 4.61, 4.68, n"Edgerunners2078_Sub_Warmup1_Clear"); }
    if Equals(clipId, "rebecca_003") { return Edgerunners2078FeedbackSystem.MakeVoiceMeta(clipId, "Rebecca", EnumInt(Edgerunners2078CastRole.Rebecca), 4.44, 4.94, n"Edgerunners2078_Sub_Warmup2_Start"); }
    if Equals(clipId, "rebecca_004") { return Edgerunners2078FeedbackSystem.MakeVoiceMeta(clipId, "Rebecca", EnumInt(Edgerunners2078CastRole.Rebecca), 3.26, 3.90, n"Edgerunners2078_Sub_KingDown"); }
    if Equals(clipId, "rebecca_005") { return Edgerunners2078FeedbackSystem.MakeVoiceMeta(clipId, "Rebecca", EnumInt(Edgerunners2078CastRole.Rebecca), 3.39, 4.00, n"Edgerunners2078_Sub_Warmup2_Clear"); }
    if Equals(clipId, "rebecca_006") { return Edgerunners2078FeedbackSystem.MakeVoiceMeta(clipId, "Rebecca", EnumInt(Edgerunners2078CastRole.Rebecca), 6.16, 5.42, n"Edgerunners2078_Sub_IgnoreWait"); }
    if Equals(clipId, "rebecca_007") { return Edgerunners2078FeedbackSystem.MakeVoiceMeta(clipId, "Rebecca", EnumInt(Edgerunners2078CastRole.Rebecca), 3.65, 5.34, n"Edgerunners2078_Sub_AllFoods_Grabbed"); }
    if Equals(clipId, "rebecca_008") { return Edgerunners2078FeedbackSystem.MakeVoiceMeta(clipId, "Rebecca", EnumInt(Edgerunners2078CastRole.Rebecca), 3.11, 3.40, n"Edgerunners2078_Sub_AllFoods_Skipped"); }
    if Equals(clipId, "rebecca_009") { return Edgerunners2078FeedbackSystem.MakeVoiceMeta(clipId, "Rebecca", EnumInt(Edgerunners2078CastRole.Rebecca), 3.36, 6.17, n"Edgerunners2078_Sub_LucyWait2_Ignored"); }
    if Equals(clipId, "rebecca_010") { return Edgerunners2078FeedbackSystem.MakeVoiceMeta(clipId, "Rebecca", EnumInt(Edgerunners2078CastRole.Rebecca), 3.24, 5.37, n"Edgerunners2078_Sub_Konpeki_MetalDetector"); }
    if Equals(clipId, "rebecca_011") { return Edgerunners2078FeedbackSystem.MakeVoiceMeta(clipId, "Rebecca", EnumInt(Edgerunners2078CastRole.Rebecca), 3.92, 3.48, n"Edgerunners2078_Sub_Konpeki_LoudPush"); }
    if Equals(clipId, "rebecca_012") { return Edgerunners2078FeedbackSystem.MakeVoiceMeta(clipId, "Rebecca", EnumInt(Edgerunners2078CastRole.Rebecca), 4.90, 6.78, n"Edgerunners2078_Sub_Penthouse_AlreadyDead"); }
    if Equals(clipId, "rebecca_013") { return Edgerunners2078FeedbackSystem.MakeVoiceMeta(clipId, "Rebecca", EnumInt(Edgerunners2078CastRole.Rebecca), 5.60, 6.21, n"Edgerunners2078_Sub_Konpeki_Escaped"); }
    if Equals(clipId, "rebecca_014") { return Edgerunners2078FeedbackSystem.MakeVoiceMeta(clipId, "Rebecca", EnumInt(Edgerunners2078CastRole.Rebecca), 6.72, 7.16, n"Edgerunners2078_Sub_Motel_RebeccaFuming"); }
    if Equals(clipId, "rebecca_015") { return Edgerunners2078FeedbackSystem.MakeVoiceMeta(clipId, "Rebecca", EnumInt(Edgerunners2078CastRole.Rebecca), 6.40, 6.97, n"Edgerunners2078_Sub_Motel_RebeccaSnaps"); }
    if Equals(clipId, "lucy_001") { return Edgerunners2078FeedbackSystem.MakeVoiceMeta(clipId, "Lucy", EnumInt(Edgerunners2078CastRole.Lucy), 4.30, 4.00, n"Edgerunners2078_Sub_LucyArrive"); }
    if Equals(clipId, "lucy_002") { return Edgerunners2078FeedbackSystem.MakeVoiceMeta(clipId, "Lucy", EnumInt(Edgerunners2078CastRole.Lucy), 3.78, 3.75, n"Edgerunners2078_Sub_LucyAccept"); }
    if Equals(clipId, "lucy_003") { return Edgerunners2078FeedbackSystem.MakeVoiceMeta(clipId, "Lucy", EnumInt(Edgerunners2078CastRole.Lucy), 3.10, 2.97, n"Edgerunners2078_Sub_LucyDisagree"); }
    if Equals(clipId, "lucy_004") { return Edgerunners2078FeedbackSystem.MakeVoiceMeta(clipId, "Lucy", EnumInt(Edgerunners2078CastRole.Lucy), 6.67, 5.88, n"Edgerunners2078_Sub_LucyWait2_Arrive"); }
    if Equals(clipId, "lucy_005") { return Edgerunners2078FeedbackSystem.MakeVoiceMeta(clipId, "Lucy", EnumInt(Edgerunners2078CastRole.Lucy), 3.69, 3.15, n"Edgerunners2078_Sub_LucyWait2_Accept"); }
    if Equals(clipId, "lucy_006") { return Edgerunners2078FeedbackSystem.MakeVoiceMeta(clipId, "Lucy", EnumInt(Edgerunners2078CastRole.Lucy), 3.67, 2.79, n"Edgerunners2078_Sub_LucyWait2_Refuse"); }
    if Equals(clipId, "kiwi_001") { return Edgerunners2078FeedbackSystem.MakeVoiceMeta(clipId, "Kiwi", EnumInt(Edgerunners2078CastRole.Kiwi), 7.08, 7.90, n"Edgerunners2078_Sub_Kiwi_Verdict"); }
    if Equals(clipId, "kiwi_002") { return Edgerunners2078FeedbackSystem.MakeVoiceMeta(clipId, "Kiwi", EnumInt(Edgerunners2078CastRole.Kiwi), 6.00, 5.40, n"Edgerunners2078_Sub_Kiwi_Insult"); }
    if Equals(clipId, "king_001") { return Edgerunners2078FeedbackSystem.MakeVoiceMeta(clipId, "King", EnumInt(Edgerunners2078CastRole.WeakKing), 3.70, 5.60, n"Edgerunners2078_Sub_Konpeki_FlatheadFried"); }
    if Equals(clipId, "king_002") { return Edgerunners2078FeedbackSystem.MakeVoiceMeta(clipId, "King", EnumInt(Edgerunners2078CastRole.WeakKing), 4.28, 4.42, n"Edgerunners2078_Sub_Penthouse_Hide"); }
    if Equals(clipId, "netrunner_001") { return Edgerunners2078FeedbackSystem.MakeVoiceMeta(clipId, "Netrunner", -1, 5.03, 4.95, n"Edgerunners2078_Sub_Netrunner_Bailed"); }
    return Edgerunners2078FeedbackSystem.MakeVoiceMeta("", "", -1, 0.0, 0.0, n"None");
  }

  private func ResolveVoiceMetaVanillaAndV(clipId: String) -> Edgerunners2078VoiceMeta {
    if Equals(clipId, "viktor_001") { return Edgerunners2078FeedbackSystem.MakeVoiceMeta(clipId, "Viktor", -1, 2.59, 5.26, n"Edgerunners2078_Sub_VikWakeup"); }
    if Equals(clipId, "royce_001") { return Edgerunners2078FeedbackSystem.MakeVoiceMeta(clipId, "Royce", EnumInt(Edgerunners2078CastRole.Royce), 4.06, 5.63, n"Edgerunners2078_Sub_AllFoods_Start"); }
    if Equals(clipId, "meredith_001") { return Edgerunners2078FeedbackSystem.MakeVoiceMeta(clipId, "Meredith Stout", EnumInt(Edgerunners2078CastRole.Meredith), 4.05, 4.44, n"Edgerunners2078_Sub_Meredith_Ambush"); }
    if Equals(clipId, "judy_001") { return Edgerunners2078FeedbackSystem.MakeVoiceMeta(clipId, "Judy", EnumInt(Edgerunners2078CastRole.Judy), 3.05, 4.59, n"Edgerunners2078_Sub_Judy_Warn"); }
    if Equals(clipId, "judy_002") { return Edgerunners2078FeedbackSystem.MakeVoiceMeta(clipId, "Judy", EnumInt(Edgerunners2078CastRole.Judy), 1.41, 2.24, n"Edgerunners2078_Sub_Judy_Leave"); }
    if Equals(clipId, "judy_003") { return Edgerunners2078FeedbackSystem.MakeVoiceMeta(clipId, "Judy", EnumInt(Edgerunners2078CastRole.Judy), 1.66, 2.90, n"Edgerunners2078_Sub_Judy_Shoot"); }
    if Equals(clipId, "judy_004") { return Edgerunners2078FeedbackSystem.MakeVoiceMeta(clipId, "Judy", EnumInt(Edgerunners2078CastRole.Judy), 0.71, 1.88, n"Edgerunners2078_Sub_Judy_Retreat"); }
    if Equals(clipId, "yorinobu_001") { return Edgerunners2078FeedbackSystem.MakeVoiceMeta(clipId, "Yorinobu", EnumInt(Edgerunners2078CastRole.Yorinobu), 3.14, 6.18, n"Edgerunners2078_Sub_Yorinobu_Confront"); }
    if Equals(clipId, "hanako_001") { return Edgerunners2078FeedbackSystem.MakeVoiceMeta(clipId, "Hanako", EnumInt(Edgerunners2078CastRole.Hanako), 2.89, 2.66, n"Edgerunners2078_Sub_Hanako_Plea"); }
    if Equals(clipId, "takemura_001") { return Edgerunners2078FeedbackSystem.MakeVoiceMeta(clipId, "Takemura", EnumInt(Edgerunners2078CastRole.Takemura), 2.21, 4.85, n"Edgerunners2078_Sub_Motel_TakemuraKnock"); }
    if Equals(clipId, "takemura_002") { return Edgerunners2078FeedbackSystem.MakeVoiceMeta(clipId, "Takemura", EnumInt(Edgerunners2078CastRole.Takemura), 2.45, 3.26, n"Edgerunners2078_Sub_Motel_TakemuraBreach"); }
    if Equals(clipId, "v_f_001") { return Edgerunners2078FeedbackSystem.MakeVoiceMeta(clipId, "V", -1, 0.63, 1.88, n"Edgerunners2078_Journal_Reply_LucyWait"); }
    if Equals(clipId, "v_m_001") { return Edgerunners2078FeedbackSystem.MakeVoiceMeta(clipId, "V", -1, 0.60, 1.90, n"Edgerunners2078_Journal_Reply_LucyWait"); }
    if Equals(clipId, "v_f_002") { return Edgerunners2078FeedbackSystem.MakeVoiceMeta(clipId, "V", -1, 1.43, 2.27, n"Edgerunners2078_Journal_Reply_LucyWait2_Wait"); }
    if Equals(clipId, "v_m_002") { return Edgerunners2078FeedbackSystem.MakeVoiceMeta(clipId, "V", -1, 1.45, 2.24, n"Edgerunners2078_Journal_Reply_LucyWait2_Wait"); }
    if Equals(clipId, "v_f_003") { return Edgerunners2078FeedbackSystem.MakeVoiceMeta(clipId, "V", -1, 2.73, 6.61, n"Edgerunners2078_Sub_Motel_WaitStart"); }
    if Equals(clipId, "v_m_003") { return Edgerunners2078FeedbackSystem.MakeVoiceMeta(clipId, "V", -1, 2.84, 6.58, n"Edgerunners2078_Sub_Motel_WaitStart"); }
    return Edgerunners2078FeedbackSystem.MakeVoiceMeta("", "", -1, 0.0, 0.0, n"None");
  }

  private func ResolveVoiceMeta(clipId: String) -> Edgerunners2078VoiceMeta {
    let m: Edgerunners2078VoiceMeta = this.ResolveVoiceMetaEdgerunners(clipId);
    if !Equals(m.clipId, "") {
      return m;
    }
    return this.ResolveVoiceMetaVanillaAndV(clipId);
  }

  private func BuildSoundIdForMode(clipId: String, mode: Int32) -> String {
    if Equals(clipId, "") || mode == 2 {
      return "";
    }
    if mode == 1 {
      return s"cb_\(clipId)";
    }
    return s"fv_\(clipId)";
  }

  private func ResolveVoiceSubtitleForMode(clipId: String, mode: Int32, fallbackLocKey: CName, fallbackLine: String) -> String {
    let gi: GameInstance = this.GetGameInstance();
    if !Equals(clipId, "") && GameInstance.IsValid(gi) {
      let locSys: ref<LocalizationSystem> = LocalizationSystem.GetInstance(gi);
      if IsDefined(locSys) {
        let prefix: String = mode == 0 ? "Edgerunners2078_VO_fv_" : "Edgerunners2078_VO_cb_";
        let subKey: String = s"\(prefix)\(clipId)";
        let subResolved: String = locSys.GetSubtitle(subKey);
        if !Equals(subResolved, "") && !Equals(subResolved, subKey) {
          return subResolved;
        }
      }
    }
    return this.ResolveLoc(fallbackLocKey, fallbackLine);
  }

  public func PlayVoiceLine(speaker: String, clipId: String, fallbackLocKey: CName, fallbackLine: String, opt fallbackDuration: Float) -> Void {
    this.StopActiveVoiceLine();
    let gi: GameInstance = this.GetGameInstance();
    let mode: Int32 = this.GetVoicePackModeInt();
    let meta: Edgerunners2078VoiceMeta = this.ResolveVoiceMeta(clipId);
    let effectiveLocKey: CName = (IsNameValid(fallbackLocKey) && NotEquals(fallbackLocKey, n"None")) ? fallbackLocKey : meta.fallbackLocKey;
    let line: String = this.ResolveVoiceSubtitleForMode(clipId, mode, effectiveLocKey, fallbackLine);

    let sndIdStr: String = !Equals(meta.clipId, "") ? this.BuildSoundIdForMode(meta.clipId, mode) : "";
    let soundName: CName = !Equals(sndIdStr, "") ? StringToName(sndIdStr) : n"None";

    let ext: ref<AudioSystemExt> = GameInstance.IsValid(gi) ? GameInstance.GetAudioSystemExt(gi) : null;
    let rawDur: Float = 0.0;
    if IsDefined(ext) && IsNameValid(soundName) && NotEquals(soundName, n"None") {
      let liveDur: Float = ext.Duration(soundName);
      if liveDur > 0.0 {
        rawDur = liveDur;
      }
    }
    if rawDur <= 0.0 {
      rawDur = mode == 0 ? meta.fvDuration : meta.cbDuration;
    }

    let dur: Float = fallbackDuration > 0.0 ? fallbackDuration : 4.5;
    if rawDur > 0.0 {
      let padded: Float = rawDur + 0.5;
      dur = padded >= 2.5 ? padded : 2.5;
    }

    this.ShowSubtitleText(speaker, line, dur);

    if mode != 2 && IsDefined(ext) && IsNameValid(soundName) && NotEquals(soundName, n"None") {
      let speakerNpc: ref<NPCPuppet> = null;
      if meta.castRoleInt >= 0 {
        let castSys: ref<Edgerunners2078CastSystem> = Edgerunners2078CastSystem.GetInstance(gi);
        if IsDefined(castSys) {
          speakerNpc = castSys.GetFirstAlivePuppetByRoleInt(meta.castRoleInt);
        }
      }

      let dispatchedSpatial: Bool = false;
      if IsDefined(speakerNpc) && speakerNpc.IsAttached() && !speakerNpc.IsDead() {
        let npcEid: EntityID = speakerNpc.GetEntityID();
        let tag: CName = Edgerunners2078FeedbackSystem.CastVoiceEmitterTag();
        if !ext.IsRegisteredEmitter(npcEid, tag) {
          let eSettings: ref<EmitterSettings> = new EmitterSettings();
          eSettings.enableSpatialization = true;
          eSettings.persistUntilSoundsFinish = false;
          eSettings.affectedByReverbMix = true;
          eSettings.enableOcclusion = false;
          ext.RegisterEmitter(npcEid, tag, StringToName(meta.speaker), eSettings);
        }
        if ext.IsRegisteredEmitter(npcEid, tag) {
          let spatialCfg: ref<AudioSettingsExt> = new AudioSettingsExt();
          spatialCfg.loop = false;
          spatialCfg.volume = 1.0;
          spatialCfg.affectedByTimeDilation = true;
          let spatialEv: ref<DynamicEmitterEvent> = DynamicEmitterEvent.Create(soundName, tag, spatialCfg);
          speakerNpc.QueueEvent(spatialEv);
          this.m_activeEmitterHandle = spatialEv;
          this.m_activeEmitterEntityId = npcEid;
          this.m_activeEmitterTag = tag;
          this.m_activeVoiceSpatial = true;
          dispatchedSpatial = true;
        }
      }

      if !dispatchedSpatial {
        let player: ref<GameObject> = this.GetLocalPlayer();
        if IsDefined(player) {
          let flatCfg: ref<AudioSettingsExt> = new AudioSettingsExt();
          flatCfg.loop = false;
          flatCfg.volume = 1.0;
          flatCfg.affectedByTimeDilation = true;
          let flatEv: ref<DynamicSoundEvent> = DynamicSoundEvent.Create(soundName, flatCfg);
          player.QueueEvent(flatEv);
          this.m_activeSoundHandle = flatEv;
          this.m_activeVoiceSpatial = false;
        }
      }
      this.m_lastVoiceEvent = soundName;
    } else {
      this.m_lastVoiceEvent = n"None";
    }

    this.m_lastVoiceClip = clipId;
    this.m_lastVoiceText = line;
    this.m_lastVoiceCount += 1;
  }

  public func PlayVoiceLineByKeyName(speaker: String, clipId: String, fallbackLocKeyStr: String, fallbackLine: String, opt fallbackDuration: Float) -> Void {
    let keyName: CName = !Equals(fallbackLocKeyStr, "") ? StringToName(fallbackLocKeyStr) : n"None";
    this.PlayVoiceLine(speaker, clipId, keyName, fallbackLine, fallbackDuration);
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

  public const func GetLastPlayedVoiceText() -> String {
    return this.m_lastVoiceText;
  }

  // ---------------------------------------------------------------------------
  // String-Only Lua Bridge & Audioware Telemetry Getters
  // ---------------------------------------------------------------------------

  public func GetAudiowareVersion() -> String {
    let gi: GameInstance = this.GetGameInstance();
    if !GameInstance.IsValid(gi) {
      return "";
    }
    let ext: ref<AudioSystemExt> = GameInstance.GetAudioSystemExt(gi);
    if !IsDefined(ext) {
      return "";
    }
    return ext.Version();
  }

  public func GetAudiowareEmittersCount() -> Int32 {
    let gi: GameInstance = this.GetGameInstance();
    if !GameInstance.IsValid(gi) {
      return 0;
    }
    let ext: ref<AudioSystemExt> = GameInstance.GetAudioSystemExt(gi);
    if !IsDefined(ext) {
      return 0;
    }
    return ext.EmittersCount();
  }

  public func GetVoiceSoundNameForClip(clipId: String, opt modeName: String) -> String {
    let meta: Edgerunners2078VoiceMeta = this.ResolveVoiceMeta(clipId);
    if Equals(meta.clipId, "") {
      return "";
    }
    let mode: Int32 = !Equals(modeName, "") ? Edgerunners2078FeedbackSystem.ParseVoicePackModeName(modeName) : this.GetVoicePackModeInt();
    if mode < 0 || mode == 2 {
      return "";
    }
    return this.BuildSoundIdForMode(meta.clipId, mode);
  }

  public func GetVoiceClipDurationSec(clipId: String) -> Float {
    return this.GetVoiceClipDurationSecInMode(clipId, this.GetVoicePackModeName());
  }

  public func GetVoiceClipDurationSecInMode(clipId: String, modeName: String) -> Float {
    let sndId: String = this.GetVoiceSoundNameForClip(clipId, modeName);
    if Equals(sndId, "") {
      return -1.0;
    }
    let gi: GameInstance = this.GetGameInstance();
    if !GameInstance.IsValid(gi) {
      return -1.0;
    }
    let ext: ref<AudioSystemExt> = GameInstance.GetAudioSystemExt(gi);
    if !IsDefined(ext) {
      return -1.0;
    }
    return ext.Duration(StringToName(sndId));
  }

  public func GetVoiceSubtitleForClip(clipId: String) -> String {
    return this.GetVoiceSubtitleForClipInMode(clipId, this.GetVoicePackModeName());
  }

  public func GetVoiceSubtitleForClipInMode(clipId: String, modeName: String) -> String {
    let mode: Int32 = Edgerunners2078FeedbackSystem.ParseVoicePackModeName(modeName);
    if mode < 0 {
      return "";
    }
    let meta: Edgerunners2078VoiceMeta = this.ResolveVoiceMeta(clipId);
    if Equals(meta.clipId, "") {
      return "";
    }
    return this.ResolveVoiceSubtitleForMode(meta.clipId, mode, meta.fallbackLocKey, "");
  }

  public func GetActiveVoicePositionSec() -> Float {
    if IsDefined(this.m_activeEmitterHandle) {
      return this.m_activeEmitterHandle.Position();
    }
    if IsDefined(this.m_activeSoundHandle) {
      return this.m_activeSoundHandle.Position();
    }
    return -1.0;
  }

  public func HasActiveVoiceHandle() -> Bool {
    return IsDefined(this.m_activeEmitterHandle) || IsDefined(this.m_activeSoundHandle);
  }

  public func IsActiveVoiceSpatial() -> Bool {
    return this.m_activeVoiceSpatial && IsDefined(this.m_activeEmitterHandle);
  }

  public func IsCastRoleEmitterRegistered(roleInt: Int32) -> Bool {
    let gi: GameInstance = this.GetGameInstance();
    if !GameInstance.IsValid(gi) {
      return false;
    }
    let castSys: ref<Edgerunners2078CastSystem> = Edgerunners2078CastSystem.GetInstance(gi);
    let ext: ref<AudioSystemExt> = GameInstance.GetAudioSystemExt(gi);
    if !IsDefined(castSys) || !IsDefined(ext) {
      return false;
    }
    let npc: ref<NPCPuppet> = castSys.GetFirstAlivePuppetByRoleInt(roleInt);
    if !IsDefined(npc) || !npc.IsAttached() {
      return false;
    }
    return ext.IsRegisteredEmitter(npc.GetEntityID(), Edgerunners2078FeedbackSystem.CastVoiceEmitterTag());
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
    if Equals(meta.clipId, "") {
      return false;
    }
    this.PlayVoiceLine(meta.speaker, meta.clipId, meta.fallbackLocKey, "", 4.5);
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

  public const func HasActiveKnockoutTimer() -> Bool {
    return this.m_knockoutDelayID != GetInvalidDelayID();
  }

  public func ClearSystemCollapseKnockoutEffects() -> Void {
    let gi: GameInstance = this.GetGameInstance();
    let player: ref<GameObject> = this.GetLocalPlayer();
    let ses: ref<StatusEffectSystem> = GameInstance.GetStatusEffectSystem(gi);
    if !IsDefined(player) || !IsDefined(ses) {
      return;
    }
    let pid: EntityID = player.GetEntityID();
    StatusEffectHelper.RemoveStatusEffect(player, t"BaseStatusEffect.JohnnySicknessHeavy", 999u);
    StatusEffectHelper.RemoveStatusEffect(player, t"GameplayRestriction.NoWeapons", 999u);
    StatusEffectHelper.RemoveStatusEffect(player, t"GameplayRestriction.NoMovement", 999u);
    ses.RemoveStatusEffect(pid, t"BaseStatusEffect.JohnnySicknessHeavy");
    ses.RemoveStatusEffect(pid, t"GameplayRestriction.NoWeapons");
    ses.RemoveStatusEffect(pid, t"GameplayRestriction.NoMovement");
    GameObjectEffectHelper.StopEffectEvent(player, n"hacking_glitch_heavy");
    let stateSys: ref<Edgerunners2078StateSystem> = Edgerunners2078StateSystem.GetInstance(gi);
    if IsDefined(stateSys) {
      stateSys.SetKnockoutPending(false);
    }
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

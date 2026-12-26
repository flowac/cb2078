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

public class Edgerunners2078FeedbackSystem extends ScriptableSystem {
  private let m_hudRoot: wref<inkCompoundWidget>;
  private let m_hudRootHops: Int32;
  private let m_subtitleRoot: wref<inkCompoundWidget>;
  private let m_subtitleGen: Int32;
  private let m_subtitleDelayID: DelayID;
  private let m_knockoutGen: Int32;
  private let m_knockoutDelayID: DelayID;
  private let m_suppressLethalKillForTest: Bool;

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
  }

  public func OnRestored(saveVersion: Int32, gameVersion: Int32) -> Void {
    this.m_suppressLethalKillForTest = false;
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
    this.ClearSubtitle();
    this.m_hudRoot = null;
    this.m_hudRootHops = 0;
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

  public func ShowSubtitle(speaker: String, locKey: CName, fallbackLine: String, opt duration: Float) -> Void {
    let line: String = this.ResolveLoc(locKey, fallbackLine);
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
      let entry: wref<JournalEntry> = jm.GetEntryByString(objPath, "gameJournalQuestObjective");
      if IsDefined(entry) {
        jm.TrackEntry(entry);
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

  public func SendLucySms(messageId: String, enableChoices: Bool) -> Void {
    let jm: ref<JournalManager> = GameInstance.GetJournalManager(this.GetGameInstance());
    if !IsDefined(jm) {
      return;
    }
    let contactPath: String = "contacts/edgerunners2078_lucy";
    let convPath: String = "contacts/edgerunners2078_lucy/conv_lucy_step1";
    let msgPath: String = s"\(convPath)/\(messageId)";

    jm.ChangeEntryState(contactPath, "gameJournalContact", gameJournalEntryState.Active, JournalNotifyOption.DoNotNotify);
    jm.ChangeEntryState(convPath, "gameJournalPhoneConversation", gameJournalEntryState.Active, JournalNotifyOption.DoNotNotify);
    jm.ChangeEntryState(msgPath, "gameJournalPhoneMessage", gameJournalEntryState.Active, JournalNotifyOption.Notify);

    if enableChoices {
      let groupPath: String = s"\(convPath)/ch_lucy_wait1";
      jm.ChangeEntryState(groupPath, "gameJournalPhoneChoiceGroup", gameJournalEntryState.Active, JournalNotifyOption.DoNotNotify);
      jm.ChangeEntryState(s"\(groupPath)/choice_lucy_wait", "gameJournalPhoneChoiceEntry", gameJournalEntryState.Active, JournalNotifyOption.DoNotNotify);
      jm.ChangeEntryState(s"\(groupPath)/choice_lucy_ignore", "gameJournalPhoneChoiceEntry", gameJournalEntryState.Active, JournalNotifyOption.DoNotNotify);
    }

    let player: ref<GameObject> = this.GetLocalPlayer();
    if IsDefined(player) {
      GameObject.PlaySoundEvent(player, n"ui_phone_sms");
    }
  }

  public func SendLucyWait2Sms(enableChoices: Bool) -> Void {
    let jm: ref<JournalManager> = GameInstance.GetJournalManager(this.GetGameInstance());
    if !IsDefined(jm) {
      return;
    }
    let contactPath: String = "contacts/edgerunners2078_lucy";
    let convPath: String = "contacts/edgerunners2078_lucy/conv_lucy_step1";
    jm.ChangeEntryState(contactPath, "gameJournalContact", gameJournalEntryState.Active, JournalNotifyOption.DoNotNotify);
    jm.ChangeEntryState(convPath, "gameJournalPhoneConversation", gameJournalEntryState.Active, JournalNotifyOption.DoNotNotify);
    jm.ChangeEntryState(s"\(convPath)/msg_lucy_wait2", "gameJournalPhoneMessage", gameJournalEntryState.Active, JournalNotifyOption.Notify);
    if enableChoices {
      let groupPath: String = s"\(convPath)/ch_lucy_wait2";
      jm.ChangeEntryState(groupPath, "gameJournalPhoneChoiceGroup", gameJournalEntryState.Active, JournalNotifyOption.DoNotNotify);
      jm.ChangeEntryState(s"\(groupPath)/choice_lucy_wait2_wait", "gameJournalPhoneChoiceEntry", gameJournalEntryState.Active, JournalNotifyOption.DoNotNotify);
      jm.ChangeEntryState(s"\(groupPath)/choice_lucy_wait2_ignore", "gameJournalPhoneChoiceEntry", gameJournalEntryState.Active, JournalNotifyOption.DoNotNotify);
    }
    let player: ref<GameObject> = this.GetLocalPlayer();
    if IsDefined(player) {
      GameObject.PlaySoundEvent(player, n"ui_phone_sms");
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
    this.ShowSubtitle("Viktor", n"Edgerunners2078_Sub_VikWakeup", "Easy there, V... Lucy had you dropped off with a fried neural port. Heist's off.", 5.5);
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
      gms.ClearGodMode(pid, n"Edgerunners2078_TeleportGuard");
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
    if IsDefined(fb) {
      fb.RegisterHudRoot(this.GetRootCompoundWidget());
    }
  }
  return res;
}

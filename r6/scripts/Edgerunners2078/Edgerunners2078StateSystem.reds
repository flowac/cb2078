module Edgerunners2078

public abstract class Edgerunners2078Facts {
  // Progression
  public static func Stage() -> CName { return n"edgerunners2078_stage"; }
  public static func WarmupCount() -> CName { return n"edgerunners2078_warmup_count"; }
  public static func HeistCalledOff() -> CName { return n"edgerunners2078_heist_called_off"; }
  public static func LucyWait1Ignored() -> CName { return n"edgerunners2078_lucy_wait1_ignored"; }
  public static func LucyWait2Ignored() -> CName { return n"edgerunners2078_lucy_wait2_ignored"; }
  public static func KnockoutPending() -> CName { return n"edgerunners2078_knockout_pending"; }

  // Cast, Prep & Branch State
  public static func KingDead() -> CName { return n"edgerunners2078_king_dead"; }
  public static func LucyWait1Disagreed() -> CName { return n"edgerunners2078_lucy_wait1_disagreed"; }
  public static func HasFlathead() -> CName { return n"edgerunners2078_has_flathead"; }
  public static func AllFoodsResolved() -> CName { return n"edgerunners2078_allfoods_resolved"; }
  public static func MeredithAmbushed() -> CName { return n"edgerunners2078_meredith_ambushed"; }
  public static func JudyWarned() -> CName { return n"edgerunners2078_judy_warned"; }

  // Step 3 Konpeki Plaza 2.0 State
  public static func KonpekiBranch() -> CName { return n"edgerunners2078_konpeki_branch"; }
  public static func KonpekiAlarm() -> CName { return n"edgerunners2078_konpeki_alarm"; }
  public static func FlatheadFried() -> CName { return n"edgerunners2078_flathead_fried"; }
  public static func HanakoMurderSeen() -> CName { return n"edgerunners2078_hanako_murder_seen"; }
  public static func NetrunnerBailed() -> CName { return n"edgerunners2078_netrunner_bailed"; }
  public static func KonpekiEscaped() -> CName { return n"edgerunners2078_konpeki_escaped"; }

  // Step 4 No-Tell Motel Fallout & Kiwi Finale State
  public static func RebeccaTeased() -> CName { return n"edgerunners2078_rebecca_teased"; }
  public static func RebeccaKilled() -> CName { return n"edgerunners2078_rebecca_killed"; }
  public static func TakemuraKnocked() -> CName { return n"edgerunners2078_takemura_knocked"; }
  public static func TakemuraDefeated() -> CName { return n"edgerunners2078_takemura_defeated"; }
  public static func MotelWaitDone() -> CName { return n"edgerunners2078_motel_wait_done"; }
  public static func MysteriousStrangerRevoked() -> CName { return n"edgerunners2078_mysterious_stranger_revoked"; }
  public static func KiwiVerdictDone() -> CName { return n"edgerunners2078_kiwi_verdict_done"; }
  public static func FlatlineReason() -> CName { return n"edgerunners2078_flatline_reason"; }

  // Overflow-Safe In-Game Clock
  public static func WaitActive() -> CName { return n"edgerunners2078_wait_active"; }
  public static func WaitTargetDay() -> CName { return n"edgerunners2078_wait_target_day"; }
  public static func WaitTargetSec() -> CName { return n"edgerunners2078_wait_target_sec"; }

  // Runtime Voice Pack Mode (0 = FrenchVanilla, 1 = Chatterbox, 2 = None; preserved across story resets)
  public static func VoicePackMode() -> CName { return n"edgerunners2078_voice_pack_mode"; }

  // Read-Only cb2076 Fact Bridge (never mutated in Step 1)
  public static func Bridge2076KiwiDead() -> CName { return n"edgerunners_kiwi_dead"; }
  public static func Bridge2076KiwiTrackerAccepted() -> CName { return n"edgerunners_kiwi_tracker_accepted"; }
}

public class Edgerunners2078StateSystem extends ScriptableSystem {
  public static func GetInstance(gi: GameInstance) -> ref<Edgerunners2078StateSystem> {
    let sc: ref<ScriptableSystemsContainer> = GameInstance.GetScriptableSystemsContainer(gi);
    if !IsDefined(sc) {
      return null;
    }
    return sc.Get(n"Edgerunners2078.Edgerunners2078StateSystem") as Edgerunners2078StateSystem;
  }

  private func GetQS() -> ref<QuestsSystem> {
    return GameInstance.GetQuestsSystem(this.GetGameInstance());
  }

  public func GetFactValue(factName: CName) -> Int32 {
    let qs: ref<QuestsSystem> = this.GetQS();
    if !IsDefined(qs) {
      return 0;
    }
    return qs.GetFact(factName);
  }

  public func SetFactValue(factName: CName, value: Int32) -> Void {
    let qs: ref<QuestsSystem> = this.GetQS();
    if IsDefined(qs) {
      qs.SetFact(factName, value);
    }
  }

  // ---------------------------------------------------------------------------
  // Progression & Cast Accessors (Int32-typed for clean future CET interop)
  // ---------------------------------------------------------------------------

  public func GetStageInt() -> Int32 {
    return this.GetFactValue(Edgerunners2078Facts.Stage());
  }

  public func SetStageInt(stage: Int32) -> Void {
    this.SetFactValue(Edgerunners2078Facts.Stage(), stage);
  }

  public func GetWarmupCount() -> Int32 {
    return this.GetFactValue(Edgerunners2078Facts.WarmupCount());
  }

  public func SetWarmupCount(count: Int32) -> Void {
    this.SetFactValue(Edgerunners2078Facts.WarmupCount(), count);
  }

  public func SetHeistCalledOff(value: Int32) -> Void {
    this.SetFactValue(Edgerunners2078Facts.HeistCalledOff(), value);
  }

  public func IsLucyWait1Ignored() -> Bool {
    return this.GetFactValue(Edgerunners2078Facts.LucyWait1Ignored()) >= 1;
  }

  public func SetLucyWait1Ignored(ignored: Bool) -> Void {
    this.SetFactValue(Edgerunners2078Facts.LucyWait1Ignored(), ignored ? 1 : 0);
  }

  public func IsKnockoutPending() -> Bool {
    return this.GetFactValue(Edgerunners2078Facts.KnockoutPending()) >= 1;
  }

  public func SetKnockoutPending(pending: Bool) -> Void {
    this.SetFactValue(Edgerunners2078Facts.KnockoutPending(), pending ? 1 : 0);
  }

  public func IsKingDead() -> Bool {
    return this.GetFactValue(Edgerunners2078Facts.KingDead()) >= 1;
  }

  public func SetKingDead(dead: Bool) -> Void {
    this.SetFactValue(Edgerunners2078Facts.KingDead(), dead ? 1 : 0);
  }

  public func SetDisagreedLucyWait1(disagreed: Bool) -> Void {
    this.SetFactValue(Edgerunners2078Facts.LucyWait1Disagreed(), disagreed ? 1 : 0);
  }

  public func HasFlathead() -> Bool {
    return this.GetFactValue(Edgerunners2078Facts.HasFlathead()) >= 1;
  }

  public func SetHasFlathead(hasBot: Bool) -> Void {
    this.SetFactValue(Edgerunners2078Facts.HasFlathead(), hasBot ? 1 : 0);
  }

  public func GetAllFoodsResolved() -> Int32 {
    return this.GetFactValue(Edgerunners2078Facts.AllFoodsResolved());
  }

  public func SetAllFoodsResolved(state: Int32) -> Void {
    this.SetFactValue(Edgerunners2078Facts.AllFoodsResolved(), state);
  }

  public func GetMeredithAmbushed() -> Int32 {
    return this.GetFactValue(Edgerunners2078Facts.MeredithAmbushed());
  }

  public func SetMeredithAmbushed(state: Int32) -> Void {
    this.SetFactValue(Edgerunners2078Facts.MeredithAmbushed(), state);
  }

  public func GetJudyWarned() -> Int32 {
    return this.GetFactValue(Edgerunners2078Facts.JudyWarned());
  }

  public func SetJudyWarned(state: Int32) -> Void {
    this.SetFactValue(Edgerunners2078Facts.JudyWarned(), state);
  }

  public func IsLucyWait2Ignored() -> Bool {
    return this.GetFactValue(Edgerunners2078Facts.LucyWait2Ignored()) >= 1;
  }

  public func SetLucyWait2Ignored(ignored: Bool) -> Void {
    this.SetFactValue(Edgerunners2078Facts.LucyWait2Ignored(), ignored ? 1 : 0);
  }

  public func GetKonpekiBranch() -> Int32 {
    return this.GetFactValue(Edgerunners2078Facts.KonpekiBranch());
  }

  public func SetKonpekiBranch(branch: Int32) -> Void {
    this.SetFactValue(Edgerunners2078Facts.KonpekiBranch(), branch);
  }

  public func IsKonpekiAlarmActive() -> Bool {
    return this.GetFactValue(Edgerunners2078Facts.KonpekiAlarm()) >= 1;
  }

  public func SetKonpekiAlarm(active: Bool) -> Void {
    this.SetFactValue(Edgerunners2078Facts.KonpekiAlarm(), active ? 1 : 0);
  }

  public func IsFlatheadFried() -> Bool {
    return this.GetFactValue(Edgerunners2078Facts.FlatheadFried()) >= 1;
  }

  public func SetFlatheadFried(fried: Bool) -> Void {
    this.SetFactValue(Edgerunners2078Facts.FlatheadFried(), fried ? 1 : 0);
  }

  public func GetHanakoMurderSeen() -> Int32 {
    return this.GetFactValue(Edgerunners2078Facts.HanakoMurderSeen());
  }

  public func SetHanakoMurderSeen(state: Int32) -> Void {
    this.SetFactValue(Edgerunners2078Facts.HanakoMurderSeen(), state);
  }

  public func HasNetrunnerBailed() -> Bool {
    return this.GetFactValue(Edgerunners2078Facts.NetrunnerBailed()) >= 1;
  }

  public func SetNetrunnerBailed(bailed: Bool) -> Void {
    this.SetFactValue(Edgerunners2078Facts.NetrunnerBailed(), bailed ? 1 : 0);
  }

  public func HasKonpekiEscaped() -> Bool {
    return this.GetFactValue(Edgerunners2078Facts.KonpekiEscaped()) >= 1;
  }

  public func SetKonpekiEscaped(escaped: Bool) -> Void {
    this.SetFactValue(Edgerunners2078Facts.KonpekiEscaped(), escaped ? 1 : 0);
  }

  public func IsRebeccaTeased() -> Bool {
    return this.GetFactValue(Edgerunners2078Facts.RebeccaTeased()) >= 1;
  }

  public func SetRebeccaTeased(teased: Bool) -> Void {
    this.SetFactValue(Edgerunners2078Facts.RebeccaTeased(), teased ? 1 : 0);
  }

  public func IsRebeccaKilled() -> Bool {
    return this.GetFactValue(Edgerunners2078Facts.RebeccaKilled()) >= 1;
  }

  public func SetRebeccaKilled(killed: Bool) -> Void {
    this.SetFactValue(Edgerunners2078Facts.RebeccaKilled(), killed ? 1 : 0);
  }

  public func HasTakemuraKnocked() -> Bool {
    return this.GetFactValue(Edgerunners2078Facts.TakemuraKnocked()) >= 1;
  }

  public func SetTakemuraKnocked(knocked: Bool) -> Void {
    this.SetFactValue(Edgerunners2078Facts.TakemuraKnocked(), knocked ? 1 : 0);
  }

  public func IsTakemuraDefeated() -> Bool {
    return this.GetFactValue(Edgerunners2078Facts.TakemuraDefeated()) >= 1;
  }

  public func SetTakemuraDefeated(defeated: Bool) -> Void {
    this.SetFactValue(Edgerunners2078Facts.TakemuraDefeated(), defeated ? 1 : 0);
  }

  public func IsMotelWaitDone() -> Bool {
    return this.GetFactValue(Edgerunners2078Facts.MotelWaitDone()) >= 1;
  }

  public func SetMotelWaitDone(done: Bool) -> Void {
    this.SetFactValue(Edgerunners2078Facts.MotelWaitDone(), done ? 1 : 0);
  }

  public func IsMysteriousStrangerRevoked() -> Bool {
    return this.GetFactValue(Edgerunners2078Facts.MysteriousStrangerRevoked()) >= 1;
  }

  public func SetMysteriousStrangerRevoked(revoked: Bool) -> Void {
    this.SetFactValue(Edgerunners2078Facts.MysteriousStrangerRevoked(), revoked ? 1 : 0);
  }

  public func IsKiwiVerdictDone() -> Bool {
    return this.GetFactValue(Edgerunners2078Facts.KiwiVerdictDone()) >= 1;
  }

  public func SetKiwiVerdictDone(done: Bool) -> Void {
    this.SetFactValue(Edgerunners2078Facts.KiwiVerdictDone(), done ? 1 : 0);
  }

  public func GetFlatlineReason() -> Int32 {
    return this.GetFactValue(Edgerunners2078Facts.FlatlineReason());
  }

  public func SetFlatlineReason(reasonCode: Int32) -> Void {
    this.SetFactValue(Edgerunners2078Facts.FlatlineReason(), reasonCode);
  }

  public func GetVoicePackMode() -> Int32 {
    let raw: Int32 = this.GetFactValue(Edgerunners2078Facts.VoicePackMode());
    if raw < 0 || raw > 2 {
      return 0;
    }
    return raw;
  }

  public func SetVoicePackMode(mode: Int32) -> Void {
    let clamped: Int32 = (mode >= 0 && mode <= 2) ? mode : 0;
    this.SetFactValue(Edgerunners2078Facts.VoicePackMode(), clamped);
  }

  // ---------------------------------------------------------------------------
  // Overflow-Safe Multi-Day GameTime Wait Clock (Days + SecondsOfDay)
  // ---------------------------------------------------------------------------

  public func GetWaitActive() -> Int32 {
    return this.GetFactValue(Edgerunners2078Facts.WaitActive());
  }

  public func StartWaitClock(waitId: Int32, durationSeconds: Int32) -> Void {
    let gi: GameInstance = this.GetGameInstance();
    let ts: ref<TimeSystem> = GameInstance.GetTimeSystem(gi);
    let qs: ref<QuestsSystem> = this.GetQS();
    if !IsDefined(ts) || !IsDefined(qs) {
      return;
    }
    let now: GameTime = ts.GetGameTime();
    let nowDay: Int32 = GameTime.Days(now);
    let nowSec: Int32 = GameTime.Hours(now) * 3600 + GameTime.Minutes(now) * 60 + GameTime.Seconds(now);
    let totalSec: Int32 = nowSec + Max(durationSeconds, 0);
    let extraDays: Int32 = totalSec / 86400;
    let targetSec: Int32 = totalSec % 86400;
    let targetDay: Int32 = nowDay + extraDays;

    qs.SetFact(Edgerunners2078Facts.WaitTargetDay(), targetDay);
    qs.SetFact(Edgerunners2078Facts.WaitTargetSec(), targetSec);
    qs.SetFact(Edgerunners2078Facts.WaitActive(), waitId);
  }

  public func ClearWaitClock() -> Void {
    let qs: ref<QuestsSystem> = this.GetQS();
    if !IsDefined(qs) {
      return;
    }
    qs.SetFact(Edgerunners2078Facts.WaitActive(), 0);
    qs.SetFact(Edgerunners2078Facts.WaitTargetDay(), 0);
    qs.SetFact(Edgerunners2078Facts.WaitTargetSec(), 0);
  }

  private func ComputeWaitRemainingSeconds(qs: ref<QuestsSystem>) -> Int32 {
    let ts: ref<TimeSystem> = GameInstance.GetTimeSystem(this.GetGameInstance());
    if !IsDefined(ts) {
      return 1;
    }
    let now: GameTime = ts.GetGameTime();
    let nowDay: Int32 = GameTime.Days(now);
    let nowSec: Int32 = GameTime.Hours(now) * 3600 + GameTime.Minutes(now) * 60 + GameTime.Seconds(now);
    let targetDay: Int32 = qs.GetFact(Edgerunners2078Facts.WaitTargetDay());
    let targetSec: Int32 = qs.GetFact(Edgerunners2078Facts.WaitTargetSec());

    if nowDay > targetDay || (nowDay == targetDay && nowSec >= targetSec) {
      return 0;
    }
    let dayDiff: Int32 = targetDay - nowDay;
    if dayDiff > 30 {
      return 2592000;
    }
    return dayDiff * 86400 + (targetSec - nowSec);
  }

  public func GetWaitRemainingSeconds() -> Int32 {
    let qs: ref<QuestsSystem> = this.GetQS();
    if !IsDefined(qs) || qs.GetFact(Edgerunners2078Facts.WaitActive()) <= 0 {
      return 0;
    }
    return this.ComputeWaitRemainingSeconds(qs);
  }

  public func IsWaitClockExpired() -> Bool {
    let qs: ref<QuestsSystem> = this.GetQS();
    if !IsDefined(qs) || qs.GetFact(Edgerunners2078Facts.WaitActive()) <= 0 {
      return false;
    }
    return this.ComputeWaitRemainingSeconds(qs) <= 0;
  }

  // ---------------------------------------------------------------------------
  // Read-Only cb2076 Fact Bridge
  // ---------------------------------------------------------------------------

  public func IsKiwiDeadFrom2076() -> Bool {
    return this.GetFactValue(Edgerunners2078Facts.Bridge2076KiwiDead()) >= 1;
  }

  public func HasMysteriousStrangerFrom2076() -> Bool {
    return this.GetFactValue(Edgerunners2078Facts.Bridge2076KiwiTrackerAccepted()) >= 1;
  }

  // Explicit Step 4 revocation beat ONLY (never called inside Reset2078StoryFacts)
  public func RevokeKiwiTrackerFrom2076() -> Void {
    this.SetFactValue(Edgerunners2078Facts.Bridge2076KiwiTrackerAccepted(), 0);
  }

  // ---------------------------------------------------------------------------
  // Full Step 1 Story Reset (never mutates cb2076 bridge facts)
  // ---------------------------------------------------------------------------

  public func Reset2078StoryFacts() -> Void {
    let qs: ref<QuestsSystem> = this.GetQS();
    if !IsDefined(qs) {
      return;
    }
    qs.SetFact(Edgerunners2078Facts.Stage(), 0);
    qs.SetFact(Edgerunners2078Facts.WarmupCount(), 0);
    qs.SetFact(Edgerunners2078Facts.HeistCalledOff(), 0);
    qs.SetFact(Edgerunners2078Facts.LucyWait1Ignored(), 0);
    qs.SetFact(Edgerunners2078Facts.LucyWait2Ignored(), 0);
    qs.SetFact(Edgerunners2078Facts.KnockoutPending(), 0);
    qs.SetFact(Edgerunners2078Facts.KingDead(), 0);
    qs.SetFact(Edgerunners2078Facts.LucyWait1Disagreed(), 0);
    qs.SetFact(Edgerunners2078Facts.HasFlathead(), 0);
    qs.SetFact(Edgerunners2078Facts.AllFoodsResolved(), 0);
    qs.SetFact(Edgerunners2078Facts.MeredithAmbushed(), 0);
    qs.SetFact(Edgerunners2078Facts.JudyWarned(), 0);
    qs.SetFact(Edgerunners2078Facts.KonpekiBranch(), 0);
    qs.SetFact(Edgerunners2078Facts.KonpekiAlarm(), 0);
    qs.SetFact(Edgerunners2078Facts.FlatheadFried(), 0);
    qs.SetFact(Edgerunners2078Facts.HanakoMurderSeen(), 0);
    qs.SetFact(Edgerunners2078Facts.NetrunnerBailed(), 0);
    qs.SetFact(Edgerunners2078Facts.KonpekiEscaped(), 0);
    qs.SetFact(Edgerunners2078Facts.RebeccaTeased(), 0);
    qs.SetFact(Edgerunners2078Facts.RebeccaKilled(), 0);
    qs.SetFact(Edgerunners2078Facts.TakemuraKnocked(), 0);
    qs.SetFact(Edgerunners2078Facts.TakemuraDefeated(), 0);
    qs.SetFact(Edgerunners2078Facts.MotelWaitDone(), 0);
    qs.SetFact(Edgerunners2078Facts.MysteriousStrangerRevoked(), 0);
    qs.SetFact(Edgerunners2078Facts.KiwiVerdictDone(), 0);
    qs.SetFact(Edgerunners2078Facts.FlatlineReason(), 0);
    qs.SetFact(Edgerunners2078Facts.WaitActive(), 0);
    qs.SetFact(Edgerunners2078Facts.WaitTargetDay(), 0);
    qs.SetFact(Edgerunners2078Facts.WaitTargetSec(), 0);
  }
}

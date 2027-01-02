module Edgerunners2078

import Codeware.Localization.ModLocalizationPackage
import Codeware.Localization.ModLocalizationProvider

public class Edgerunners2078LocalizationProvider extends ModLocalizationProvider {
  public static func GetInstance(gi: GameInstance) -> ref<Edgerunners2078LocalizationProvider> {
    let sc: ref<ScriptableSystemsContainer> = GameInstance.GetScriptableSystemsContainer(gi);
    if !IsDefined(sc) {
      return null;
    }
    return sc.Get(n"Edgerunners2078.Edgerunners2078LocalizationProvider") as Edgerunners2078LocalizationProvider;
  }

  public func GetPackage(language: CName) -> ref<ModLocalizationPackage> {
    if Equals(language, n"en-us") {
      return new Edgerunners2078EnglishPackage();
    }
    return null;
  }

  public func GetFallback() -> CName {
    return n"en-us";
  }
}

public class Edgerunners2078EnglishPackage extends ModLocalizationPackage {
  protected func DefineTexts() -> Void {
    this.DefineVoicePackTexts();
    this.DefineDialogTexts();
    this.DefineBannerAndReplyTexts();
    this.DefineFallbackSubTexts();
  }

  protected func DefineSubtitles() -> Void {
    this.DefineFrenchVanillaSubtitles();
    this.DefineChatterboxSubtitles();
    this.DefineGenderedVSubtitles();
  }

  private func DefineVoicePackTexts() -> Void {
    this.Text("Edgerunners2078_VO_pack_fv", "FrenchVanilla");
    this.Text("Edgerunners2078_VO_pack_cb", "Chatterbox");
    this.Text("Edgerunners2078_VO_pack_none", "None");
  }

  private func DefineDialogTexts() -> Void {
    this.Text("Edgerunners2078_Dlg_LucyWait1_Title", "Lucy");
    this.Text("Edgerunners2078_Dlg_LucyWait1_Accept", "[Accept] Call off Konpeki 2.0.");
    this.Text("Edgerunners2078_Dlg_LucyWait1_Disagree", "[Disagree] We're doing the heist anyway.");
    this.Text("Edgerunners2078_Dlg_AllFoods_Title", "Royce (All Foods)");
    this.Text("Edgerunners2078_Dlg_AllFoods_Grab", "[Grab Flathead] Take the bot by force.");
    this.Text("Edgerunners2078_Dlg_AllFoods_Skip", "[Skip Flathead] Leave it and head for Konpeki.");
    this.Text("Edgerunners2078_Dlg_Meredith_Title", "Meredith Stout");
    this.Text("Edgerunners2078_Dlg_Meredith_Ask", "[Ask about the lost convoy]");
    this.Text("Edgerunners2078_Dlg_Judy_Title", "Judy Alvarez");
    this.Text("Edgerunners2078_Dlg_Judy_Leave", "[Leave peacefully] Sorry to bother you, Judy.");
    this.Text("Edgerunners2078_Dlg_Judy_Refuse", "[Refuse to leave] I need Konpeki intel, Judy.");
    this.Text("Edgerunners2078_Dlg_LucyWait2_Title", "Lucy (Pre-Konpeki)");
    this.Text("Edgerunners2078_Dlg_LucyWait2_Accept", "[Back down] Call off Konpeki 2.0.");
    this.Text("Edgerunners2078_Dlg_LucyWait2_Refuse", "[Refuse] Push into Konpeki anyway.");
    this.Text("Edgerunners2078_Dlg_IgnoreWait2_Title", "Konpeki Plaza Approach");
    this.Text("Edgerunners2078_Dlg_IgnoreWait2_Push", "[Ignore Lucy] Head straight into Konpeki Plaza.");
    this.Text("Edgerunners2078_Dlg_KonpekiEnter_Title", "Konpeki Plaza Entrance");
    this.Text("Edgerunners2078_Dlg_KonpekiEnter_Go", "[Enter Konpeki Plaza] Start the infiltration.");
    this.Text("Edgerunners2078_Dlg_LobbyLift_Title", "Konpeki Lobby Lift");
    this.Text("Edgerunners2078_Dlg_LobbyLift_Go", "[Override Lift] Head up to Yorinobu's Penthouse (Z=308).");
    this.Text("Edgerunners2078_Dlg_Penthouse_Title", "Yorinobu's Penthouse Safe");
    this.Text("Edgerunners2078_Dlg_Penthouse_Hide", "[Check Safe & Hide Behind Screen]");
    this.Text("Edgerunners2078_Dlg_Penthouse_Inspect", "[Check Safe & Inspect Body]");
    this.Text("Edgerunners2078_Dlg_EscapeLift_Title", "Penthouse Escape Lift");
    this.Text("Edgerunners2078_Dlg_EscapeLift_Go", "[Take Lift Down to Lobby] Hard escape!");
    this.Text("Edgerunners2078_Dlg_EscapeExit_Title", "Konpeki Lobby Exit");
    this.Text("Edgerunners2078_Dlg_EscapeExit_Go", "[Breach Exit to Waterfront] Escape Konpeki Plaza.");
    this.Text("Edgerunners2078_Dlg_MotelRebecca_Title", "Rebecca (Room 204)");
    this.Text("Edgerunners2078_Dlg_MotelRebecca_Tease", "[Tease Rebecca] At least we didn't end up like David's last mission.");
    this.Text("Edgerunners2078_Dlg_MotelRebecca_Quiet", "[Let her vent] Stay quiet and catch your breath.");
    this.Text("Edgerunners2078_Dlg_MotelDoor_Title", "Room 204 Door (Takemura)");
    this.Text("Edgerunners2078_Dlg_MotelDoor_Open", "[Open the door for Takemura]");
    this.Text("Edgerunners2078_Dlg_MotelDoor_Brace", "[Don't open] Brace for breach!");
    this.Text("Edgerunners2078_Dlg_KiwiFinal_Title", "Kiwi (Final Verdict)");
    this.Text("Edgerunners2078_Dlg_KiwiFinal_Leave", "[Let Kiwi leave] Say nothing and walk away.");
    this.Text("Edgerunners2078_Dlg_KiwiFinal_Attack", "[Attack Kiwi] Draw on her.");
  }

  private func DefineBannerAndReplyTexts() -> Void {
    this.Text("Edgerunners2078_Banner_SystemCollapse", "SYSTEM COLLAPSE - NEURAL SHUTDOWN");
    this.Text("Edgerunners2078_Banner_HeistCalledOff", "KONPEKI 2.0 CALLED OFF");
    this.Text("Edgerunners2078_Banner_Step2Ready", "KONPEKI 2.0 PREP UNLOCKED");
    this.Text("Edgerunners2078_Banner_FlatheadAcquired", "FLATHEAD ACQUIRED");
    this.Text("Edgerunners2078_Banner_KonpekiReady", "KONPEKI PLAZA 2.0 READY");
    this.Text("Edgerunners2078_Banner_KonpekiAlarm", "KONPEKI LOCKDOWN - ALARM ACTIVE");
    this.Text("Edgerunners2078_Banner_NetrunnerBailed", "NETRUNNER BAILED - HARD ESCAPE");
    this.Text("Edgerunners2078_Banner_KonpekiEscaped", "ESCAPED KONPEKI - NO-TELL MOTEL NEXT");
    this.Text("Edgerunners2078_Banner_TakemuraFlatline", "TAKEMURA AMBUSH - FLATLINED");
    this.Text("Edgerunners2078_Banner_SynapseBurnout", "SYNAPSE BURNOUT - CRITICAL NEURAL FAILURE");
    this.Text("Edgerunners2078_Banner_MysteriousStrangerRevoked", "MYSTERIOUS STRANGER PERK REVOKED");
    this.Text("Edgerunners2078_Banner_QuestComplete", "EDGERUNNERS 2078 - COMPLETE");
    this.Text("Edgerunners2078_Journal_Reply_LucyWait", "Fine. I'll wait 30 minutes.", "Fine. I'll wait 30 minutes.");
    this.Text("Edgerunners2078_Journal_Reply_LucyIgnore", "Not happening, Lucy. We're moving to Konpeki prep.", "Not happening, Lucy. We're moving to Konpeki prep.");
    this.Text("Edgerunners2078_Journal_Reply_LucyWait2_Wait", "Fine. I'll wait here 30 minutes.", "Fine. I'll wait here 30 minutes.");
    this.Text("Edgerunners2078_Journal_Reply_LucyWait2_Ignore", "Too late, Lucy. We're going into Konpeki.", "Too late, Lucy. We're going into Konpeki.");
  }

  private func DefineFallbackSubTexts() -> Void {
    this.Text("Edgerunners2078_Sub_Warmup1_Start", "Alright V, King's got our flank -- let's clear these gonks fast!");
    this.Text("Edgerunners2078_Sub_Warmup1_Clear", "Clean sweep! Next warm-up is up at the Northside Crane Dockyard.");
    this.Text("Edgerunners2078_Sub_Warmup2_Start", "Dockyard's crawling with mercs. Stay sharp, King -- don't eat lead!");
    this.Text("Edgerunners2078_Sub_KingDown", "Shit! King's flatlined! We're finishing this without him!");
    this.Text("Edgerunners2078_Sub_Warmup2_Clear", "Two for two! Wait -- Lucy's blowing up your holo.");
    this.Text("Edgerunners2078_Sub_LucyArrive", "I told you to wait, V. Call off Konpeki 2.0 right now.");
    this.Text("Edgerunners2078_Sub_LucyAccept", "Smartest choice you've made all week. Stay out of Konpeki.");
    this.Text("Edgerunners2078_Sub_LucyDisagree", "Then you leave me no choice. Sleep it off at Vik's.");
    this.Text("Edgerunners2078_Sub_VikWakeup", "Easy there, V... Lucy had you dropped off with a fried neural port. Heist's off.");
    this.Text("Edgerunners2078_Sub_IgnoreWait", "Screw waiting around -- let's roll on All Foods and prep Konpeki 2.0!");
    this.Text("Edgerunners2078_Sub_AllFoods_Start", "Another Flathead?! You've got balls walking back onto my turf, V!");
    this.Text("Edgerunners2078_Sub_AllFoods_Grabbed", "Got the Flathead! Let's move on Konpeki Plaza!");
    this.Text("Edgerunners2078_Sub_AllFoods_Skipped", "No Flathead? Fine, we shoot our way in!");
    this.Text("Edgerunners2078_Sub_Meredith_Ambush", "Losing another convoy? Open fire -- waste this merc!");
    this.Text("Edgerunners2078_Sub_Judy_Warn", "Get out of my apartment, V. Now. I'm not helping you do Konpeki again.");
    this.Text("Edgerunners2078_Sub_Judy_Leave", "Good. Stay out of trouble, V.");
    this.Text("Edgerunners2078_Sub_Judy_Shoot", "I told you to leave! Take the hint!");
    this.Text("Edgerunners2078_Sub_Judy_Retreat", "And stay out!");
    this.Text("Edgerunners2078_Sub_LucyWait2_Arrive", "You actually came to Konpeki?! Are you trying to get everyone killed?! Call it off right now!");
    this.Text("Edgerunners2078_Sub_LucyWait2_Accept", "Good. Go home before Arasaka buries you.");
    this.Text("Edgerunners2078_Sub_LucyWait2_Refuse", "I warned you twice, V. Shutting you down.");
    this.Text("Edgerunners2078_Sub_LucyWait2_Ignored", "Lucy can yell all she wants -- Konpeki 2.0 is a go!");
    this.Text("Edgerunners2078_Sub_Konpeki_MetalDetector", "Whoops! Metal detector tripped -- guns hot, V!");
    this.Text("Edgerunners2078_Sub_Konpeki_FlatheadFried", "Security EMP'd the Flathead! Alarm's live -- push for the penthouse lift!");
    this.Text("Edgerunners2078_Sub_Konpeki_LoudPush", "No Flathead, no subtlety -- blast straight to the lift, V!");
    this.Text("Edgerunners2078_Sub_Penthouse_Hide", "Safe's completely empty! Shh -- someone's coming, behind the screen!");
    this.Text("Edgerunners2078_Sub_Yorinobu_Confront", "You clung to Father's ghosts too long, sister. Arasaka dies with you.");
    this.Text("Edgerunners2078_Sub_Hanako_Plea", "Yorinobu -- stop! What have you done?!");
    this.Text("Edgerunners2078_Sub_Penthouse_AlreadyDead", "Safe's bone dry and Hanako's already flatlined! Whole tower's locking down!");
    this.Text("Edgerunners2078_Sub_Netrunner_Bailed", "Code Red! Arasaka ICE is burning my deck -- I'm jacking out! You're on your own!");
    this.Text("Edgerunners2078_Sub_Konpeki_Escaped", "Made it out! Zero eddies, zero loot -- regroup at the No-Tell Motel!");
    this.Text("Edgerunners2078_Sub_Motel_RebeccaFuming", "Zero loot! Zero payout! We nearly got flatlined at Konpeki for NOTHING, V!");
    this.Text("Edgerunners2078_Sub_Motel_RebeccaSnaps", "Don't you EVER bring up David's last mission! I'm gonna paint Room 204 with you!");
    this.Text("Edgerunners2078_Sub_Motel_TakemuraKnock", "V! Open this door immediately! Arasaka knows you were in that penthouse!");
    this.Text("Edgerunners2078_Sub_Motel_TakemuraBreach", "Foolish merc. You should have stayed dead the first time.");
    this.Text("Edgerunners2078_Sub_Motel_WaitStart", "Takemura's down. Lay low in Room 204 for 30 minutes -- Lucy's watching the corridor cameras.");
    this.Text("Edgerunners2078_Sub_Kiwi_Verdict", "This message is from Lucy, though it goes for me as well. You are the most unprincipled, unrestrained merc I have ever met.");
    this.Text("Edgerunners2078_Sub_Kiwi_Insult", "Mysterious Stranger is revoked. Don't ever cross our path again, you reckless gonk.");
  }

  // Matches french-vanilla/manifest.txt (26 Edgerunners Qwen3-TTS + 17 Vanilla CP2077 Spoken Lines)
  private func DefineFrenchVanillaSubtitles() -> Void {
    this.Subtitle("Edgerunners2078_VO_fv_rebecca_001", "Alright V, King's got our flank -- let's clear these gonks fast!");
    this.Subtitle("Edgerunners2078_VO_fv_rebecca_002", "Clean sweep! Next warm-up is up at the Northside Crane Dockyard.");
    this.Subtitle("Edgerunners2078_VO_fv_rebecca_003", "Dockyard's crawling with mercs. Stay sharp, King -- don't eat lead!");
    this.Subtitle("Edgerunners2078_VO_fv_rebecca_004", "Shit! King's flatlined! We're finishing this without him!");
    this.Subtitle("Edgerunners2078_VO_fv_rebecca_005", "Two for two! Wait -- Lucy's blowing up your holo.");
    this.Subtitle("Edgerunners2078_VO_fv_rebecca_006", "Screw waiting around -- let's roll on All Foods and prep Konpeki 2.0!");
    this.Subtitle("Edgerunners2078_VO_fv_rebecca_007", "Got the Flathead! Let's move on Konpeki Plaza!");
    this.Subtitle("Edgerunners2078_VO_fv_rebecca_008", "No Flathead? Fine, we shoot our way in!");
    this.Subtitle("Edgerunners2078_VO_fv_rebecca_009", "Lucy can yell all she wants -- Konpeki 2.0 is a go!");
    this.Subtitle("Edgerunners2078_VO_fv_rebecca_010", "Whoops! Metal detector tripped -- guns hot, V!");
    this.Subtitle("Edgerunners2078_VO_fv_rebecca_011", "No Flathead, no subtlety -- blast straight to the lift, V!");
    this.Subtitle("Edgerunners2078_VO_fv_rebecca_012", "Safe's bone dry and Hanako's already flatlined! Whole tower's locking down!");
    this.Subtitle("Edgerunners2078_VO_fv_rebecca_013", "Made it out! Zero eddies, zero loot -- regroup at the No-Tell Motel!");
    this.Subtitle("Edgerunners2078_VO_fv_rebecca_014", "Zero loot! Zero payout! We nearly got flatlined at Konpeki for NOTHING, V!");
    this.Subtitle("Edgerunners2078_VO_fv_rebecca_015", "Don't you EVER bring up David's last mission! I'm gonna paint Room 204 with you!");
    this.Subtitle("Edgerunners2078_VO_fv_lucy_001", "I told you to wait, V. Call off Konpeki 2.0 right now.");
    this.Subtitle("Edgerunners2078_VO_fv_lucy_002", "Smartest choice you've made all week. Stay out of Konpeki.");
    this.Subtitle("Edgerunners2078_VO_fv_lucy_003", "Then you leave me no choice. Sleep it off at Vik's.");
    this.Subtitle("Edgerunners2078_VO_fv_lucy_004", "You actually came to Konpeki?! Are you trying to get everyone killed?! Call it off right now!");
    this.Subtitle("Edgerunners2078_VO_fv_lucy_005", "Good. Go home before Arasaka buries you.");
    this.Subtitle("Edgerunners2078_VO_fv_lucy_006", "I warned you twice, V. Shutting you down.");
    this.Subtitle("Edgerunners2078_VO_fv_kiwi_001", "This message is from Lucy, though it goes for me as well. You are the most unprincipled, unrestrained merc I have ever met.");
    this.Subtitle("Edgerunners2078_VO_fv_kiwi_002", "Mysterious Stranger is revoked. Don't ever cross our path again, you reckless gonk.");
    this.Subtitle("Edgerunners2078_VO_fv_king_001", "Security EMP'd the Flathead! Alarm's live -- push for the penthouse lift!");
    this.Subtitle("Edgerunners2078_VO_fv_king_002", "Safe's completely empty! Shh -- someone's coming, behind the screen!");
    this.Subtitle("Edgerunners2078_VO_fv_netrunner_001", "Code Red! Arasaka ICE is burning my deck -- I'm jacking out! You're on your own!");
    this.Subtitle("Edgerunners2078_VO_fv_viktor_001", "Eeaasy there. Don't move just yet.");
    this.Subtitle("Edgerunners2078_VO_fv_royce_001", "All right, you want the Flathead? I better see some eddies.");
    this.Subtitle("Edgerunners2078_VO_fv_meredith_001", "Try to fuck me in any way, and I'll be seeing you real soon.");
    this.Subtitle("Edgerunners2078_VO_fv_judy_001", "Got nothin' more to say to each other. Thought I made that clear.");
    this.Subtitle("Edgerunners2078_VO_fv_judy_002", "All right. Enough.");
    this.Subtitle("Edgerunners2078_VO_fv_judy_003", "I'm done playing around!");
    this.Subtitle("Edgerunners2078_VO_fv_judy_004", "Get lost.");
    this.Subtitle("Edgerunners2078_VO_fv_yorinobu_001", "Violent delights with violent ends...");
    this.Subtitle("Edgerunners2078_VO_fv_hanako_001", "What have you done?! Now you will have to face them all!");
    this.Subtitle("Edgerunners2078_VO_fv_takemura_001", "Get out. Let's not waste time.");
    this.Subtitle("Edgerunners2078_VO_fv_takemura_002", "I have eagerly awaited this!");
    this.Subtitle("Edgerunners2078_VO_fv_v_f_001", "We wait...");
    this.Subtitle("Edgerunners2078_VO_fv_v_m_001", "We wait...");
    this.Subtitle("Edgerunners2078_VO_fv_v_f_002", "All right, all right...");
    this.Subtitle("Edgerunners2078_VO_fv_v_m_002", "All right, all right...");
    this.Subtitle("Edgerunners2078_VO_fv_v_f_003", "Neutralized. Down to the last.");
    this.Subtitle("Edgerunners2078_VO_fv_v_m_003", "Neutralized. Down to the last.");
  }

  // Matches voice_txt/manifest.json (43 full custom script lines; used for Chatterbox and None modes)
  private func DefineChatterboxSubtitles() -> Void {
    this.Subtitle("Edgerunners2078_VO_cb_rebecca_001", "Alright V, King's got our flank -- let's clear these gonks fast!");
    this.Subtitle("Edgerunners2078_VO_cb_rebecca_002", "Clean sweep! Next warm-up is up at the Northside Crane Dockyard.");
    this.Subtitle("Edgerunners2078_VO_cb_rebecca_003", "Dockyard's crawling with mercs. Stay sharp, King -- don't eat lead!");
    this.Subtitle("Edgerunners2078_VO_cb_rebecca_004", "Shit! King's flatlined! We're finishing this without him!");
    this.Subtitle("Edgerunners2078_VO_cb_rebecca_005", "Two for two! Wait -- Lucy's blowing up your holo.");
    this.Subtitle("Edgerunners2078_VO_cb_rebecca_006", "Screw waiting around -- let's roll on All Foods and prep Konpeki 2.0!");
    this.Subtitle("Edgerunners2078_VO_cb_rebecca_007", "Got the Flathead! Let's move on Konpeki Plaza!");
    this.Subtitle("Edgerunners2078_VO_cb_rebecca_008", "No Flathead? Fine, we shoot our way in!");
    this.Subtitle("Edgerunners2078_VO_cb_rebecca_009", "Lucy can yell all she wants -- Konpeki 2.0 is a go!");
    this.Subtitle("Edgerunners2078_VO_cb_rebecca_010", "Whoops! Metal detector tripped -- guns hot, V!");
    this.Subtitle("Edgerunners2078_VO_cb_rebecca_011", "No Flathead, no subtlety -- blast straight to the lift, V!");
    this.Subtitle("Edgerunners2078_VO_cb_rebecca_012", "Safe's bone dry and Hanako's already flatlined! Whole tower's locking down!");
    this.Subtitle("Edgerunners2078_VO_cb_rebecca_013", "Made it out! Zero eddies, zero loot -- regroup at the No-Tell Motel!");
    this.Subtitle("Edgerunners2078_VO_cb_rebecca_014", "Zero loot! Zero payout! We nearly got flatlined at Konpeki for NOTHING, V!");
    this.Subtitle("Edgerunners2078_VO_cb_rebecca_015", "Don't you EVER bring up David's last mission! I'm gonna paint Room 204 with you!");
    this.Subtitle("Edgerunners2078_VO_cb_lucy_001", "I told you to wait, V. Call off Konpeki 2.0 right now.");
    this.Subtitle("Edgerunners2078_VO_cb_lucy_002", "Smartest choice you've made all week. Stay out of Konpeki.");
    this.Subtitle("Edgerunners2078_VO_cb_lucy_003", "Then you leave me no choice. Sleep it off at Vik's.");
    this.Subtitle("Edgerunners2078_VO_cb_lucy_004", "You actually came to Konpeki?! Are you trying to get everyone killed?! Call it off right now!");
    this.Subtitle("Edgerunners2078_VO_cb_lucy_005", "Good. Go home before Arasaka buries you.");
    this.Subtitle("Edgerunners2078_VO_cb_lucy_006", "I warned you twice, V. Shutting you down.");
    this.Subtitle("Edgerunners2078_VO_cb_kiwi_001", "This message is from Lucy, though it goes for me as well. You are the most unprincipled, unrestrained merc I have ever met.");
    this.Subtitle("Edgerunners2078_VO_cb_kiwi_002", "Mysterious Stranger is revoked. Don't ever cross our path again, you reckless gonk.");
    this.Subtitle("Edgerunners2078_VO_cb_king_001", "Security EMP'd the Flathead! Alarm's live -- push for the penthouse lift!");
    this.Subtitle("Edgerunners2078_VO_cb_king_002", "Safe's completely empty! Shh -- someone's coming, behind the screen!");
    this.Subtitle("Edgerunners2078_VO_cb_netrunner_001", "Code Red! Arasaka ICE is burning my deck -- I'm jacking out! You're on your own!");
    this.Subtitle("Edgerunners2078_VO_cb_viktor_001", "Easy there, V... Lucy had you dropped off with a fried neural port. Heist's off.");
    this.Subtitle("Edgerunners2078_VO_cb_royce_001", "Another Flathead?! You've got balls walking back onto my turf, V!");
    this.Subtitle("Edgerunners2078_VO_cb_meredith_001", "Losing another convoy? Open fire -- waste this merc!");
    this.Subtitle("Edgerunners2078_VO_cb_judy_001", "Get out of my apartment, V. Now. I'm not helping you do Konpeki again.");
    this.Subtitle("Edgerunners2078_VO_cb_judy_002", "Good. Stay out of trouble, V.");
    this.Subtitle("Edgerunners2078_VO_cb_judy_003", "I told you to leave! Take the hint!");
    this.Subtitle("Edgerunners2078_VO_cb_judy_004", "And stay out!");
    this.Subtitle("Edgerunners2078_VO_cb_yorinobu_001", "You clung to Father's ghosts too long, sister. Arasaka dies with you.");
    this.Subtitle("Edgerunners2078_VO_cb_hanako_001", "Yorinobu -- stop! What have you done?!");
    this.Subtitle("Edgerunners2078_VO_cb_takemura_001", "V! Open this door immediately! Arasaka knows you were in that penthouse!");
    this.Subtitle("Edgerunners2078_VO_cb_takemura_002", "Foolish merc. You should have stayed dead the first time.");
    this.Subtitle("Edgerunners2078_VO_cb_v_f_001", "Fine. I'll wait 30 minutes.");
    this.Subtitle("Edgerunners2078_VO_cb_v_m_001", "Fine. I'll wait 30 minutes.");
    this.Subtitle("Edgerunners2078_VO_cb_v_f_002", "Fine. I'll wait here 30 minutes.");
    this.Subtitle("Edgerunners2078_VO_cb_v_m_002", "Fine. I'll wait here 30 minutes.");
    this.Subtitle("Edgerunners2078_VO_cb_v_f_003", "Takemura's down. Lay low in Room 204 for 30 minutes -- Lucy's watching the corridor cameras.");
    this.Subtitle("Edgerunners2078_VO_cb_v_m_003", "Takemura's down. Lay low in Room 204 for 30 minutes -- Lucy's watching the corridor cameras.");
  }

  private func DefineGenderedVSubtitles() -> Void {
    this.Subtitle("Edgerunners2078_VO_fv_v_001", "We wait...", "We wait...");
    this.Subtitle("Edgerunners2078_VO_fv_v_002", "All right, all right...", "All right, all right...");
    this.Subtitle("Edgerunners2078_VO_fv_v_003", "Neutralized. Down to the last.", "Neutralized. Down to the last.");
    this.Subtitle("Edgerunners2078_VO_cb_v_001", "Fine. I'll wait 30 minutes.", "Fine. I'll wait 30 minutes.");
    this.Subtitle("Edgerunners2078_VO_cb_v_002", "Fine. I'll wait here 30 minutes.", "Fine. I'll wait here 30 minutes.");
    this.Subtitle("Edgerunners2078_VO_cb_v_003", "Takemura's down. Lay low in Room 204 for 30 minutes -- Lucy's watching the corridor cameras.", "Takemura's down. Lay low in Room 204 for 30 minutes -- Lucy's watching the corridor cameras.");
  }
}

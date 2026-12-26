module Edgerunners2078

// -----------------------------------------------------------------------------
// Pure ListChoiceData Builders (Value Structs Only, Zero `new` on RED4 Structs)
// -----------------------------------------------------------------------------

public abstract class Edgerunners2078DialogHub {
  public static func MakeQuestChoice(localizedName: String) -> ListChoiceData {
    let choice: ListChoiceData;
    choice.inputActionName = n"None";
    choice.localizedName = localizedName;
    ChoiceTypeWrapper.SetType(choice.type, gameinteractionsChoiceType.QuestImportant);
    return choice;
  }

  public static func BuildSingleChoiceList(choice0: String) -> array<ListChoiceData> {
    let choices: array<ListChoiceData>;
    ArrayPush(choices, Edgerunners2078DialogHub.MakeQuestChoice(choice0));
    return choices;
  }

  public static func BuildTwoChoiceList(choice0: String, choice1: String) -> array<ListChoiceData> {
    let choices: array<ListChoiceData>;
    ArrayPush(choices, Edgerunners2078DialogHub.MakeQuestChoice(choice0));
    ArrayPush(choices, Edgerunners2078DialogHub.MakeQuestChoice(choice1));
    return choices;
  }
}

// -----------------------------------------------------------------------------
// Anti-Wipe DialogChoiceHubs Wraps & SMS Reply Hook
// (Never bare GetGameInstance() inside UI/HUD controllers)
// -----------------------------------------------------------------------------

@wrapMethod(InteractionUIBase)
protected cb func OnDialogsData(value: Variant) -> Bool {
  let playerObj: ref<GameObject> = this.GetPlayerControlledObject();
  if IsDefined(playerObj) {
    let encSys: ref<Edgerunners2078EncounterSystem> = Edgerunners2078EncounterSystem.GetInstance(playerObj.GetGame());
    if IsDefined(encSys) && encSys.HasActiveCustomDialogHub() {
      let incoming: DialogChoiceHubs = FromVariant<DialogChoiceHubs>(value);
      if ArraySize(incoming.choiceHubs) == 0 {
        let customHubs: DialogChoiceHubs = encSys.GetActiveCustomDialogHubs();
        value = ToVariant(customHubs);
      }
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

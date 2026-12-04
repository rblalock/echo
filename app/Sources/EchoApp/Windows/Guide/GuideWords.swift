import Foundation

/// The permission guide's words.
enum GuideWords {
  static func label(_ number: Int, _ count: Int, _ name: String) -> String {
    String(
      localized: "\(number) of \(count) · \(name)",
      comment: "Permission guide: which permission, among those this place needs, with its name in System Settings"
    )
  }

  static let dragTitle = String(
    localized: "Drag Echo into the list",
    comment: "Permission guide: the title for Accessibility"
  )
  static let dragTitleTop = String(
    localized: "Drag Echo into the top list",
    comment: "Permission guide: the title for Screen Recording, whose pane has a second list for system audio only"
  )
  static let wellCaption = String(
    localized: "Drag this icon into System Settings.",
    comment: "Permission guide: under Echo's icon"
  )
  static let dragHelp = String(
    localized: "Drag Echo into the list in System Settings",
    comment: "Permission guide: Echo's icon's tooltip, which VoiceOver reads too"
  )
  static let iconName = String(localized: "Echo", comment: "Permission guide: Echo's icon, as VoiceOver names it")
  static let stepDrag = String(localized: "Drag Echo into the list.", comment: "Permission guide: a step")
  static let stepDragTop = String(
    localized: "Drag Echo into the top list.",
    comment: "Permission guide: a step, for Screen Recording"
  )
  static let orPlus = String(
    localized: "Or click + and choose Echo in Applications.",
    comment: "Permission guide: under the drag step, the other way"
  )
  static let stepSwitchAccessibility = String(
    localized: "Make sure Echo's switch is on.",
    comment: "Permission guide: a step, for Accessibility, which macOS turns on as Echo is added"
  )
  static let stepSwitch = String(localized: "Turn on Echo's switch.", comment: "Permission guide: a step")
  static let password = String(
    localized: "macOS may ask for your password.",
    comment: "Permission guide: under the switch step"
  )
  static let stepQuitReopen = String(
    localized: "Click Quit & Reopen.",
    comment: "Permission guide: a step, the button in macOS's sheet"
  )
  static let quitReopenDetail = String(
    localized: "Echo opens again and picks up here.",
    comment: "Permission guide: under the Quit & Reopen step"
  )
  static let alreadyOn = String(
    localized: "Already on there? Remove Echo with −, then drag it in again.",
    comment: "Permission guide: the rarer fix, under the steps"
  )
  static let staleTitle = String(
    localized: "Echo is listed, but still off",
    comment: "Permission guide: Echo's entry in the list doesn't count"
  )
  static let staleLine = String(
    localized: "An older copy of Echo left this entry behind.",
    comment: "Permission guide: under the title, when Echo's entry doesn't count"
  )
  static let stepRemove = String(
    localized: "Select Echo in the list and click −.",
    comment: "Permission guide: a step, removing the old entry"
  )
  static let stepAddAgain = String(localized: "Drag Echo in again.", comment: "Permission guide: a step")
  static let waiting = String(
    localized: "Waiting for you…",
    comment: "Permission guide: the status while the person acts in System Settings"
  )

  static func isOn(_ name: String) -> String {
    String(
      localized: "\(name) is on.",
      comment: "Permission guide: the status once a permission is on, with its name in System Settings"
    )
  }

  static let allSet = String(localized: "All set.", comment: "Permission guide: every permission is on")
  static let close = String(localized: "Close", comment: "Permission guide: closes it")
  static let moveFirst = String(
    localized: "Move Echo to Applications first, then open it from there.",
    comment: "Permission guide: Echo runs from where macOS moves a downloaded app"
  )

  static func step(_ number: Int, _ state: String, _ text: String) -> String {
    String(
      localized: "Step \(number), \(state), \(text)",
      comment: "Permission guide: a step as VoiceOver reads it, such as Step 1, done, Drag Echo into the list."
    )
  }

  static let stepDone = String(localized: "done", comment: "Permission guide: a step, as VoiceOver reads it")
  static let stepNow = String(localized: "now", comment: "Permission guide: the step to do now, as VoiceOver reads it")
  static let stepLater = String(localized: "later", comment: "Permission guide: a step after, as VoiceOver reads it")
}

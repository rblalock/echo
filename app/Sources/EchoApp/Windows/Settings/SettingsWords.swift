import Foundation

/// Settings' and Setup's words.
enum SettingsWords {
  static let title = String(localized: "Settings", comment: "The Settings window's title")
  static let sharing = String(localized: "Sharing", comment: "Settings pane")
  static let macs = String(localized: "Macs", comment: "Settings pane")
  static let otherSharing = String(localized: "Sharing", comment: "Settings: another Mac found that is shared")
  static let picture = String(localized: "Picture", comment: "Settings pane")
  static let keyboard = String(localized: "Keyboard", comment: "Settings pane")
  static let about = String(localized: "About", comment: "Settings pane")
  static let share = String(localized: "Share this Mac", comment: "Settings: the sharing switch")
  static let shareDetail = String(
    localized: "Your approved Macs can see and use it.",
    comment: "Settings: what sharing does"
  )
  static let nameTitle = String(localized: "Shown to your other Macs as", comment: "Settings: this Mac's name")
  static let newMacs = String(localized: "New Macs can", comment: "Settings: what a new Mac may do")
  static let newMacsDetail = String(
    localized: "Each new Mac still asks you first.",
    comment: "Settings: under New Macs can"
  )
  static let watchAndControl = String(localized: "Watch and control", comment: "Settings: New Macs can")
  static let onlyWatch = String(localized: "Only watch", comment: "Settings: New Macs can")
  static let screenRecording = String(localized: "Screen Recording", comment: "A permission")
  static let screenRecordingDetail = String(
    localized: "So your other Macs can see this screen.",
    comment: "What Screen Recording is for"
  )
  static let accessibility = String(localized: "Accessibility", comment: "A permission")
  static let accessibilityDetail = String(
    localized: "So they can click and type here, and ⌘Space reaches them.",
    comment: "What Accessibility is for"
  )
  static let turnedDown = String(
    localized: """
      Turn on Echo in Privacy & Security. If it already shows as on, remove it with −, then turn it on again.
      """,
    // An entry left by an Echo signed differently looks on, but no longer counts.
    comment: "A permission asked for and still off"
  )
  static let turnedDownReopen = String(
    localized: """
      Turn on Echo in Privacy & Security, then reopen Echo. If it already shows as on, remove it with −, then turn it \
      on again.
      """,
    comment: "Screen Recording asked for and not yet seen as on"
  )
  static let reopen = String(localized: "Reopen", comment: "Reopens Echo")
  static let on = String(localized: "On", comment: "A permission that is allowed")
  static let allow = String(localized: "Allow…", comment: "Asks for a permission")
  static let openSettings = String(localized: "Open Settings", comment: "Opens Privacy & Security")
  static let openAtLogin = String(localized: "Open at login", comment: "Settings switch")
  static let openAtLoginDetail = String(
    localized: "Keeps Echo ready in the menu bar.",
    comment: "Settings: under Open at login"
  )
  static let noRemembered = String(
    localized: "None yet. A Mac you allow from the prompt is listed here.",
    comment: "Settings: no remembered Macs"
  )
  static let rememberedTitle = String(
    localized: "Allowed to open this Mac",
    comment: "Settings: the Macs that may open this one"
  )
  static let othersTitle = String(localized: "Other Macs", comment: "Settings: the other Macs found")
  static let openedTitle = String(localized: "Opened from this Mac", comment: "Settings: the Macs this one opens")
  static let noOpened = String(
    localized: "None yet. A Mac you open from the menu bar is listed here once paired.",
    comment: "Settings: no Mac opened from this one"
  )
  static let openedFootnote = String(
    localized: "This Mac opens these as paired. Forget one whose Echo was installed again, then open it to pair again.",
    comment: "Settings: under the Macs this one opens"
  )
  static let forgetOpenedDetail = String(
    localized:
      "If Echo was installed again there, opening it pairs again with a code. Otherwise forget this Mac there too.",
    comment: "Settings: what forgetting a Mac this one opens does"
  )
  static let noOthers = String(
    localized: "None found. Echo looks on Tailscale and your local network.",
    comment: "Settings: no other Mac found"
  )
  static let rememberedFootnote = String(
    localized: "These Macs open this one without asking. Forget one and it has to ask again.",
    comment: "Settings: under the remembered Macs"
  )
  static let canControl = String(localized: "Can control", comment: "Settings: a remembered Mac")
  static let canWatch = String(localized: "Can watch", comment: "Settings: a remembered Mac")
  static let forget = String(localized: "Forget", comment: "Settings: forgets a Mac")
  static let reopening = String(localized: "Reopening…", comment: "Settings: Echo is opening again")
  static let openAtLoginFailed = String(
    localized: "macOS didn't take the change. Move Echo to Applications, then try again.",
    comment: "Settings: Open at Login couldn't change"
  )
  static let forgetDetail = String(
    localized: "It has to ask again, and be allowed here, before it opens this Mac.",
    comment: "Settings: what forgetting a Mac does"
  )

  static func forgetQuestion(_ name: String) -> String {
    String(localized: "Forget \(name)?", comment: "Settings: asked before forgetting a Mac")
  }
  static let showStats = String(localized: "Show stats", comment: "Settings switch")
  static let showStatsDetail = String(
    localized: "Delay, frames, size and data over the picture.",
    comment: "Settings: under Show stats"
  )
  static let systemShortcuts = String(localized: "Send system shortcuts", comment: "Settings switch")
  static let systemShortcutsDetail = String(
    localized: "⌘Space, ⌘Tab and Mission Control go to the other Mac.",
    comment: "Settings: under Send system shortcuts"
  )
  static let takeControl = String(localized: "Take or give back control", comment: "Settings: the control shortcut")
  static let shortcutsOn = String(
    localized: "Sending system shortcuts needs Accessibility on this Mac. It is on.",
    comment: "Settings: Keyboard footnote"
  )
  static let shortcutsOff = String(
    localized: "Sending system shortcuts needs Accessibility on this Mac. Turn it on in Sharing.",
    comment: "Settings: Keyboard footnote"
  )
  static let aboutNote = String(
    localized: "Your screen goes straight from Mac to Mac.\nEcho has no account and no servers.",
    comment: "About"
  )

  static func version(_ version: String, _ build: String) -> String {
    String(localized: "Version \(version) (\(build))", comment: "About: the app's version")
  }
}

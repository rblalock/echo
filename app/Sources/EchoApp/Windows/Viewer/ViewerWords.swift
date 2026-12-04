import Foundation

/// The viewer window's words.
enum ViewerWords {
  /// The shortcut that takes control and gives it back, as a key cap shows it.
  static let controlKeys = String(localized: "⌘ Esc", comment: "The shortcut that takes control and gives it back")
  static let watch = String(localized: "Watch", comment: "Viewer: watch only")
  static let control = String(localized: "Control", comment: "Viewer: control the other Mac")
  static let stats = String(localized: "Stats", comment: "Viewer: shows the stats")
  static let fit = String(localized: "Fit", comment: "Viewer: the whole screen in the window")
  static let actual = String(localized: "100%", comment: "Viewer: one pixel there per pixel here")
  static let fullScreen = String(localized: "Full Screen", comment: "Viewer: fills this screen with the picture")
  static let exitFullScreen = String(localized: "Exit Full Screen", comment: "Viewer: leaves full screen")
  static let modeLabel = String(localized: "Watch or control", comment: "Viewer: VoiceOver's name for Watch · Control")
  static let scaleLabel = String(localized: "Picture size", comment: "Viewer: VoiceOver's name for Fit · 100%")
  static let disconnect = String(localized: "Disconnect", comment: "Viewer: ends the session")
  static let cancel = String(localized: "Cancel", comment: "Viewer: stops connecting")
  static let close = String(localized: "Close", comment: "Viewer: closes the window after the visit ended")
  static let openAgain = String(
    localized: "Open Again",
    comment: "Viewer: opens the Mac again after it ended the visit"
  )
  static let tryAgain = String(
    localized: "Try Again",
    comment: "Viewer: connects again, or asks for the picture again, after something failed"
  )
  static let askAgain = String(localized: "Ask Again", comment: "Viewer: asks again after the other Mac said no")
  static let pairAgain = String(
    localized: "Pair Again…",
    comment: "Viewer: forgets the Mac paired at that address and pairs again, comparing a code"
  )
  static let downloadUpdate = String(
    localized: "Download Update",
    comment: "Viewer: opens the page Echo is downloaded from"
  )
  static let theyDontMatch = String(
    localized: "They Don't Match",
    comment: "Viewer: the code here isn't the one the other Mac shows"
  )
  static let codesMatch = String(localized: "They Match", comment: "Viewer: the codes on both Macs are the same")
  static let watching = String(localized: "Watching", comment: "Viewer state")
  static let controlling = String(localized: "Controlling", comment: "Viewer state")
  static let connectingState = String(localized: "Connecting…", comment: "Viewer state")
  static let waitingState = String(localized: "Waiting for approval", comment: "Viewer state")
  static let reconnectingState = String(localized: "Reconnecting", comment: "Viewer state")
  static let notAnsweringState = String(localized: "Not answering", comment: "Viewer state")
  static let lockedState = String(localized: "Locked", comment: "Viewer state")
  static let watchingOnlyState = String(localized: "Watching only", comment: "Viewer state")
  static let noPictureState = String(localized: "No picture", comment: "Viewer state")
  static let stoppedState = String(localized: "Ended", comment: "Viewer state: the other Mac ended the visit")
  static let cantReachState = String(localized: "Can't reach", comment: "Viewer state: the other Mac never answered")
  static let lostState = String(localized: "Connection lost", comment: "Viewer state: two minutes of tries ran out")
  static let notAllowedState = String(localized: "Not allowed", comment: "Viewer state: the other Mac said no")
  static let lostPairingState = String(localized: "Not paired", comment: "Viewer state: this Mac lost its pairing")
  static let otherKeyState = String(
    localized: "Not the paired Mac",
    comment: "Viewer state: the Mac at that address answered with another key"
  )
  static let needsUpdateState = String(
    localized: "Needs an update",
    comment: "Viewer state: the other Mac has a newer Echo than this one"
  )
  static let otherVersionState = String(
    localized: "Other version",
    comment: "Viewer state: the other Mac has an older Echo than this one"
  )
  static let codesDifferState = String(
    localized: "Codes didn't match",
    comment: "Viewer state: the person here said the codes differ"
  )
  static let connectingBody = String(localized: "This takes a moment the first time.", comment: "Viewer: connecting")
  static let reconnecting = String(
    localized: "Reconnecting…",
    comment: "Viewer: chip over a paused picture, and the wait while Echo reopens on the other Mac"
  )
  static let reconnectingDetail = String(
    localized: "The picture is paused. Nothing you type is sent.",
    comment: "Viewer: under Reconnecting"
  )
  static let otherKeyBody = String(
    localized:
      "It answered with a different key, as it does after Echo is installed again. Pair again only if you know that happened.",
    comment: "Viewer: under the other-key title"
  )
  static let reopeningBody = String(
    localized: "Screen Recording is on. This window reconnects as soon as Echo is back.",
    comment: "Viewer: under Echo is reopening on the other Mac"
  )
  static let cantDecodeBody = String(
    localized: "What arrived couldn't be shown here.",
    comment: "Viewer: the picture doesn't decode on this Mac"
  )
  static let cantDecodeHelp = String(
    localized: "If it keeps failing, restart this Mac.",
    comment: "Viewer: help line when the picture doesn't decode on this Mac"
  )
  static let cantDrawTitle = String(
    localized: "This Mac can't draw other screens",
    comment: "Viewer: this Mac's graphics can't draw the picture"
  )
  static let thisMacShows = String(localized: "This Mac shows", comment: "Viewer: over the code this Mac shows")
  static let nothingShared = String(
    localized: "Nothing was shared",
    comment: "Viewer: the person here said the codes differ"
  )
  static let givesBack = String(localized: "gives back", comment: "Viewer: control note, after the key")
  static let delay = String(localized: "Delay", comment: "Stats: screen there to screen here")
  static let frames = String(localized: "Frames", comment: "Stats: frames shown a second")
  static let picture = String(localized: "Picture", comment: "Stats: the picture's size in pixels")
  static let data = String(localized: "Data", comment: "Stats: picture data a second")
  static let roundTrip = String(localized: "Round trip", comment: "Stats: network round trip")
  static let encode = String(localized: "Encode", comment: "Stats: capture to encoded, on the other Mac")
  static let network = String(localized: "Network", comment: "Stats: encoded there to received here")
  static let decode = String(localized: "Decode", comment: "Stats: received to decoded")
  static let draw = String(localized: "Draw", comment: "Stats: decoded to on screen")
  static let quality = String(localized: "Quality", comment: "Stats: the encoder's quantizer")
  static let late = String(localized: "Late", comment: "Stats: pictures slower than 150 ms, last 5 seconds")
  static let none = String(localized: "–", comment: "Stats: nothing measured yet")

  /// What the pointer resting on Watch or Control shows: its name and the shortcut that switches between them.
  static func modeHelp(_ title: String) -> String {
    String(
      localized: "\(title)  ⌘Esc",
      comment: "Viewer: help on Watch or Control, with the shortcut that switches between them"
    )
  }

  static func stopped(_ name: String) -> String {
    String(localized: "\(name) ended the session", comment: "Viewer: the other Mac ended the session")
  }

  static func stoppedBody(_ name: String) -> String {
    String(
      localized: "It was stopped on \(name). You can open it again while it's shared.",
      comment: "Viewer: under the other Mac ended the session"
    )
  }

  static func cantReach(_ name: String) -> String {
    String(localized: "Can't reach \(name)", comment: "Viewer: the other Mac never answered")
  }

  static func cantReachBody(_ name: String) -> String {
    String(
      localized: "Make sure \(name) is awake, with Echo open and Share this Mac on.",
      comment: "Viewer: under Can't reach"
    )
  }

  static func lost(_ name: String) -> String {
    String(localized: "Lost the connection to \(name)", comment: "Viewer: two minutes of tries after a drop ran out")
  }

  static func lostBody(_ name: String) -> String {
    String(
      localized: "Echo tried for 2 minutes. Make sure \(name) is awake and online.",
      comment: "Viewer: under Lost the connection"
    )
  }

  static func notAllowed(_ name: String) -> String {
    String(localized: "\(name) didn't allow this Mac", comment: "Viewer: the other Mac said no")
  }

  static func notAllowedBody(_ name: String) -> String {
    String(
      localized: "Nobody allowed it there in time. Ask again when someone is at \(name).",
      comment: "Viewer: under the other Mac didn't allow this Mac"
    )
  }

  static func lostPairing(_ name: String) -> String {
    String(localized: "\(name) needs to pair again", comment: "Viewer: this Mac lost its pairing")
  }

  static func lostPairingBody(_ name: String, _ thisMac: String) -> String {
    String(
      localized: "This Mac lost its pairing. On \(name), forget \(thisMac), then try again.",
      comment: "Viewer: under the lost-pairing title; the second name is this Mac's"
    )
  }

  static func onMac(_ name: String) -> String {
    String(localized: "On \(name):", comment: "Viewer: help line's lead, before a path in Echo's Settings there")
  }

  static func forgetPath(_ thisMac: String) -> String {
    String(
      localized: "Echo Settings › Macs › \(thisMac) › Forget",
      comment: "Viewer: help line's path to forget this Mac on the other Mac"
    )
  }

  static func otherKey(_ name: String) -> String {
    String(localized: "This may not be your \(name)", comment: "Viewer: the Mac answered with another key")
  }

  static func newerThere(_ name: String) -> String {
    String(localized: "Update Echo to open \(name)", comment: "Viewer: the other Mac's Echo is newer")
  }

  static func newerThereBody(_ name: String) -> String {
    String(
      localized: "\(name) has a newer Echo than this Mac. Download the update, then try again.",
      comment: "Viewer: under the newer-version title"
    )
  }

  static func olderThere(_ name: String) -> String {
    String(localized: "\(name) needs a newer Echo", comment: "Viewer: the other Mac's Echo is older")
  }

  static func olderThereBody(_ name: String) -> String {
    String(
      localized: "\(name) has an older Echo than this Mac. Update it there, then try again.",
      comment: "Viewer: under the older-version title"
    )
  }

  static func noPicture(_ name: String) -> String {
    String(localized: "\(name) can't share its screen yet", comment: "Viewer: no Screen Recording there")
  }

  static func noPictureBody(_ name: String) -> String {
    String(
      localized: "Someone on \(name) needs to turn on Screen Recording for Echo. This window picks up by itself.",
      comment: "Viewer: under the other Mac can't share its screen"
    )
  }

  static func waitingFor(_ name: String) -> String {
    String(
      localized: "Waiting for \(name)…",
      comment: "Viewer: the wait while Screen Recording is off there, and the chip while the other Mac doesn't answer"
    )
  }

  static func reopening(_ name: String) -> String {
    String(localized: "Echo is reopening on \(name)", comment: "Viewer: Echo quits and opens again on the other Mac")
  }

  static func pictureStopped(_ name: String) -> String {
    String(localized: "The picture stopped on \(name)", comment: "Viewer: the picture stopped")
  }

  static func pictureStoppedBody(_ name: String) -> String {
    String(
      localized: "Something went wrong on \(name)'s side.",
      comment: "Viewer: under the picture stopped, for a reason other than Screen Recording"
    )
  }

  static func pictureStoppedHelp(_ name: String) -> String {
    String(
      localized: "If it keeps stopping, quit and reopen Echo on \(name).",
      comment: "Viewer: help line when the picture stopped on the other Mac"
    )
  }

  static func cantDecode(_ name: String) -> String {
    String(localized: "This Mac can't show \(name)'s picture", comment: "Viewer: the picture doesn't decode here")
  }

  static func cantDraw(_ name: String) -> String {
    String(
      localized: "Its graphics can't draw the picture Echo receives, so it can't open \(name).",
      comment: "Viewer: under this Mac can't draw other screens"
    )
  }

  static func connecting(_ name: String) -> String {
    String(localized: "Connecting to \(name)", comment: "Viewer: connecting")
  }

  static func stillConnecting(_ name: String) -> String {
    String(localized: "Still connecting to \(name)", comment: "Viewer: connecting has taken 10 seconds")
  }

  static func awakeAndOnline(_ name: String) -> String {
    String(
      localized: "Make sure \(name) is awake and online.",
      comment: "Viewer: under Still connecting"
    )
  }

  static func checkCode(_ name: String) -> String {
    String(localized: "Check the code on \(name)", comment: "Viewer: pairing, compare the code on both Macs")
  }

  static func checkCodeBody(_ name: String) -> String {
    String(
      localized: "If \(name) shows the same code, click They Match, then Allow on \(name).",
      comment: "Viewer: under Check the code"
    )
  }

  static func waitingTitle(_ name: String) -> String {
    String(
      localized: "Waiting for \(name)",
      comment: "Viewer: waiting for Allow on the other Mac; also the state while Screen Recording is off there"
    )
  }

  static func clickAllowThere(_ name: String) -> String {
    String(
      localized: "Someone at \(name) needs to click Allow.",
      comment: "Viewer: under Waiting for, after the codes matched"
    )
  }

  static func codeMatched(_ code: String) -> String {
    String(localized: "Code \(code) matched", comment: "Viewer: the wait for Allow, with the code compared")
  }

  static func codesDifferBody(_ name: String) -> String {
    String(
      localized:
        "The codes didn't match, so this Mac didn't connect. If they differ again, the Mac at that address may not be \(name).",
      comment: "Viewer: under Nothing was shared"
    )
  }

  static func stillTrying(_ name: String) -> String {
    String(
      localized: "Still trying for up to 2 minutes. Make sure \(name) is awake and online.",
      comment: "Viewer: under Reconnecting, after 15 seconds"
    )
  }

  static func stoppedAnswering(_ name: String) -> String {
    String(
      localized: "\(name) has stopped answering. Nothing you type is sent.",
      comment: "Viewer: under Waiting for, when the other Mac hasn't answered for 15 seconds"
    )
  }

  static func locked(_ name: String) -> String {
    String(localized: "\(name) is locked", comment: "Viewer: the other Mac is locked")
  }

  static func lockedBody(_ name: String) -> String {
    String(
      localized: "Unlock it on \(name) and the picture comes back by itself.",
      comment: "Viewer: under the other Mac is locked"
    )
  }

  static func waitingToUnlock(_ name: String) -> String {
    String(localized: "Waiting for \(name) to unlock…", comment: "Viewer: the wait while the other Mac is locked")
  }

  static func display(_ number: Int) -> String {
    String(localized: "Display \(number)", comment: "Viewer: a display with no name, by its place in the list")
  }

  static func controlNote(_ name: String) -> String {
    String(localized: "Your keys and clicks go to \(name)", comment: "Viewer: control note, before the key")
  }

  static func needsAccessibility(_ name: String) -> String {
    String(
      localized: "To control \(name), turn on Accessibility for Echo there.",
      comment: "Viewer: the other Mac lacks Accessibility"
    )
  }

  static func watchOnly(_ name: String) -> String {
    String(localized: "\(name) lets you watch, not control.", comment: "Viewer: the other Mac allowed watching only")
  }

  static func clipboardNotAllowed(_ name: String) -> String {
    String(
      localized: "To copy from \(name), set Echo to Allow in Paste from Other Apps there.",
      comment: "Viewer: macOS there would ask before Echo reads the clipboard"
    )
  }

  static func delay(_ median: String, slowest: String) -> String {
    String(localized: "\(median) · \(slowest)", comment: "Stats: the typical delay, then the slowest twentieth's")
  }

  // The picture's sharpness in a word, then the encoder's number for it, lower being sharper.
  private static let sharpUpTo: UInt8 = 24
  private static let clearUpTo: UInt8 = 34

  static func qp(_ value: UInt8) -> String {
    let word =
      value <= sharpUpTo
      ? String(localized: "Sharp", comment: "Stats: picture quality")
      : value <= clearUpTo
        ? String(localized: "Clear", comment: "Stats: picture quality")
        : String(localized: "Soft", comment: "Stats: picture quality")
    return String(localized: "\(word) · \(String(value))", comment: "Stats: quality in a word, then its number")
  }

  static func lateFrames(_ count: Int) -> String {
    String(localized: "\(count) in 5 s", comment: "Stats: how many pictures were late in the last 5 seconds")
  }

  static func perSecond(_ count: Int) -> String {
    String(localized: "\(count) fps", comment: "Stats: frames a second")
  }

  static func size(_ width: UInt32, _ height: UInt32) -> String {
    String(localized: "\(String(width)) × \(String(height))", comment: "Stats: the picture's size in pixels")
  }

  static func bytes(_ size: String) -> String {
    String(localized: "\(size)/s", comment: "Stats: bytes a second")
  }
}

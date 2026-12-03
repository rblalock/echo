import Foundation

/// The viewer window's words.
enum ViewerWords {
  static let cantDraw = String(
    localized: "This Mac's graphics can't show the other Mac's screen.",
    comment: "Viewer: why this Mac can't draw the picture"
  )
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
  static let close = String(localized: "Close", comment: "Viewer: closes after it ended")
  static let watching = String(localized: "Watching", comment: "Viewer state")
  static let controlling = String(localized: "Controlling", comment: "Viewer state")
  static let connectingState = String(localized: "Connecting…", comment: "Viewer state")
  static let waitingState = String(localized: "Waiting for approval", comment: "Viewer state")
  static let reconnectingState = String(localized: "Reconnecting", comment: "Viewer state")
  static let lockedState = String(localized: "Locked", comment: "Viewer state")
  static let watchingOnlyState = String(localized: "Watching only", comment: "Viewer state")
  static let noPictureState = String(localized: "No picture", comment: "Viewer state")
  static let cantReachState = String(localized: "Can't reach", comment: "Viewer state")
  static let notApprovedState = String(localized: "Not approved", comment: "Viewer state")
  static let connectingBody = String(localized: "This takes a moment the first time.", comment: "Viewer: connecting")
  static let reconnecting = String(localized: "Reconnecting…", comment: "Viewer: chip over a paused picture")
  static let notAnsweringState = String(localized: "Not answering", comment: "Viewer state")

  /// What the pointer resting on Watch or Control shows: its name and the shortcut that switches between them.
  static func modeHelp(_ title: String) -> String {
    String(
      localized: "\(title)  ⌘Esc",
      comment: "Viewer: help on Watch or Control, with the shortcut that switches between them"
    )
  }

  static func oneAtATime(_ name: String) -> String {
    String(
      localized: "Echo opens one Mac at a time. Disconnect from \(name) first.",
      comment: "Viewer: another Mac was asked for during a visit"
    )
  }

  static func notAnswering(_ name: String) -> String {
    String(localized: "Waiting for \(name)…", comment: "Viewer: chip while the other Mac doesn't answer")
  }

  static let reconnectingDetail = String(
    localized: "The picture is paused. Nothing you type is sent.",
    comment: "Viewer: under Reconnecting"
  )
  static let lockedBody = String(
    localized: "Unlock it on that Mac. The picture comes back by itself.",
    comment: "Viewer: the other Mac is locked"
  )
  static let noPictureBody = String(
    localized: "On that Mac, open Echo and turn on Screen Recording.",
    comment: "Viewer: the other Mac can't share its screen"
  )
  static let cantReachBody = String(
    localized: "Check that it is on and has Echo open, with Share this Mac on.",
    comment: "Viewer: the other Mac didn't answer"
  )
  static let notApprovedBody = String(
    localized:
      "It wasn't allowed there: someone clicked Don't Allow, nobody answered in time, or too many Macs asked this minute.",
    comment: "Viewer: the other Mac declined"
  )
  static let askAgain = String(localized: "Ask again", comment: "Viewer: tries again after a no")
  static let cantDecodeBody = String(
    localized: "It couldn't decode what arrived. Try again; if it keeps failing, restart this Mac.",
    comment: "Viewer: the picture doesn't decode on this Mac"
  )
  static let tryAgain = String(localized: "Try Again", comment: "Viewer: asks for the picture again after it stopped")
  static let pictureStoppedBody = String(
    localized: "Something went wrong with the picture there. Try again; if it keeps stopping, reopen Echo on that Mac.",
    comment: "Viewer: the picture stopped for a reason other than Screen Recording"
  )
  static let codesMatch = String(localized: "They Match", comment: "Viewer: the codes on both Macs are the same")
  static let waitingBody = String(
    localized: "Check that it shows the same code, then click They Match here and Allow there.",
    comment: "Viewer: waiting for approval, before the person confirms here"
  )
  static let matchedBody = String(
    localized: "Click Allow there to go on.",
    comment: "Viewer: waiting for approval, after the person confirmed here"
  )
  static let stoppedState = String(localized: "Ended", comment: "Viewer state")
  static let stoppedBody = String(
    localized: "Someone there clicked Stop, or turned off sharing.",
    comment: "Viewer: the other Mac ended the session"
  )
  static let cantDrawTitle = String(localized: "This Mac can't draw the picture", comment: "Viewer: no Metal")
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
  static let none = String(localized: "–", comment: "Stats: nothing measured yet")

  static func connecting(_ name: String) -> String {
    String(localized: "Connecting to \(name)", comment: "Viewer: connecting")
  }

  static func approveOn(_ name: String) -> String {
    String(localized: "Approve on \(name)", comment: "Viewer: waiting for approval")
  }

  static func locked(_ name: String) -> String {
    String(localized: "\(name) is locked", comment: "Viewer: the other Mac is locked")
  }

  static func noPicture(_ name: String) -> String {
    String(localized: "\(name) can't share its screen yet", comment: "Viewer: no Screen Recording there")
  }

  static func cantDecode(_ name: String) -> String {
    String(localized: "This Mac can't show \(name)'s picture", comment: "Viewer: the picture doesn't decode here")
  }

  static func pictureStopped(_ name: String) -> String {
    String(localized: "The picture stopped on \(name)", comment: "Viewer: the picture stopped")
  }

  static func cantReach(_ name: String) -> String {
    String(localized: "Can't reach \(name)", comment: "Viewer: the other Mac didn't answer")
  }

  static func saidNo(_ name: String) -> String {
    String(localized: "\(name) didn't let this Mac in", comment: "Viewer: the other Mac declined")
  }

  static func display(_ number: Int) -> String {
    String(localized: "Display \(number)", comment: "Viewer: a display with no name, by its place in the list")
  }

  static func stopped(_ name: String) -> String {
    String(localized: "\(name) ended the session", comment: "Viewer: the other Mac ended the session")
  }

  static func newerVersion(_ name: String) -> String {
    String(localized: "\(name) runs a newer version of Echo", comment: "Viewer: the other Mac's Echo is newer")
  }

  static func olderVersion(_ name: String) -> String {
    String(localized: "\(name) runs an older version of Echo", comment: "Viewer: the other Mac's Echo is older")
  }

  static func updateThisMac(_ name: String) -> String {
    String(
      localized: "Update Echo on this Mac to match \(name), then open it again.",
      comment: "Viewer: under the newer-version title"
    )
  }

  static func updateOtherMac(_ name: String) -> String {
    String(
      localized: "Update Echo on \(name) to match this Mac, then open it again.",
      comment: "Viewer: under the older-version title"
    )
  }
  static let otherVersionState = String(localized: "Other version", comment: "Viewer state")
  static let lostPairingState = String(localized: "Not paired", comment: "Viewer state")
  static let otherKeyState = String(localized: "Not the paired Mac", comment: "Viewer state")

  static func otherKey(_ name: String) -> String {
    String(localized: "This isn't the \(name) you paired with", comment: "Viewer: the Mac answered with another key")
  }

  static func otherKeyBody(_ name: String) -> String {
    String(
      localized:
        "It answered with another key, as after Echo is installed again there. If you trust it, forget \(name) in Settings › Macs, then open it to pair again.",
      comment: "Viewer: under the other-key title"
    )
  }

  static func lostPairing(_ name: String) -> String {
    String(localized: "Pair with \(name) again", comment: "Viewer: this Mac lost its pairing")
  }

  static func lostPairingBody(_ name: String) -> String {
    String(
      localized:
        "This Mac lost its pairing with \(name). In Echo on \(name), forget this Mac in Settings, then open it again.",
      comment: "Viewer: under the lost-pairing title"
    )
  }

  static func controlNote(_ name: String) -> String {
    String(localized: "Your keys and clicks go to \(name)", comment: "Viewer: control note, before the key")
  }

  static func needsAccessibility(_ name: String) -> String {
    String(
      localized: "To control it, turn on Accessibility for Echo on \(name).",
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

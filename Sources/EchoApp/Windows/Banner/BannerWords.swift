import EchoHost
import Foundation

/// The banner's words.
enum BannerWords {
  static let stop = String(localized: "Stop", comment: "Banner: ends the session")
  static let needsScreenRecording = String(
    localized: "Echo needs Screen Recording to share it.",
    comment: "Banner: Screen Recording is off for Echo on this Mac, so the Mac connected sees no picture"
  )
  static let needsAccessibility = String(
    localized: "To let it control this Mac, turn on Accessibility for Echo.",
    comment: "Banner: a Mac allowed to control this one only watches, as Accessibility is off for Echo here"
  )

  static func connected(_ name: String) -> String {
    String(localized: "\(name) is connected", comment: "Banner: a Mac is connected to this one")
  }

  static func transferred(_ file: String, count: Int, way: Transferred.Way) -> String {
    switch (way, count) {
    case (.arrived, 1):
      String(localized: "\(file) arrived", comment: "Banner: the Mac connected dropped a file here")
    case (.arrived, _):
      String(localized: "\(count) items arrived", comment: "Banner: the Mac connected dropped files here")
    case (.sent, 1):
      String(localized: "\(file) was sent", comment: "Banner: a file copied here went to the Mac connected")
    case (.sent, _):
      String(localized: "\(count) items were sent", comment: "Banner: files copied here went to the Mac connected")
    }
  }

  static func cantSeeScreen(_ name: String) -> String {
    String(
      localized: "\(name) can't see this screen",
      comment: "Banner: a Mac is connected, but Screen Recording is off for Echo here"
    )
  }

  static func controlling(since time: String) -> String {
    String(localized: "Controlling this Mac · since \(time)", comment: "Banner: the Mac controls this one")
  }

  static func watching(since time: String) -> String {
    String(localized: "Watching this Mac · since \(time)", comment: "Banner: the Mac only watches this one")
  }

  static func connected(since time: String) -> String {
    String(
      localized: "Connected · since \(time)",
      comment: "Banner: a Mac connected that sees no picture, and since when"
    )
  }

  static func watchingOnly(since time: String) -> String {
    String(
      localized: "Watching only · since \(time)",
      comment: "Banner: a Mac allowed to control that only watches, as Accessibility is off here, and since when"
    )
  }
}

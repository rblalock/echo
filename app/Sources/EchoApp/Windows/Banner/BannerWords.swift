import Foundation

/// The banner's words.
enum BannerWords {
  static let stop = String(localized: "Stop", comment: "Banner: ends the session")

  static func connected(_ name: String) -> String {
    String(localized: "\(name) is connected", comment: "Banner: a Mac is connected to this one")
  }

  static func controlling(since time: String) -> String {
    String(localized: "Controlling this Mac · since \(time)", comment: "Banner: the Mac controls this one")
  }

  static func watching(since time: String) -> String {
    String(localized: "Watching this Mac · since \(time)", comment: "Banner: the Mac only watches this one")
  }
}

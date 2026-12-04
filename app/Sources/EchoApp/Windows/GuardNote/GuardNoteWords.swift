import Foundation

/// The words of the note that Echo's windows can't be used from another Mac.
enum GuardNoteWords {
  static let title = String(
    localized: "Echo can't be used from another Mac",
    comment: "Note on the shared Mac: the other Mac clicked one of Echo's windows, which it can't use"
  )

  static func detail(_ name: String) -> String {
    String(
      localized: "Use Echo's windows on \(name) itself.",
      comment: "Note on the shared Mac, under its title: where Echo's windows can be used; the name is this Mac's"
    )
  }
}

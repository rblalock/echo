import Foundation

/// The viewer's words for files or a picture copied on the other Mac and brought here. `name` is the other Mac's name,
/// `file` the first item's, `size` how many bytes, as Finder says it.
extension ViewerWords {
  static let bring = String(
    localized: "Bring",
    comment: "Viewer: fetches files copied on the other Mac that didn't come by themselves"
  )
  static let fetchCancelled = String(
    localized: "Cancelled. Nothing was kept on this Mac.",
    comment: "Viewer: the person cancelled files coming from the other Mac"
  )
  static let pictureTooBigToBring = String(
    localized: "That picture is too big to bring here.",
    comment: "Viewer: a picture copied on the other Mac is larger than one is held"
  )
  static let shownInFinder = String(localized: "Shown in Finder", comment: "Viewer: brought files are shown in Finder")

  static func gettingFrom(_ file: String, items: UInt32, picture: Bool, from name: String) -> String {
    if picture {
      return String(
        localized: "Getting a picture from \(name)…",
        comment: "Viewer: a picture copied on the other Mac coming here"
      )
    }
    return items == 1
      ? String(
        localized: "Getting \(file) from \(name)…",
        comment: "Viewer: a file copied on the other Mac coming here"
      )
      : String(
        localized: "Getting \(items) items from \(name)…",
        comment: "Viewer: files copied on the other Mac coming here"
      )
  }

  static func bringHere(_ file: String, items: UInt32) -> String {
    items == 1
      ? String(
        localized: "Bring \(file) here?",
        comment: "Viewer: a file copied on the other Mac is too large to come by itself, and waits for Bring"
      )
      : String(
        localized: "Bring \(items) items here?",
        comment: "Viewer: files copied on the other Mac are too large to come by themselves, and wait for Bring"
      )
  }

  static func offeredSize(_ size: String, on name: String) -> String {
    String(
      localized: "\(size) on \(name)",
      comment: "Viewer: under a copy waiting for Bring, how large it is and which Mac it is on"
    )
  }

  static func placed(_ file: String, items: UInt32, in folder: String) -> String {
    items == 1
      ? String(
        localized: "\(file) is in \(folder).",
        comment: "Viewer: a file dragged out of the picture was put where it was dropped"
      )
      : String(
        localized: "\(items) items are in \(folder).",
        comment: "Viewer: files dragged out of the picture were put where they were dropped"
      )
  }

  static func placedSome(_ placed: Int, of asked: Int, in folder: String) -> String {
    placed == 1
      ? String(
        localized: "1 of \(asked) items is in \(folder).",
        comment: "Viewer: only one of the files dragged out of the picture could be put where they were dropped"
      )
      : String(
        localized: "\(placed) of \(asked) items are in \(folder).",
        comment: "Viewer: only some of the files dragged out of the picture could be put where they were dropped"
      )
  }

  static func copiedFrom(_ name: String) -> String {
    String(
      localized: "Copied from \(name). Press ⌘V to paste.",
      comment: "Viewer: what was copied on the other Mac is on this Mac's clipboard"
    )
  }

  static func copiedHereMeanwhile(_ file: String) -> String {
    String(
      localized: "You copied something else here, so \(file) isn't on the clipboard.",
      comment: "Viewer: brought files were shown in Finder, as something was copied on this Mac while they came"
    )
  }

  static func noRoomHere(for size: String) -> String {
    String(
      localized: "This Mac has no room for \(size). Nothing was brought.",
      comment: "Viewer: brought files don't fit here"
    )
  }

  static func lockedThereCopy(_ name: String) -> String {
    String(
      localized: "\(name) is locked. Unlock it there, then copy again.",
      comment: "Viewer: files fetched while the other Mac is locked"
    )
  }

  static func copyReplaced(_ name: String) -> String {
    String(
      localized: "That copy on \(name) was replaced. Copy it again there.",
      comment: "Viewer: something newer was copied on the other Mac before Bring"
    )
  }

  static func droppedNotBrought(_ file: String) -> String {
    String(
      localized: "The connection dropped. \(file) wasn't brought.",
      comment: "Viewer: the link ended while files came"
    )
  }

  static func didntAnswer(_ name: String, _ file: String) -> String {
    String(
      localized: "\(name) didn't answer in time. \(file) wasn't brought.",
      comment: "Viewer: the other Mac didn't start sending files in time"
    )
  }

  static func couldntReadThere(_ name: String, _ file: String) -> String {
    String(
      localized: "\(name) couldn't read \(file).",
      comment: "Viewer: the other Mac couldn't read files copied there"
    )
  }

  static func couldntReadOneThere(_ name: String) -> String {
    String(
      localized: "\(name) couldn't read one of the files.",
      comment: "Viewer: the other Mac couldn't read one of several files copied there"
    )
  }

  static func couldntSave(_ file: String) -> String {
    String(
      localized: "This Mac couldn't save \(file). Nothing was kept.",
      comment: "Viewer: brought files couldn't be written here"
    )
  }

  static func notBrought(_ file: String, _ name: String) -> String {
    String(
      localized: "\(file) couldn't be brought from \(name). Nothing was kept.",
      comment: "Viewer: the other Mac sent what it hadn't offered"
    )
  }

  static func filesUnreadable(_ name: String) -> String {
    String(
      localized:
        "\(name) couldn't read the files copied there. Check Files & Folders for Echo there, in Privacy & Security.",
      comment: "Viewer: files copied on the other Mac couldn't be read there"
    )
  }
}

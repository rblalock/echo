import Foundation

/// The viewer's words for files dropped on the picture, and files or a picture pasted there. `name` is the other Mac's
/// name, `file` the first item's.
extension ViewerWords {
  static let takeControlToDrop = String(
    localized: "Take control to drop files there.",
    comment: "Viewer: files dragged over the picture while only watching"
  )
  static let cancelTransfer = String(localized: "Cancel", comment: "Viewer: stops the files going to the other Mac")
  static let waitingForConnection = String(
    localized: "Waiting for the connection…",
    comment: "Viewer: files going either way wait, where they stood, for the dropped connection to come back"
  )
  static let tooMany = String(
    localized: "That's more than 100,000 items. Nothing was sent.",
    comment: "Viewer: too many files dropped at once"
  )

  static func dropHere(_ name: String) -> String {
    String(localized: "Drop to send to \(name)", comment: "Viewer: files dragged over the picture")
  }

  static func getting(_ file: String) -> String {
    String(localized: "Getting \(file)…", comment: "Viewer: an app is still handing over files dropped from it")
  }

  static func sending(_ file: String, count: Int, to name: String) -> String {
    count == 1
      ? String(localized: "Sending \(file) to \(name)…", comment: "Viewer: one dropped item going to the other Mac")
      : String(localized: "Sending \(count) items to \(name)…", comment: "Viewer: dropped items going to the other Mac")
  }

  static func moreAfter(_ count: Int) -> String {
    String(localized: "and \(count) more after it", comment: "Viewer: drops waiting behind the one going")
  }

  static func dropped(_ file: String, count: Int, on name: String) -> String {
    count == 1
      ? String(localized: "\(file) was dropped on \(name).", comment: "Viewer: the item landed where it was let go")
      : String(localized: "\(count) items were dropped on \(name).", comment: "Viewer: the items landed where let go")
  }

  static func saved(_ file: String, count: Int, on name: String) -> String {
    count == 1
      ? String(
        localized: "\(file) is in that folder on \(name).",
        comment: "Viewer: the item was saved in the Finder window or desktop it was let go on"
      )
      : String(
        localized: "\(count) items are in that folder on \(name).",
        comment: "Viewer: the items were saved in the Finder window or desktop they were let go on"
      )
  }

  static func shown(on name: String) -> String {
    String(
      localized: "Shown in Finder on \(name)",
      comment: "Viewer: what was under the drop didn't take the items; Finder shows them where they wait"
    )
  }

  static func keepShown(_ file: String, count: Int) -> String {
    count == 1
      ? String(
        localized: "\(file) couldn't go there. Move it to keep it: it goes in a week.",
        comment: "Viewer: an item shown in Finder on the other Mac is removed from Echo's folder after a week"
      )
      : String(
        localized: "\(count) items couldn't go there. Move them to keep them: they go in a week.",
        comment: "Viewer: items shown in Finder on the other Mac are removed from Echo's folder after a week"
      )
  }

  static func cancelled(_ name: String) -> String {
    String(localized: "Cancelled. Nothing was left on \(name).", comment: "Viewer: the person cancelled the files")
  }

  static func noRoom(_ name: String, for size: String) -> String {
    String(localized: "\(name) has no room for \(size). Nothing was sent.", comment: "Viewer: the other Mac is full")
  }

  static func lockedThere(_ name: String) -> String {
    String(
      localized: "\(name) is locked. Unlock it there, then drop again.",
      comment: "Viewer: files dropped while the other Mac is locked"
    )
  }

  static func cantTakeFiles(_ name: String) -> String {
    String(
      localized: "\(name) can't take files right now. Nothing was sent.",
      comment: "Viewer: the other Mac couldn't make a place for the files"
    )
  }

  static func linkDropped(_ file: String) -> String {
    String(
      localized: "The connection dropped. \(file) wasn't sent.",
      comment: "Viewer: the link ended while files were going"
    )
  }

  static func notOpened(_ name: String, _ file: String) -> String {
    String(
      localized: "\(name) didn't answer in time. \(file) wasn't sent.",
      comment: "Viewer: the other Mac didn't let the files start"
    )
  }

  static func couldntRead(_ file: String) -> String {
    String(localized: "This Mac couldn't read \(file).", comment: "Viewer: a dropped file can't be read here")
  }

  static func couldntWrite(_ name: String, _ file: String) -> String {
    String(
      localized: "\(name) couldn't save \(file). Nothing was left there.",
      comment: "Viewer: the other Mac couldn't write the files"
    )
  }

  static func notSent(_ file: String, _ name: String) -> String {
    String(
      localized: "\(file) couldn't be sent to \(name). Nothing was left there.",
      comment: "Viewer: the transfer broke a rule and was thrown away"
    )
  }

  static func missed(_ count: Int) -> String {
    count == 1
      ? String(
        localized: "1 item the app didn't hand over wasn't sent.",
        comment: "Viewer: an app that promised a dropped file never handed it over"
      )
      : String(
        localized: "\(count) items the app didn't hand over weren't sent.",
        comment: "Viewer: an app that promised dropped files never handed them over"
      )
  }

  static func linksLeftOut(_ count: Int) -> String {
    count == 1
      ? String(
        localized: "1 link that points outside the folder wasn't sent.",
        comment: "Viewer: a link in a dropped folder pointed outside it"
      )
      : String(
        localized: "\(count) links that point outside the folder weren't sent.",
        comment: "Viewer: links in a dropped folder pointed outside it"
      )
  }

  static let pastedPicture = String(
    localized: "Picture.png",
    comment: "Viewer: the name a picture copied here goes by while it is sent to the other Mac"
  )

  static func copiedThere(_ name: String) -> String {
    String(
      localized: "Copied to \(name). Press ⌘V there to paste.",
      comment: "Viewer: what was pasted took too long, so it is on the other Mac's clipboard without being pasted"
    )
  }

  static func pictureTooBig(_ name: String) -> String {
    String(
      localized: "That picture is too big to paste on \(name).",
      comment: "Viewer: a copied picture is over what the other Mac takes on its clipboard"
    )
  }
}

import Foundation

/// What went wrong between the two Macs, as the sentence a person reads.
public enum LinkError: Error, Equatable, Sendable, CustomStringConvertible {
  /// This Mac's key couldn't be read from or made in the Keychain.
  case identityUnavailable
  /// The saved list of paired Macs couldn't be read.
  case pairedMacsUnreadable
  /// This Mac's key was made anew where only Echo can reach it, so the Macs paired with the old one must pair again.
  case keyMoved
  /// The list of paired Macs couldn't be saved.
  case pairedMacsUnsaved
  /// This Mac can't listen for other Macs.
  case cantListen
  /// The other Mac didn't answer in time.
  case unreachable(String)
  /// The Mac at that address answered with another key than the one it was paired with: a clean install there, or
  /// another Mac.
  case otherKey(String)
  /// The other Mac answered, but didn't let this one in: they aren't paired, and pairing isn't on there.
  case refused(String)
  /// The other Mac says it is paired with this one, but this one has lost that pairing, so it can't check it.
  case forgotten(String)
  /// The person at the other Mac didn't allow pairing, or didn't answer in time.
  case declined(String)
  /// The other Mac has another version of Echo: a newer one than this Mac's, or an older one.
  case otherVersion(newer: Bool)
  /// The connection ended.
  case closed
  /// The other Mac didn't let a new transfer start in time; the session goes on.
  case notOpened
  /// The other Mac sent bytes that aren't an Echo message.
  case garbled

  /// The sentence a person reads.
  public var description: String {
    switch self {
    // What the app shows of this Mac's own problems; how a visit ended, the viewer window says in its own words.
    case .identityUnavailable:
      String(
        localized:
          "Echo couldn't read or make this Mac's key in the Keychain. Restart this Mac and log in, then open Echo again.",
        comment: "This Mac's key can't be made"
      )
    case .pairedMacsUnreadable:
      String(
        localized: "Echo couldn't read the list of paired Macs, so it started a new one. Pair your Macs again.",
        comment: "The paired list was set aside"
      )
    case .keyMoved:
      String(
        localized: """
          Echo now keeps this Mac's key where only Echo can reach it, so it started a new list of paired Macs. On each \
          Mac paired with this one, forget this Mac in Settings, then pair again.
          """,
        comment: "This Mac's key moved to the data protection keychain"
      )
    case .pairedMacsUnsaved:
      String(
        localized: "Echo couldn't save the paired Mac. Check there's free space and try again.",
        comment: "The paired list can't be saved"
      )
    case .cantListen:
      String(
        localized: "Echo couldn't listen for other Macs. Quit any other copy of Echo, then turn sharing on again.",
        comment: "Sharing can't start"
      )
    case .notOpened:
      String(localized: "The other Mac didn't answer in time. Try again.", comment: "A transfer couldn't start")
    case .unreachable, .otherKey, .refused, .forgotten, .declined, .otherVersion, .closed, .garbled:
      String(localized: "The connection ended.", comment: "A connection ended")
    }
  }
}

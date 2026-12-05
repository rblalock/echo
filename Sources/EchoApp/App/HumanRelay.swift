import Foundation
import Security

/// Apple's own services that pass a person's clicks and keys on from elsewhere: Screen Sharing and Remote Desktop,
/// from another Mac's screen, and Universal Control, from another Mac's keyboard and trackpad. A press they post is
/// still the person's, so it counts as one at the Mac itself does. Only code Apple signed with one of those identities
/// counts: a script or another app posting the same events is not one of them.
nonisolated enum HumanRelay {
  private static let requirement =
    #"anchor apple and (identifier "com.apple.screensharing.agent" or identifier "com.apple.RemoteDesktopAgent" "#
    + #"or identifier "com.apple.universalcontrol")"#

  /// Whether the process that posted an event is one of Apple's relays of a person's input.
  ///
  /// - Parameter poster: The posting process's ID, as the event says.
  /// - Returns: Whether its code is Apple's and one of the relays.
  static func posted(by poster: Int64) -> Bool {
    guard poster > 0, let pid = pid_t(exactly: poster) else {
      return false
    }
    var code: SecCode?
    // Unsafe: Security writes the code object through a pointer to `code`, which lives for the call.
    let found = unsafe SecCodeCopyGuestWithAttributes(
      nil,
      [kSecGuestAttributePid: pid] as CFDictionary,
      [],
      &code
    )
    var relay: SecRequirement?
    // Unsafe: Security writes the requirement through a pointer to `relay`, which lives for the call.
    let made = unsafe SecRequirementCreateWithString(requirement as CFString, [], &relay)
    guard found == errSecSuccess, made == errSecSuccess, let code, let relay else {
      return false
    }
    return SecCodeCheckValidity(code, [], relay) == errSecSuccess
  }
}

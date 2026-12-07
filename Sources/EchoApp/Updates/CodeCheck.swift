import Foundation
import Security

/// Echo's signature as its developer signs it, and the checks the updater makes against it before it trusts a copy:
/// a Developer ID certificate Apple issued, Echo's bundle identifier, and the developer's team, which the running
/// copy's own signed Info.plist names.
nonisolated struct CodeCheck: Sendable {
  // A team identifier: ten capital letters and digits.
  private static let teamLength = 10

  /// The developer's team.
  let team: String
  /// The requirement every copy of Echo meets, in the signing language.
  let requirement: String

  /// The check for copies signed by `team`.
  ///
  /// - Parameter team: The developer's team identifier; none, or one that isn't, makes no check.
  init?(team: String?) {
    guard let team, team.count == Self.teamLength,
      team.allSatisfy({ $0.isASCII && ($0.isUppercase || $0.isNumber) })
    else { return nil }
    self.team = team
    requirement = """
      anchor apple generic and identifier "\(Configuration.bundleID)" and certificate leaf[subject.OU] = "\(team)" \
      and certificate 1[field.1.2.840.113635.100.6.2.6] exists and certificate leaf[field.1.2.840.113635.100.6.1.13] \
      exists
      """
  }

  /// Checks that `app` is Echo, signed by its developer, every file in it sealed, as `codesign` checks it.
  ///
  /// - Parameter app: The app bundle.
  /// - Throws: ``UpdateFailure/invalid`` when it isn't.
  func verify(_ app: URL) async throws(UpdateFailure) {
    try await ChildProcess.run(
      "/usr/bin/codesign",
      ["--verify", "--deep", "--strict", "-R", "=" + requirement, app.path],
      failing: .invalid
    )
  }

  /// Whether `app` is Echo, signed by its developer, as ``verify(_:)`` checks it.
  func isSigned(_ app: URL) async -> Bool {
    do {
      try await verify(app)
      return true
    } catch { return false }
  }

  /// Checks that Gatekeeper lets `app` run: notarized, and signed with a Developer ID it trusts.
  ///
  /// - Parameter app: The app bundle.
  /// - Throws: ``UpdateFailure/invalid`` when it doesn't.
  static func assess(_ app: URL) async throws(UpdateFailure) {
    try await ChildProcess.run("/usr/sbin/spctl", ["--assess", "--type", "execute", app.path], failing: .invalid)
  }

  /// Checks that Gatekeeper lets `image` open: signed with a Developer ID it trusts.
  ///
  /// - Parameter image: The disk image.
  /// - Throws: ``UpdateFailure/invalid`` when it doesn't.
  static func assessImage(_ image: URL) async throws(UpdateFailure) {
    try await ChildProcess.run(
      "/usr/sbin/spctl",
      ["--assess", "--type", "open", "--context", "context:primary-signature", image.path],
      failing: .invalid
    )
  }

  /// Whether `app` is signed by Echo's developer and is the very code process `pid` runs: one reading of the app,
  /// checked against the requirement, whose code hash the process must have.
  ///
  /// - Parameters:
  ///   - app: The installed app.
  ///   - pid: The process, this one unless given.
  /// - Returns: Whether both hold.
  @concurrent func runs(_ app: URL, pid: pid_t = ProcessInfo.processInfo.processIdentifier) async -> Bool {
    var disk: SecStaticCode?
    var signed: SecRequirement?
    var current: SecCode?
    // Unsafe: Security writes owned references into the locals, only during each call.
    guard unsafe SecStaticCodeCreateWithPath(app as CFURL, [], &disk) == errSecSuccess, let disk,
      unsafe SecRequirementCreateWithString(requirement as CFString, [], &signed) == errSecSuccess, let signed,
      SecStaticCodeCheckValidity(disk, [], signed) == errSecSuccess,
      unsafe SecCodeCopyGuestWithAttributes(nil, [kSecGuestAttributePid: pid] as CFDictionary, [], &current)
        == errSecSuccess, let current,
      let hash = Self.hash(of: disk)
    else { return false }
    var same: SecRequirement?
    // Unsafe: Security writes the parsed requirement into the local strong reference.
    guard unsafe SecRequirementCreateWithString("cdhash H\"\(hash)\"" as CFString, [], &same) == errSecSuccess,
      let same
    else { return false }
    return SecCodeCheckValidity(current, [], same) == errSecSuccess
  }

  private static func hash(of code: SecStaticCode) -> String? {
    var info: CFDictionary?
    // Unsafe: Security writes the signing information into the local strong reference.
    guard unsafe SecCodeCopySigningInformation(code, [], &info) == errSecSuccess,
      let unique = (info as? [String: Any])?[kSecCodeInfoUnique as String] as? Data
    else { return nil }
    return unique.hex
  }
}

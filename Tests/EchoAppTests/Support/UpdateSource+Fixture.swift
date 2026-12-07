import Foundation

@testable import EchoApp

extension UpdateSource {
  /// A source at example.org with a fixed key, signed by Echo's team.
  static func fixture() throws -> Self {
    let key = Data(repeating: 1, count: 32)
      .base64EncodedString()
    guard
      let source = UpdateSource(address: "https://example.org/updates/stable.json", publicKey: key, team: "A474HM679A")
    else { throw CocoaError(.featureUnsupported) }
    return source
  }
}

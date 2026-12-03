import Foundation

/// How a viewer gets in, on the control lane: hello and welcome, then, the first time two Macs meet, pairing. The
/// viewer's side is ``enter(_:calling:as:knowsMac:pause:confirm:)`` and the shared Mac's is
/// ``admit(_:as:paired:approval:pause:)``.
public enum Admission {
  /// How long a code stays up for the person at the shared Mac to compare and answer.
  public static let decisionWindow = Duration.seconds(60)
  // Every answer but the person's decision is immediate, so this only bounds a Mac that has gone quiet.
  static let answerLimit = Duration.seconds(5)
  // What a viewer that gives no name is called.
  static let unnamed = String(localized: "A Mac", comment: "The name of a Mac that gave none")
  // A hello or a pairing message fits in a few hundred bytes; nothing longer is read from a Mac not yet trusted.
  static let unpairedLongest = 512

  /// The name a Mac gave, or "A Mac" when it gave none, or only spaces, which would show as nothing.
  ///
  /// - Parameter name: The name it gave.
  /// - Returns: The name to show.
  static func named(_ name: String) -> String {
    name.trimmingCharacters(in: .whitespacesAndNewlines)
      .isEmpty ? unnamed : name
  }
}

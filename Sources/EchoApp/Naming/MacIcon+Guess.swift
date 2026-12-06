import EchoUI

extension MacIcon {
  /// The kind of Mac a name suggests, by its words, so "Dominik's MacBook" isn't taken for a mini; a laptop when the
  /// name doesn't say. The notched MacBook is never guessed: only the person can tell it from an older one.
  ///
  /// - Parameter name: The name shown.
  /// - Returns: The icon to draw it with.
  static func guess(_ name: String) -> MacIcon {
    let words = name.lowercased()
      .split { !$0.isLetter && !$0.isNumber }
      .map(String.init)
    let said = Set(words)
    if said.contains("imac") {
      return .iMac
    }
    if said.contains("display") {
      return .display
    }
    if said.contains("studio") {
      return .macStudio
    }
    if said.contains("mini") {
      return .macMini
    }
    let pairs = zip(words, words.dropFirst())
    if said.contains("macpro") || pairs.contains(where: { $0 == ("mac", "pro") }) {
      return .macPro
    }
    return .laptop
  }
}

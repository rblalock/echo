/// The kind of Mac, guessed from the words of its name, so "Dominik's MacBook" isn't taken for a mini; a laptop when
/// the name doesn't say.
enum MacSymbol {
  /// The SF Symbol for a Mac's name.
  ///
  /// - Parameter name: Its name.
  /// - Returns: "display", "macstudio", "macmini" or "laptopcomputer".
  static func guess(_ name: String) -> String {
    let parts = name.lowercased()
      .split { !$0.isLetter && !$0.isNumber }
    let words = Set(parts.map(String.init))
    if words.contains("imac") || words.contains("display") {
      return "display"
    }
    if words.contains("studio") {
      return "macstudio"
    }
    if words.contains("mini") {
      return "macmini"
    }
    return "laptopcomputer"
  }
}

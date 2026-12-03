/// What a text field may hold: at most 255 bytes of UTF-8, with no control, format, line-breaking or direction
/// characters, since names are shown to the person before the other Mac is trusted.
public enum WireText {
  static let longest = 255

  /// Whether every character may be shown.
  ///
  /// - Parameter text: The text.
  /// - Returns: Whether it holds nothing that can't be shown.
  public static func isReadable(_ text: String) -> Bool {
    text.unicodeScalars.allSatisfy(isAllowed)
  }

  /// The text with what can't be read dropped, cut at a character boundary to fit.
  ///
  /// - Parameter text: The text.
  /// - Returns: The text as it may be sent and shown.
  public static func fitted(_ text: String) -> String {
    var fitted = String(String.UnicodeScalarView(text.unicodeScalars.filter(isAllowed)))
    while fitted.utf8.count > longest {
      fitted.removeLast()
    }
    return fitted
  }

  // Controls, format characters (direction overrides, isolates and marks, invisible joiners) and line or paragraph
  // separators, any of which can make a name read as something else, or break a prompt into lines.
  private static let refused: Set<Unicode.GeneralCategory> = [.control, .format, .lineSeparator, .paragraphSeparator]

  private static func isAllowed(_ scalar: Unicode.Scalar) -> Bool {
    !refused.contains(scalar.properties.generalCategory)
  }
}

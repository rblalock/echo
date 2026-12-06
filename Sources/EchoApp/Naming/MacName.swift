import EchoWire
import Foundation

/// What a name chosen for a Mac may be: what the wire carries for any Mac's name, at most ``longest`` characters, and
/// trimmed. An empty name is no name: the Mac's own shows.
enum MacName {
  /// The most the approval prompt on another Mac shows of a name before it cuts it, and about what a sidebar row shows
  /// before it truncates: a name chosen here is never cut on the other Mac.
  static let longest = 40

  /// The name as typed so far: what can't be shown dropped, as from the wire, and cut to fit.
  ///
  /// - Parameter text: The field's text.
  /// - Returns: What the field keeps.
  static func typed(_ text: String) -> String {
    let shown = WireText.fitted(text)
    return String(shown.prefix(longest))
  }

  /// The name to keep.
  ///
  /// - Parameters:
  ///   - text: The field's text.
  ///   - own: The Mac's own name.
  /// - Returns: It, typed and trimmed; nil when nothing is left or it is the Mac's own name, so a Mac that renames
  ///   itself later shows its new name.
  static func chosen(_ text: String, own: String) -> String? {
    let trimmed = typed(text)
      .trimmingCharacters(in: .whitespacesAndNewlines)
    return trimmed.isEmpty || trimmed == own ? nil : trimmed
  }
}

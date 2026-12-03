/// The keys of Settings… and Quit, wherever they show: one place, so a label never says one key and the binding
/// answers another.
enum MenuKeys {
  static let settings: Character = ","
  static let quit: Character = "q"

  /// A key as a menu writes it, after ⌘.
  ///
  /// - Parameter key: The key.
  /// - Returns: "⌘," or "⌘Q".
  static func shown(_ key: Character) -> String {
    "⌘" + key.uppercased()
  }
}

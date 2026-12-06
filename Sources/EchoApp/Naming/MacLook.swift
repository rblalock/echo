import EchoUI

/// A name and an icon chosen for a Mac. Either left nil is automatic: the Mac's own name, and the icon the name shown
/// suggests.
struct MacLook: Equatable, Codable {
  /// The name chosen, already ``MacName/chosen(_:own:)``.
  var name: String?
  /// The icon chosen.
  var icon: MacIcon?

  /// Whether nothing is chosen.
  var isEmpty: Bool {
    name == nil && icon == nil
  }

  /// Creates a look.
  ///
  /// - Parameters:
  ///   - name: The name chosen, if any.
  ///   - icon: The icon chosen, if any.
  init(name: String? = nil, icon: MacIcon? = nil) {
    self.name = name
    self.icon = icon
  }

  /// Reads a saved look. An icon a later version added, which this one doesn't draw, is automatic here.
  ///
  /// - Parameter decoder: The decoder.
  /// - Throws: When the saved look isn't readable.
  init(from decoder: any Decoder) throws {
    let values = try decoder.container(keyedBy: CodingKeys.self)
    name = try values.decodeIfPresent(String.self, forKey: .name)
    icon = try values.decodeIfPresent(String.self, forKey: .icon)
      .flatMap(MacIcon.init(rawValue:))
  }

  /// The name shown.
  ///
  /// - Parameter own: The Mac's own name.
  /// - Returns: The name chosen, else its own.
  func shownName(own: String) -> String {
    name ?? own
  }

  /// The icon drawn.
  ///
  /// - Parameter own: The Mac's own name.
  /// - Returns: The icon chosen, else the one the name shown suggests.
  func shownIcon(own: String) -> MacIcon {
    icon ?? .guess(shownName(own: own))
  }
}

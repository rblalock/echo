/// One icon the editor offers, with the name VoiceOver and the pointer's help give it.
public struct MacIconChoice: Equatable, Sendable, Identifiable {
  /// The icon.
  public var icon: MacIcon
  /// "Mac Studio".
  public var name: String
  /// Whether it is the icon drawn now.
  public var isSelected: Bool

  /// Its identity in the grid.
  public var id: MacIcon {
    icon
  }

  /// Creates the choice.
  public init(icon: MacIcon, name: String, isSelected: Bool) {
    self.icon = icon
    self.name = name
    self.isSelected = isSelected
  }
}

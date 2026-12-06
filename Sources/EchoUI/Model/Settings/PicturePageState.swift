/// Picture: how the other Mac's screen shows here.
public struct PicturePageState: Equatable, Sendable {
  /// "While you watch", over the rows.
  public var title: String
  /// The switch that shows the stats over the picture.
  public var showStats: SwitchRowState

  /// Creates the page.
  public init(title: String, showStats: SwitchRowState) {
    self.title = title
    self.showStats = showStats
  }
}

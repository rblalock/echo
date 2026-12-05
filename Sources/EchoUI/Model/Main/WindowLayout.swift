/// How the main window is laid out, decided in this one place: as a window; in full screen with the sidebar and the
/// card; or in full screen with a visit's stage taking the screen, showing its picture, with the header in the title
/// bar macOS slides down, or a message, with the header drawn over it.
public enum WindowLayout: Equatable, Sendable {
  /// Not in full screen.
  case window
  /// In full screen with no visit's picture on the stage: the window's layout at the screen's size.
  case screen
  /// In full screen with a visit's message in the picture's place: the stage takes the screen, its header over it.
  case message
  /// In full screen with a visit's picture: the picture alone on black, the header in the title bar.
  case picture

  /// The layout for where the window is and what its stage shows.
  ///
  /// - Parameters:
  ///   - isFullScreen: Whether the window is in full screen, or on its way there.
  ///   - isOnStage: Whether a visit's picture has the stage.
  ///   - stage: What the stage shows.
  public init(isFullScreen: Bool, isOnStage: Bool, stage: StageState) {
    if !isFullScreen {
      self = .window
    } else if !isOnStage {
      self = .screen
    } else {
      self = stage == .picture ? .picture : .message
    }
  }

  /// Whether the window is in full screen.
  public var isFullScreen: Bool {
    self != .window
  }

  /// Whether the stage takes the whole screen: no card's inset, edge or corner, and no sidebar beside it.
  public var stageTakesScreen: Bool {
    self == .message || self == .picture
  }

  /// Whether the header and the toggle ride in the title bar macOS slides down with the menu bar.
  public var headerRidesInBar: Bool {
    self == .picture
  }
}

extension MainEvent {
  /// Whether it starts or changes a Mac's name and icon, rather than doing something else in the window, which keeps
  /// the change open.
  public var changesLook: Bool {
    switch self {
    case .edit, .editor: true
    default: false
    }
  }
}

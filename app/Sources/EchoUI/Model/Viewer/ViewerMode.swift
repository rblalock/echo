/// Whether the person only watches the other Mac or controls it. A window opens watching.
public enum ViewerMode: Equatable, Sendable {
  /// Only watching: nothing typed or clicked is sent.
  case watching
  /// Keys, clicks and scrolls go to the other Mac.
  case controlling
}

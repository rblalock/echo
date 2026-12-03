/// How the picture fills the window.
public enum ViewerScale: Equatable, Sendable {
  /// The whole screen, in the window's size.
  case fit
  /// One of the other Mac's pixels per pixel here; the picture scrolls.
  case actual
}

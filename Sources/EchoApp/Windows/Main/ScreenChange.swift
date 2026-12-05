/// The main window on its way into full screen or out of it, from macOS's will to its did: nothing goes to the other
/// Mac meanwhile, and the bar in the title bar is not put on until the window lands.
enum ScreenChange: Equatable {
  /// Into full screen.
  case entering
  /// Out of full screen.
  case leaving
}

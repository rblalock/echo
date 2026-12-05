import SwiftUI

extension MainLayout {
  /// How much of a small screen the first window takes.
  static let firstShare: CGFloat = 0.9

  /// The window's first size: ``firstSize``, or as much of a small screen as it can take.
  ///
  /// - Parameter screen: The room the screen gives windows, if known.
  /// - Returns: The window's content size.
  public static func openingSize(screen: CGSize?) -> CGSize {
    guard let screen else {
      return firstSize
    }
    return CGSize(
      width: min(firstSize.width, floor(screen.width * firstShare)),
      height: min(firstSize.height, floor(screen.height * firstShare))
    )
  }
}

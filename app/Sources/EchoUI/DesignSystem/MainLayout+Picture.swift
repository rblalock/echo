import SwiftUI

extension MainLayout {
  /// The window's room round the picture in a window: the title band the header stands in, the card's insets and the
  /// stage's.
  public static let pictureChrome = CGSize(
    width: WindowChrome.cardInset * 2 + stageInset * 2,
    height: WindowChrome.titleBand + stageInset * 2 + WindowChrome.cardInset
  )

  /// The picture's room: the card's stage with the sidebar hidden, or in full screen the whole window under a title
  /// bar that stays, if one does. The sidebar is never in it, nor anything that only comes and goes, as the title bar
  /// with the menu bar, so none of them changes the picture's size, which would restart the picture.
  ///
  /// - Parameters:
  ///   - window: The window's content size.
  ///   - isFullScreen: Whether the window is in full screen.
  ///   - band: The height a title bar that stays covers in full screen, else 0.
  ///   - chromeShare: How much of the window's chrome shows, all of it but on the way out of full screen.
  /// - Returns: The room.
  public static func pictureRoom(window: CGSize, isFullScreen: Bool, band: CGFloat, chromeShare: CGFloat) -> CGSize {
    guard !isFullScreen else {
      return CGSize(width: window.width, height: max(window.height - band, .zero))
    }
    return CGSize(
      width: max(window.width - pictureChrome.width * chromeShare, .zero),
      height: max(window.height - pictureChrome.height * chromeShare, .zero)
    )
  }
}

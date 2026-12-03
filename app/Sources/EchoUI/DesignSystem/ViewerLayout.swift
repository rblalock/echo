import SwiftUI

/// The viewer window's sizes.
public enum ViewerLayout {
  /// The toolbar's height, a band above the picture, never over it.
  public static let toolbar: CGFloat = 52
  /// The gap after the window's buttons at the toolbar's start.
  public static let afterWindowButtons: CGFloat = 16
  /// The toolbar's start in full screen, where there are no window buttons.
  public static let fullScreenInset: CGFloat = 20
  static let control: CGFloat = 32
  static let ring: CGFloat = 2
  /// The viewer window's own corner radius on macOS 26, measured: the ring's bottom corners follow it, as SwiftUI
  /// can't learn the corners of an AppKit window it is hosted in.
  static let windowCorner: CGFloat = 16
  static let noteTop: CGFloat = 44
  static let statsWidth: CGFloat = 196
  static let statsTop: CGFloat = 36
  static let statsTrailing: CGFloat = 12
  static let messageWidth: CGFloat = 340
  static let messageIcon: CGFloat = 48
  /// How dark a paused picture is drawn while reconnecting.
  static let paused = 0.45
  static let capsulePadding: CGFloat = 14
  static let icon: CGFloat = 14
  static let messageSymbol: CGFloat = 20
  // The mark is drawn in a square of which it fills under half, so this shows it 20 pt tall, as the symbols are.
  static let messageMark: CGFloat = 44
  static let chipGap: CGFloat = 10
  static let pausedText = 0.85
  static let statsLabel = 0.6
  static let statsRow: CGFloat = 18
  static let statsPadding: CGFloat = 10
}

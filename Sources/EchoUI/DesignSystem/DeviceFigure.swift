import SwiftUI

/// The sizes of a Mac drawn with its state on its corner: in a viewer message, and large on a Mac's page.
struct DeviceFigure: Equatable {
  /// The Mac's frame.
  let device: CGSize
  /// The badge, and its symbol.
  let badge: CGFloat
  let badgeIcon: CGFloat
  /// The ground's ring that cuts the badge out of the Mac behind it.
  let ring: CGFloat
  /// Where the badge sits, from the Mac's bottom-trailing corner.
  let offset: CGSize

  /// In a viewer message.
  static let message = DeviceFigure(
    device: CGSize(width: ViewerLayout.messageDevice, height: ViewerLayout.messageDevice),
    badge: ViewerLayout.messageBadge,
    badgeIcon: ViewerLayout.messageBadgeIcon,
    ring: ViewerLayout.badgeRing,
    offset: ViewerLayout.badgeOffset
  )
  /// On a Mac's page.
  static let page = DeviceFigure(
    device: MainLayout.pageDevice,
    badge: MainLayout.pageBadge,
    badgeIcon: MainLayout.pageBadgeIcon,
    ring: MainLayout.pageBadgeRing,
    offset: MainLayout.pageBadgeOffset
  )
}

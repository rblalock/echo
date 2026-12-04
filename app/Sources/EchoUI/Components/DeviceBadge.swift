import SwiftUI

/// The Mac a viewer state is about, drawn as its kind, with what happened as a small badge on its corner. Hidden from
/// VoiceOver: the title beside it says what happened.
struct DeviceBadge: View {
  let device: String
  let badge: String?
  let color: Color
  let ink: Color
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  /// Creates the Mac.
  ///
  /// - Parameters:
  ///   - device: The Mac's SF Symbol, such as "macstudio" or "laptopcomputer".
  ///   - badge: The badge's SF Symbol, or nil for none.
  ///   - color: The badge's fill.
  ///   - ink: The badge's symbol, chosen to read on its fill.
  init(device: String, badge: String?, color: Color, ink: Color) {
    self.device = device
    self.badge = badge
    self.color = color
    self.ink = ink
  }

  var body: some View {
    Image(systemName: device)
      .resizable()
      .scaledToFit()
      .fontWeight(.thin)
      .foregroundStyle(.secondary)
      .frame(width: ViewerLayout.messageDevice, height: ViewerLayout.messageDevice)
      .overlay(alignment: .bottomTrailing) {
        if let badge {
          Image(systemName: badge)
            .font(.system(size: ViewerLayout.messageBadgeIcon, weight: .bold))
            .foregroundStyle(ink)
            .contentTransition(badgeChange)
            .frame(width: ViewerLayout.messageBadge, height: ViewerLayout.messageBadge)
            .background(color, in: Circle())
            .background {
              Circle()
                .fill(Palette.stage)
                .padding(-ViewerLayout.badgeRing)
            }
            .offset(ViewerLayout.badgeOffset)
        }
      }
      .accessibilityHidden(true)
  }

  // A badge that changes, as waiting becoming ended, swaps its symbol in place; with Reduce Motion it cross-fades.
  private var badgeChange: ContentTransition {
    reduceMotion ? .opacity : .symbolEffect(.replace)
  }
}

#if DEBUG
  #Preview("Grey and orange") {
    HStack(spacing: Spacing.xxxl) {
      DeviceBadge(device: "macstudio", badge: "stop.fill", color: Palette.badge, ink: Palette.onAccent)
      DeviceBadge(device: "laptopcomputer", badge: "exclamationmark", color: Palette.waiting, ink: Palette.onWaiting)
    }
    .padding(Spacing.xxxl)
    .background(Palette.stage)
  }

  #Preview("Grey and orange, dark") {
    HStack(spacing: Spacing.xxxl) {
      DeviceBadge(device: "macstudio", badge: "stop.fill", color: Palette.badge, ink: Palette.onAccent)
      DeviceBadge(device: "laptopcomputer", badge: "exclamationmark", color: Palette.waiting, ink: Palette.onWaiting)
    }
    .padding(Spacing.xxxl)
    .background(Palette.stage)
    .preferredColorScheme(.dark)
  }
#endif

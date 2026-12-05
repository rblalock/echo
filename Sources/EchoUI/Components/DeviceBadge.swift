import SwiftUI

/// The Mac a viewer state or a page is about, drawn as its kind, with what happened as a small badge on its corner,
/// cut out of the Mac by a ring of the ground behind it. Hidden from VoiceOver: the title beside it says what happened.
struct DeviceBadge: View {
  let device: String
  let badge: ViewerBadge?
  let figure: DeviceFigure
  let ground: Color
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  /// Creates the Mac.
  ///
  /// - Parameters:
  ///   - device: The Mac's SF Symbol, such as "macstudio" or "laptopcomputer".
  ///   - badge: What happened, or nil for no badge.
  ///   - figure: The sizes it is drawn at.
  ///   - ground: What it stands on, which the badge's ring is drawn in.
  init(device: String, badge: ViewerBadge?, figure: DeviceFigure, ground: Color) {
    self.device = device
    self.badge = badge
    self.figure = figure
    self.ground = ground
  }

  var body: some View {
    Image(systemName: device)
      .resizable()
      .scaledToFit()
      .fontWeight(.thin)
      .foregroundStyle(.secondary)
      .frame(width: figure.device.width, height: figure.device.height)
      .overlay(alignment: .bottomTrailing) {
        if let badge {
          Image(systemName: badge.symbol)
            .font(.system(size: figure.badgeIcon, weight: .bold))
            .foregroundStyle(badge.tone.ink)
            .contentTransition(badgeChange)
            .frame(width: figure.badge, height: figure.badge)
            .background(badge.tone.fill, in: Circle())
            .background {
              Circle()
                .fill(ground)
                .padding(-figure.ring)
            }
            .offset(figure.offset)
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
  #Preview("Ended, waiting and ready") {
    HStack(spacing: Spacing.xxxl) {
      DeviceBadge(
        device: "macstudio",
        badge: ViewerBadge(symbol: "stop.fill", tone: .ended),
        figure: .message,
        ground: Palette.card
      )
      DeviceBadge(
        device: "laptopcomputer",
        badge: ViewerBadge(symbol: "exclamationmark", tone: .waiting),
        figure: .message,
        ground: Palette.card
      )
      DeviceBadge(
        device: "laptopcomputer",
        badge: ViewerBadge(symbol: "checkmark", tone: .ready),
        figure: .page,
        ground: Palette.card
      )
    }
    .padding(Spacing.xxxl)
    .background(Palette.card)
  }

  #Preview("Ended, waiting and ready, dark") {
    HStack(spacing: Spacing.xxxl) {
      DeviceBadge(
        device: "macstudio",
        badge: ViewerBadge(symbol: "stop.fill", tone: .ended),
        figure: .message,
        ground: Palette.cardOnStage
      )
      DeviceBadge(
        device: "laptopcomputer",
        badge: ViewerBadge(symbol: "exclamationmark", tone: .waiting),
        figure: .message,
        ground: Palette.cardOnStage
      )
      DeviceBadge(
        device: "laptopcomputer",
        badge: ViewerBadge(symbol: "checkmark", tone: .ready),
        figure: .page,
        ground: Palette.card
      )
    }
    .padding(Spacing.xxxl)
    .background(Palette.cardOnStage)
    .preferredColorScheme(.dark)
  }
#endif

import SwiftUI

/// The card's header, in the title band over it: the Mac's name and where it stands with its dot, and while a visit
/// goes on, its controls and Disconnect, or Cancel while a code is checked, on a glass capsule of its own, all on the
/// window buttons' line with as much room above them as below. On full screen's dark bar its words turn pale and its
/// glass dark. The window can be dragged by it.
struct CardHeader: View {
  let header: HeaderState
  /// The inset before its words: its own beside the sidebar, clear of the window buttons and the toggle without it.
  let leading: CGFloat
  /// How much of its room its words hold back while the sidebar moves (``SidebarSlide``).
  let hold: CGFloat
  /// Whether it stands on the dark ground, as on full screen's bar.
  let onStage: Bool
  let send: (MainEvent) -> Void
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  var body: some View {
    HStack(spacing: MainLayout.headerGap) {
      HStack(spacing: MainLayout.headerGap) {
        Text(header.name)
          .font(Typography.headline)
          .foregroundStyle(onStage ? Palette.inkOnStage : Color.primary)
          .layoutPriority(1)
        HStack(spacing: ControlLayout.dotGap) {
          if let dot = header.dot {
            StateDot(color: dot.color)
          }
          Text(header.status)
            .font(Typography.small)
            .foregroundStyle(onStage ? Palette.inkSecondaryOnStage : Color.secondary)
        }
      }
      .lineLimit(1)
      .padding(.trailing, hold)
      .accessibilityElement(children: .combine)
      .accessibilityAddTraits(.isHeader)
      Spacer(minLength: 0)
      HStack(spacing: MainLayout.controlGap) {
        if let controls = header.controls {
          HeaderControls(state: controls, pulse: header.pulse, send: send)
            .transition(PageEntrance.arriving(reduceMotion: reduceMotion))
        }
        if let leave = header.leave {
          Button(leave) { send(.viewer(.leave)) }
            .buttonStyle(.headerCapsule)
            .transition(PageEntrance.arriving(reduceMotion: reduceMotion))
        }
      }
      .darkOnStage(onStage)
    }
    .padding(.leading, leading)
    .padding(.trailing, MainLayout.headerTrailing)
    .frame(height: WindowChrome.titleBand)
    .background {
      Color.clear
        .contentShape(Rectangle())
        .gesture(WindowDragGesture())
    }
    .animation(reduceMotion ? Motion.reduced : Motion.headerInk, value: onStage)
  }
}

#if DEBUG
  #Preview("A Mac's page, connecting and on the stage") {
    VStack(spacing: 0) {
      CardHeader(header: PreviewStates.headerHome, leading: MainLayout.headerInset, hold: 0, onStage: false) { _ in }
        .background(Palette.card)
      CardHeader(header: PreviewStates.headerConnecting, leading: MainLayout.headerInset, hold: 0, onStage: false) {
        _ in
      }
      .background(Palette.card)
      CardHeader(header: PreviewStates.headerOnStage, leading: PreviewStates.headerBesideToggle, hold: 0, onStage: true)
      { _ in }
      .background(Palette.cardOnStage)
    }
    .frame(width: PreviewStates.cardWidth)
  }

  #Preview("A Mac's page and Cancel, dark") {
    VStack(spacing: 0) {
      CardHeader(header: PreviewStates.headerHome, leading: MainLayout.headerInset, hold: 0, onStage: false) { _ in }
      CardHeader(header: PreviewStates.headerChecking, leading: MainLayout.headerInset, hold: 0, onStage: false) {
        _ in
      }
    }
    .frame(width: PreviewStates.cardWidth)
    .background(Palette.card)
    .preferredColorScheme(.dark)
  }
#endif

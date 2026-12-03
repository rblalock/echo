import SwiftUI

/// What is ever drawn on the picture, all solid: the control ring, the control note, the stats card, the paused
/// picture's dimming and chip, and a note at the bottom. It never takes a click; each part comes and goes with a short
/// fade, and the ring and the control note with their own timing.
public struct ViewerOverlay: View {
  let state: ViewerChromeState
  /// Whether the control note shows now.
  let showsControlNote: Bool

  /// Creates the overlay.
  public init(state: ViewerChromeState, showsControlNote: Bool) {
    self.state = state
    self.showsControlNote = showsControlNote
  }

  /// The view's content.
  public var body: some View {
    ZStack {
      if let reconnecting = state.reconnecting {
        Palette.pausedDim
          .transition(.opacity)
        VStack(spacing: ViewerLayout.chipGap) {
          OverlayChip {
            ProgressView()
              .controlSize(.small)
            Text(reconnecting)
          }
          if let detail = state.reconnectingDetail {
            Text(detail)
              .font(Typography.small)
              .foregroundStyle(Palette.pausedText)
          }
        }
        .transition(.opacity)
      }
      // Stroked on its edge at twice the width: the half outside the window is cut, so the ring is drawn inside it,
      // following the window's corners.
      ConcentricRectangle()
        .stroke(Color.accentColor, lineWidth: ViewerLayout.ring * 2)
        .opacity(state.mode == .controlling ? 1 : 0)
        .animation(state.mode == .controlling ? nil : Motion.ringOut, value: state.mode)
      VStack {
        OverlayChip {
          Text(state.controlNote.lead)
          KeyCap(keys: state.controlNote.keys)
          Text(state.controlNote.tail)
        }
        .padding(.top, ViewerLayout.noteTop)
        .opacity(showsControlNote ? 1 : 0)
        .animation(showsControlNote ? Motion.noteIn : Motion.noteOut, value: showsControlNote)
        Spacer()
        if let note = state.note {
          OverlayChip(height: ControlLayout.noteChip) {
            Text(note)
              .font(Typography.small)
          }
          .padding(.bottom, Spacing.m)
          .transition(.opacity)
        }
      }
      if !state.statsLines.isEmpty {
        VStack {
          HStack {
            Spacer()
            StatsView(state: StatsState(lines: state.statsLines))
              .padding(.trailing, ViewerLayout.statsTrailing)
          }
          .padding(.top, ViewerLayout.statsTop)
          Spacer()
        }
        .transition(.opacity)
      }
    }
    .animation(Motion.strong(Motion.crossFade), value: state.reconnecting)
    .animation(Motion.strong(Motion.crossFade), value: state.note)
    .animation(Motion.strong(Motion.crossFade), value: state.statsLines.isEmpty)
    .environment(\.colorScheme, .dark)
    .allowsHitTesting(false)
  }
}

#if DEBUG
  #Preview("Control begins, stats on") {
    ViewerOverlay(state: PreviewStates.controlling, showsControlNote: true)
      .frame(width: 900, height: 560)
      .background(.gray)
  }
#endif

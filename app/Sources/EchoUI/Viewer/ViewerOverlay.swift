import SwiftUI

/// What is ever drawn on the picture, all solid: the control ring, the lit edge while files dragged over it would go
/// there, the control note, the stats card, the paused picture's dimming and chip, and a note at the bottom, above the
/// transfer chip when there is one. It never takes a click; each part comes and goes with a short fade, and the ring
/// and the control note with their own timing.
public struct ViewerOverlay: View {
  let state: ViewerChromeState
  /// Whether the control note shows now.
  let showsControlNote: Bool
  /// Whether the picture is in a window, whose rounded bottom corners the ring follows; in full screen it is square.
  let inWindow: Bool

  /// Creates the overlay.
  ///
  /// - Parameters:
  ///   - state: What the window shows.
  ///   - showsControlNote: Whether the control note shows now.
  ///   - inWindow: Whether the picture is in a window rather than full screen.
  public init(state: ViewerChromeState, showsControlNote: Bool, inWindow: Bool) {
    self.state = state
    self.showsControlNote = showsControlNote
    self.inWindow = inWindow
  }

  // The picture's edge: square where it meets the toolbar, and at the bottom rounded as the window is, so the window
  // never cuts the ring's corners away; square all round in full screen.
  private var ring: UnevenRoundedRectangle {
    let corner = inWindow ? ViewerLayout.windowCorner : 0
    return UnevenRoundedRectangle(bottomLeadingRadius: corner, bottomTrailingRadius: corner)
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
              .contentTransition(.opacity)
          }
        }
        .transition(.opacity)
      }
      // Stroked on its edge at twice the width and clipped to the same shape, so only the inner half shows: the ring is
      // the same width on every side, where the window's edge is and where it meets the toolbar.
      ring
        .stroke(Color.accentColor, lineWidth: ViewerLayout.ring * 2)
        .clipShape(ring)
        .opacity(state.mode == .controlling ? 1 : 0)
        .animation(state.mode == .controlling ? nil : Motion.ringOut, value: state.mode)
      ZStack {
        Palette.dropTint
        ring
          .stroke(Color.accentColor, lineWidth: ViewerLayout.dropEdge * 2)
          .clipShape(ring)
      }
      .opacity(state.dropping ? 1 : 0)
      .animation(Motion.strong(Motion.crossFade), value: state.dropping)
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
          .padding(.bottom, state.noteRaised ? ViewerLayout.noteOverChip : Spacing.m)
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
    .animation(Motion.strong(Motion.crossFade), value: state.reconnectingDetail)
    // A note rises over the transfer chip as the chip fades in, and settles back as it goes, rather than jumping.
    .animation(Motion.strong(Motion.crossFade), value: state.noteRaised)
    .animation(Motion.strong(Motion.crossFade), value: state.note)
    .animation(Motion.strong(Motion.crossFade), value: state.statsLines.isEmpty)
    .environment(\.colorScheme, .dark)
    .allowsHitTesting(false)
  }
}

#if DEBUG
  #Preview("Control begins, stats on") {
    ViewerOverlay(state: PreviewStates.controlling, showsControlNote: true, inWindow: true)
      .frame(width: 900, height: 560)
      .background(.gray)
  }

  #Preview("Files dragged over, light") {
    ViewerOverlay(state: PreviewStates.dropping, showsControlNote: false, inWindow: true)
      .frame(width: 900, height: 560)
      .background(.gray)
      .preferredColorScheme(.light)
  }

  #Preview("Files dragged over, dark") {
    ViewerOverlay(state: PreviewStates.dropping, showsControlNote: false, inWindow: true)
      .frame(width: 900, height: 560)
      .background(.gray)
      .preferredColorScheme(.dark)
  }

  #Preview("Files dragged over while watching") {
    ViewerOverlay(state: PreviewStates.dropWhileWatching, showsControlNote: false, inWindow: true)
      .frame(width: 900, height: 560)
      .background(.gray)
  }

  #Preview("Reconnecting, still trying") {
    ViewerOverlay(state: PreviewStates.stillReconnecting, showsControlNote: false, inWindow: true)
      .frame(width: 900, height: 560)
      .background(.gray)
  }
#endif

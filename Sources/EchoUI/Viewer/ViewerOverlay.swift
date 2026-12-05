import SwiftUI

/// What is ever drawn on the picture, all solid: the control ring, the lit edge while files dragged over it would go
/// there, the stats card, a paused picture's dimming and, once the pause has lasted, its chip, and at the bottom the
/// control note and a note, above the transfer chip when there is one. It never takes a click; each part comes and
/// goes with a short fade, and the ring and the control note with their own timing.
public struct ViewerOverlay: View {
  let state: ViewerChromeState
  /// Whether the control note shows now.
  let showsControlNote: Bool
  /// The picture's corner, which the ring follows.
  let corner: CGFloat

  /// Creates the overlay.
  ///
  /// - Parameters:
  ///   - state: What the window shows.
  ///   - showsControlNote: Whether the control note shows now.
  ///   - corner: The picture's corner: rounded in a window, square in full screen.
  public init(state: ViewerChromeState, showsControlNote: Bool, corner: CGFloat) {
    self.state = state
    self.showsControlNote = showsControlNote
    self.corner = corner
  }

  // The picture's edge, its corners rounded as the picture's, so nothing cuts the ring's corners away.
  private var ring: RoundedRectangle {
    RoundedRectangle(cornerRadius: corner)
  }

  /// The view's content.
  public var body: some View {
    ZStack {
      if state.dimmed {
        Palette.pausedDim
          .transition(.opacity)
      }
      if let reconnecting = state.reconnecting {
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
      // the same width on every side, its corners following the picture's.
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
        Spacer()
        OverlayChip {
          Text(state.controlNote.lead)
          KeyCap(keys: state.controlNote.keys)
          Text(state.controlNote.tail)
        }
        .opacity(showsControlNote ? 1 : 0)
        .animation(showsControlNote ? Motion.noteIn : Motion.noteOut, value: showsControlNote)
        .padding(.bottom, state.note == nil && !state.noteRaised ? MainLayout.hintBottom : Spacing.s)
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
    .animation(Motion.strong(Motion.crossFade), value: state.dimmed)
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
    ViewerOverlay(state: PreviewStates.controlling, showsControlNote: true, corner: MainLayout.screenRadius)
      .frame(width: 900, height: 560)
      .background(.gray)
  }

  #Preview("Files dragged over, light") {
    ViewerOverlay(state: PreviewStates.dropping, showsControlNote: false, corner: MainLayout.screenRadius)
      .frame(width: 900, height: 560)
      .background(.gray)
      .preferredColorScheme(.light)
  }

  #Preview("Files dragged over, dark") {
    ViewerOverlay(state: PreviewStates.dropping, showsControlNote: false, corner: MainLayout.screenRadius)
      .frame(width: 900, height: 560)
      .background(.gray)
      .preferredColorScheme(.dark)
  }

  #Preview("Files dragged over while watching") {
    ViewerOverlay(state: PreviewStates.dropWhileWatching, showsControlNote: false, corner: MainLayout.screenRadius)
      .frame(width: 900, height: 560)
      .background(.gray)
  }

  #Preview("Paused, before the chip") {
    ViewerOverlay(state: PreviewStates.paused, showsControlNote: false, corner: MainLayout.screenRadius)
      .frame(width: 900, height: 560)
      .background(.gray)
  }

  #Preview("Reconnecting, still trying") {
    ViewerOverlay(state: PreviewStates.stillReconnecting, showsControlNote: false, corner: MainLayout.screenRadius)
      .frame(width: 900, height: 560)
      .background(.gray)
  }
#endif

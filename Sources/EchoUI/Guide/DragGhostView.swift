import SwiftUI

/// Echo's icon, see-through, carried by a hand from the guide's icon into System Settings' list: how to allow Echo,
/// shown as well as told. Under Reduce Motion nothing flies; a still hint rests where Echo lands. It takes no clicks,
/// and VoiceOver skips it, as the card says the same in words. Nothing is drawn without a path.
public struct DragGhostView: View {
  let path: DragGhostPath?
  // A render's one moment of the loop, and whether it is drawn as Reduce Motion would; nil plays the loop.
  let moment: TimeInterval?
  let drawsStill: Bool
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  /// Creates the ghost.
  ///
  /// - Parameter path: Where it travels; nil draws nothing.
  public init(path: DragGhostPath?) {
    self.path = path
    moment = nil
    drawsStill = false
  }

  /// The ghost on its path, playing, at one moment, or still.
  public var body: some View {
    Group {
      if let path {
        if let moment {
          ghost(DragGhostTrack.at(moment, reduceMotion: reduceMotion || drawsStill), on: path)
        } else if reduceMotion {
          ghost(.landed, on: path)
        } else {
          TimelineView(.animation(minimumInterval: Motion.ghostFrame)) { context in
            ghost(DragGhostTrack.at(context.date.timeIntervalSince(path.start), reduceMotion: false), on: path)
          }
        }
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .allowsHitTesting(false)
    .accessibilityHidden(true)
  }

  private func ghost(_ track: DragGhostTrack, on path: DragGhostPath) -> some View {
    ZStack(alignment: .bottomTrailing) {
      AppIconArt(side: GuideLayout.icon)
      Image(systemName: "hand.point.up.left.fill")
        .font(.system(size: GuideLayout.ghostHand))
        .foregroundStyle(Palette.overlay)
        .shadow(color: Palette.onAccent, radius: ControlLayout.hairline)
        .offset(x: GuideLayout.ghostHandOffset, y: GuideLayout.ghostHandOffset)
    }
    .scaleEffect(track.scale)
    .opacity(track.opacity * GuideLayout.ghostOpacity)
    .position(path.point(at: track.progress))
  }
}

#if DEBUG
  extension DragGhostView {
    /// The ghost drawn at one moment of its loop, as a preview shows it.
    init(path: DragGhostPath, at moment: TimeInterval, reduceMotion: Bool = false) {
      self.path = path
      self.moment = moment
      drawsStill = reduceMotion
    }
  }

  #Preview("Four moments, and still") {
    let path = DragGhostPath(from: CGPoint(x: 60, y: 160), to: CGPoint(x: 300, y: 70), start: .now)
    VStack {
      ForEach([0.2, 0.9, 1.5, 1.9], id: \.self) { moment in
        DragGhostView(path: path, at: moment)
          .frame(width: 360, height: 220)
          .background(Palette.fillSoft)
      }
      DragGhostView(path: path, at: 0.9, reduceMotion: true)
        .frame(width: 360, height: 220)
        .background(Palette.fillSoft)
    }
    .padding()
  }

  #Preview("Playing, dark") {
    DragGhostView(path: DragGhostPath(from: CGPoint(x: 60, y: 160), to: CGPoint(x: 300, y: 70), start: .now))
      .frame(width: 360, height: 220)
      .background(Palette.window)
      .preferredColorScheme(.dark)
  }
#endif

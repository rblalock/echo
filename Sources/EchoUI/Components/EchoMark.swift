import SwiftUI

/// Echo's mark: this Mac as a disc in front, the other Mac as a ring behind it, with a clean gap between.
/// Active, the ring fills in. Drawn in one colour so it works as a template. While connecting, the disc and the ring
/// trade places and back (``ConnectingMark``).
public struct EchoMark: View {
  /// The side of the square the mark's geometry is drawn in.
  public static let square = EchoLayout.square
  /// The part of that square the mark covers, centred in it.
  public static let box = EchoLayout.box

  let active: Bool
  let swap: Double

  /// Creates the mark.
  ///
  /// - Parameters:
  ///   - active: Whether another Mac is watching this one, which fills the ring in.
  ///   - swap: How far the disc and the ring have traded places: 0 at rest, 1 swapped.
  public init(active: Bool, swap: Double = 0) {
    self.active = active
    self.swap = swap
  }

  /// The mark, scaled to fill its frame.
  public var body: some View {
    Canvas { context, size in
      let scale = min(size.width, size.height) / EchoLayout.square
      context.translateBy(
        x: (size.width - EchoLayout.square * scale) / 2,
        y: (size.height - EchoLayout.square * scale) / 2
      )
      context.scaleBy(x: scale, y: scale)
      let centres = EchoLayout.centres(swap: swap)
      context.drawLayer { layer in
        if active {
          layer.fill(Self.circle(centres.behind, EchoLayout.disc), with: .foreground)
        } else {
          layer.stroke(
            Self.circle(centres.behind, EchoLayout.ring),
            with: .foreground,
            lineWidth: EchoLayout.ringWidth
          )
        }
        layer.blendMode = .clear
        layer.fill(Self.circle(centres.front, EchoLayout.gap), with: .foreground)
      }
      context.fill(Self.circle(centres.front, EchoLayout.disc), with: .foreground)
    }
  }

  private static func circle(_ centre: CGPoint, _ radius: CGFloat) -> Path {
    Path(ellipseIn: CGRect(x: centre.x - radius, y: centre.y - radius, width: radius * 2, height: radius * 2))
  }
}

#if DEBUG
  #Preview("Idle and active") {
    HStack {
      ForEach([false, true], id: \.self) { active in
        EchoMark(active: active)
          .frame(width: EchoMark.square, height: EchoMark.square)
      }
    }
    .padding()
  }

  #Preview("Half way and swapped") {
    HStack {
      ForEach([0.5, 1], id: \.self) { swap in
        EchoMark(active: false, swap: swap)
          .frame(width: EchoMark.square, height: EchoMark.square)
      }
    }
    .padding()
  }
#endif

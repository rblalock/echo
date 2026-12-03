import SwiftUI

/// Echo's mark: this Mac as a disc in front, the other Mac as a ring behind it, with a clean gap between.
/// Active, the ring fills in. Drawn in one colour so it works as a template.
public struct EchoMark: View {
  /// The side of the square the mark's geometry is drawn in.
  public static let square = EchoLayout.square
  /// The part of that square the mark covers, centred in it.
  public static let box = EchoLayout.box

  let active: Bool

  /// Creates the mark.
  ///
  /// - Parameter active: Whether another Mac is watching this one, which fills the ring in.
  public init(active: Bool) {
    self.active = active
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
      context.drawLayer { layer in
        if active {
          layer.fill(Self.circle(EchoLayout.behind, EchoLayout.disc), with: .foreground)
        } else {
          layer.stroke(
            Self.circle(EchoLayout.behind, EchoLayout.ring),
            with: .foreground,
            lineWidth: EchoLayout.ringWidth
          )
        }
        layer.blendMode = .clear
        layer.fill(Self.circle(EchoLayout.front, EchoLayout.gap), with: .foreground)
      }
      context.fill(Self.circle(EchoLayout.front, EchoLayout.disc), with: .foreground)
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
#endif

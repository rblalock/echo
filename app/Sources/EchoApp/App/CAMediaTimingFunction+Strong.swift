import EchoUI
import QuartzCore

extension CAMediaTimingFunction {
  /// The strong ease-out every fade uses, for AppKit and Core Animation.
  static let strong = CAMediaTimingFunction(
    controlPoints: Float(Motion.curve.0),
    Float(Motion.curve.1),
    Float(Motion.curve.2),
    Float(Motion.curve.3)
  )
}

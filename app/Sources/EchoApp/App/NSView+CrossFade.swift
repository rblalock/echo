import AppKit
import EchoUI
import QuartzCore

extension NSView {
  /// Cross-fades what the view draws next from what it draws now, on the strong curve. For hosted SwiftUI that Auto
  /// Layout sizes from its intrinsic size, as the transfer chip over the picture: a change is applied inside that
  /// measurement, where its parts don't animate, and a small view changing whole reads better as one fade.
  ///
  /// - Parameter duration: The fade's duration in seconds.
  func crossFadeNextChange(over duration: Double) {
    wantsLayer = true
    let fade = CATransition()
    fade.type = .fade
    fade.duration = duration
    fade.timingFunction = .strong
    layer?.add(fade, forKey: nil)
  }
}

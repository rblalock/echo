import SwiftUI

/// The ghost at one moment of its loop: how far it has come from the card's icon to the list, how much of it shows,
/// and its size. Each loop it appears, travels, lands smaller as it fades, then rests unseen.
public struct DragGhostTrack: Equatable, Sendable {
  /// How far along from the icon to the list, from 0 to 1.
  public var progress: Double
  /// How much of it shows, from 0 to 1.
  public var opacity: Double
  /// Its size, 1 being the icon's.
  public var scale: Double

  /// Creates a moment.
  public init(progress: Double, opacity: Double, scale: Double) {
    self.progress = progress
    self.opacity = opacity
    self.scale = scale
  }

  /// Resting where it lands, whole: what Reduce Motion shows in place of the flight.
  public static let landed = DragGhostTrack(progress: 1, opacity: 1, scale: 1)

  /// The moment `time` into the loop, or the still hint under Reduce Motion, where nothing moves.
  ///
  /// - Parameters:
  ///   - time: Seconds since the loop began; it repeats every ``Motion/ghostCycle``.
  ///   - reduceMotion: Whether Reduce Motion is on.
  /// - Returns: The ghost then.
  public static func at(_ time: TimeInterval, reduceMotion: Bool) -> DragGhostTrack {
    guard !reduceMotion else {
      return landed
    }
    let remainder = time.truncatingRemainder(dividingBy: Motion.ghostCycle)
    let moment = remainder < 0 ? remainder + Motion.ghostCycle : remainder
    switch moment {
    case ..<Motion.ghostAppear:
      return DragGhostTrack(progress: 0, opacity: moment / Motion.ghostAppear, scale: 1)
    case ..<Motion.ghostTravel:
      let travelled = (moment - Motion.ghostAppear) / (Motion.ghostTravel - Motion.ghostAppear)
      return DragGhostTrack(progress: eased(travelled), opacity: 1, scale: 1)
    case ..<Motion.ghostLand:
      let landing = (moment - Motion.ghostTravel) / (Motion.ghostLand - Motion.ghostTravel)
      return DragGhostTrack(progress: 1, opacity: 1 - landing, scale: 1 - Motion.ghostShrink * landing)
    default:
      return DragGhostTrack(progress: 1, opacity: 0, scale: 1 - Motion.ghostShrink)
    }
  }

  /// Eases in and out: slow off the icon, quick across, slow into the list.
  ///
  /// - Parameter linear: How far along in time, from 0 to 1.
  /// - Returns: How far along the path.
  static func eased(_ linear: Double) -> Double {
    let rest = 2 - 2 * linear
    return linear < 1 / 2 ? 2 * linear * linear : 1 - rest * rest / 2
  }
}

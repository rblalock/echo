import CoreGraphics
import EchoLink
import Synchronization

/// The one way an event Echo posted may reach Echo's own windows: while a drop Echo began itself runs, for at most a
/// second, one left press inside its panel and into the panel's window, then the left drags and the release that carry
/// the drag it starts. Every other posted event is dropped on its way into Echo, so a viewer can never click or type
/// into its windows.
///
/// Drags and the release follow the press to the window it went to, the panel, and then carry the drag: no other Echo
/// window takes them without a press of its own, which is refused.
public final class DropOpening: Sendable {
  struct State: Equatable {
    /// The panel, in global points from the top left.
    var panel: CGRect
    /// The panel's window, which the press must reach.
    var window: Int
    /// Host time past which nothing more is let in.
    var until: UInt64
    /// Whether the panel has had its press: no second one passes.
    var pressed = false
  }

  /// The longest a drop may run, from the press to the drag's end.
  static let longest: UInt64 = 1_000_000_000

  private let state = Mutex<State?>(nil)

  /// Closed: nothing posted reaches Echo.
  public init() {}

  /// A drop begins, its panel at this place: open from now for at most ``longest``.
  ///
  /// - Parameters:
  ///   - panel: The panel, in global points from the top left.
  ///   - window: The panel's window number.
  func open(_ panel: CGRect, window: Int) {
    state.withLock { $0 = State(panel: panel, window: window, until: HostTime.now() + Self.longest) }
  }

  /// The panel had its press: from now only the drags and the release pass.
  ///
  /// - Parameter window: The panel's window number; another drop's opening is left alone.
  func pressed(window: Int) {
    state.withLock { state in
      if state?.window == window {
        state?.pressed = true
      }
    }
  }

  /// The drop is over.
  ///
  /// - Parameter window: The panel's window number; another drop's opening is left alone.
  func close(window: Int) {
    state.withLock { state in
      if state?.window == window {
        state = nil
      }
    }
  }

  /// Whether an event Echo posted may reach Echo now.
  ///
  /// - Parameters:
  ///   - type: Its type.
  ///   - location: Where it is, in global points from the top left.
  ///   - window: The window it goes to, by number; nil where that isn't told, and the place alone decides.
  /// - Returns: Whether it passes.
  public func admits(_ type: CGEventType, at location: CGPoint, window: Int?) -> Bool {
    let open = state.withLock { $0 }
    return Self.admits(type, at: location, window: window, open, now: HostTime.now())
  }

  /// The rule: only one left press, inside the panel and into its window, then left drags and the release, and only
  /// while a drop is open.
  ///
  /// - Parameters:
  ///   - type: The event's type.
  ///   - location: Where it is.
  ///   - window: The window it goes to, or nil when that isn't told.
  ///   - open: The drop under way, if any.
  ///   - now: Host time now.
  /// - Returns: Whether it passes.
  static func admits(_ type: CGEventType, at location: CGPoint, window: Int?, _ open: State?, now: UInt64) -> Bool {
    guard let open, now <= open.until else {
      return false
    }
    switch type {
    case .leftMouseDown:
      return !open.pressed && open.panel.contains(location) && (window ?? open.window) == open.window
    case .leftMouseDragged, .leftMouseUp:
      return true
    default:
      return false
    }
  }
}

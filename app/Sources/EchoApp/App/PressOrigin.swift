import AppKit
import EchoLink

/// Where a press on one of Echo's own controls came from: the person's own mouse, trackpad or keyboard on that window
/// just now, or anything else (an accessibility press, which runs with no event, or an event another process posted).
nonisolated enum PressOrigin: Equatable, Sendable {
  case person
  case elsewhere

  // A control's action runs while AppKit handles the click or key that made it, 7 ms after it in Atlas's helper; a
  // quarter second is far beyond that and short of a person's next click.
  private static let fresh: TimeInterval = 0.25
  private static let presses: Set<NSEvent.EventType> = [.leftMouseDown, .leftMouseUp, .keyDown, .keyUp]

  /// Where the press being answered now came from.
  ///
  /// - Parameter window: The window whose control was pressed.
  /// - Returns: The person, when AppKit is handling their own click or key in that window; else elsewhere.
  @MainActor
  static func now(in window: NSWindow) -> PressOrigin {
    let event = NSApplication.shared.currentEvent
    let quartz = event?.cgEvent
    let inWindow = event?.window === window
    let age = event.map { ProcessInfo.processInfo.systemUptime - $0.timestamp } ?? 0
    let tagged = quartz?.getIntegerValueField(.eventSourceUserData) == InputTag.value
    let poster = quartz?.getIntegerValueField(.eventSourceUnixProcessID)
    let relayed = poster.map(HumanRelay.posted(by:)) ?? false
    let origin = of(type: event?.type, inWindow: inWindow, age: age, tagged: tagged, poster: poster, relayed: relayed)
    // What each press was judged on, so a press of the person's own that asks anyway can be told apart: no name, key or
    // place in it.
    let type = event.map { String(describing: $0.type.rawValue) } ?? "none"
    let posterText = poster.map(String.init) ?? "none"
    Log.input.notice(
      """
      A press on Echo's own control: event \(type, privacy: .public), in its window \(inWindow, privacy: .public), \
      \(Int(age * 1_000), privacy: .public) ms old, tagged \(tagged, privacy: .public), \
      posted by \(posterText, privacy: .public), relayed \(relayed, privacy: .public): \
      \(origin == .person ? "the person" : "elsewhere", privacy: .public)
      """
    )
    return origin
  }

  /// Where a press came from, by the event AppKit is handling as it runs.
  ///
  /// - Parameters:
  ///   - type: The event's type; nil without one, as for an accessibility press.
  ///   - inWindow: Whether it is in the window whose control was pressed.
  ///   - age: How long ago it happened, in seconds.
  ///   - tagged: Whether it carries Echo's tag, as one Echo posted for a viewer.
  ///   - poster: The process that posted it, which macOS writes over whatever the poster set: 0 for the window server,
  ///     and so for the Mac's own keyboard, mouse and trackpad; nil without a Quartz event.
  ///   - relayed: Whether that process is one of Apple's relays of a person's input, as ``HumanRelay`` says: Screen
  ///     Sharing, Remote Desktop or Universal Control, posting what the person does elsewhere.
  /// - Returns: The person only for a fresh click or key of their own in that window, made here or relayed by Apple.
  static func of(
    type: NSEvent.EventType?,
    inWindow: Bool,
    age: TimeInterval,
    tagged: Bool,
    poster: Int64?,
    relayed: Bool
  ) -> PressOrigin {
    guard let type, presses.contains(type), inWindow, age >= 0, age <= fresh, !tagged, let poster,
      poster == 0 || relayed
    else {
      return .elsewhere
    }
    return .person
  }
}

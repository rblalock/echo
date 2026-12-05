import AppKit
import EchoWire

// The wire's modifiers and AppKit's flags, each as the other writes them.
nonisolated extension Modifiers {
  private static let flagPairs: [(flag: NSEvent.ModifierFlags, modifier: Modifiers)] = [
    (.shift, .shift), (.control, .control), (.option, .option), (.command, .command), (.capsLock, .capsLock),
    (.function, .function),
  ]

  /// The modifiers held, from an event's flags.
  ///
  /// - Parameter flags: The flags.
  init(_ flags: NSEvent.ModifierFlags) {
    self = Self.flagPairs.reduce(into: Modifiers()) { result, pair in
      if flags.contains(pair.flag) {
        result.insert(pair.modifier)
      }
    }
  }

  /// The modifiers as AppKit writes them, as a menu's key equivalent takes them.
  var eventFlags: NSEvent.ModifierFlags {
    Self.flagPairs.reduce(into: NSEvent.ModifierFlags()) { result, pair in
      if contains(pair.modifier) {
        result.insert(pair.flag)
      }
    }
  }
}

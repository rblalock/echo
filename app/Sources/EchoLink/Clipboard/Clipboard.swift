import AppKit
import EchoWire

/// This Mac's clipboard as Echo shares it: text only, never a copy marked concealed or transient (such as a
/// password), never the same copy twice or the text Echo wrote itself, and read where macOS would ask the person
/// first, or from another device, only when the person is pasting. Each look is a hand-off: what it returns is sent.
@MainActor
public final class Clipboard {
  // nspasteboard.org's markers for copies that shouldn't leave the Mac.
  private static let privateTypes = [
    NSPasteboard.PasteboardType("org.nspasteboard.ConcealedType"),
    NSPasteboard.PasteboardType("org.nspasteboard.TransientType"),
  ]
  // A copy from another device through Universal Clipboard, fetched over the air when read.
  private static let remote = NSPasteboard.PasteboardType("com.apple.is-remote-clipboard")

  private let pasteboard: NSPasteboard
  private let access: @MainActor () -> NSPasteboard.AccessBehavior
  private var seen: Int?

  /// The general clipboard.
  ///
  /// - Parameter skipsCurrent: Whether what is on it now never goes: true on the shared Mac, where only copies made
  ///   during the session go; false on the viewer, whose person may have copied before opening the Mac.
  public convenience init(skipsCurrent: Bool) {
    let general = NSPasteboard.general
    self.init(general, skipsCurrent: skipsCurrent) { general.accessBehavior }
  }

  init(
    _ pasteboard: NSPasteboard,
    skipsCurrent: Bool = true,
    access: @escaping @MainActor () -> NSPasteboard.AccessBehavior
  ) {
    self.pasteboard = pasteboard
    self.access = access
    seen = skipsCurrent ? pasteboard.changeCount : nil
  }

  /// Puts text the other Mac sent on the clipboard.
  ///
  /// - Parameter text: The text.
  public func write(_ text: ClipboardText) {
    pasteboard.clearContents()
    pasteboard.setString(text.text, forType: .string)
    seen = pasteboard.changeCount
  }

  /// What was copied since the last look, if anything.
  ///
  /// - Parameter asking: Whether macOS may ask the person before Echo reads: only when they are pasting here.
  /// - Returns: The text, ``ClipboardCopy/notAllowed`` when reading would ask and may not, or nil.
  public func copied(asking: Bool) -> ClipboardCopy? {
    guard pasteboard.changeCount != seen else {
      return nil
    }
    switch access() {
    case .alwaysAllow:
      break
    case .alwaysDeny:
      seen = pasteboard.changeCount
      return nil
    default:
      // Not marked seen: once allowed, or when the person pastes, it is still sent.
      guard asking else {
        return .notAllowed
      }
    }
    let count = pasteboard.changeCount
    let types = pasteboard.types ?? []
    guard asking || !types.contains(Self.remote) else {
      return nil
    }
    let string = types.contains(where: Self.privateTypes.contains) ? nil : pasteboard.string(forType: .string)
    // A copy made while reading is read again next time.
    guard pasteboard.changeCount == count else {
      return nil
    }
    seen = count
    guard let string else {
      return nil
    }
    guard let text = ClipboardText(string) else {
      Log.clipboard.info("A copy too long to send stays on this Mac")
      return nil
    }
    return .text(text)
  }
}

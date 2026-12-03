import EchoLink
import EchoWire

/// The person's input on its way to the shared Mac, with this Mac's clipboard: what was copied here goes just before
/// the ⌘V that pastes it, and when the window becomes key if macOS lets Echo read without asking. A paste is read
/// a turn of the main run loop later, since macOS may ask the person first and the event tap that caught it must
/// return at once; input that comes meanwhile waits behind it, in order.
@MainActor
final class ViewerInput {
  private let clipboard: Clipboard
  private let send: (InputMessage) -> Void
  private var waiting: [InputMessage]?

  /// Creates the input.
  ///
  /// - Parameters:
  ///   - clipboard: This Mac's clipboard.
  ///   - send: Sends a message to the shared Mac.
  init(clipboard: Clipboard = Clipboard(skipsCurrent: false), send: @escaping (InputMessage) -> Void) {
    self.clipboard = clipboard
    self.send = send
  }

  /// Sends a message, after a paste being read.
  ///
  /// - Parameter message: The message.
  func input(_ message: InputMessage) {
    if waiting != nil {
      waiting?.append(message)
    } else {
      send(message)
    }
  }

  /// Sends what was copied here, then the ⌘V that pastes it.
  ///
  /// - Parameter key: The V key going down, with ⌘.
  func paste(_ key: Key) {
    guard waiting == nil else {
      waiting?.append(.key(key))
      return
    }
    waiting = []
    // Unstructured: runs on the main actor once the tap or the view that caught the key has returned. It has no wait,
    // so it runs to its end once started, and sends on the session of the moment.
    Task {
      if case .text(let text) = clipboard.copied(asking: true) {
        send(.clipboard(text))
      }
      send(.key(key))
      let held = waiting ?? []
      waiting = nil
      held.forEach(send)
    }
  }

  /// Control began: what was copied here goes ahead, if macOS lets Echo read it without asking.
  func arrive() {
    if case .text(let text) = clipboard.copied(asking: false) {
      input(.clipboard(text))
    }
  }

  /// Puts text copied on the shared Mac on this Mac's clipboard.
  ///
  /// - Parameter text: The text.
  func write(_ text: ClipboardText) {
    clipboard.write(text)
  }
}

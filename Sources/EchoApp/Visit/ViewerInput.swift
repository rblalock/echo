import AppKit
import EchoLink
import EchoViewer
import EchoWire

/// The person's input on its way to the shared Mac, with this Mac's clipboard: what was copied here goes just before
/// the ⌘V that pastes it, and copied text when the window becomes key if macOS lets Echo read without asking. A paste
/// is read a turn of the main run loop later, since macOS may ask the person first and the event tap that caught it
/// must return at once; input that comes meanwhile waits behind it, in order. Copied files or a picture are sent as a
/// transfer, and the ⌘V waits for them as ``PasteHold`` says; once that ran out, a ⌘V pressed while they are still on
/// their way waits for them as ``LatePaste`` says.
@MainActor
final class ViewerInput {
  // What waits behind a ⌘V being read: input, or another ⌘V, which goes only if the first did, or once a late paste
  // lands, as otherwise it would paste what was on the other Mac's clipboard before.
  private enum Held {
    case input(InputMessage)
    case paste(Key)
  }

  private let clipboard: Clipboard
  private let pasting: (ClipboardCopy) async -> PasteHold.Step
  private let send: (InputMessage) -> Void
  private let held: () -> NSEvent.ModifierFlags
  private var waiting: [Held]?
  // Counts each ⌘V read and each let go that cut one short, so a ⌘V whose wait was cut sends nothing when it ends.
  private var holds = 0
  private var late = LatePaste()

  /// Creates the input.
  ///
  /// - Parameters:
  ///   - clipboard: This Mac's clipboard.
  ///   - pasting: Sends copied files or a picture, and returns how the ⌘V's wait for them ended.
  ///   - held: The modifier flags the person holds now.
  ///   - send: Sends a message to the shared Mac.
  init(
    clipboard: Clipboard = Clipboard(skipsCurrent: false),
    pasting: @escaping (ClipboardCopy) async -> PasteHold.Step = { _ in .missed },
    held: @escaping () -> NSEvent.ModifierFlags = { NSEvent.modifierFlags },
    send: @escaping (InputMessage) -> Void
  ) {
    self.clipboard = clipboard
    self.pasting = pasting
    self.held = held
    self.send = send
  }

  /// Sends a message, after a paste being read. A let go goes at once, and the ⌘V being read, with the input behind
  /// it, never goes, nor one waiting for a late paste: control stopped, so nothing stays held there and nothing reaches
  /// a later session.
  ///
  /// - Parameter message: The message.
  func input(_ message: InputMessage) {
    guard case .letGo = message else {
      if waiting == nil {
        send(message)
      } else {
        waiting?.append(.input(message))
      }
      return
    }
    late.drop()
    if waiting != nil {
      waiting = nil
      holds += 1
    }
    send(message)
  }

  /// Sends what was copied here, then the ⌘V that pastes it: at once for text, and for files or a picture once they
  /// are on the other Mac's clipboard, if that is soon enough. With nothing new copied, it waits for a late paste.
  ///
  /// - Parameter key: The V key going down, with ⌘.
  func paste(_ key: Key) {
    guard waiting == nil else {
      waiting?.append(.paste(key))
      return
    }
    waiting = []
    holds += 1
    let hold = holds
    // Unstructured: runs on the main actor once the tap or the view that caught the key has returned. It runs to its
    // end on its own, within the hold's patience at most, and sends only while no let go cut its wait short.
    Task {
      guard holds == hold else {
        return
      }
      let step = await pastes(clipboard.copied(asking: true, files: true), with: key)
      guard holds == hold else {
        return
      }
      if step == .paste {
        send(.key(key))
      }
      let held = waiting ?? []
      waiting = nil
      for next in held {
        switch next {
        case .input(let message): send(message)
        case .paste(let other) where step == .paste: send(.key(other))
        case .paste(let other) where step == .late: late.press(other)
        case .paste: break
        }
      }
    }
  }

  /// A paste that ran past its hold ended: the ⌘V pressed while it went goes now, if it put what was copied on the
  /// other Mac's clipboard, and is never sent otherwise.
  ///
  /// - Parameter end: How its transfer ended.
  /// - Returns: Whether that ⌘V went.
  @discardableResult
  func latePasteEnded(_ end: FileEnd) -> Bool {
    guard let key = late.ended(end) else {
      return false
    }
    send(.key(key))
    // Its own key up may have gone before it, with the input after it: this one keeps the V from staying down there,
    // with the modifiers held now, so the ⌘ let go of meanwhile doesn't make the next click there a ⌘-click.
    if let up = InputMapping.key(code: key.code, down: false, flags: held()) {
      send(.key(up))
    }
    return true
  }

  /// What was copied here and never reached the other Mac's clipboard goes again with the next ⌘V, unless something
  /// newer was looked at since.
  func again() {
    clipboard.again()
  }

  // Sends a copy ahead of its ⌘V: how the ⌘V's wait for it ended. A copy newer than a late paste on its way drops the
  // ⌘V waiting for that paste, and with nothing new the ⌘V waits for it, if one is on its way.
  private func pastes(_ copy: ClipboardCopy?, with key: Key) async -> PasteHold.Step {
    guard let copy else {
      return late.press(key) ? .late : .paste
    }
    late.drop()
    switch copy {
    case .text(let text):
      send(.clipboard(text))
      return .paste
    case .notAllowed:
      return .paste
    case .files, .picture:
      let step = await pasting(copy)
      if step == .late {
        late.wentLate()
      }
      return step
    }
  }

  /// Control began: text copied here goes ahead, if macOS lets Echo read it without asking.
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

  /// Puts files or a picture brought from the shared Mac on this Mac's clipboard; never sent back with a ⌘V.
  ///
  /// - Parameter files: The files, where they are kept, or the picture's PNG bytes.
  /// - Returns: Whether they went on.
  func write(_ files: ClipboardFiles) -> Bool {
    clipboard.write(files)
  }

  /// This Mac's clipboard's change count, which tells a copy made here since.
  var count: Int {
    clipboard.count
  }
}

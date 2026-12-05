import AppKit
import CoreGraphics
import EchoLink
import EchoWire

/// Posts the viewer's input on this Mac, in order, from its own task: to the session event tap only, and nothing while
/// the screen is locked. The session decides whether this viewer may control the Mac. What it posts is tagged, and the
/// app drops tagged events that reach Echo's own windows.
actor InputPoster {
  private enum Order {
    case post(InputMessage)
    case show(UInt32)
    case lock(Bool)
    case letGo
    case drop([URL], CGPoint, CheckedContinuation<Bool, Never>)
  }

  private let source: CGEventSource
  private let clipboard: Clipboard
  private let dropping: @Sendable ([URL], CGPoint) async -> Bool
  private let queue: AsyncStream<Order>
  private let orders: AsyncStream<Order>.Continuation
  private var state = InputState()
  private var display: UInt32 = 0
  private var locked = false
  private var at: CGPoint?
  private var remainder: (x: Double, y: Double) = (0, 0)

  /// Creates the poster; fails when macOS gives no event source.
  ///
  /// - Parameters:
  ///   - clipboard: Where text the viewer copied goes, before the ⌘V that pastes it.
  ///   - dropping: Drops files at a point, as a person's drag would; whether the place there took them.
  init?(clipboard: Clipboard, dropping: @escaping @Sendable ([URL], CGPoint) async -> Bool) {
    // A source of its own, so this Mac's own keyboard state never mixes into what the viewer sends.
    guard let source = CGEventSource(stateID: .privateState) else {
      return nil
    }
    self.source = source
    self.clipboard = clipboard
    self.dropping = dropping
    (queue, orders) = AsyncStream<Order>.makeStream()
  }

  /// Posts what is sent, in order, until ``finish()``; the lane reader never waits on it.
  func work() async {
    for await order in queue {
      await run(order)
    }
  }

  /// Whether Echo may post input on this Mac.
  nonisolated var mayControl: Bool {
    AXIsProcessTrusted()
  }

  /// Posts one message, after those before it.
  nonisolated func post(_ message: InputMessage) {
    orders.yield(.post(message))
  }

  /// The picture now shows `display`, which positions are fractions of.
  nonisolated func show(_ display: UInt32) {
    orders.yield(.show(display))
  }

  /// The screen locked or unlocked; locking lets go of everything, and nothing is posted until it unlocks.
  nonisolated func lock(_ locked: Bool) {
    orders.yield(.lock(locked))
  }

  /// Drops files where the viewer let them go, after the input before it; the input after it waits for it, as it
  /// waits behind a paste. Nothing is dropped while the screen is locked, while the viewer holds a button down, or off
  /// the display shown.
  ///
  /// - Parameters:
  ///   - files: The files, on this Mac.
  ///   - point: The place checked for the drop, in global points, as ``point(x:y:)`` gave it.
  /// - Returns: Whether the place there took them.
  nonisolated func drop(_ files: [URL], at point: CGPoint) async -> Bool {
    await withCheckedContinuation { taken in
      if case .terminated = orders.yield(.drop(files, point, taken)) {
        taken.resume(returning: false)
      }
    }
  }

  /// Where a point the viewer sent is on this Mac's screen: on the display shown, in global points.
  ///
  /// - Parameters:
  ///   - x: Across the display, as a pointer's.
  ///   - y: Down the display, as a pointer's.
  /// - Returns: The point; nil when no display is shown.
  func point(x: UInt16, y: UInt16) -> CGPoint? {
    PointerMap.point(x: x, y: y, on: CGDisplayBounds(display))
  }

  /// Lets go of everything held, then ends ``work()``.
  nonisolated func finish() {
    orders.yield(.letGo)
    orders.finish()
  }

  private func run(_ order: Order) async {
    switch order {
    case .post(let message):
      guard !locked else {
        return
      }
      if case .clipboard(let text) = message {
        await clipboard.write(text)
      } else {
        deliver(message)
      }
    case .show(let display):
      self.display = display
    case .lock(let locked):
      self.locked = locked
      if locked {
        release()
      }
    case .letGo:
      release()
    case .drop(let files, let point, let taken):
      // The very place that was checked, and only while it is still on the display shown: a switch since would put
      // the drop somewhere nobody looked.
      let shown = CGDisplayBounds(display)
      guard !locked, state.held.buttons.isEmpty, shown.contains(point) else {
        taken.resume(returning: false)
        return
      }
      let took = await dropping(files, point)
      // The drop left the pointer there; the viewer's next move takes it back.
      at = point
      taken.resume(returning: took)
    }
  }

  private func deliver(_ message: InputMessage) {
    let bounds = CGDisplayBounds(display)
    let event: CGEvent?
    switch message {
    case .key(let key):
      let repeating = state.note(message)
      event = InputEvents.key(key, repeating: repeating, source: source)
    case .pointer(let pointer):
      at = PointerMap.point(x: pointer.x, y: pointer.y, on: bounds)
      event = at.flatMap { point in
        InputEvents.move(to: point, buttons: pointer.buttons, modifiers: state.modifiers, source: source)
      }
    case .click(let click):
      at = PointerMap.point(x: click.x, y: click.y, on: bounds)
      guard let point = at else {
        return
      }
      state.note(message)
      event = InputEvents.click(click, at: point, modifiers: state.modifiers, source: source)
    case .scroll(let scroll):
      event = at.flatMap {
        InputEvents.scroll(scroll, at: $0, modifiers: state.modifiers, remainder: &remainder, source: source)
      }
    case .letGo:
      release()
      return
    case .frameAck, .clipboard, .draggedOut:
      return
    }
    event?.post(tap: .cgSessionEventTap)
  }

  private func release() {
    let held = state.held
    for code in held.keys {
      if let key = Key(code: code, down: false, modifiers: []) {
        InputEvents.key(key, repeating: false, source: source)?
          .post(tap: .cgSessionEventTap)
      }
    }
    if let point = at {
      for button in held.buttons {
        if let click = Click(button: button, down: false, count: 1, x: 0, y: 0) {
          InputEvents.click(click, at: point, modifiers: [], source: source)?
            .post(tap: .cgSessionEventTap)
        }
      }
    }
    state = InputState()
  }
}

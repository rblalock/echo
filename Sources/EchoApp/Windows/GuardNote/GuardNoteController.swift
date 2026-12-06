import AppKit
import EchoUI

/// The note on the shared Mac when a click the other Mac sent through Echo lands on one of Echo's own windows, which
/// Echo drops: so the window doesn't look frozen to the person at the other Mac, who sees the note in the picture. It
/// shows by the window clicked, on its Space, clear of the prompt and the banner; it never takes the keyboard or a
/// click, and fades after a few seconds.
final class GuardNoteController {
  private let hosting: CardHostingView<GuardNoteView>
  private let window: CardWindow
  private let fade: CardFade
  private var shownAt: ContinuousClock.Instant?
  private var hold: Task<Void, Never>?
  private let name: () -> String

  /// Creates the note, hidden.
  ///
  /// - Parameter name: This Mac's name, as other Macs see it, read as the note shows, as the person may rename it.
  init(name: @escaping () -> String) {
    self.name = name
    hosting = CardHostingView(rootView: GuardNoteView(state: GuardNotePresenter.note(thisMac: name())))
    hosting.sizingOptions = [.intrinsicContentSize]
    window = CardWindow(content: hosting, keyboard: .never)
    window.ignoresMouseEvents = true
    // Level with the prompt and the banner, so one that comes up while the note holds is ordered over it.
    window.level = .floating
    fade = CardFade(window)
  }

  /// Shows the note by the window under a click Echo dropped, unless it showed a moment ago.
  ///
  /// - Parameter location: Where the click was, as Quartz gives it.
  func show(at location: CGPoint) {
    let now = ContinuousClock.now
    guard GuardNotePresenter.shows(since: shownAt.map { $0.duration(to: now) }),
      let main = NSScreen.screens.first
    else {
      return
    }
    hosting.rootView = GuardNoteView(state: GuardNotePresenter.note(thisMac: name()))
    let point = GuardNotePresenter.screenPoint(location, mainHeight: main.frame.height)
    // The note lets clicks through, so the window clicked can be the one under it.
    var number = NSWindow.windowNumber(at: point, belowWindowWithWindowNumber: 0)
    if number == window.windowNumber {
      number = NSWindow.windowNumber(at: point, belowWindowWithWindowNumber: number)
    }
    // A menu's window is no NSWindow: the note goes by the click itself.
    let clicked = NSApplication.shared.window(withWindowNumber: number)
    guard
      let screen = clicked?.screen ?? NSScreen.screens.first(where: { $0.frame.contains(point) }) ?? NSScreen.main
    else {
      return
    }
    let cards = NSApplication.shared.windows
      .compactMap { $0 as? CardWindow }
      .filter { $0 !== window && $0.isVisible && !$0.isPutAway }
      .map(\.card)
    let frame = GuardNotePresenter.frame(
      hosting.fittingSize,
      near: (clicked as? CardWindow)?.card ?? clicked?.frame ?? CGRect(origin: point, size: .zero),
      within: screen.visibleFrame,
      clear: cards
    )
    window.setCard(frame, display: true)
    shownAt = now
    fade.show()
    hold?.cancel()
    // Unstructured: the note's hold, replaced by the next note's and acting only while the note stands.
    hold = Task { [weak self] in
      guard (try? await Task.sleep(for: Motion.guardNoteHold)) != nil else {
        return
      }
      self?.fade.hide()
    }
  }
}

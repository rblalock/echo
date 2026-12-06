import AppKit
import EchoUI

/// The banner at the top right of the screen when another Mac connects, or what it may do changes, with Stop. It fades
/// after a few seconds, as the glyph goes on showing the session and the panel has Stop, so it never sits over the
/// person's work, or over the picture the other Mac sees. When this Mac can't give what was asked (no picture without
/// Screen Recording, no control without Accessibility), it stays, with the permission's next step, until that is
/// fixed or the session stopped. It never takes the keyboard.
final class BannerController {
  private let handler: SettingsHandler
  private let hosting = CardHostingView(rootView: BannerView(state: BannerPresenter.placeholder) { _ in })
  private let window: CardWindow
  private let fade: CardFade
  private var shown: BannerState?
  private var hold: Task<Void, Never>?
  // Whether the banner follows the permissions, which it does while it offers a fix.
  private var watching = false

  /// Creates the banner, hidden until a Mac connects.
  ///
  /// - Parameter handler: Where the session is and what the fix's step does, as the permission rows do it.
  init(handler: SettingsHandler) {
    self.handler = handler
    hosting.sizingOptions = [.intrinsicContentSize]
    window = CardWindow(content: hosting.pinnedToTop(), onEverySpace: true, keyboard: .never)
    window.level = .floating
    fade = CardFade(window)
    hosting.resized = { [weak self] in
      self?.fit($0)
    }
    follow { [echo = handler.echo, permissions = handler.permissions, preferences = handler.preferences] in
      BannerPresenter.banner(
        echo.host,
        since: echo.personSince ?? .now,
        permissions: permissions.states,
        asked: preferences.asked,
        reopening: echo.reopening,
        looks: echo.looks
      )
    } apply: { [weak self] state in
      self?.show(state)
    }
  }

  private func show(_ state: BannerState?) {
    watch(state?.fix != nil)
    guard let state else {
      shown = nil
      hold?.cancel()
      fade.hide()
      return
    }
    // Shown again only for a new session or a change in it, not for every update of the same one.
    guard state != shown else {
      return
    }
    shown = state
    guard draw(state) else {
      return
    }
    fade.show()
    hold?.cancel()
    hold = nil
    guard state.fix == nil else {
      return
    }
    // Unstructured: the banner's hold, cancelled when the session ends or changes, and acting only while it stands.
    hold = Task { [weak self] in
      // A sleep that ended just as a new state cancelled it must not hide what replaced it.
      guard (try? await Task.sleep(for: Motion.bannerHold)) != nil, !Task.isCancelled else {
        return
      }
      self?.fade.hide()
    }
  }

  // The banner drawn. One already up keeps its place and follows its content's size; one coming in takes its place
  // at the top right of the screen at once. False without a screen to put it on.
  private func draw(_ state: BannerState) -> Bool {
    hosting.rootView = BannerView(state: state) { [weak self] in self?.handle($0) }
    guard !window.isVisible else {
      return true
    }
    guard let screen = NSScreen.main else {
      return false
    }
    let size = hosting.fittingSize
    let visible = screen.visibleFrame
    window.setCard(
      NSRect(
        x: visible.maxX - ApprovalLayout.bannerInset - size.width,
        y: visible.maxY - ApprovalLayout.bannerInset - size.height,
        width: size.width,
        height: size.height
      ),
      display: true
    )
    return true
  }

  // A fix row coming, going or changing its step resizes the banner in step with it, its top right corner kept.
  private func fit(_ size: NSSize) {
    guard window.isVisible else {
      return
    }
    window.fitCard(size, keepingRight: true, over: Motion.crossFade)
  }

  private func handle(_ event: BannerEvent) {
    switch event {
    case .stop:
      handler.echo.send(.endSession)
    case .fix(let step):
      // The guide counts and comes back to what Settings shows: the banner has no list of its own.
      handler.handle(step, from: .settings)
    }
  }

  // A fix follows the permission as the person turns it on, with nothing polled.
  private func watch(_ on: Bool) {
    guard on != watching else {
      return
    }
    watching = on
    if on {
      handler.permissions.begin()
    } else {
      handler.permissions.end()
    }
  }
}

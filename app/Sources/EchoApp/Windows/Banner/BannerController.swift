import AppKit
import EchoUI

/// The banner at the top right of the screen when another Mac connects, or what it may do changes, with Stop. It fades
/// after a few seconds, as the glyph goes on showing the session and the panel has Stop, so it never sits over the
/// person's work, or over the picture the other Mac sees. It never takes the keyboard.
final class BannerController {
  private let echo: EchoController
  private let hosting = CardHostingView(rootView: BannerView(state: BannerPresenter.placeholder) {})
  private let window: CardWindow
  private let fade: CardFade
  private var shown: BannerState?
  private var hold: Task<Void, Never>?

  init(echo: EchoController) {
    self.echo = echo
    hosting.sizingOptions = [.intrinsicContentSize]
    window = CardWindow(content: hosting, onEverySpace: true, keyboard: .never)
    window.level = .floating
    fade = CardFade(window)
    follow { [echo] in
      BannerPresenter.banner(echo.host, since: echo.personSince ?? .now)
    } apply: { [weak self] state in
      self?.show(state)
    }
  }

  private func show(_ state: BannerState?) {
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
    hosting.rootView = BannerView(state: state) { [echo] in echo.send(.endSession) }
    guard let screen = NSScreen.main else {
      return
    }
    let size = hosting.fittingSize
    let visible = screen.visibleFrame
    window.setFrame(
      NSRect(
        x: visible.maxX - ApprovalLayout.bannerInset - size.width,
        y: visible.maxY - ApprovalLayout.bannerInset - size.height,
        width: size.width,
        height: size.height
      ),
      display: true
    )
    fade.show()
    hold?.cancel()
    // Unstructured: the banner's hold, cancelled when the session ends or changes, and acting only while it stands.
    hold = Task { [weak self] in
      guard (try? await Task.sleep(for: Motion.bannerHold)) != nil else {
        return
      }
      self?.fade.hide()
    }
  }
}

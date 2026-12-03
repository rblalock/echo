import AppKit
import EchoUI

/// The banner at the top right of the screen while another Mac is connected, with Stop. It never takes the keyboard
/// from the person's own work.
final class BannerController {
  private let echo: EchoController
  private let hosting = CardHostingView(rootView: BannerView(state: BannerPresenter.placeholder) {})
  private let window: CardWindow
  private let fade: CardFade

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
      fade.hide()
      return
    }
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
  }
}

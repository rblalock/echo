import AppKit
import EchoLink
import EchoUI

/// The prompt near the top of the screen while an unknown Mac asks. It never takes the keyboard from the person's
/// work, so a Return typed elsewhere can't allow a Mac: once the person clicks the card, Return allows and Esc doesn't.
/// It counts down the time left.
final class ApprovalController {
  // The countdown shows whole seconds.
  private static let tick = Duration.seconds(1)
  private static let settle = Duration.milliseconds(700)

  private let echo: EchoController
  private let hosting = CardHostingView(rootView: ApprovalView(state: ApprovalPresenter.placeholder) { _ in })
  private let window: CardWindow
  private let fade: CardFade
  private var ticking: Task<Void, Never>?
  // When the prompt came up: Allow counts only once it has been seen, so a click meant for what was under it, a
  // moment before, never lets a Mac in.
  private var shownAt: (code: String, at: ContinuousClock.Instant)?

  init(echo: EchoController) {
    self.echo = echo
    hosting.sizingOptions = [.intrinsicContentSize]
    window = CardWindow(content: hosting, onEverySpace: true, keyboard: .afterClick)
    window.level = .floating
    fade = CardFade(window)
    follow { [echo] in
      (echo.host.request, echo.prompt, echo.requestSince)
    } apply: { [weak self] request, choice, since in
      self?.show(request, choice: choice, since: since)
    }
  }

  private func show(_ request: PairingRequest?, choice: PromptChoice, since: Date?) {
    guard let request else {
      ticking?.cancel()
      ticking = nil
      // A prompt the person clicked goes at once, so a request that comes during a fade can't find it holding the
      // keyboard.
      if window.isKeyWindow {
        fade.drop()
      } else {
        fade.hide()
      }
      return
    }
    let now = Date.now
    let elapsed = Duration.seconds(now.timeIntervalSince(since ?? now))
    let state = ApprovalPresenter.prompt(request, choice: choice, left: Admission.decisionWindow - elapsed)
    hosting.rootView = ApprovalView(state: state) { [weak self] in self?.handle($0, request) }
    // Each request is seen before it can be allowed, also one that replaced another on the same prompt, and never
    // inherits the keyboard from the last: Return allows only a request the person clicked.
    if shownAt?.code != request.code.digits {
      shownAt = (request.code.digits, .now)
      if window.isKeyWindow {
        fade.drop()
      }
    }
    // A prompt already counting down is only redrawn, placed again if its size changed, as for a longer name; one
    // taken off for a new request comes back without the keyboard.
    guard ticking == nil else {
      let fitting = hosting.fittingSize
      let size = window.frame.size
      // AppKit rounds a fractional size, which would otherwise place it again every second.
      if Rounding.differs(fitting.width, size.width) || Rounding.differs(fitting.height, size.height) {
        place()
      }
      fade.show()
      return
    }
    place()
    fade.show()
    // Unstructured: the countdown redraws once a second while the prompt is up.
    ticking = Task { [weak self] in
      while (try? await Task.sleep(for: Self.tick)) != nil {
        guard let self else {
          return
        }
        self.show(self.echo.host.request, choice: self.echo.prompt, since: self.echo.requestSince)
      }
    }
  }

  private func place() {
    guard let screen = NSScreen.main else {
      return
    }
    let size = hosting.fittingSize
    let frame = screen.frame
    window.setFrame(
      NSRect(
        x: frame.midX - size.width / 2,
        y: frame.maxY - ApprovalLayout.top - size.height,
        width: size.width,
        height: size.height
      ),
      display: true
    )
  }

  private func handle(_ event: ApprovalEvent, _ request: PairingRequest) {
    switch event {
    case .letControl(let on):
      echo.send(.letControl(on))
    case .remember(let on):
      echo.send(.remember(on))
    case .allow:
      guard let shownAt, shownAt.code == request.code.digits, shownAt.at.duration(to: .now) >= Self.settle else {
        return
      }
      echo.send(.allow(code: request.code.digits))
    case .deny:
      echo.send(.decline(code: request.code.digits))
    }
  }
}

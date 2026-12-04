import AppKit
import EchoLink
import EchoUI
import SwiftUI

/// The prompt near the top of the screen while an unknown Mac asks. It never takes the keyboard from the person's
/// work, so a Return typed elsewhere can't allow a Mac: once the person clicks the card, Return allows and Esc doesn't.
/// It counts down the time left, and when nobody answered in time it says so for a moment, taking no clicks.
final class ApprovalController {
  // The countdown shows whole seconds.
  private static let tick = Duration.seconds(1)

  private let echo: EchoController
  private let hosting = CardHostingView(rootView: ApprovalView(state: ApprovalPresenter.placeholder) { _ in })
  private let window: CardWindow
  private let fade: CardFade
  private var ticking: Task<Void, Never>?
  // Which request the prompt came up with, and when, for whether a click on Allow counts.
  private var shownAt: (code: String, at: ContinuousClock.Instant)?
  // Whether a choice on the prompt was changed other than by the person's own click or key, for the request it shows;
  // Allow then needs the owner confirmed.
  private var choicesElsewhere = false
  // macOS asking the owner to confirm an Allow; a second press waits for that answer rather than asking again.
  private var confirming: Task<Void, Never>?
  // The request the prompt shows, and whether the person here answered it, for whether it ran out once it goes.
  private var prompted: PairingRequest?
  private var answered = false
  private var ranOutHold: Task<Void, Never>?

  init(echo: EchoController) {
    self.echo = echo
    hosting.sizingOptions = [.intrinsicContentSize]
    window = CardWindow(content: hosting.pinnedToTop(), onEverySpace: true, keyboard: .afterClick)
    window.level = .floating
    fade = CardFade(window)
    // A prompt up takes a new size at once, as for a longer name: what it shows changes without motion.
    hosting.resized = { [weak self] in
      self?.placeShown($0)
    }
    follow { [echo] in
      (echo.host.request, echo.prompt, echo.requestSince)
    } apply: { [weak self] request, choice, since in
      self?.show(request, choice: choice, since: since)
    }
  }

  private func show(_ request: PairingRequest?, choice: PromptChoice, since: Date?) {
    guard let request else {
      went()
      return
    }
    ranOutHold?.cancel()
    ranOutHold = nil
    window.ignoresMouseEvents = false
    prompted = request
    let now = Date.now
    let elapsed = Duration.seconds(now.timeIntervalSince(since ?? now))
    let state = ApprovalPresenter.prompt(request, choice: choice, left: Admission.decisionWindow - elapsed)
    hosting.rootView = ApprovalView(state: state) { [weak self] in self?.handle($0, request) }
    // Each request is seen before it can be allowed, also one that replaced another on the same prompt, and never
    // inherits the keyboard from the last: Return allows only a request the person clicked.
    if shownAt?.code != request.code.digits {
      shownAt = (request.code.digits, .now)
      choicesElsewhere = false
      answered = false
      stopConfirming()
      if window.isKeyWindow {
        fade.drop()
      }
    }
    // A prompt already counting down is only redrawn, and placed again once its size changed; one taken off for a new
    // request comes back without the keyboard.
    guard ticking == nil else {
      fade.show()
      return
    }
    place(hosting.fittingSize)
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

  // The request went: the prompt says so for a moment when it ran out unanswered, else goes at once.
  private func went() {
    ticking?.cancel()
    ticking = nil
    stopConfirming()
    // Already saying it ran out: that holds its time.
    guard ranOutHold == nil else {
      return
    }
    let upFor = shownAt.map { $0.at.duration(to: .now) } ?? .zero
    defer { prompted = nil }
    guard let request = prompted, ApprovalPresenter.ranOut(upFor: upFor, answered: answered) else {
      // A prompt the person clicked goes at once, so a request that comes during a fade can't find it holding the
      // keyboard.
      if window.isKeyWindow {
        fade.drop()
      } else {
        fade.hide()
      }
      return
    }
    showRanOut(request)
  }

  // Held without the keyboard, and letting clicks through to what is under it, until its time is up or a new request
  // replaces it.
  private func showRanOut(_ request: PairingRequest) {
    if window.isKeyWindow {
      fade.drop()
    }
    let state = ApprovalPresenter.ranOut(request)
    window.ignoresMouseEvents = true
    // The prompt dips out and the smaller card comes in its place, rather than snapping to it.
    fade.swap { [weak self] in
      guard let self else {
        return
      }
      self.hosting.rootView = ApprovalView(state: state) { _ in }
      self.place(self.hosting.fittingSize)
    }
    AccessibilityNotification.Announcement(state.title)
      .post()
    // Unstructured: the ran-out card's hold, cancelled by a new request; acts only while it stands.
    ranOutHold = Task { [weak self] in
      // A sleep that ended just as a new request cancelled it must not hide that request's prompt.
      guard (try? await Task.sleep(for: Motion.promptRanOut)) != nil, !Task.isCancelled, let self else {
        return
      }
      self.ranOutHold = nil
      self.fade.hide()
    }
  }

  private func placeShown(_ size: NSSize) {
    guard window.isVisible else {
      return
    }
    place(size)
  }

  private func place(_ size: NSSize) {
    guard let screen = NSScreen.main else {
      return
    }
    let frame = screen.frame
    window.setCard(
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
    // Read first, while AppKit is still handling the click or key that ran the action, if one did.
    let origin = PressOrigin.now(in: window)
    switch event {
    case .letControl(let on):
      choicesElsewhere = choicesElsewhere || origin != .person
      echo.send(.letControl(on))
    case .remember(let on):
      choicesElsewhere = choicesElsewhere || origin != .person
      echo.send(.remember(on))
    case .allow:
      let upFor = shownAt.map { $0.at.duration(to: .now) } ?? .zero
      guard ApprovalPresenter.counts(code: request.code.digits, shown: shownAt?.code, upFor: upFor) else {
        return
      }
      guard ApprovalPresenter.confirms(origin, choicesByPerson: !choicesElsewhere) else {
        answered = true
        echo.send(.allow(code: request.code.digits))
        return
      }
      confirm(request)
    case .deny:
      answered = true
      echo.send(.decline(code: request.code.digits))
    }
  }

  // Allow pressed other than by the person's own click or key, or after a choice was: the Mac goes in once macOS
  // confirms the owner, if the same request still asks with the same choices.
  private func confirm(_ request: PairingRequest) {
    guard confirming == nil else {
      return
    }
    let code = request.code.digits
    let asked = echo.prompt
    // Unstructured: macOS's dialog, up until the owner answers; cancelled, which takes the dialog away, when the
    // request goes or another replaces it.
    confirming = Task { [weak self] in
      let confirmed = await OwnerCheck.confirm(ApprovalPresenter.confirmation(request))
      guard let self, !Task.isCancelled else {
        return
      }
      self.confirming = nil
      let asking = self.echo.host.request?.code.digits
      let choice = self.echo.prompt
      if confirmed, ApprovalPresenter.counts(code: code, asking: asking, choice: choice, confirmedFor: asked) {
        self.answered = true
        self.echo.send(.allow(code: code))
      }
    }
  }

  private func stopConfirming() {
    confirming?.cancel()
    confirming = nil
  }
}

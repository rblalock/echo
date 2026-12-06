import EchoHost
import EchoLink
import EchoUI
import Foundation

/// The prompt's state, from the shared Mac's.
enum ApprovalPresenter {
  // Allow counts only once the prompt has been seen this long, so a click meant for what was under it, a moment
  // before it came up, never lets a Mac in.
  private static let settle = Duration.milliseconds(700)
  // The countdown turns orange for its last ten seconds: still time to compare six digits and answer, and a warning
  // that the prompt is about to go.
  static let urgentFrom = Duration.seconds(10)
  // The countdown's tick: a request that went within the last second of its time ran out.
  private static let lastSecond = Duration.seconds(1)

  /// The prompt, while a Mac is asking.
  ///
  /// - Parameters:
  ///   - request: The Mac asking.
  ///   - choice: The person's choices so far.
  ///   - left: The time left to answer.
  ///   - locale: How the time left is written.
  /// - Returns: What the prompt draws.
  static func prompt(
    _ request: PairingRequest,
    choice: PromptChoice,
    left: Duration,
    locale: Locale = .current
  ) -> ApprovalState {
    // Whole seconds, as the countdown shows them, so it turns orange as it reads 0:10.
    let seconds = max(left, .zero) / .seconds(1)
    let remaining = Duration.seconds(seconds.rounded())
    let style = Duration.TimeFormatStyle(pattern: .minuteSecond(padMinuteToLength: 1))
      .locale(locale)
    let time = remaining.formatted(style)
    return ApprovalState(
      title: ApprovalWords.title(Self.shown(request.name)),
      message: ApprovalWords.message,
      codeLabel: ApprovalWords.codeLabel(Self.shown(request.name)),
      code: request.code.grouped,
      control: ApprovalWords.control,
      controls: choice.control,
      remember: ApprovalWords.remember,
      remembers: choice.remember,
      deny: ApprovalWords.deny,
      allow: ApprovalWords.allow,
      countdown: ApprovalWords.countdown(time),
      urgent: remaining <= urgentFrom
    )
  }

  /// The prompt held a moment after nobody answered in time: what happened, with nothing to press.
  ///
  /// - Parameter request: The Mac that asked.
  /// - Returns: What the prompt draws.
  static func ranOut(_ request: PairingRequest) -> ApprovalState {
    var state = placeholder
    state.title = ApprovalWords.noAnswerInTime
    state.message = ApprovalWords.wasntLetIn(Self.shown(request.name))
    state.ranOut = true
    return state
  }

  /// Whether a request that went ran out: unanswered here, and up until the last second of its time. One answered
  /// here, or withdrawn earlier by the Mac that asked, didn't.
  ///
  /// - Parameters:
  ///   - upFor: How long the prompt showed it.
  ///   - answered: Whether the person here allowed it or not.
  /// - Returns: Whether the prompt says it ran out.
  static func ranOut(upFor: Duration, answered: Bool) -> Bool {
    !answered && upFor >= Admission.decisionWindow - lastSecond
  }

  /// Whether a click on Allow counts: only for the request the prompt shows, once it has been up a moment.
  ///
  /// - Parameters:
  ///   - code: The code of the request Allow was clicked for.
  ///   - shown: The code of the request the prompt came up with last, if any.
  ///   - upFor: How long the prompt has shown that request.
  /// - Returns: Whether the click lets the Mac in.
  static func counts(code: String, shown: String?, upFor: Duration) -> Bool {
    shown == code && upFor >= settle
  }

  /// Whether Allow needs macOS to confirm the owner first: unless the person pressed it with their own click or key,
  /// and made every choice on the prompt the same way.
  ///
  /// - Parameters:
  ///   - origin: Where the press on Allow came from.
  ///   - choicesByPerson: Whether every change to the prompt's choices came from the person's own click or key.
  /// - Returns: Whether to ask macOS to confirm the owner before the Mac is let in.
  static func confirms(_ origin: PressOrigin, choicesByPerson: Bool) -> Bool {
    origin != .person || !choicesByPerson
  }

  /// Whether an Allow macOS confirmed still lets the Mac in once the owner answered: only while the same request asks,
  /// with the choices it was confirmed for.
  ///
  /// - Parameters:
  ///   - code: The code of the request Allow was pressed for.
  ///   - asking: The code of the request asking now, if any.
  ///   - choice: The prompt's choices now.
  ///   - confirmedFor: The prompt's choices when Allow was pressed.
  /// - Returns: Whether the Mac is let in.
  static func counts(code: String, asking: String?, choice: PromptChoice, confirmedFor: PromptChoice) -> Bool {
    asking == code && choice == confirmedFor
  }

  /// What macOS's confirmation says Echo is trying to do.
  ///
  /// - Parameter request: The Mac asking.
  /// - Returns: The end of the sentence "Echo is trying to …".
  static func confirmation(_ request: PairingRequest) -> String {
    ApprovalWords.confirm(Self.shown(request.name))
  }

  /// A prompt with nothing in it, before the first request.
  static let placeholder = ApprovalState(
    title: "",
    message: "",
    codeLabel: "",
    code: "",
    control: "",
    controls: true,
    remember: "",
    remembers: true,
    deny: "",
    allow: "",
    countdown: ""
  )

  // A name the asking Mac chose, cut to what a prompt can show, so it can't push the code or the choices away: as long
  // as a name chosen in Echo may be, so one never shows cut.
  private static let longestName = MacName.longest

  static func shown(_ name: String) -> String {
    name.count > longestName ? String(name.prefix(longestName)) + "…" : name
  }
}

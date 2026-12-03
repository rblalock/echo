import EchoHost
import EchoLink
import EchoUI
import Foundation

/// The prompt's state, from the shared Mac's.
enum ApprovalPresenter {
  // Allow counts only once the prompt has been seen this long, so a click meant for what was under it, a moment
  // before it came up, never lets a Mac in.
  private static let settle = Duration.milliseconds(700)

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
    let remaining = max(left, .zero)
    let style = Duration.TimeFormatStyle(pattern: .minuteSecond(padMinuteToLength: 1))
      .locale(locale)
    let time = remaining.formatted(style)
    return ApprovalState(
      title: ApprovalWords.title(Self.shown(request.name)),
      message: ApprovalWords.message,
      codeLabel: ApprovalWords.codeLabel(Self.shown(request.name)),
      code: request.code.digits,
      control: ApprovalWords.control,
      controls: choice.control,
      remember: ApprovalWords.remember,
      remembers: choice.remember,
      deny: ApprovalWords.deny,
      allow: ApprovalWords.allow,
      countdown: ApprovalWords.countdown(time)
    )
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

  // A name the asking Mac chose, cut to what a prompt can show, so it can't push the code or the choices away.
  private static let longestName = 40

  static func shown(_ name: String) -> String {
    name.count > longestName ? String(name.prefix(longestName)) + "…" : name
  }
}

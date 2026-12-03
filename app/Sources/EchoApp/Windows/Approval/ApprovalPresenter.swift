import EchoHost
import EchoLink
import EchoUI
import Foundation

/// The prompt's state, from the shared Mac's.
enum ApprovalPresenter {
  /// The prompt, while a Mac is asking.
  ///
  /// - Parameters:
  ///   - request: The Mac asking.
  ///   - choice: The person's choices so far.
  ///   - left: The time left to answer.
  /// - Returns: What the prompt draws.
  static func prompt(_ request: PairingRequest, choice: PromptChoice, left: Duration) -> ApprovalState {
    let remaining = max(left, .zero)
    let time = remaining.formatted(.time(pattern: .minuteSecond(padMinuteToLength: 1)))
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

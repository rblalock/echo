/// The question asked before leaving the Mac shown for another.
public struct SwitchPromptState: Equatable, Sendable {
  /// "Leave Studio for isswork?".
  public var title: String
  /// "One Mac at a time: Studio is told you left.".
  public var line: String
  /// "Stay", which Esc answers.
  public var stay: String
  /// "Switch", which Return answers.
  public var confirm: String

  /// Creates the prompt.
  public init(title: String, line: String, stay: String, confirm: String) {
    self.title = title
    self.line = line
    self.stay = stay
    self.confirm = confirm
  }
}

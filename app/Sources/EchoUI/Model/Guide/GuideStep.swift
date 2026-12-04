/// One step of the permission guide's checklist, as the person reads it and VoiceOver speaks it.
public struct GuideStep: Equatable, Sendable, Identifiable {
  /// Where the step stands.
  public enum State: Equatable, Sendable {
    /// Echo saw it done.
    case done
    /// The step to do now: the lit one.
    case current
    /// A step after the one to do now.
    case later
  }

  /// Its identity in the list.
  public var id: String
  /// Its place in the list, from 1.
  public var number: Int
  /// What to do: "Drag Echo into the list."
  public var text: String
  /// A quieter line under it, such as the other way to do it; nil for none.
  public var detail: String?
  /// Where it stands.
  public var state: State
  /// The step as one sentence: "Step 1, done, Drag Echo into the list."
  public var accessibilityLabel: String

  /// Creates the step.
  public init(id: String, number: Int, text: String, detail: String?, state: State, accessibilityLabel: String) {
    self.id = id
    self.number = number
    self.text = text
    self.detail = detail
    self.state = state
    self.accessibilityLabel = accessibilityLabel
  }
}

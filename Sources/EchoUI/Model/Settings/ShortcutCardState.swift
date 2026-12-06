/// The control shortcut drawn as keys, with the button that records another.
public struct ShortcutCardState: Equatable, Sendable {
  /// The keys, one cap each: "⌘" and "Esc"; while it waits, what to type.
  public var keys: [String]
  /// What VoiceOver reads for the keys: "⌘Esc".
  public var spoken: String
  /// Whether it waits for a shortcut.
  public var isRecording: Bool
  /// "Take or give back control".
  public var title: String
  /// While it waits: what to type, or why the shortcut typed was refused; nil otherwise.
  public var detail: String?
  /// "Change Shortcut…", or "Cancel" while it waits.
  public var change: String
  /// "Use ⌘Esc", while another shortcut is chosen; nil while ⌘Esc is.
  public var reset: String?

  /// Creates the card.
  public init(
    keys: [String],
    spoken: String,
    isRecording: Bool,
    title: String,
    detail: String?,
    change: String,
    reset: String?
  ) {
    self.keys = keys
    self.spoken = spoken
    self.isRecording = isRecording
    self.title = title
    self.detail = detail
    self.change = change
    self.reset = reset
  }
}

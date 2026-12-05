/// The row with the control shortcut, which records another when clicked.
public struct ShortcutRowState: Equatable, Sendable {
  /// "Take or give back control".
  public var title: String
  /// Why the shortcut typed was refused, or what to type while it waits; nil otherwise.
  public var detail: String?
  /// The shortcut, as a key cap writes it, or "Type a shortcut" while it waits for one.
  public var keys: String
  /// Whether it waits for a shortcut.
  public var isRecording: Bool
  /// VoiceOver's name for the recorder.
  public var recordLabel: String
  /// "Use ⌘Esc", while another shortcut is chosen; nil while ⌘Esc is.
  public var reset: String?

  /// Creates the row.
  public init(title: String, detail: String?, keys: String, isRecording: Bool, recordLabel: String, reset: String?) {
    self.title = title
    self.detail = detail
    self.keys = keys
    self.isRecording = isRecording
    self.recordLabel = recordLabel
    self.reset = reset
  }
}

/// The card in a corner: on the picture while files go to the other Mac or come from it, and for a moment after; in
/// the main window while Echo checks for, downloads and installs an update.
public struct CornerCardState: Equatable, Sendable {
  /// How what it shows stands, which its symbol shows.
  public enum Mark: Equatable, Sendable {
    /// Waiting for the person to ask for it.
    case offered
    /// Under way: a ring that fills as it goes, or turns while how far can't be told.
    case going
    /// It landed.
    case done
    /// It didn't, or only in part.
    case problem
  }

  /// "Sending report.pdf to Studio…", or how it ended: "report.pdf was dropped on Studio."
  public var line: String
  /// The most lines ``line`` wraps to, or nil to show it whole, as a problem's is.
  public var lineLimit: Int?
  /// The line under it: "and 1 more after it", or what to know about how it ended; nil for none.
  public var detail: String?
  /// How far it has got, from 0 to 1; nil while that can't be told.
  public var progress: Double?
  /// "40%", while files go or an update downloads.
  public var percent: String?
  /// The widest ``percent`` gets, "100%", which the card keeps room for so it holds its width as the digits count up.
  public var widestPercent: String?
  /// The button that acts on it, "Bring" or "Update"; nil for none.
  public var action: String?
  /// The cancel button's name, while cancelling still changes anything.
  public var cancel: String?
  /// Under way, done or not.
  public var mark: Mark
  /// What VoiceOver reads out as what the card shows ends or waits for the person, as a transfer that landed or an
  /// update offered; nil while it goes.
  public var announcement: String? {
    mark == .going ? nil : line
  }

  /// Creates the state.
  public init(
    line: String,
    lineLimit: Int? = CornerCardLayout.lines,
    detail: String? = nil,
    progress: Double? = nil,
    percent: String? = nil,
    widestPercent: String? = nil,
    action: String? = nil,
    cancel: String? = nil,
    mark: Mark
  ) {
    self.line = line
    self.lineLimit = lineLimit
    self.detail = detail
    self.progress = progress
    self.percent = percent
    self.widestPercent = widestPercent
    self.action = action
    self.cancel = cancel
    self.mark = mark
  }
}

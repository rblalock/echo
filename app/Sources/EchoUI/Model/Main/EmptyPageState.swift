/// The card's page while there is no Mac to show, or for "Add a Mac…": Echo's mark, what to do on the other Mac, and
/// the buttons that lead on.
public struct EmptyPageState: Equatable, Sendable {
  /// "No other Macs yet", "Add a Mac".
  public var title: String
  /// What to do on the other Mac.
  public var detail: String
  /// "Open Setup".
  public var openSetup: String
  /// "Look Again"; nil when a look can't help, as when this Mac's key couldn't be read.
  public var lookAgain: String?

  /// Creates the page.
  public init(title: String, detail: String, openSetup: String, lookAgain: String?) {
    self.title = title
    self.detail = detail
    self.openSetup = openSetup
    self.lookAgain = lookAgain
  }
}

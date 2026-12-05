/// The banner on the shared Mac while another Mac is connected.
public struct BannerState: Equatable, Sendable {
  /// What this Mac can't give the Mac connected, and the step that fixes it.
  public struct Fix: Equatable, Sendable {
    /// "Echo needs Screen Recording to share it."
    public var line: String
    /// The permission's next step, as its row offers it; nil while there is none, as while Echo reopens.
    public var action: RowAction?
    /// Whether the step is drawn in the accent: nothing works without it.
    public var isPrimary: Bool

    /// Creates the fix.
    public init(line: String, action: RowAction?, isPrimary: Bool) {
      self.line = line
      self.action = action
      self.isPrimary = isPrimary
    }
  }

  /// "Studio is connected", or "Studio can't see this screen".
  public var title: String
  /// "Controlling this Mac · since 10:31".
  public var detail: String
  /// "Stop".
  public var stop: String
  /// What this Mac can't give, which keeps the banner up until it is fixed or stopped; nil for none.
  public var fix: Fix?
  /// Which transfer of files the detail names, so a second of the same name shows the banner again; 0 for none.
  public var transfer: Int

  /// Creates the state.
  public init(title: String, detail: String, stop: String, fix: Fix? = nil, transfer: Int = 0) {
    self.title = title
    self.detail = detail
    self.stop = stop
    self.fix = fix
    self.transfer = transfer
  }
}

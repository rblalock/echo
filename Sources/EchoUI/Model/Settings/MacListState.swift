/// One list of Macs in Settings: its title, its Macs or what it says without any, and what it means.
public struct MacListState: Equatable, Sendable {
  /// "Allowed to open this Mac".
  public var title: String
  /// Its Macs.
  public var macs: [RememberedMac]
  /// What it says when it has none.
  public var empty: String
  /// What the list means, under it; nil for nothing.
  public var footnote: String?

  /// Creates the list.
  public init(title: String, macs: [RememberedMac], empty: String, footnote: String?) {
    self.title = title
    self.macs = macs
    self.empty = empty
    self.footnote = footnote
  }
}

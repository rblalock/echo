/// The banner on the shared Mac while another Mac is connected.
public struct BannerState: Equatable, Sendable {
  /// "isswork is connected".
  public var title: String
  /// "Controlling this Mac · since 10:31".
  public var detail: String
  /// "Stop".
  public var stop: String

  /// Creates the state.
  public init(title: String, detail: String, stop: String) {
    self.title = title
    self.detail = detail
    self.stop = stop
  }
}

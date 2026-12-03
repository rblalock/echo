import EchoHost
import EchoUI
import Foundation

/// The banner's state, from the shared Mac's.
enum BannerPresenter {
  /// A banner with nothing in it, before the first Mac connects.
  static let placeholder = BannerState(title: "", detail: "", stop: "")

  /// The banner, while a Mac is connected.
  ///
  /// - Parameters:
  ///   - host: The shared Mac's state.
  ///   - since: When the Mac came in.
  /// - Returns: What the banner draws, or nil while no Mac is connected.
  static func banner(_ host: HostState, since: Date) -> BannerState? {
    guard let viewer = host.viewer else {
      return nil
    }
    let time = since.formatted(date: .omitted, time: .shortened)
    return BannerState(
      title: BannerWords.connected(viewer),
      detail: host.viewerMayControl ? BannerWords.controlling(since: time) : BannerWords.watching(since: time),
      stop: BannerWords.stop
    )
  }
}

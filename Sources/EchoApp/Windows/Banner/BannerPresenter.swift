import EchoHost
import EchoUI
import Foundation

/// The banner's state, from the shared Mac's.
enum BannerPresenter {
  /// A banner with nothing in it, before the first Mac connects.
  static let placeholder = BannerState(title: "", detail: "", stop: "")

  /// The banner, while a Mac is connected: what it does here, or what this Mac can't give it, with the step that
  /// fixes it, or what it last dropped here.
  ///
  /// - Parameters:
  ///   - host: The shared Mac's state.
  ///   - since: When the Mac came in.
  ///   - permissions: Where each permission stands.
  ///   - asked: The permissions the person asked to allow.
  ///   - reopening: Whether Echo is reopening.
  ///   - looks: The names the person chose, which name the Mac by its key over its own.
  /// - Returns: What the banner draws, or nil while no Mac is connected.
  static func banner(
    _ host: HostState,
    since: Date,
    permissions: [Permission: Bool] = [:],
    asked: Set<Permission> = [],
    reopening: Bool = false,
    looks: MacLooks = MacLooks()
  ) -> BannerState? {
    guard let own = host.viewer else {
      return nil
    }
    let look = host.viewerKey.map(looks.look(ofKey:)) ?? MacLook()
    let viewer = look.shownName(own: own)
    let time = since.formatted(date: .omitted, time: .shortened)
    func fix(_ permission: Permission, line: String) -> BannerState.Fix {
      let status = SettingsPresenter.status(
        permission,
        on: permissions[permission] ?? false,
        asked: asked.contains(permission),
        reopening: reopening
      )
      // Nothing is shared without Screen Recording; without Accessibility the Mac still watches.
      return BannerState.Fix(
        line: line,
        action: action(status, for: permission),
        isPrimary: permission == .screenRecording
      )
    }
    if host.pictureBlocked {
      return BannerState(
        title: BannerWords.cantSeeScreen(viewer),
        detail: BannerWords.connected(since: time),
        stop: BannerWords.stop,
        fix: fix(.screenRecording, line: BannerWords.needsScreenRecording)
      )
    }
    if host.controlBlocked, host.viewerMayControl {
      return BannerState(
        title: BannerWords.connected(viewer),
        detail: BannerWords.watchingOnly(since: time),
        stop: BannerWords.stop,
        fix: fix(.accessibility, line: BannerWords.needsAccessibility)
      )
    }
    if let transferred = host.transferred {
      return BannerState(
        title: BannerWords.connected(viewer),
        detail: BannerWords.transferred(transferred.name, count: transferred.count, way: transferred.way),
        stop: BannerWords.stop,
        transfer: transferred.number
      )
    }
    return BannerState(
      title: BannerWords.connected(viewer),
      detail: host.viewerMayControl ? BannerWords.controlling(since: time) : BannerWords.watching(since: time),
      stop: BannerWords.stop
    )
  }

  /// The banner's one step for a permission, as its row offers it: Allow…, or Reopen once Screen Recording was asked
  /// for; none while Echo reopens. Screen Recording that reads as on still needs Echo reopened before the picture
  /// shows; Accessibility on is seen by the session within a second, and the banner clears.
  ///
  /// - Parameters:
  ///   - status: Where the permission stands, as its row says.
  ///   - permission: The permission.
  /// - Returns: The button, or nil for none.
  static func action(_ status: PermissionRowState.Status, for permission: Permission) -> RowAction? {
    switch status {
    case .allow(let title):
      RowAction(title: title, event: .allow(permission.rawValue))
    case .reopen(let title, _):
      RowAction(title: title, event: .reopen)
    case .reopening:
      nil
    case .on:
      permission == .screenRecording ? RowAction(title: SettingsWords.reopen, event: .reopen) : nil
    }
  }
}

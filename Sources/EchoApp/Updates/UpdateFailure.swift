import Foundation

/// Why a check, download or install didn't finish. ``UpdateWords`` says each to the person.
nonisolated enum UpdateFailure: Error, Equatable {
  /// The image stayed mounted.
  case eject
  /// This build names no update feed.
  case unconfigured
  /// The feed, the image or the app in it failed a check.
  case invalid
  /// The newer version can't run on this Mac.
  case incompatible
  /// The feed or the image couldn't be reached.
  case network
  /// Something couldn't be written to disk.
  case save
  /// Echo's folder can't be written, or it runs from a translocated copy.
  case location
  /// The new version didn't open, or didn't say it was ready; the previous one is back.
  case launch
  /// The new version didn't open within ``UpdateHandoff/openLimit``; the previous one is back.
  case slowLaunch
  /// The previous version couldn't be put back.
  case restore
  /// Echo on disk is no longer the copy that runs.
  case changed
  /// Another process, in any account, runs from the installed app.
  case inUse
  /// The new version couldn't be withdrawn or stopped, so it may run beside this one.
  case unstopped

  /// Whether trying again may work, so the card offers Retry.
  var canRetry: Bool {
    switch self {
    case .invalid, .network, .save, .launch, .slowLaunch, .inUse: true
    case .eject, .unconfigured, .incompatible, .location, .restore, .changed, .unstopped: false
    }
  }
}

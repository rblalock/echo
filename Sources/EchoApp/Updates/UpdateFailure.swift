import Foundation

/// Why a check, download or install didn't finish. ``UpdateWords`` says each to the person.
nonisolated enum UpdateFailure: Error, Equatable {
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
  /// The new version didn't open within ``HandoffLaunch/openLimit``; the previous one is back.
  case slowLaunch
  /// The previous version couldn't be put back, so what is installed is unknown.
  case restore
  /// An earlier install's folder is still beside Echo, which the next launch settles.
  case unfinished
  /// Echo on disk is no longer the copy that runs.
  case changed
  /// Another process, in any account, runs from the installed app.
  case inUse
  /// Another install, or another account's Echo tidying up, holds the folder Echo is in.
  case busy
  /// The new version couldn't be withdrawn or stopped, so it may run beside this one.
  case unstopped

  /// Whether trying again may work, so the card offers Retry.
  var canRetry: Bool {
    switch self {
    case .invalid, .network, .save, .launch, .slowLaunch, .inUse, .busy: true
    case .unconfigured, .incompatible, .location, .restore, .unfinished, .changed, .unstopped: false
    }
  }

  /// Whether the staged copy is kept for Retry, which checks it again and installs it without a download: when only
  /// something else running stood in the way.
  var keepsStaged: Bool {
    self == .inUse || self == .busy
  }

  /// Whether the card may be put away: not while a new copy may still share this Mac, which the person must deal with.
  var canDismiss: Bool {
    self != .unstopped
  }

  /// Whether no update starts until Echo is installed again by hand, a check showing this failure instead: an install
  /// that left what is on disk unknown.
  var blocksUpdates: Bool {
    self == .restore
  }
}

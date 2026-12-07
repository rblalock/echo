import Foundation

/// The update card's words.
enum UpdateWords {
  static let checking = String(localized: "Checking for updates…", comment: "Update card: a check under way")
  static let current = String(localized: "Echo is up to date.", comment: "Update card: no newer version")
  static let reopensAfter = String(
    localized: "Reopens after updating.",
    comment: "Update card: under a newer version, what Update does"
  )
  static let update = String(localized: "Update", comment: "Update card: downloads and installs the newer version")
  static let downloading = String(localized: "Downloading update…", comment: "Update card: the download under way")
  static let preparing = String(localized: "Preparing update…", comment: "Update card: the download is being unpacked")
  static let ready = String(localized: "Update ready", comment: "Update card: waiting for a session to end")
  static let reopensWhenEnded = String(
    localized: "Echo will reopen when your session ends.",
    comment: "Update card: under Update ready, when it installs"
  )
  static let reopening = String(localized: "Updating and reopening…", comment: "Update card: installing")
  static let retry = String(localized: "Retry", comment: "Update card: tries a failed check or download again")
  static let cancel = String(localized: "Cancel", comment: "Update card: stops the check or download")
  static let dismiss = String(localized: "Dismiss", comment: "Update card: puts the card away")

  static func available(_ version: String) -> String {
    String(localized: "Echo \(version)", comment: "Update card: the newer version offered")
  }

  static func verifying(_ version: String) -> String {
    String(
      localized: "Verifying Echo \(version)…",
      comment: "Update card: checking the download's size and hash against the signed feed"
    )
  }

  static func message(_ failure: UpdateFailure) -> String {
    switch failure {
    case .unconfigured:
      String(
        localized: "Update checks aren’t available in this build.",
        comment: "Update card: a build with no update feed"
      )
    case .invalid: String(localized: "Echo couldn’t verify this update.", comment: "Update card: a check failed")
    case .incompatible:
      String(
        localized: "This update requires a different Mac or a newer macOS.",
        comment: "Update card: the newer version can't run on this Mac"
      )
    case .network:
      String(localized: "Couldn’t reach Echo’s update server.", comment: "Update card: the feed or image failed")
    case .save: String(localized: "Couldn’t save the update.", comment: "Update card: writing the download failed")
    case .location: String(localized: "Echo can’t update here.", comment: "Update card: the app's folder is read-only")
    case .launch: String(localized: "Echo couldn’t reopen.", comment: "Update card: the new version didn't open")
    case .slowLaunch:
      String(
        localized: "The new version took too long to open.",
        comment: "Update card: the new version didn't open within two minutes"
      )
    case .restore:
      String(localized: "Couldn’t restore Echo.", comment: "Update card: putting the old version back failed")
    case .unfinished:
      String(localized: "An earlier update didn’t finish.", comment: "Update card: an earlier install left its folder")
    case .changed: String(localized: "Echo changed on disk.", comment: "Update card: another install replaced Echo")
    case .inUse:
      String(localized: "Echo is open in another account.", comment: "Update card: another account runs this copy")
    case .busy:
      String(localized: "Echo’s folder is busy.", comment: "Update card: another install holds Echo's folder")
    case .unstopped:
      String(localized: "The new version didn’t close.", comment: "Update card: the new version may still run")
    }
  }

  static func detail(_ failure: UpdateFailure) -> String? {
    switch failure {
    case .location:
      String(
        localized: "Quit Echo. Copy it to the Applications folder in your home folder, then open that copy.",
        comment: "Update card: what to do when Echo's folder can't be written"
      )
    case .launch, .slowLaunch:
      String(localized: "Your previous version was restored.", comment: "Update card: after a failed reopen")
    case .changed: String(localized: "Reopen Echo and check again.", comment: "Update card: what to do")
    case .restore:
      String(
        localized: "Quit Echo, then download it again and replace this copy.",
        comment: "Update card: what to do when the old version couldn't be put back"
      )
    case .unfinished:
      String(
        localized: "Quit Echo, then open it again.",
        comment: "Update card: what to do when an earlier install left its folder; opening again settles it"
      )
    case .save: String(localized: "Check your free disk space.", comment: "Update card: what to do")
    case .network: String(localized: "Check your internet connection.", comment: "Update card: what to do")
    case .inUse: String(localized: "Quit Echo in every account, then try again.", comment: "Update card: what to do")
    case .busy: String(localized: "Try again in a moment.", comment: "Update card: what to do")
    case .unstopped:
      String(
        localized: "Quit the other copy of Echo, with Force Quit if it doesn’t respond. Echo goes on once it has.",
        comment: "Update card: what to do when the new version still runs beside this one"
      )
    case .unconfigured, .invalid, .incompatible: nil
    }
  }
}

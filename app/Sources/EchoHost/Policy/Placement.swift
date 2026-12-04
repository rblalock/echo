import Foundation

/// Where files that arrived go: dropped where they were let go, by a drag posted there; else saved into the desktop's
/// folder when that is where they were let go; else shown in Finder in Echo's kept folder.
enum Placement: Equatable {
  /// Posted as a drop at the point.
  case post
  /// Moved into this folder.
  case save(URL)
  /// Shown in Finder where they are kept.
  case reveal

  /// What to try first. A drop is posted only while the viewer controls this Mac, onto the window that was there when
  /// they were let go, and never onto one of Echo's own.
  ///
  /// - Parameters:
  ///   - spot: What was under the point when the files were let go; nil when the point was off the screen shown.
  ///   - now: What is under it now.
  ///   - controlling: Whether the viewer may control this Mac now, and Echo may post here.
  /// - Returns: The placement.
  static func first(at spot: DropSpot?, now: DropSpot?, controlling: Bool) -> Placement {
    guard controlling, let spot, !spot.isEcho, now == spot else {
      return instead(of: spot)
    }
    return .post
  }

  /// What to do when a posted drop wasn't taken, or wasn't tried.
  ///
  /// - Parameter spot: What was under the point when the files were let go.
  /// - Returns: Saved into its folder, or shown.
  static func instead(of spot: DropSpot?) -> Placement {
    guard let spot, !spot.isEcho, let folder = spot.folder else {
      return .reveal
    }
    return .save(folder)
  }
}

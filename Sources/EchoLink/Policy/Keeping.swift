import Foundation

/// How long files a drop handed over stay in Echo's kept folder. A terminal, an agent's prompt, a browser's upload or a
/// document that took a drop holds only the file's path, and reads it later, so a dropped file can't go as the session
/// ends: each drop's files stay a week, and the oldest go first once they take more than ``most`` together.
enum Keeping {
  /// One drop's folder in the kept folder.
  struct Kept: Equatable, Sendable {
    /// Its folder's name.
    var name: String
    /// When it was made.
    var made: Date
    /// The room its files take, in bytes.
    var bytes: UInt64
  }

  /// How long a drop's files are kept: a week, long enough to finish what was begun with them.
  static let longest: TimeInterval = 7 * 24 * 60 * 60
  /// The most bytes kept, together: past it the oldest go first, though never the newest drop.
  static let most: UInt64 = 10_000_000_000

  /// The drops to throw away now: those older than ``longest``, then the oldest while the rest take more than
  /// ``most``. The newest is never thrown away for its size, as it was just handed over.
  ///
  /// - Parameters:
  ///   - kept: Every drop kept.
  ///   - now: Now.
  /// - Returns: The names of the drops to throw away.
  static func stale(_ kept: [Kept], now: Date) -> [String] {
    var total: UInt64 = 0
    var full = false
    var stale: [String] = []
    let newestFirst = kept.sorted { $0.made > $1.made }
    for (index, drop) in newestFirst.enumerated() {
      let (sum, over) = total.addingReportingOverflow(drop.bytes)
      full = full || index > 0 && (over || sum > most)
      if full || now.timeIntervalSince(drop.made) > longest {
        stale.append(drop.name)
      } else {
        total = sum
      }
    }
    return stale
  }
}

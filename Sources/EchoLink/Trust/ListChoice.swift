/// Which saved list of paired Macs Echo goes by, of the Keychain's and the file's copies: the newer one it trusts, so
/// neither an uninstaller that moved the file away nor an older Echo that saved only to the file loses a change.
struct ListChoice: Equatable {
  /// What Echo goes by.
  enum Start: Equatable {
    /// This list, saved under this serial.
    case list(PairedMacs, serial: UInt64)
    /// No Macs, as none were ever saved.
    case empty
    /// No Macs while the Keychain can't say what it holds, and no change saved: a file can't stand in for a Keychain
    /// copy that may be newer than it, as one that forgot a Mac.
    case unconfirmed
    /// No Macs, in place of a saved list that was lost; the copies stay as they are until a change is saved.
    case lost(ListLoss)
  }

  /// While the Keychain can't say the newest serial, when neither copy can be checked.
  static let unanswered = ListChoice(start: .unconfirmed, behind: false)

  /// What Echo goes by.
  let start: Start
  /// Whether a copy doesn't hold the list Echo goes by, so both are saved again.
  let behind: Bool

  private init(start: Start, behind: Bool) {
    self.start = start
    self.behind = behind
  }

  /// Chooses from what each copy held.
  ///
  /// - Parameters:
  ///   - latest: The newest serial saved.
  ///   - kept: What the Keychain held.
  ///   - file: What the file held; nil when Echo keeps no file.
  init(latest: UInt64, kept: ListReading, file: ListReading?) {
    // A file can't stand in for a Keychain copy that may be newer than the serial says, as one saved by a copy of Echo
    // that stopped before recording its serial.
    if kept == .unknown {
      self = .unanswered
      return
    }
    // The file first: at equal serials, two copies of Echo saved at once, and the file holds the later save, as a
    // save writes the Keychain before the file and an older Echo writes only the file.
    let readings = (file.map { [$0] } ?? []) + [kept]
    let trusted = readings.compactMap(\.trusted)
    let highest = trusted.map(\.serial)
      .max()
    if let newest = trusted.first(where: { $0.serial == highest }) {
      // A copy that couldn't be read now likely can't be written either: it is left for a launch that can read it.
      let behind = readings.contains {
        $0 != .unknown && ($0.trusted?.serial != newest.serial || $0.trusted?.macs != newest.macs)
      }
      self.init(start: .list(newest.macs, serial: newest.serial), behind: behind)
    } else if readings.contains(.unknown) {
      self = .unanswered
    } else if readings.contains(.refused) {
      self.init(start: .lost(.damaged), behind: false)
    } else if latest > 0 {
      self.init(start: .lost(.missing), behind: false)
    } else {
      self.init(start: .empty, behind: false)
    }
  }
}

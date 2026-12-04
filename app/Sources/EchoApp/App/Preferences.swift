import Foundation
import Observation

/// The person's choices in Settings and Setup, kept in the app's user defaults across launches and updates.
@Observable
final class Preferences {
  private enum Key {
    static let shareThisMac = "shareThisMac"
    static let newMacsControl = "newMacsControl"
    static let showStats = "showStats"
    static let systemShortcuts = "systemShortcuts"
    static let setupDone = "setupDone"
    static let pairAgain = "pairAgain"
    static let asked = "askedFor."
    static let guideMark = "guideMark"
  }

  @ObservationIgnored private let defaults: UserDefaults

  /// Whether this Mac is shared, as the person left it.
  var shareThisMac: Bool {
    didSet { defaults.set(shareThisMac, forKey: Key.shareThisMac) }
  }

  /// Whether the prompt starts with "Let it control this Mac" on.
  var newMacsControl: Bool {
    didSet { defaults.set(newMacsControl, forKey: Key.newMacsControl) }
  }

  /// Whether a viewer window opens with the stats showing.
  var showStats: Bool {
    didSet { defaults.set(showStats, forKey: Key.showStats) }
  }

  /// Whether ⌘Space, ⌘Tab and the like go to the other Mac while its window is key.
  var systemShortcuts: Bool {
    didSet { defaults.set(systemShortcuts, forKey: Key.systemShortcuts) }
  }

  /// The permissions the person asked to allow, so a row still off says so in one line.
  private(set) var asked: Set<Permission>

  /// Whether the person finished Setup.
  var setupDone: Bool {
    didSet { defaults.set(setupDone, forKey: Key.setupDone) }
  }

  /// Whether this Mac's key was made anew, so the Macs paired before must pair again: said until one is paired.
  var pairAgain: Bool {
    didSet { defaults.set(pairAgain, forKey: Key.pairAgain) }
  }

  /// Where the permission guide was, so it is picked up after Echo reopens; nil when no guide runs.
  var guideMark: GuideMark? {
    didSet {
      // A mark that can't be written only means the guide isn't picked up after reopening; the rows still say
      // what's left.
      let encoder = JSONEncoder()
      defaults.set(guideMark.flatMap { try? encoder.encode($0) }, forKey: Key.guideMark)
    }
  }

  /// Reads the choices; the first time, control and system shortcuts are on and the stats off.
  ///
  /// - Parameter defaults: Where they are kept.
  init(_ defaults: UserDefaults = .standard) {
    self.defaults = defaults
    defaults.register(defaults: [Key.newMacsControl: true, Key.systemShortcuts: true])
    shareThisMac = defaults.bool(forKey: Key.shareThisMac)
    newMacsControl = defaults.bool(forKey: Key.newMacsControl)
    showStats = defaults.bool(forKey: Key.showStats)
    systemShortcuts = defaults.bool(forKey: Key.systemShortcuts)
    setupDone = defaults.bool(forKey: Key.setupDone)
    pairAgain = defaults.bool(forKey: Key.pairAgain)
    asked = Set(Permission.allCases.filter { defaults.bool(forKey: Key.asked + $0.rawValue) })
    // A mark from another version that no longer reads is dropped, as an old one is.
    let decoder = JSONDecoder()
    guideMark = defaults.data(forKey: Key.guideMark)
      .flatMap { try? decoder.decode(GuideMark.self, from: $0) }
  }

  /// The choices now, for a presenter.
  var values: PreferenceValues {
    PreferenceValues(
      newMacsControl: newMacsControl,
      showStats: showStats,
      systemShortcuts: systemShortcuts,
      asked: asked
    )
  }

  /// Notes that the person asked to allow a permission.
  func noteAsked(_ permission: Permission) {
    asked.insert(permission)
    defaults.set(true, forKey: Key.asked + permission.rawValue)
  }
}

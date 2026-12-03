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

  /// The permissions Echo asked macOS for before, so a second ask opens System Settings instead.
  private(set) var asked: Set<Permission>

  /// Whether the person finished Setup.
  var setupDone: Bool {
    didSet { defaults.set(setupDone, forKey: Key.setupDone) }
  }

  /// Whether this Mac's key was made anew, so the Macs paired before must pair again: said until one is paired.
  var pairAgain: Bool {
    didSet { defaults.set(pairAgain, forKey: Key.pairAgain) }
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

  /// Notes that Echo asked for a permission.
  func noteAsked(_ permission: Permission) {
    asked.insert(permission)
    defaults.set(true, forKey: Key.asked + permission.rawValue)
  }
}

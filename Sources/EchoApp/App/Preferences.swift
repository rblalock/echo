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
    static let controlShortcut = "controlShortcut"
    static let setupDone = "setupDone"
    static let pairAgain = "pairAgain"
    static let listLost = "listLost"
    static let asked = "askedFor."
    static let guideMark = "guideMark"
    static let sidebarHidden = "sidebarHidden"
    static let lastOpened = "lastOpened"
    static let updateCheck = "lastUpdateCheck"
    static let checksForUpdates = "checksForUpdates"
    static let looks = "macLooks"
  }

  @ObservationIgnored private let defaults: UserDefaults

  /// When Echo last checked its update feed.
  var lastUpdateCheck: Date? {
    get { defaults.object(forKey: Key.updateCheck) as? Date }
    set { defaults.set(newValue, forKey: Key.updateCheck) }
  }

  /// Whether opening the main window checks for a newer Echo by itself, once a day.
  var checksForUpdates: Bool {
    didSet { defaults.set(checksForUpdates, forKey: Key.checksForUpdates) }
  }

  /// Whether this Mac is shared, as the person left it.
  var shareThisMac: Bool {
    didSet { defaults.set(shareThisMac, forKey: Key.shareThisMac) }
  }

  /// Whether the prompt starts with "Let it control this Mac" on.
  var newMacsControl: Bool {
    didSet { defaults.set(newMacsControl, forKey: Key.newMacsControl) }
  }

  /// Whether a visit opens with the stats showing.
  var showStats: Bool {
    didSet { defaults.set(showStats, forKey: Key.showStats) }
  }

  /// Whether ⌘Space, ⌘Tab and the like go to the other Mac while its window is key.
  var systemShortcuts: Bool {
    didSet { defaults.set(systemShortcuts, forKey: Key.systemShortcuts) }
  }

  /// The shortcut that takes control and gives it back.
  var controlShortcut: ControlShortcut {
    didSet {
      // One that can't be written is ⌘Esc again at the next launch; the shortcut chosen works meanwhile.
      let encoder = JSONEncoder()
      defaults.set(try? encoder.encode(controlShortcut), forKey: Key.controlShortcut)
    }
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

  /// Whether the saved list of paired Macs was lost, so the Macs paired before must pair again: said until one is
  /// paired.
  var listLost: Bool {
    didSet { defaults.set(listLost, forKey: Key.listLost) }
  }

  /// Whether the person hid the main window's sidebar, which the next launch remembers.
  var sidebarHidden: Bool {
    didSet { defaults.set(sidebarHidden, forKey: Key.sidebarHidden) }
  }

  /// When each Mac was last opened from this one, by its paired key or else its address, which its page says.
  var lastOpened: [String: Date] {
    didSet { defaults.set(lastOpened.mapValues(\.timeIntervalSinceReferenceDate), forKey: Key.lastOpened) }
  }

  /// The names and icons the person chose for this Mac and the others.
  var looks: MacLooks {
    didSet {
      // Looks that can't be written leave the ones last kept for the next launch; those chosen show meanwhile.
      let encoder = JSONEncoder()
      if let written = try? encoder.encode(looks) {
        defaults.set(written, forKey: Key.looks)
      }
    }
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

  /// Reads the choices; the first time, control, system shortcuts and checks for updates are on and the stats off.
  ///
  /// - Parameters:
  ///   - defaults: Where they are kept.
  ///   - macOSKeeps: The shortcuts macOS has on now, which the control shortcut kept can't be.
  init(_ defaults: UserDefaults = .standard, macOSKeeps: Set<KeyChord> = []) {
    self.defaults = defaults
    defaults.register(defaults: [Key.newMacsControl: true, Key.systemShortcuts: true, Key.checksForUpdates: true])
    shareThisMac = defaults.bool(forKey: Key.shareThisMac)
    newMacsControl = defaults.bool(forKey: Key.newMacsControl)
    showStats = defaults.bool(forKey: Key.showStats)
    systemShortcuts = defaults.bool(forKey: Key.systemShortcuts)
    checksForUpdates = defaults.bool(forKey: Key.checksForUpdates)
    let decoder = JSONDecoder()
    // One that no longer reads, or that is refused now, as one macOS or Echo's menus took since, is ⌘Esc.
    controlShortcut =
      defaults.data(forKey: Key.controlShortcut)
      .flatMap { try? decoder.decode(ControlShortcut.self, from: $0) }
      .flatMap { $0.refusal(macOSKeeps: macOSKeeps) == nil ? $0 : nil } ?? .standard
    setupDone = defaults.bool(forKey: Key.setupDone)
    pairAgain = defaults.bool(forKey: Key.pairAgain)
    listLost = defaults.bool(forKey: Key.listLost)
    sidebarHidden = defaults.bool(forKey: Key.sidebarHidden)
    let opened = defaults.dictionary(forKey: Key.lastOpened) as? [String: Double] ?? [:]
    lastOpened = opened.mapValues(Date.init(timeIntervalSinceReferenceDate:))
    // Looks from another version that no longer read are dropped: each Mac shows its own name and icon again.
    let looksRead = defaults.data(forKey: Key.looks)
      .flatMap { try? decoder.decode(MacLooks.self, from: $0) }
    looks = looksRead ?? MacLooks()
    asked = Set(Permission.allCases.filter { defaults.bool(forKey: Key.asked + $0.rawValue) })
    // A mark from another version that no longer reads is dropped, as an old one is.
    guideMark = defaults.data(forKey: Key.guideMark)
      .flatMap { try? decoder.decode(GuideMark.self, from: $0) }
  }

  /// The choices now, for a presenter.
  var values: PreferenceValues {
    PreferenceValues(
      newMacsControl: newMacsControl,
      showStats: showStats,
      systemShortcuts: systemShortcuts,
      checksForUpdates: checksForUpdates,
      controlShortcut: controlShortcut,
      asked: asked
    )
  }

  /// Notes that the person asked to allow a permission.
  func noteAsked(_ permission: Permission) {
    asked.insert(permission)
    defaults.set(true, forKey: Key.asked + permission.rawValue)
  }
}

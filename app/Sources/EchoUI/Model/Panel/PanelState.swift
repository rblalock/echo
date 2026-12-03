import SwiftUI

/// What the menu bar panel draws: sharing, who is using this Mac, the other Macs, then Settings and Quit.
public struct PanelState: Equatable, Sendable {
  /// "Share this Mac".
  public var shareTitle: String
  /// What sharing means now.
  public var shareDetail: String
  /// Whether this Mac is shared.
  public var isSharing: Bool
  /// What went wrong, such as sharing failing to start, if anything.
  public var problem: String?
  /// The Mac using this one, if any.
  public var person: PanelPerson?
  /// "Your Macs".
  public var section: String
  /// The other Macs.
  public var macs: [PanelMac]
  /// What the list says when it has no Macs.
  public var empty: String
  /// "Settings…".
  public var settings: String
  /// Settings' shortcut, as written.
  public var settingsKeys: String
  /// Settings' key, with ⌘.
  public var settingsKey: KeyEquivalent
  /// "Quit Echo".
  public var quit: String
  /// Quit's shortcut, as written.
  public var quitKeys: String
  /// Quit's key, with ⌘.
  public var quitKey: KeyEquivalent

  /// Creates the state.
  public init(
    shareTitle: String,
    shareDetail: String,
    isSharing: Bool,
    problem: String?,
    person: PanelPerson?,
    section: String,
    macs: [PanelMac],
    empty: String,
    settings: String,
    settingsKeys: String,
    settingsKey: KeyEquivalent,
    quit: String,
    quitKeys: String,
    quitKey: KeyEquivalent
  ) {
    self.shareTitle = shareTitle
    self.shareDetail = shareDetail
    self.isSharing = isSharing
    self.problem = problem
    self.person = person
    self.section = section
    self.macs = macs
    self.empty = empty
    self.settings = settings
    self.settingsKeys = settingsKeys
    self.settingsKey = settingsKey
    self.quit = quit
    self.quitKeys = quitKeys
    self.quitKey = quitKey
  }
}

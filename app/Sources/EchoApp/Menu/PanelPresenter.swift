import EchoHost
import EchoLink
import EchoUI
import Foundation
import SwiftUI

/// The panel's state and the glyph's, from the app's.
enum PanelPresenter {
  /// The panel.
  ///
  /// - Parameters:
  ///   - sharing: Whether this Mac is shared.
  ///   - host: The shared Mac's state.
  ///   - since: When the Mac using this one came in.
  ///   - macs: The Macs to list, from ``MacDirectory/listed``.
  ///   - connection: Where opening a Mac has got to.
  ///   - problem: What went wrong, if anything.
  ///   - looking: Whether a look is under way, so an empty list says so rather than that nothing was found.
  ///   - now: The time now, for when the Mac using this one came in if not known.
  /// - Returns: What the panel draws.
  static func state(
    sharing: Bool,
    host: HostState,
    since: Date?,
    macs: [ListedMac],
    connection: Connection,
    problem: String?,
    looking: Bool = false,
    now: Date
  ) -> PanelState {
    PanelState(
      shareTitle: MenuWords.share,
      shareDetail: sharing ? MenuWords.sharingOn : MenuWords.sharingOff,
      isSharing: sharing,
      problem: problem,
      person: person(host, since: since ?? now),
      section: MenuWords.yourMacs,
      macs: rows(macs, opening: connection.opening),
      empty: looking ? MenuWords.looking : MenuWords.noMacs,
      settings: MenuWords.settings,
      settingsKeys: MenuKeys.shown(MenuKeys.settings),
      settingsKey: KeyEquivalent(MenuKeys.settings),
      quit: MenuWords.quit,
      quitKeys: MenuKeys.shown(MenuKeys.quit),
      quitKey: KeyEquivalent(MenuKeys.quit)
    )
  }

  /// The glyph.
  static func glyph(sharing: Bool, host: HostState, connection: Connection) -> GlyphState {
    if host.viewer != nil {
      return .inUse
    }
    if host.request != nil || connection.opening != nil {
      return .connecting
    }
    return sharing ? .sharing : .idle
  }

  private static func person(_ host: HostState, since: Date) -> PanelPerson? {
    guard let viewer = host.viewer else {
      return nil
    }
    let time = since.formatted(date: .omitted, time: .shortened)
    let detail = host.viewerMayControl ? MenuWords.controlling(since: time) : MenuWords.watching(since: time)
    return PanelPerson(name: viewer, symbol: MacSymbol.guess(viewer), detail: detail, stop: MenuWords.stop)
  }

  private static func rows(_ macs: [ListedMac], opening: String?) -> [PanelMac] {
    macs.map { row($0, opening) }
  }

  private static func row(_ mac: ListedMac, _ opening: String?) -> PanelMac {
    let (detail, reach): (String, PanelMac.Reach)
    if opening == mac.id {
      (detail, reach) = (MenuWords.connecting, .opening)
    } else if mac.otherKey {
      (detail, reach) = (MenuWords.otherKey, .open)
    } else if mac.online == false {
      (detail, reach) = (MenuWords.offline, .closed)
    } else if let sharing = mac.sharing {
      (detail, reach) = sharing ? (MenuWords.sharing, .open) : (MenuWords.notSharing, .closed)
    } else {
      (detail, reach) = (MenuWords.looking, .open)
    }
    return PanelMac(
      id: mac.id,
      name: mac.name,
      detail: detail,
      symbol: MacSymbol.guess(mac.name),
      isSharing: reach == .open && mac.sharing == true && !mac.otherKey,
      isDimmed: mac.online == false,
      reach: reach,
      open: MenuWords.open
    )
  }
}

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
  ///   - visiting: The address of the Mac open here, until its visit ends.
  ///   - looks: The names and icons the person chose, which the rows show over the Macs' own.
  ///   - now: The time now, for when the Mac using this one came in if not known.
  /// - Returns: What the panel draws.
  static func state(
    sharing: Bool,
    host: HostState,
    since: Date?,
    macs: [ListedMac],
    connection: Connection,
    problem: Problem?,
    looking: Bool = false,
    visiting: String? = nil,
    looks: MacLooks = MacLooks(),
    now: Date
  ) -> PanelState {
    PanelState(
      shareTitle: MenuWords.share,
      shareDetail: sharing ? MenuWords.sharingOn : MenuWords.sharingOff,
      isSharing: sharing,
      callout: problem.flatMap(callout),
      problemLine: problem.flatMap(line),
      person: person(host, since: since ?? now, looks: looks),
      section: MenuWords.yourMacs,
      macs: macs.map { row($0, look: looks.look(of: $0), opening: connection.opening, visiting: visiting) },
      isLooking: looking && macs.isEmpty,
      lookingTitle: MenuWords.lookingForMacs,
      emptyTitle: MenuWords.noMacsTitle,
      emptyDetail: MenuWords.noMacsDetail,
      openSetup: MenuWords.openSetup,
      settings: MenuWords.settings,
      settingsKeys: MenuKeys.settings.shown,
      settingsKey: KeyEquivalent(MenuKeys.settings.key),
      checkUpdates: MenuWords.checkUpdates,
      quit: MenuWords.quit,
      quitKeys: MenuKeys.quit.shown,
      quitKey: KeyEquivalent(MenuKeys.quit.key)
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

  private static func person(_ host: HostState, since: Date, looks: MacLooks) -> PanelPerson? {
    guard let own = host.viewer else {
      return nil
    }
    let look = host.viewerKey.map(looks.look(ofKey:)) ?? MacLook()
    let time = since.formatted(date: .omitted, time: .shortened)
    // What this Mac can't give, as the banner says it.
    let (detail, fix): (String, String?) =
      if host.pictureBlocked {
        (MenuWords.connected(since: time), MenuWords.needsScreenRecording)
      } else if host.controlBlocked, host.viewerMayControl {
        (MenuWords.watchingOnly(since: time), MenuWords.needsAccessibility)
      } else {
        (host.viewerMayControl ? MenuWords.controlling(since: time) : MenuWords.watching(since: time), nil)
      }
    return PanelPerson(
      name: look.shownName(own: own),
      symbol: look.shownIcon(own: own).symbol,
      detail: detail,
      stop: MenuWords.stop,
      fix: fix
    )
  }

  // A problem the panel can offer a way past is a callout; one whose fix is a restart or free space stays a line.
  private static func callout(_ problem: Problem) -> PanelCallout? {
    switch problem {
    case .link(.cantListen):
      PanelCallout(
        title: MenuWords.sharingCouldntStart,
        detail: MenuWords.anotherCopy,
        actions: [.init(title: MenuWords.tryAgain, event: .share(true), isPrimary: true)]
      )
    case .pairAgain:
      pairAgain(because: MenuWords.pairAgainDetail)
    case .listLost:
      pairAgain(because: MenuWords.listLostDetail)
    case .reopenFailed:
      PanelCallout(
        title: MenuWords.couldntReopen,
        detail: MenuWords.quitAndOpen,
        actions: [.init(title: MenuWords.quit, event: .quit)]
      )
    case .link:
      nil
    }
  }

  private static func pairAgain(because detail: String) -> PanelCallout {
    PanelCallout(
      title: MenuWords.pairAgainTitle,
      detail: detail,
      actions: [
        .init(title: MenuWords.showMacs, event: .showMacs),
        .init(title: MenuWords.done, event: .pairAgainSeen),
      ]
    )
  }

  private static func line(_ problem: Problem) -> String? {
    callout(problem) == nil ? problem.description : nil
  }

  private static func row(_ mac: ListedMac, look: MacLook, opening: String?, visiting: String?) -> PanelMac {
    let name = look.shownName(own: mac.name)
    var row = PanelMac(
      id: mac.id,
      name: name,
      detail: MenuWords.looking,
      symbol: look.shownIcon(own: mac.name).symbol,
      dot: nil,
      hint: nil,
      isDimmed: mac.online == false,
      reach: .open,
      // While a Mac is open here, opening another leaves it.
      open: visiting == nil ? MenuWords.open : MenuWords.switchTo
    )
    if opening == mac.id {
      (row.detail, row.reach) = (MenuWords.connecting, .opening)
    } else if visiting == mac.id {
      (row.detail, row.dot, row.open) = (MenuWords.openHere, .open, MenuWords.show)
    } else if mac.otherKey {
      (row.detail, row.dot, row.open) = (MenuWords.otherKey, .caution, MenuWords.check)
    } else if mac.online == false {
      (row.detail, row.hint, row.reach) = (MenuWords.offline, MenuWords.offlineHint, .closed)
    } else if mac.sharing == false {
      (row.detail, row.hint, row.reach) = (MenuWords.notSharing, MenuWords.turnOnSharing(name), .closed)
    } else if mac.sharing == true {
      (row.detail, row.dot) = (MenuWords.sharing, .live)
    }
    return row
  }
}

import EchoLink
import EchoUI
import Foundation

/// Setup's state. Screen Recording shows only while this Mac is shared: a Mac used only to look from needs
/// Accessibility alone.
enum SetupPresenter {
  static func state(
    sharing: Bool,
    onTailnet: [FoundMac],
    onNetwork: [FoundMac],
    tailscaleInstalled: Bool,
    preferences: PreferenceValues,
    permissions: [Permission: Bool],
    problem: Problem? = nil,
    reopening: Bool = false,
    macOS: OperatingSystemVersion
  ) -> SetupState {
    let rows = Permission.needed(sharing: sharing)
      .map {
        SettingsPresenter.row(
          $0,
          on: permissions[$0] ?? false,
          asked: preferences.asked.contains($0),
          reopening: reopening,
          macOS: macOS
        )
      }
    let left = rows.filter { !$0.isOn }
      .map(\.title)
    let online = onTailnet.filter(\.online)
      .map(\.name)
    let nearby = onNetwork.map(\.name)
    return SetupState(
      title: SetupWords.title,
      subtitle: SetupWords.subtitle,
      thisMacTitle: SetupWords.thisMac,
      share: SwitchRowState(title: SettingsWords.share, detail: SetupWords.shareDetail, isOn: sharing),
      shareProblem: SettingsPresenter.shareProblem(problem),
      shareSymbol: "rectangle.on.rectangle",
      permissions: rows,
      findingTitle: SetupWords.finding,
      tailscale: tailscale(installed: tailscaleInstalled, online: online),
      network: FinderRowState(
        symbol: "wifi",
        title: SetupWords.network,
        detail: nearby.isEmpty ? SetupWords.noneYet : SetupWords.found(nearby),
        on: nearby.isEmpty ? nil : SettingsWords.on,
        action: nil
      ),
      findingFootnote: SetupWords.findingFootnote,
      newMacsTitle: SetupWords.newMacs,
      approveTitle: SetupWords.approve,
      approveSymbol: "checkmark.shield",
      approveDetail: SetupWords.approveDetail,
      status: left.isEmpty ? SetupWords.ready : SetupWords.left(left),
      later: left.isEmpty ? nil : SetupWords.later,
      done: SetupWords.done
    )
  }

  // Without Tailscale the row offers to get it; with it and nothing online, to open it, where the person signs in.
  // Opening is offered only once it is installed, as opening a missing app shows nothing.
  private static func tailscale(installed: Bool, online: [String]) -> FinderRowState {
    let (detail, action): (String, RowAction?) =
      if !installed {
        (SetupWords.findsAnywhere, RowAction(title: SetupWords.getTailscale, event: .getTailscale))
      } else if online.isEmpty {
        (SetupWords.noneOnline, RowAction(title: SetupWords.openTailscale, event: .openTailscale))
      } else {
        (SetupWords.found(online), nil)
      }
    return FinderRowState(
      symbol: "point.3.connected.trianglepath.dotted",
      title: SetupWords.tailscale,
      detail: detail,
      on: action == nil ? SettingsWords.on : nil,
      action: action
    )
  }
}

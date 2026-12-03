import EchoLink
import EchoUI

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
    problem: String? = nil,
    reopening: Bool = false
  ) -> SetupState {
    let needed = Permission.allCases.filter { $0 != .screenRecording || sharing }
    let rows = needed.map {
      SettingsPresenter.row(
        $0,
        on: permissions[$0] ?? false,
        asked: preferences.asked.contains($0),
        reopening: reopening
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
      share: SwitchRowState(title: SettingsWords.share, detail: problem ?? SetupWords.shareDetail, isOn: sharing),
      shareSymbol: "rectangle.on.rectangle",
      permissions: rows,
      findingTitle: SetupWords.finding,
      tailscale: FinderRowState(
        symbol: "point.3.connected.trianglepath.dotted",
        title: SetupWords.tailscale,
        detail: !tailscaleInstalled
          ? SetupWords.noTailscale
          : online.isEmpty
            ? SetupWords.noneFound
            : SetupWords.found(online),
        on: tailscaleInstalled ? SettingsWords.on : nil
      ),
      network: FinderRowState(
        symbol: "wifi",
        title: SetupWords.network,
        detail: nearby.isEmpty ? SetupWords.noneNearby : SetupWords.found(nearby),
        on: nearby.isEmpty ? nil : SettingsWords.on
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
}

import EchoLink
import EchoUI
import Foundation
import Testing

@testable import EchoApp

@MainActor
struct SettingsPresenterTests {
  private let preferences = PreferenceValues(
    newMacsControl: true,
    showStats: false,
    systemShortcuts: true,
    controlShortcut: .standard,
    asked: []
  )

  private let macOS = OperatingSystemVersion(majorVersion: 26, minorVersion: 0, patchVersion: 0)

  private func state(
    problem: Problem? = nil,
    accessibility: Bool = false,
    openAtLoginFailed: Bool = false,
    macOS: OperatingSystemVersion? = nil,
    shortcut: ControlShortcut = .standard,
    recording: Bool = false,
    typed: ShortcutRecorder.Outcome? = nil
  ) -> SettingsState {
    var preferences = preferences
    preferences.controlShortcut = shortcut
    return SettingsPresenter.state(
      sharing: true,
      name: "Home",
      macs: [],
      others: [],
      preferences: preferences,
      recording: recording,
      typed: typed,
      permissions: [.accessibility: accessibility],
      openAtLogin: false,
      openAtLoginFailed: openAtLoginFailed,
      problem: problem,
      reopening: false,
      version: ("1", "1"),
      macOS: macOS ?? self.macOS
    )
  }

  @Test("the Macs' lists, their Forget questions and this Mac's name row use the names and icons chosen")
  func chosenLooks() {
    let key = KeyHash(bytes: Data("work".utf8))
    let work = PairedMac(name: "work", address: "work.local", key: key, mayConnectHere: true)
    var looks = MacLooks()
    looks.keep(MacLook(name: "Desk", icon: .iMac), for: ListedMac.choiceID(key: work.key))
    looks.thisMac = MacLook(name: "Studio")
    let state = SettingsPresenter.state(
      sharing: true,
      name: "Home",
      macs: [work],
      looks: looks,
      preferences: preferences,
      permissions: [:],
      openAtLogin: false,
      problem: nil,
      version: ("1", "1"),
      macOS: macOS
    )
    #expect(state.remembered.map(\.name) == ["Desk"])
    #expect(state.opened.map(\.symbol) == [MacIcon.iMac.symbol])
    #expect(state.remembered.first?.forgetQuestion == SettingsWords.forgetQuestion("Desk"))
    #expect(state.name == "Studio")
    #expect(state.nameSymbol == MacIcon.macStudio.symbol)
  }

  private func row(_ permission: Permission, on: Bool, asked: Bool, reopening: Bool = false) -> PermissionRowState {
    SettingsPresenter.row(permission, on: on, asked: asked, reopening: reopening, macOS: macOS)
  }

  @Test("a permission off offers Allow…, asked before or not, with Reopen beside it for Screen Recording once asked")
  func permissionRows() {
    #expect(row(.accessibility, on: true, asked: true).isOn)
    #expect(row(.accessibility, on: false, asked: false).status == .allow(SettingsWords.allow))
    #expect(row(.accessibility, on: false, asked: true).status == .allow(SettingsWords.allow))
    #expect(row(.screenRecording, on: false, asked: false).status == .allow(SettingsWords.allow))
    let recording = row(.screenRecording, on: false, asked: true)
    #expect(recording.status == .reopen(SettingsWords.reopen, allow: SettingsWords.allow))
    let reopening = row(.screenRecording, on: false, asked: true, reopening: true)
    #expect(reopening.status == .reopening(SettingsWords.reopening))
  }

  @Test("a permission turned down says Off in one line, with the rare fix as a hint")
  func turnedDown() {
    let recording = row(.screenRecording, on: false, asked: true)
    #expect(recording.detail == SettingsWords.offReopen)
    #expect(recording.hint == SettingsWords.alreadyOn)
    #expect(recording.isWarning)
    let accessibility = row(.accessibility, on: false, asked: true)
    #expect(accessibility.detail == SettingsWords.off)
    #expect(accessibility.hint == SettingsWords.alreadyOn)
    let unasked = row(.accessibility, on: false, asked: false)
    #expect(unasked.detail == SettingsWords.accessibilityDetail)
    #expect(unasked.hint == nil)
    #expect(!unasked.isWarning)
    #expect(row(.accessibility, on: true, asked: true).hint == nil)
  }

  @Test("sharing that couldn't start is its own row under the switch, with Try Again; another problem has no action")
  func shareProblem() {
    #expect(state().shareProblem == nil)
    let cantListen = state(problem: .link(.cantListen))
    #expect(cantListen.share.detail == SettingsWords.shareDetail)
    #expect(
      cantListen.shareProblem
        == WarningRowState(
          text: SettingsWords.sharingCouldntStart,
          action: RowAction(title: SettingsWords.tryAgain, event: .share(true))
        )
    )
    let unsaved = state(problem: .link(.pairedMacsUnsaved))
    #expect(unsaved.shareProblem == WarningRowState(text: Problem.link(.pairedMacsUnsaved).description, action: nil))
  }

  @Test("Open at login that failed says Echo needs to be in Applications, with Show in Finder")
  func openAtLoginFailed() {
    #expect(state().openAtLoginProblem == nil)
    let failed = state(openAtLoginFailed: true)
    #expect(failed.openAtLogin.detail == SettingsWords.openAtLoginDetail)
    #expect(
      failed.openAtLoginProblem
        == WarningRowState(
          text: SettingsWords.needsApplications,
          action: RowAction(title: SettingsWords.showInFinder, event: .showInFinder)
        )
    )
  }

  @Test("the keyboard's footnote says whether Accessibility here lets system shortcuts go, in System Settings' name")
  func keyboardFootnote() {
    let next = OperatingSystemVersion(majorVersion: 27, minorVersion: 0, patchVersion: 0)
    #expect(state(accessibility: true).keyboardFootnote == SettingsWords.shortcutsOn(SettingsWords.accessibility))
    #expect(
      state(accessibility: false, macOS: next).keyboardFootnote
        == SettingsWords.shortcutsOff(SettingsWords.deviceControl)
    )
  }

  @Test(
    "the control shortcut shows as a key cap, offers ⌘Esc back once another is chosen, and says why a key did nothing"
  )
  func shortcutRow() {
    let chosen = ControlShortcut(keyCode: 8, character: "c", modifiers: [.control, .option])
    #expect(state().takeControl.keys == "⌘ Esc")
    #expect(state().takeControl.reset == nil)
    #expect(state(shortcut: chosen).takeControl.keys == "⌃⌥ C")
    #expect(state(shortcut: chosen).takeControl.reset == SettingsWords.useShortcut("⌘Esc"))
    let waiting = state(shortcut: chosen, recording: true).takeControl
    #expect(waiting.keys == SettingsWords.typeShortcut)
    #expect(waiting.detail == SettingsWords.typeShortcutDetail)
    #expect(waiting.reset == nil)
    let tab = ControlShortcut(keyCode: KeyCode.tab, character: "\t", modifiers: .command)
    let refused = state(recording: true, typed: .refused(tab, .macOSKeeps)).takeControl
    #expect(refused.detail == SettingsWords.shortcutRefused(.macOSKeeps, keys: "⌘⇥"))
    #expect(state(recording: true, typed: .typesNothing).takeControl.detail == SettingsWords.typesNothing)
  }

  @Test("Macs that may open this one and Macs this one opens are listed apart, each with its own Forget")
  func remembered() {
    let key = KeyHash(bytes: Data(repeating: 2, count: 32))
    let macs = [
      PairedMac(name: "work", address: nil, key: key, mayConnectHere: true, mayControl: false),
      PairedMac(name: "studio", address: "studio", key: key, mayConnectHere: false),
    ]
    let state = SettingsPresenter.state(
      sharing: true,
      name: "Home",
      macs: macs,
      preferences: preferences,
      permissions: [:],
      openAtLogin: false,
      problem: nil,
      version: ("1.0", "1"),
      macOS: macOS
    )
    #expect(state.remembered.map(\.name) == ["work"])
    #expect(state.remembered.first?.detail == SettingsWords.canWatch)
    #expect(state.remembered.first?.forgetEvent == .forget(macs[0].rowID))
    #expect(state.opened.map(\.name) == ["studio"])
    #expect(state.opened.first?.forgetEvent == .forgetOpened(macs[1].rowID))
  }

  @Test("a Mac paired both ways is in both lists, under a different row identity in each")
  func bothWays() {
    let key = KeyHash(bytes: Data(repeating: 2, count: 32))
    let mac = PairedMac(name: "Home", address: "home.ts.net", key: key, mayConnectHere: true)
    let state = SettingsPresenter.state(
      sharing: true,
      name: "work",
      macs: [mac],
      preferences: preferences,
      permissions: [:],
      openAtLogin: false,
      problem: nil,
      version: ("1", "1"),
      macOS: macOS
    )
    #expect(state.remembered.first?.id != state.opened.first?.id)
    #expect(state.remembered.first?.forgetEvent == .forget(mac.rowID))
    #expect(state.opened.first?.forgetEvent == .forgetOpened(mac.rowID))
  }

  @Test("Other Macs lists the Macs found that are shared, in Settings' own words, beside the Macs allowed here")
  func others() {
    let key = KeyHash(bytes: Data(repeating: 2, count: 32))
    let allowed = PairedMac(name: "work", address: "work.local", key: key, mayConnectHere: true)
    let found = [
      ListedMac(
        id: "studio.tail1234.ts.net",
        name: "studio",
        address: "studio.tail1234.ts.net",
        online: true,
        sharing: true,
        otherKey: false
      )
    ]
    let state = SettingsPresenter.state(
      sharing: true,
      name: "Home",
      macs: [allowed],
      others: found,
      preferences: preferences,
      permissions: [:],
      openAtLogin: false,
      problem: nil,
      version: ("1", "1"),
      macOS: macOS
    )
    #expect(state.remembered.map(\.name) == ["work"])
    #expect(state.others.map(\.id) == ["studio.tail1234.ts.net"])
    #expect(state.others.map(\.detail) == [SettingsWords.otherSharing])
    #expect(state.others.map(\.symbol) == ["macstudio"])
  }
}

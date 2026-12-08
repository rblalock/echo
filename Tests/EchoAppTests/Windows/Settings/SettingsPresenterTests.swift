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
    checksForUpdates: true,
    controlShortcut: .standard,
    asked: []
  )

  private let macOS = OperatingSystemVersion(majorVersion: 26, minorVersion: 0, patchVersion: 0)

  private func state(
    _ section: SettingsSection,
    sharing: Bool = true,
    macs: [PairedMac] = [],
    looks: MacLooks = MacLooks(),
    updates: Bool = false
  ) -> SettingsState {
    SettingsPresenter.state(
      session: SettingsSession(section: section),
      sharing: sharing,
      name: "Home",
      macs: macs,
      looks: looks,
      preferences: preferences,
      permissions: [:],
      openAtLogin: false,
      problem: nil,
      version: ("1.0", "1"),
      updates: updates,
      macOS: macOS
    )
  }

  private func sharing(
    problem: Problem? = nil,
    openAtLoginFailed: Bool = false,
    openAtLoginWaits: Bool = false
  ) -> SharingPageState {
    SettingsPresenter.sharingPage(
      sharing: true,
      name: "Home",
      looks: MacLooks(),
      editing: nil,
      preferences: preferences,
      permissions: [:],
      openAtLogin: false,
      openAtLoginFailed: openAtLoginFailed,
      openAtLoginWaits: openAtLoginWaits,
      problem: problem,
      reopening: false,
      macOS: macOS
    )
  }

  private func keyboard(
    accessibility: Bool = false,
    macOS: OperatingSystemVersion? = nil,
    shortcut: ControlShortcut = .standard,
    recording: Bool = false,
    typed: ShortcutRecorder.Outcome? = nil
  ) -> KeyboardPageState {
    var preferences = preferences
    preferences.controlShortcut = shortcut
    return SettingsPresenter.keyboardPage(
      preferences,
      recording: recording,
      typed: typed,
      accessibility: accessibility,
      macOS: macOS ?? self.macOS
    )
  }

  @Test("every section's page is made, in the sidebar's order, and the chosen one is named in the title band")
  func pages() {
    let macs = state(.macs)
    #expect(macs.pages.map(\.section) == SettingsSection.allCases)
    #expect(macs.sidebar.sections.map(\.section) == SettingsSection.allCases)
    #expect(macs.sidebar.selected == .macs)
    #expect(macs.sectionTitle == SettingsWords.macs)
    #expect(macs.pages.first { $0.section == .about }?.lead == nil)
  }

  @Test("the sidebar says whether this Mac is shared, under the name and icon chosen for it")
  func thisMacSummary() {
    var looks = MacLooks()
    looks.thisMac = MacLook(name: "Studio")
    let shared = state(.about, looks: looks).sidebar.thisMac
    #expect(shared.name == "Studio")
    #expect(shared.symbol == MacIcon.macStudio.symbol)
    #expect(shared.status == SettingsWords.thisMacSharing)
    #expect(shared.isSharing)
    let alone = state(.about, sharing: false).sidebar.thisMac
    #expect(alone.status == SettingsWords.thisMacNotShared)
    #expect(!alone.isSharing)
  }

  @Test("the Macs' lists, their Forget questions and this Mac's panel use the names and icons chosen")
  func chosenLooks() {
    let key = KeyHash(bytes: Data("work".utf8))
    let work = PairedMac(name: "work", address: "work.local", key: key, mayConnectHere: true)
    var looks = MacLooks()
    looks.keep(MacLook(name: "Desk", icon: .iMac), for: ListedMac.choiceID(key: work.key))
    looks.thisMac = MacLook(name: "Studio")
    let macs = SettingsPresenter.macsPage(macs: [work], others: [], looks: looks)
    #expect(macs.allowed.macs.map(\.name) == ["Desk"])
    #expect(macs.opened.macs.map(\.symbol) == [MacIcon.iMac.symbol])
    #expect(macs.allowed.macs.first?.forgetQuestion == SettingsWords.forgetQuestion("Desk"))
    guard case .sharing(let page) = state(.sharing, looks: looks).pages.first?.content else {
      Issue.record("Sharing shows another section's page")
      return
    }
    #expect(page.name == "Studio")
    #expect(page.symbol == MacIcon.macStudio.symbol)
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
    #expect(sharing().shareProblem == nil)
    let cantListen = sharing(problem: .link(.cantListen))
    #expect(cantListen.share.detail == SettingsWords.shareDetail)
    #expect(
      cantListen.shareProblem
        == WarningRowState(
          text: SettingsWords.sharingCouldntStart,
          action: RowAction(title: SettingsWords.tryAgain, event: .share(true))
        )
    )
    let unsaved = sharing(problem: .link(.pairedMacsUnsaved))
    #expect(unsaved.shareProblem == WarningRowState(text: Problem.link(.pairedMacsUnsaved).description, action: nil))
  }

  @Test("Open at login waiting for approval says Echo won't open at login yet, with Open Login Items")
  func openAtLoginWaits() {
    #expect(
      sharing(openAtLoginWaits: true).openAtLoginProblem
        == WarningRowState(
          text: SettingsWords.loginWaits,
          action: RowAction(title: SettingsWords.openLoginItems, event: .openLoginItems)
        )
    )
  }

  @Test("a refused change says what fixes it before a wait for approval does")
  func openAtLoginRefusedFirst() {
    let both = sharing(openAtLoginFailed: true, openAtLoginWaits: true)
    #expect(both.openAtLoginProblem?.text == SettingsWords.needsApplications)
  }

  @Test("Open at login that failed says Echo needs to be in Applications, with Show in Finder")
  func openAtLoginFailed() {
    #expect(sharing().openAtLoginProblem == nil)
    let failed = sharing(openAtLoginFailed: true)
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
    #expect(keyboard(accessibility: true).footnote == SettingsWords.shortcutsOn(SettingsWords.accessibility))
    #expect(
      keyboard(accessibility: false, macOS: next).footnote == SettingsWords.shortcutsOff(SettingsWords.deviceControl)
    )
  }

  @Test(
    "the control shortcut shows a key for each modifier and its key, offers ⌘Esc back, and says why a key did nothing"
  )
  func shortcutCard() {
    let chosen = ControlShortcut(keyCode: 8, character: "c", modifiers: [.control, .option])
    #expect(keyboard().shortcut.keys == ["⌘", "Esc"])
    #expect(keyboard().shortcut.spoken == "⌘Esc")
    #expect(keyboard().shortcut.reset == nil)
    #expect(keyboard().shortcut.change == SettingsWords.changeShortcut)
    #expect(keyboard(shortcut: chosen).shortcut.keys == ["⌃", "⌥", "C"])
    #expect(keyboard(shortcut: chosen).shortcut.reset == SettingsWords.useShortcut("⌘Esc"))
    let waiting = keyboard(shortcut: chosen, recording: true).shortcut
    #expect(waiting.keys == [SettingsWords.typeShortcut])
    #expect(waiting.detail == SettingsWords.typeShortcutDetail)
    #expect(waiting.change == SettingsWords.cancel)
    #expect(waiting.reset == nil)
    let tab = ControlShortcut(keyCode: KeyCode.tab, character: "\t", modifiers: .command)
    let refused = keyboard(recording: true, typed: .refused(tab, .macOSKeeps)).shortcut
    #expect(refused.detail == SettingsWords.shortcutRefused(.macOSKeeps, keys: "⌘⇥"))
    #expect(keyboard(recording: true, typed: .typesNothing).shortcut.detail == SettingsWords.typesNothing)
  }

  @Test("Macs that may open this one and Macs this one opens are listed apart, each with its own Forget")
  func remembered() {
    let key = KeyHash(bytes: Data(repeating: 2, count: 32))
    let macs = [
      PairedMac(name: "work", address: nil, key: key, mayConnectHere: true, mayControl: false),
      PairedMac(name: "studio", address: "studio", key: key, mayConnectHere: false),
    ]
    let page = SettingsPresenter.macsPage(macs: macs, others: [], looks: MacLooks())
    #expect(page.allowed.macs.map(\.name) == ["work"])
    #expect(page.allowed.macs.first?.detail == SettingsWords.canWatch)
    #expect(page.allowed.macs.first?.forgetEvent == .forget(macs[0].rowID))
    #expect(page.opened.macs.map(\.name) == ["studio"])
    #expect(page.opened.macs.first?.forgetEvent == .forgetOpened(macs[1].rowID))
  }

  @Test("a Mac paired both ways is in both lists, under a different row identity in each")
  func bothWays() {
    let key = KeyHash(bytes: Data(repeating: 2, count: 32))
    let mac = PairedMac(name: "Home", address: "home.ts.net", key: key, mayConnectHere: true)
    let page = SettingsPresenter.macsPage(macs: [mac], others: [], looks: MacLooks())
    #expect(page.allowed.macs.first?.id != page.opened.macs.first?.id)
    #expect(page.allowed.macs.first?.forgetEvent == .forget(mac.rowID))
    #expect(page.opened.macs.first?.forgetEvent == .forgetOpened(mac.rowID))
  }

  @Test("Other Macs lists the Macs found that are shared, in Settings' own words, with nothing to forget")
  func others() {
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
    let page = SettingsPresenter.macsPage(macs: [], others: found, looks: MacLooks())
    #expect(page.others.macs.map(\.id) == ["studio.tail1234.ts.net"])
    #expect(page.others.macs.map(\.detail) == [SettingsWords.otherSharing])
    #expect(page.others.macs.map(\.symbol) == ["macstudio"])
    #expect(page.others.macs.allSatisfy { $0.forgetEvent == nil })
  }

  @Test("About offers the switch for checking for updates only in a build that can update itself")
  func updatesSwitch() {
    func about(updates: Bool) -> AboutPageState? {
      let page = state(.about, updates: updates)
        .pages
        .first { $0.section == .about }
      guard case .about(let about) = page?.content else { return nil }
      return about
    }
    #expect(about(updates: true)?.checksForUpdates?.isOn == preferences.checksForUpdates)
    #expect(about(updates: false)?.checksForUpdates == nil)
  }
}

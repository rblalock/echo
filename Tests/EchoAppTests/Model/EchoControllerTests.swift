import EchoHost
import EchoLink
import EchoTestSupport
import Foundation
import Security
import Testing

@testable import EchoApp

// One fixed domain, emptied after each test, one test at a time: macOS keeps a file for every domain ever named.
@MainActor
@Suite(.serialized)
final class EchoControllerTests {
  private nonisolated static let suite = "echo-tests-echo"

  deinit {
    UserDefaults(suiteName: Self.suite)?
      .removePersistentDomain(forName: Self.suite)
  }

  // Echo without this Mac's key: nothing is shared or opened, so only its own state moves.
  private func keyless(_ preferences: Preferences? = nil) throws -> EchoController {
    let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
    return EchoController(
      thisMac: .failure(.identityUnavailable),
      tailnet: Tailnet { [] },
      nearby: Nearby { [] },
      preferences: try preferences ?? Preferences(try #require(UserDefaults(suiteName: Self.suite))),
      hidden: HiddenWindows(),
      makeViewer: { _, _ in preconditionFailure("No viewer is made without this Mac's key") },
      arrivals: folder.appending(path: "Arriving", directoryHint: .isDirectory),
      kept: folder.appending(path: "Dropped", directoryHint: .isDirectory)
    )
  }

  // Echo with a key and the paired list `keeping` holds under `seal`.
  private func keyed(_ keeping: ListKeeping, seal: Seal, keyMoved: Bool = false) throws -> EchoController {
    let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
    let attributes: [CFString: Any] = [kSecAttrKeyType: kSecAttrKeyTypeECSECPrimeRandom, kSecAttrKeySizeInBits: 256]
    let key = try #require(SecKeyCreateRandomKey(attributes as CFDictionary, nil))
    let identity = try #require(Identity(privateKey: key, name: "home", counter: .unsaved()))
    let store = PairedMacsStore(keeping: keeping, seal: seal)
    let preferences = Preferences(try #require(UserDefaults(suiteName: Self.suite)))
    return EchoController(
      thisMac: .success(ThisMac(name: "home", identity: identity, store: store, keyMoved: keyMoved)),
      tailnet: Tailnet { [] },
      nearby: Nearby { [] },
      preferences: preferences,
      hidden: HiddenWindows(),
      makeViewer: { thisMac, onChange in
        ViewerController(
          thisMac: thisMac,
          preferences: preferences,
          pane: PicturePane(preferences: preferences, leftOut: HiddenWindows()),
          present: {},
          download: {},
          onChange: onChange
        )
      },
      arrivals: folder.appending(path: "Arriving", directoryHint: .isDirectory),
      kept: folder.appending(path: "Dropped", directoryHint: .isDirectory)
    )
  }

  // A seal under which a list was saved, so a place that holds none has lost it.
  private func sealAfterSave() async throws -> Seal {
    let seal = TestSeal.make()
    let work = PairedMac(
      name: "work",
      address: "work",
      key: KeyHash(bytes: Data(repeating: 1, count: 32)),
      mayConnectHere: true
    )
    try await PairedMacsStore(keeping: .unsaved(), seal: seal)
      .remember(work)
    return seal
  }

  @Test("a paired list lost before launch is said as Echo opens")
  func listLost() async throws {
    let echo = try keyed(.unsaved(), seal: try await sealAfterSave())
    #expect(echo.problem == .listLost)
  }

  @Test("Done on a lost list lets it go, so the next launch no longer says it")
  func listLostSeen() async throws {
    let (keeping, seal) = (ListKeeping.unsaved(), try await sealAfterSave())
    let echo = try keyed(keeping, seal: seal)
    echo.send(.pairAgainSeen)
    #expect(echo.problem == nil)
    await eventually { PairedMacsStore(keeping: keeping, seal: seal).loss == nil }
  }

  @Test("a key made anew asks to pair again, and lets the list the old key signed go at once")
  func keyMoved() async throws {
    let (keeping, seal) = (ListKeeping.unsaved(), try await sealAfterSave())
    let echo = try keyed(keeping, seal: seal, keyMoved: true)
    #expect(echo.problem == .pairAgain)
    await eventually { PairedMacsStore(keeping: keeping, seal: seal).loss == nil }
  }

  private func idle(stopsUnderway: Int = 0, drainingVisits: Int = 0) -> Bool {
    EchoController.isIdle(
      closed: false,
      stopsUnderway: stopsUnderway,
      host: HostState(),
      visiting: false,
      drainingVisits: drainingVisits
    )
  }

  @Test("Echo's windows drop posted input while sharing, and until every service switched off has stopped")
  func guarding() {
    #expect(EchoController.guarding(sharing: true, stopsUnderway: 0))
    #expect(EchoController.guarding(sharing: false, stopsUnderway: 1))
    #expect(!EchoController.guarding(sharing: false, stopsUnderway: 0))
  }

  @Test("an update waits while a visit that ended still lets go of its session")
  func drainingVisitIsBusy() {
    #expect(!idle(drainingVisits: 1))
    #expect(idle())
  }

  @Test("an update waits while sharing switched off still winds down")
  func stoppingServiceIsBusy() {
    #expect(!idle(stopsUnderway: 1))
  }

  @Test("sharing that isn't idle yet opens Echo to sessions again, says when to ask, and lets nothing go")
  func notIdleOpensAgain() async {
    var shut: [Bool] = []
    var letGo = false
    let answer = await EchoController.close(
      idle: true,
      shut: { shut.append($0) },
      sharing: { .retry(after: .seconds(3)) },
      letGo: { letGo = true }
    )
    #expect(answer == .retry(after: .seconds(3)))
    #expect(shut == [true, false])
    #expect(!letGo)
  }

  @Test("Echo is shut to sessions before sharing is asked, and lets go once sharing closes")
  func shutsBeforeAsking() async {
    var shut: [Bool] = []
    var shutWhenAsked: Bool?
    var letGo = false
    let answer = await EchoController.close(
      idle: true,
      shut: { shut.append($0) },
      sharing: {
        shutWhenAsked = shut.last
        return .closed
      },
      letGo: { letGo = true }
    )
    #expect(answer == .closed)
    #expect(shutWhenAsked == true)
    #expect(shut == [true])
    #expect(letGo)
  }

  @Test("an update never closes Echo while a permission Reopen is under way, and leaves it under way")
  func updateLeavesReopen() async throws {
    let echo = try keyless()
    echo.beginReopen()
    #expect(await echo.closeIfIdle() == .retry(after: .zero))
    #expect(echo.reopening)
  }

  @Test("sharing switched off while Echo is closed for an update stays off when Echo opens again")
  func shareOffWhileClosed() async throws {
    let preferences = Preferences(try #require(UserDefaults(suiteName: Self.suite)))
    preferences.shareThisMac = true
    let echo = try keyless(preferences)
    #expect(await echo.closeIfIdle() == .closed)
    echo.send(.share(false))
    #expect(!preferences.shareThisMac)
  }
}

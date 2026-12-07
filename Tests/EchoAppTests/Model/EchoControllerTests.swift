import EchoHost
import EchoLink
import Foundation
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
    echo.resumeAfterUpdate()
    #expect(!echo.sharing)
  }
}

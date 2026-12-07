import Foundation
import Testing

@testable import EchoApp

@MainActor
struct UpdateLaunchTests {
  private func configuration(_ staged: StagedUpdate, launching id: UUID?) throws -> Configuration {
    var configuration = Configuration.fixture(source: try UpdateSource.fixture(), at: staged.installed)
    configuration.updateLaunchID = id
    return configuration
  }

  @Test("the copy opened for the install under way registers, then confirms")
  func thisInstall() async throws {
    try await InstallFixture.withInstall { staged in
      let transaction = try UpdateTransaction.begin(staged)
      try transaction.exchange()
      guard
        case .handingOver(let handshake) = UpdateLaunch.register(try configuration(staged, launching: transaction.id))
      else {
        Issue.record("The new copy didn't register")
        return
      }
      #expect(UpdateLaunch.confirm(handshake))
      #expect(transaction.handshake.acknowledged)
    }
  }

  @Test("a copy macOS reopens at login with an update's identifier starts as any copy and records nothing")
  func reopenedAtLogin() async throws {
    try await InstallFixture.withInstall { staged in
      guard case .ordinary = UpdateLaunch.register(try configuration(staged, launching: UUID())) else {
        Issue.record("A copy with a finished update's identifier didn't start")
        return
      }
      // The new copy took over, and the old one ended before it retired the install.
      let transaction = try UpdateTransaction.begin(staged)
      try transaction.exchange()
      try transaction.handshake.register(pid: 42)
      try transaction.handshake.confirm(pid: 42)
      guard case .ordinary = UpdateLaunch.register(try configuration(staged, launching: transaction.id)) else {
        Issue.record("A copy reopened at login didn't start")
        return
      }
      #expect(transaction.handshake.launchingPID == 42)
      #expect(transaction.handshake.acknowledged)
    }
  }

  @Test("a launch that finds Echo's folder held by another install starts, leaving the install to whoever holds it")
  func recoveryWhileBusy() async throws {
    try await InstallFixture.withInstall { staged in
      let transaction = try UpdateTransaction.begin(staged)
      try transaction.exchange()
      let lock = try FolderLock(for: staged.installed)
      defer { lock.release() }
      #expect(await UpdateLaunch.recover(try configuration(staged, launching: nil)) == .start(nil))
      #expect(try InstallFixture.build(at: staged.installed) == "11")
    }
  }

  @Test("a build that names no signature can't trust either copy of an unfinished update")
  func unsigned() async throws {
    try await InstallFixture.withInstall { staged in
      _ = try UpdateTransaction.begin(staged)
      var configuration = try configuration(staged, launching: nil)
      configuration.updateSource = nil
      #expect(await UpdateLaunch.recover(configuration) == .start(.restore))
    }
  }
}

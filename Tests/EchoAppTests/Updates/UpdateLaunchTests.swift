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

  @Test("a copy opened for another install, or for none under way, quits without saying anything")
  func otherInstall() async throws {
    try await InstallFixture.withInstall { staged in
      #expect(!UpdateLaunch.register(try configuration(staged, launching: UUID())))
      let transaction = try UpdateTransaction.begin(staged)
      #expect(!UpdateLaunch.register(try configuration(staged, launching: UUID())))
      #expect(!UpdateLaunch.confirm(try configuration(staged, launching: UUID())))
      #expect(transaction.handshake.launchingPID == nil)
    }
  }

  @Test("the copy opened for the install under way registers, then confirms")
  func thisInstall() async throws {
    try await InstallFixture.withInstall { staged in
      let transaction = try UpdateTransaction.begin(staged)
      let opened = try configuration(staged, launching: transaction.id)
      #expect(UpdateLaunch.register(opened))
      #expect(UpdateLaunch.confirm(opened))
      #expect(transaction.handshake.acknowledged)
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

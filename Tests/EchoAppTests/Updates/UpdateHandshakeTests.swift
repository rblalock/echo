import Foundation
import Testing

@testable import EchoApp

struct UpdateHandshakeTests {
  @Test("a late replacement cannot acknowledge a withdrawn launch")
  func expiredLaunch() async throws {
    try await InstallFixture.withInstall { staged in
      let transaction = try UpdateTransaction.begin(staged)
      try transaction.handshake.register(pid: 42)
      try transaction.handshake.withdraw()
      #expect(throws: UpdateFailure.launch) { try transaction.handshake.confirm(pid: 42) }
      #expect(throws: UpdateFailure.launch) { try transaction.handshake.register(pid: 43) }
      // Recorded all the same, so the old copy can find the late one and stop it.
      #expect(transaction.handshake.launchingPID == 43)
      #expect(!transaction.handshake.acknowledged)
    }
  }

  @Test("only the process that said it is launching can say it is ready")
  func onlyTheLauncherConfirms() async throws {
    try await InstallFixture.withInstall { staged in
      let handshake = try UpdateTransaction.begin(staged)
        .handshake
      try handshake.register(pid: 42)
      #expect(throws: UpdateFailure.launch) { try handshake.confirm(pid: 43) }
      try handshake.confirm(pid: 42)
      #expect(!handshake.isReady(43))
      #expect(handshake.acknowledged)
    }
  }

  @Test("a launch withdrawn after it said it was ready is no longer acknowledged")
  func withdrawnAfterReady() async throws {
    try await InstallFixture.withInstall { staged in
      let handshake = try UpdateTransaction.begin(staged)
        .handshake
      try handshake.register(pid: 42)
      try handshake.confirm(pid: 42)
      try handshake.withdraw()
      #expect(!handshake.acknowledged)
    }
  }

  @Test("records left by another install name no process")
  func otherInstall() async throws {
    try await InstallFixture.withInstall { staged in
      let handshake = try UpdateTransaction.begin(staged)
        .handshake
      let stale = Data("\(UUID().uuidString) 42".utf8)
      try stale.write(to: handshake.folder.appending(path: UpdateFiles.launching))
      try stale.write(to: handshake.folder.appending(path: UpdateFiles.ready))
      #expect(handshake.launchingPID == nil)
      #expect(!handshake.acknowledged)
    }
  }
}

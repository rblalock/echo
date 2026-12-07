import AppKit
import EchoTestSupport
import Testing

@testable import EchoApp

@MainActor
struct UpdateHandoffTests {
  private func install(
    _ staged: StagedUpdate,
    isRunning: Bool = true,
    verify: @escaping (URL) async throws(UpdateFailure) -> Void = { _ in },
    othersRunning: @escaping () -> Bool = { false },
    launch: (UpdateTransaction) async throws(UpdateFailure) -> Void
  ) async throws(UpdateFailure) {
    let checks = HandoffChecks(isRunning: { _ in isRunning }, verify: verify, othersRunning: { _ in othersRunning() })
    try await UpdateHandoff.install(staged, checks: checks, launch: launch)
  }

  private var pendingGone: (StagedUpdate) -> Bool {
    { !FileManager.default.fileExists(atPath: UpdateFiles.pending(for: $0.installed).path) }
  }

  @Test("the old app stays recoverable until the replacement opens at the original path, then goes")
  func reopensInPlace() async throws {
    try await InstallFixture.withInstall { staged in
      try await install(staged) { transaction in
        #expect(transaction.installed == staged.installed)
        #expect((try? InstallFixture.build(at: transaction.installed)) == "11")
        #expect((try? InstallFixture.build(at: transaction.backup)) == "10")
      }
      let installed = try InstallFixture.build(at: staged.installed)
      #expect(installed == "11")
      #expect(pendingGone(staged))
    }
  }

  @Test("a failed launch restores the previous app in place and ends the install")
  func restores() async throws {
    try await InstallFixture.withInstall { staged in
      await #expect(throws: UpdateFailure.launch) {
        try await install(staged) { _ throws(UpdateFailure) in throw .launch }
      }
      let installed = try InstallFixture.build(at: staged.installed)
      #expect(installed == "10")
      #expect(pendingGone(staged))
    }
  }

  @Test("a new copy that couldn't be stopped is left installed, with its journal, for the next launch to settle")
  func unstoppedStays() async throws {
    try await InstallFixture.withInstall { staged in
      await #expect(throws: UpdateFailure.unstopped) {
        try await install(staged) { _ throws(UpdateFailure) in throw .unstopped }
      }
      let installed = try InstallFixture.build(at: staged.installed)
      #expect(installed == "11")
      #expect(!pendingGone(staged))
    }
  }

  @Test("the replacement is opened at the installed path, as a new copy given the install's identifier")
  func opensWithInstall() async throws {
    let signer = try UpdateSource.fixture()
      .signer
    try await InstallFixture.withInstall { staged in
      let transaction = try UpdateTransaction.begin(staged)
      try await UpdateHandoff.reopen(staged.installed, transaction: transaction, signer: signer) { url, arguments in
        #expect(url == staged.installed)
        #expect(arguments == [Configuration.updateArgument, transaction.id.uuidString])
        return .current
      } ready: { _ in
        true
      } pause: { duration in
        try await ManualClock.never(duration)
      }
    }
  }

  @Test("a copy that opens but never says it is ready is withdrawn and the previous Echo put back")
  func neverReady() async throws {
    let signer = try UpdateSource.fixture()
      .signer
    try await InstallFixture.withInstall { staged in
      await #expect(throws: UpdateFailure.launch) {
        try await install(staged) { transaction throws(UpdateFailure) in
          defer { #expect(!transaction.handshake.acceptsLaunch) }
          try await UpdateHandoff.reopen(staged.installed, transaction: transaction, signer: signer) { _, _ in
            .current
          } ready: { _ in
            false
          } pause: { duration in
            try await ManualClock.never(duration)
          }
        }
      }
      let installed = try InstallFixture.build(at: staged.installed)
      #expect(installed == "10")
    }
  }

  @Test("a new version that doesn't open in time is withdrawn and the previous Echo put back")
  func openTakesTooLong() async throws {
    let signer = try UpdateSource.fixture()
      .signer
    try await InstallFixture.withInstall { staged in
      let (never, opens) = AsyncStream<Void>.makeStream()
      defer { opens.finish() }
      await #expect(throws: UpdateFailure.slowLaunch) {
        try await install(staged) { transaction throws(UpdateFailure) in
          defer { #expect(!transaction.handshake.acceptsLaunch) }
          try await UpdateHandoff.reopen(staged.installed, transaction: transaction, signer: signer) { _, _ in
            for await _ in never {}
            throw CocoaError(.userCancelled)
          } ready: { _ in
            Issue.record("A launch that never opened has no process to check.")
            return true
          } pause: { _ in
          }
        }
      }
      let installed = try InstallFixture.build(at: staged.installed)
      #expect(installed == "10")
    }
  }

  @Test("declining Open withdraws the launch and puts the previous Echo back")
  func declinedOpen() async throws {
    let signer = try UpdateSource.fixture()
      .signer
    try await InstallFixture.withInstall { staged in
      await #expect(throws: UpdateFailure.launch) {
        try await install(staged) { transaction throws(UpdateFailure) in
          defer { #expect(!transaction.handshake.acceptsLaunch) }
          try await UpdateHandoff.reopen(staged.installed, transaction: transaction, signer: signer) { _, _ in
            throw CocoaError(.userCancelled)
          } ready: { _ in
            Issue.record("A declined launch has no process to check.")
            return true
          } pause: { duration in
            try await ManualClock.never(duration)
          }
        }
      }
      let installed = try InstallFixture.build(at: staged.installed)
      #expect(installed == "10")
    }
  }

  @Test("an update never replaces Echo while another account runs it, checked last, and keeps its copy to try again")
  func runningElsewhere() async throws {
    try await InstallFixture.withInstall { staged in
      var verified = false
      await #expect(throws: UpdateFailure.inUse) {
        try await install(staged, verify: { _ in verified = true }, othersRunning: { verified }) { _ in
          Issue.record("Unexpected launch")
        }
      }
      let installed = try InstallFixture.build(at: staged.installed)
      #expect(installed == "10")
      try await install(staged) { _ in }
      let updated = try InstallFixture.build(at: staged.installed)
      #expect(updated == "11")
    }
  }

  @Test("a copy that fails its last check before the swap is never swapped in")
  func checkedAgainBeforeSwap() async throws {
    try await InstallFixture.withInstall { staged in
      await #expect(throws: UpdateFailure.invalid) {
        let verify: (URL) async throws(UpdateFailure) -> Void = { url throws(UpdateFailure) in
          let pending = UpdateFiles.pending(for: staged.installed)
          #expect(url == pending.appending(path: "Echo.app", directoryHint: .isDirectory))
          throw .invalid
        }
        try await install(staged, verify: verify) { _ in
          Issue.record("Unexpected launch")
        }
      }
      let installed = try InstallFixture.build(at: staged.installed)
      #expect(installed == "10")
      #expect(pendingGone(staged))
    }
  }

  @Test("an update never replaces a copy another installer changed, or one that isn't the code running here")
  func changed() async throws {
    for (build, isRunning) in [("9", true), ("10", false)] {
      try await InstallFixture.withInstall { staged in
        let stale = StagedUpdate(
          folder: staged.folder,
          candidate: staged.candidate,
          installed: staged.installed,
          previousBuild: build
        )
        await #expect(throws: UpdateFailure.changed) {
          try await install(stale, isRunning: isRunning) { _ in
            Issue.record("Unexpected launch")
          }
        }
        let installed = try InstallFixture.build(at: staged.installed)
        #expect(installed == "10")
        #expect(!FileManager.default.fileExists(atPath: staged.folder.path))
      }
    }
  }

  @Test("a crash before the swap leaves the installed version in place")
  func interruptedBeforeSwap() async throws {
    try await InstallFixture.withInstall { staged in
      _ = try UpdateTransaction.begin(staged)
      #expect(try await !UpdateHandoff.recover(at: staged.installed) { _ in true })
      #expect(try InstallFixture.build(at: staged.installed) == "10")
      #expect(!FileManager.default.fileExists(atPath: UpdateFiles.pending(for: staged.installed).path))
    }
  }

  @Test("a fresh launch restores an interrupted swap exactly once")
  func interruptedAfterSwap() async throws {
    try await InstallFixture.withInstall { staged in
      let transaction = try UpdateTransaction.begin(staged)
      try transaction.exchange()
      #expect(try await UpdateHandoff.recover(at: staged.installed) { _ in true })
      #expect(try InstallFixture.build(at: staged.installed) == "10")
      #expect(try await !UpdateHandoff.recover(at: staged.installed) { _ in true })
    }
  }

  @Test("a verified manual reinstall supersedes an interrupted update and can update again")
  func reinstalledAfterSwap() async throws {
    try await InstallFixture.withInstall { staged in
      let manager = FileManager.default
      let transaction = try UpdateTransaction.begin(staged)
      try transaction.exchange()
      let displaced = staged.installed.deletingLastPathComponent()
        .appending(path: "Displaced.app")
      try manager.moveItem(at: staged.installed, to: displaced)
      try manager.copyItem(at: displaced, to: staged.installed)
      try manager.moveItem(at: transaction.backup, to: transaction.folder.appending(path: "Original.app"))
      try manager.copyItem(at: displaced, to: transaction.backup)
      await #expect(throws: UpdateFailure.restore) {
        try await UpdateHandoff.recover(at: staged.installed) { _ in false }
      }
      #expect(try await !UpdateHandoff.recover(at: staged.installed) { $0 == staged.installed })
      #expect(try InstallFixture.build(at: staged.installed) == "11")
      #expect(try InstallFixture.build(at: InstallFixture.preservedBackup(beside: staged.installed)) == "11")
      try manager.createDirectory(
        at: staged.folder,
        withIntermediateDirectories: false,
        attributes: [.posixPermissions: 0o700]
      )
      try manager.copyItem(at: staged.installed, to: staged.candidate)
      _ = try UpdateTransaction.begin(staged)
    }
  }

  @Test("the replacement leaves a live installer's rollback copy alone")
  func installerOwnsRecovery() async throws {
    try await InstallFixture.withInstall { staged in
      let lock = try FolderLock(for: staged.installed)
      defer { lock.release() }
      let transaction = try UpdateTransaction.begin(staged)
      try transaction.exchange()
      #expect(try await !UpdateHandoff.recover(at: staged.installed) { _ in true })
      #expect(try InstallFixture.build(at: transaction.backup) == "10")
    }
  }

  @Test("a verified Echo keeps an unidentified backup and can update again", arguments: [false, true])
  func damagedJournal(hasRecord: Bool) async throws {
    try await InstallFixture.withInstall { staged in
      let manager = FileManager.default
      let pending = UpdateFiles.pending(for: staged.installed)
      try manager.createDirectory(
        at: pending,
        withIntermediateDirectories: false,
        attributes: [.posixPermissions: 0o700]
      )
      try manager.copyItem(at: staged.candidate, to: pending.appending(path: "Echo.app"))
      if hasRecord {
        try Data("{".utf8)
          .write(to: pending.appending(path: "transaction.json"))
      }
      await #expect(throws: UpdateFailure.restore) {
        try await UpdateHandoff.recover(at: staged.installed) { _ in false }
      }
      #expect(try await !UpdateHandoff.recover(at: staged.installed) { _ in true })
      #expect(try InstallFixture.build(at: staged.installed) == "10")
      #expect(try InstallFixture.build(at: InstallFixture.preservedBackup(beside: staged.installed)) == "11")
      _ = try UpdateTransaction.begin(staged)
    }
  }

  @Test("recovery leaves a journal with unexpected permissions untouched")
  func untrustedJournal() async throws {
    try await InstallFixture.withInstall { staged in
      let manager = FileManager.default
      let pending = UpdateFiles.pending(for: staged.installed)
      try manager.createDirectory(at: pending, withIntermediateDirectories: false)
      try manager.setAttributes([.posixPermissions: 0o755], ofItemAtPath: pending.path)
      await #expect(throws: UpdateFailure.restore) {
        try await UpdateHandoff.recover(at: staged.installed) { _ in true }
      }
      #expect(manager.fileExists(atPath: pending.path))
    }
  }

  @Test("recovery preserves an acknowledged build even if the old app died during cleanup")
  func readyBeforeCleanup() async throws {
    try await InstallFixture.withInstall { staged in
      let transaction = try UpdateTransaction.begin(staged)
      try transaction.exchange()
      try transaction.handshake.register(pid: 42)
      try transaction.handshake.confirm(pid: 42)
      #expect(try await !UpdateHandoff.recover(at: staged.installed) { _ in true })
      #expect(try InstallFixture.build(at: staged.installed) == "11")
    }
  }

  @Test("recovery refuses an unverified backup")
  func refusesDifferentCode() async throws {
    try await InstallFixture.withInstall { staged in
      let transaction = try UpdateTransaction.begin(staged)
      try transaction.exchange()
      await #expect(throws: UpdateFailure.restore) {
        try await UpdateHandoff.recover(at: staged.installed) { $0 == staged.installed }
      }
      #expect(try InstallFixture.build(at: staged.installed) == "11")
      #expect(try InstallFixture.build(at: transaction.backup) == "10")
    }
  }

}

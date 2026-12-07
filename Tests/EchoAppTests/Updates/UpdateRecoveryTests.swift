import Foundation
import Testing

@testable import EchoApp

struct UpdateRecoveryTests {
  @Test("a crash before the swap leaves the installed version in place")
  func interruptedBeforeSwap() async throws {
    try await InstallFixture.withInstall { staged in
      _ = try UpdateTransaction.begin(staged)
      #expect(try await !UpdateRecovery.recover(at: staged.installed) { _ in true })
      #expect(try InstallFixture.build(at: staged.installed) == "10")
      #expect(!FileManager.default.fileExists(atPath: UpdateFiles.pending(for: staged.installed).path))
    }
  }

  @Test("a fresh launch restores an interrupted swap exactly once")
  func interruptedAfterSwap() async throws {
    try await InstallFixture.withInstall { staged in
      let transaction = try UpdateTransaction.begin(staged)
      try transaction.exchange()
      #expect(try await UpdateRecovery.recover(at: staged.installed) { _ in true })
      #expect(try InstallFixture.build(at: staged.installed) == "10")
      #expect(try await !UpdateRecovery.recover(at: staged.installed) { _ in true })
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
        try await UpdateRecovery.recover(at: staged.installed) { _ in false }
      }
      #expect(try await !UpdateRecovery.recover(at: staged.installed) { $0 == staged.installed })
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
      #expect(try await !UpdateRecovery.recover(at: staged.installed) { _ in true })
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
        try await UpdateRecovery.recover(at: staged.installed) { _ in false }
      }
      #expect(try await !UpdateRecovery.recover(at: staged.installed) { _ in true })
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
        try await UpdateRecovery.recover(at: staged.installed) { _ in true }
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
      #expect(try await !UpdateRecovery.recover(at: staged.installed) { _ in true })
      #expect(try InstallFixture.build(at: staged.installed) == "11")
    }
  }

  @Test("recovery refuses an unverified backup")
  func refusesDifferentCode() async throws {
    try await InstallFixture.withInstall { staged in
      let transaction = try UpdateTransaction.begin(staged)
      try transaction.exchange()
      await #expect(throws: UpdateFailure.restore) {
        try await UpdateRecovery.recover(at: staged.installed) { $0 == staged.installed }
      }
      #expect(try InstallFixture.build(at: staged.installed) == "11")
      #expect(try InstallFixture.build(at: transaction.backup) == "10")
    }
  }
}

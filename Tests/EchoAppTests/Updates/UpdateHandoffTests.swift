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
      #expect(pendingGone(staged))
      try await install(staged) { _ in }
      let updated = try InstallFixture.build(at: staged.installed)
      #expect(updated == "11")
    }
  }

  @Test("an update that finds Echo's folder held by another install keeps its copy to try again")
  func folderBusy() async throws {
    try await InstallFixture.withInstall { staged in
      let lock = try FolderLock(for: staged.installed)
      await #expect(throws: UpdateFailure.busy) {
        try await install(staged) { _ in
          Issue.record("Unexpected launch")
        }
      }
      #expect(FileManager.default.fileExists(atPath: staged.candidate.path))
      lock.release()
      try await install(staged) { _ in }
      #expect(try InstallFixture.build(at: staged.installed) == "11")
    }
  }

  @Test("a copy that fails its last check before the swap is never swapped in")
  func checkedAgainBeforeSwap() async throws {
    try await InstallFixture.withInstall { staged in
      await #expect(throws: UpdateFailure.invalid) {
        let verify: (URL) async throws(UpdateFailure) -> Void = { url throws(UpdateFailure) in
          #expect(url == staged.candidate)
          throw .invalid
        }
        try await install(staged, verify: verify) { _ in
          Issue.record("Unexpected launch")
        }
      }
      let installed = try InstallFixture.build(at: staged.installed)
      #expect(installed == "10")
      #expect(pendingGone(staged))
      #expect(!FileManager.default.fileExists(atPath: staged.folder.path))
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
}

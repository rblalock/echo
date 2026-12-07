import Foundation
import Testing

@testable import EchoApp

struct UpdateTransactionTests {
  @Test("a journal write failure leaves the installation intact and reports a disk error")
  func cannotWriteJournal() async throws {
    try await InstallFixture.withInstall { staged in
      try FileManager.default.createDirectory(
        at: staged.folder.appending(path: "transaction.json"),
        withIntermediateDirectories: false
      )
      #expect(throws: UpdateFailure.save) { try UpdateTransaction.begin(staged) }
      #expect(try InstallFixture.build(at: staged.installed) == "10")
    }
  }

  @Test("taking an install back before the swap leaves the staged copy as it was, with no journal")
  func withdrawToStaged() async throws {
    try await InstallFixture.withInstall { staged in
      let transaction = try UpdateTransaction.begin(staged)
      try transaction.withdraw(to: staged)
      #expect(!FileManager.default.fileExists(atPath: UpdateFiles.pending(for: staged.installed).path))
      #expect(!FileManager.default.fileExists(atPath: staged.folder.appending(path: UpdateFiles.journal).path))
      let kept = try InstallFixture.build(at: staged.candidate)
      #expect(kept == "11")
    }
  }

  @Test("an install never begins over another's pending folder")
  func pendingLeftBehind() async throws {
    try await InstallFixture.withInstall { staged in
      try FileManager.default.createDirectory(
        at: UpdateFiles.pending(for: staged.installed),
        withIntermediateDirectories: false
      )
      #expect(throws: UpdateFailure.restore) { try UpdateTransaction.begin(staged) }
    }
  }
}

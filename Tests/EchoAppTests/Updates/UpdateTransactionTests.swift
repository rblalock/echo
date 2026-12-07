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

  @Test("an install never begins over another's pending folder")
  func pendingLeftBehind() async throws {
    try await InstallFixture.withInstall { staged in
      try FileManager.default.createDirectory(
        at: UpdateFiles.pending(for: staged.installed),
        withIntermediateDirectories: false
      )
      #expect(throws: UpdateFailure.unfinished) { try UpdateTransaction.begin(staged) }
    }
  }
}

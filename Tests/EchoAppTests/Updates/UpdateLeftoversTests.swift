import Foundation
import Testing

@testable import EchoApp

struct UpdateLeftoversTests {
  private let now = Date(timeIntervalSinceReferenceDate: 1_000_000)

  private func entry(_ prefix: String, own: Bool = true, age: Duration = .zero) -> UpdateLeftovers.Entry {
    let modified = now.addingTimeInterval(-TimeInterval(age.components.seconds))
    return UpdateLeftovers.Entry(name: prefix + UUID().uuidString, isOwnFolder: own, modified: modified)
  }

  @Test("only this account's finished installs, staged copies a day old and set-aside copies a month old go")
  func leftovers() {
    let day = UpdateLeftovers.stagedFor
    let month = UpdateLeftovers.setAsideFor
    #expect(UpdateLeftovers.isLeftover(entry(UpdateFiles.retiredPrefix), now: now))
    #expect(!UpdateLeftovers.isLeftover(entry(UpdateFiles.retiredPrefix, own: false), now: now))
    #expect(!UpdateLeftovers.isLeftover(entry(UpdateFiles.stagingPrefix, age: day - .seconds(1)), now: now))
    #expect(UpdateLeftovers.isLeftover(entry(UpdateFiles.stagingPrefix, age: day), now: now))
    #expect(!UpdateLeftovers.isLeftover(entry(UpdateFiles.setAsidePrefix, age: month - .seconds(1)), now: now))
    #expect(UpdateLeftovers.isLeftover(entry(UpdateFiles.setAsidePrefix, age: month), now: now))
    #expect(!UpdateLeftovers.isLeftover(entry(".Echo.app.pending-update", age: month), now: now))
  }

  @Test("leftovers stay while an install holds the folder's lock, and go once it lets go")
  func sweepLeavesALockedFolder() async throws {
    try await InstallFixture.withInstall { staged in
      let retired = UpdateFiles.retired(beside: staged.installed)
      try FileManager.default.createDirectory(at: retired, withIntermediateDirectories: false)
      let lock = try FolderLock(for: staged.installed)
      await UpdateLeftovers.sweep(beside: staged.installed)
      #expect(FileManager.default.fileExists(atPath: retired.path))
      lock.release()
      await UpdateLeftovers.sweep(beside: staged.installed)
      #expect(!FileManager.default.fileExists(atPath: retired.path))
    }
  }

  @Test("a disk image's folder no copy of Echo holds is removed, and one still held is left alone")
  func sweepImages() async throws {
    let temporary = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: temporary) }
    let held = UpdateFiles.image(in: temporary)
    let left = UpdateFiles.image(in: temporary)
    for folder in [held, left] {
      try FileManager.default.createDirectory(
        at: folder.appending(path: UpdateFiles.mountPoint),
        withIntermediateDirectories: true
      )
    }
    let lock = try FolderLock(on: held)
    defer { lock.release() }
    await UpdateLeftovers.sweepImages(in: temporary)
    #expect(FileManager.default.fileExists(atPath: held.path))
    #expect(!FileManager.default.fileExists(atPath: left.path))
  }
}

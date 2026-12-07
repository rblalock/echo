import Foundation
import Testing

@testable import EchoApp

struct UpdateLeftoversTests {
  private let now = Date(timeIntervalSinceReferenceDate: 1_000_000)

  private func entry(_ prefix: String, own: Bool = true, age: TimeInterval = 0) -> UpdateLeftovers.Entry {
    UpdateLeftovers.Entry(name: prefix + UUID().uuidString, isOwnFolder: own, modified: now.addingTimeInterval(-age))
  }

  @Test("only this account's finished installs, staged copies a day old and set-aside copies a month old go")
  func leftovers() {
    let day = UpdateLeftovers.stagedFor
    let month = UpdateLeftovers.setAsideFor
    #expect(UpdateLeftovers.isLeftover(entry(UpdateFiles.retiredPrefix), now: now))
    #expect(!UpdateLeftovers.isLeftover(entry(UpdateFiles.retiredPrefix, own: false), now: now))
    #expect(!UpdateLeftovers.isLeftover(entry(UpdateFiles.stagingPrefix, age: day - 1), now: now))
    #expect(UpdateLeftovers.isLeftover(entry(UpdateFiles.stagingPrefix, age: day), now: now))
    #expect(!UpdateLeftovers.isLeftover(entry(UpdateFiles.setAsidePrefix, age: month - 1), now: now))
    #expect(UpdateLeftovers.isLeftover(entry(UpdateFiles.setAsidePrefix, age: month), now: now))
    #expect(!UpdateLeftovers.isLeftover(entry(".Echo.app.pending-update", age: month), now: now))
  }
}

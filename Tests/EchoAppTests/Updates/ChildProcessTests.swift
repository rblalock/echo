import EchoTestSupport
import Foundation
import Testing

@testable import EchoApp

struct ChildProcessTests {
  @Test("cancelling an update stops the tool it is waiting for", .timeLimit(.minutes(1)))
  func cancelStops() async {
    let running = Task {
      try await ChildProcess.run("/bin/sleep", ["600"], failing: .invalid, pause: ManualClock.never)
    }
    running.cancel()
    await #expect(throws: UpdateFailure.invalid) { try await running.value }
  }

  @Test("a tool that runs past its limit is stopped", .timeLimit(.minutes(1)))
  func limitStops() async {
    await #expect(throws: UpdateFailure.eject) {
      try await ChildProcess.run("/bin/sleep", ["600"], failing: .eject, pause: { _ in })
    }
  }

  @Test("cleanup that must finish runs to its end in a cancelled update", .timeLimit(.minutes(1)))
  func cleanupFinishes() async throws {
    // The tool waits for a line through a pipe, which the test writes only once the update is cancelled.
    let pipe = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    #expect(mkfifo(pipe.path, 0o600) == 0)
    defer { try? FileManager.default.removeItem(at: pipe) }
    let running = Task {
      try await ChildProcess.run(
        "/bin/sh",
        ["-c", "read line < \"$0\"", pipe.path],
        failing: .invalid,
        stopsWhenCancelled: false,
        pause: ManualClock.never
      )
    }
    running.cancel()
    // Opened both ways, the pipe never waits for its reader, and holds the line until the tool reads it.
    let writer = FileHandle(fileDescriptor: open(pipe.path, O_RDWR), closeOnDealloc: true)
    try writer.write(contentsOf: Data("go\n".utf8))
    try await running.value
    try writer.close()
  }

  @Test("a tool that can't start fails at once rather than waiting")
  func cantStart() async {
    await #expect(throws: UpdateFailure.save) {
      try await ChildProcess.run("/nonexistent/tool", [], failing: .save, pause: ManualClock.never)
    }
  }
}

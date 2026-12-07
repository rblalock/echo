import Foundation
import Testing

@testable import EchoApp

struct FolderWatchTests {
  @Test("a file written into the folder as the new copy writes ready is heard", .timeLimit(.minutes(1)))
  func hearsAWrite() async throws {
    let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
    defer { try? FileManager.default.removeItem(at: folder) }
    let (changes, changed) = AsyncStream<Void>.makeStream(bufferingPolicy: .bufferingNewest(1))
    let watch = try #require(FolderWatch(folder) { changed.yield() })
    defer { watch.stop() }
    try Data("ready".utf8)
      .write(to: folder.appending(path: UpdateFiles.ready), options: .atomic)
    var heard = changes.makeAsyncIterator()
    #expect(await heard.next() != nil)
  }
}

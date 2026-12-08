import AppKit
import EchoTestSupport
import EchoViewer
import EchoWire
import Synchronization
import Testing

@testable import EchoApp

struct PromisedFilesTests {
  @Test("a drop whose second place is taken says one of two was placed, and the drop hears why the other wasn't")
  func secondPlaceTaken() async throws {
    let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
    defer { try? FileManager.default.removeItem(at: folder) }
    let (arrived, destination) = (folder.appending(path: "in"), folder.appending(path: "Destination"))
    for place in [arrived, destination] {
      try FileManager.default.createDirectory(at: place, withIntermediateDirectories: true)
    }
    for name in ["a.txt", "b.txt"] {
      #expect(FileManager.default.createFile(atPath: arrived.appending(path: name).path, contents: Data(name.utf8)))
    }
    #expect(FileManager.default.createFile(atPath: destination.appending(path: "b.txt").path, contents: nil))
    let items = [try #require(DragItem(.file, named: "a.txt")), try #require(DragItem(.file, named: "b.txt"))]
    let started = Mutex<DragDelivery?>(nil)
    let promised = PromisedFiles(try #require(DragOffered(id: 1, items: items))) { delivery in
      started.withLock { $0 = delivery }
    }
    let answers = Recorder<Int?>()
    for (provider, name) in zip(promised.makeProviders(), ["a.txt", "b.txt"]) {
      promised.filePromiseProvider(provider, writePromiseTo: destination.appending(path: name)) { error in
        answers.record(error.map { ($0 as NSError).code })
      }
    }
    let delivery = try #require(started.withLock { $0 })
    let placement = await delivery.deliver(["a.txt", "b.txt"].map { arrived.appending(path: $0) })
    let named = FileManager.default.displayName(atPath: destination.path(percentEncoded: false))
    #expect(placement == DragPlacement(folder: named, first: "a.txt", placed: 1, asked: 2))
    #expect(answers.all == [nil, CocoaError.fileWriteFileExists.rawValue])
  }
}

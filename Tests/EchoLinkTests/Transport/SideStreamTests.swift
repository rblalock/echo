import CryptoKit
import EchoLink
import EchoTestSupport
import EchoWire
import Foundation
import Testing

struct SideStreamTests {
  private let viewerKey = KeyHash(bytes: Data(SHA256.hash(data: Data("viewer".utf8))))
  private let hostKey = KeyHash(bytes: Data(SHA256.hash(data: Data("host".utf8))))

  private static func offer() throws -> FileMessage {
    .offer(try #require(FileOffer(purpose: .dropped, x: 10, y: 20, items: 1, bytes: 5, name: "notes.txt")))
  }

  @Test("a file stream the viewer opens reaches the session on the shared Mac, and messages cross both ways")
  func reachesSession() async throws {
    let (viewer, host, close) = Link.memoryPair(viewer: viewerKey, host: hostKey)
    var arriving = host.fileStreams()
      .makeAsyncIterator()
    let sending = try await viewer.openFileStream()
    try await sending.send(try Self.offer())
    let receiving = try #require(await arriving.next())
    #expect(try await receiving.next() == (try Self.offer()))
    try await receiving.send(.accept)
    #expect(try await sending.next() == .accept)
    close()
  }

  @Test("each Mac reads the other's end once it finished, and nothing is sent after its own")
  func directionsEnd() async throws {
    let (sending, receiving, _) = SideStream<FileMessage>.memoryPair()
    try await sending.send(.done)
    try await sending.finish()
    try await sending.finish()
    #expect(try await receiving.next() == .done)
    #expect(try await receiving.next() == nil)
    await #expect(throws: LinkError.closed) {
      try await sending.send(.done)
    }
    try await receiving.send(.landed(FileLanding(outcome: .saved, name: "notes.txt")))
    await receiving.end()
    #expect(try await sending.next() == .landed(FileLanding(outcome: .saved, name: "notes.txt")))
    #expect(try await sending.next() == nil)
  }

  @Test("a file stream no session takes is ended at once: before the session runs, and after it stopped")
  func untaken() async throws {
    let (viewer, host, close) = Link.memoryPair(viewer: viewerKey, host: hostKey)
    let early = try await viewer.openFileStream()
    #expect(try await early.next() == nil)
    let taking = Task {
      for await stream in host.fileStreams() {
        await stream.end()
      }
    }
    taking.cancel()
    await taking.value
    let late = try await viewer.openFileStream()
    #expect(try await late.next() == nil)
    close()
  }

  @Test("a connection that drops fails a transfer under way on both Macs, and no new one opens")
  func dropped() async throws {
    let (viewer, host, close) = Link.memoryPair(viewer: viewerKey, host: hostKey)
    var arriving = host.fileStreams()
      .makeAsyncIterator()
    let sending = try await viewer.openFileStream()
    let receiving = try #require(await arriving.next())
    close()
    await #expect(throws: LinkError.closed) {
      try await receiving.next()
    }
    await #expect(throws: LinkError.closed) {
      try await sending.send(try Self.offer())
    }
    await #expect(throws: LinkError.closed) {
      try await viewer.openFileStream()
    }
  }
}

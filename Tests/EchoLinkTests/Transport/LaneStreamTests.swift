import EchoLink
import EchoTestSupport
import EchoWire
import Foundation
import Testing

struct LaneStreamTests {
  @Test("a message longer than the limit asked for is refused, as before two Macs are paired")
  func limit() async throws {
    let (viewer, host, _) = LaneStream<ControlMessage>.memoryPair()
    try await viewer.send(.hello(Hello(name: String(repeating: "a", count: 200))))
    await #expect(throws: LinkError.garbled) {
      try await host.receive(longest: 64)
    }
  }

  @Test("a closed lane ends a waiting receive instead of hanging")
  func closed() async {
    let (_, host, close) = LaneStream<InputMessage>.memoryPair()
    let result = await withTaskGroup(of: Result<InputMessage, LinkError>.self) { group in
      group.addTask {
        do throws(LinkError) {
          return .success(try await host.receive())
        } catch {
          return .failure(error)
        }
      }
      close()
      return await group.next()
    }
    #expect(result == .failure(.closed))
  }

  @Test("a receive that is cancelled ends the lane, as it ends a QUIC stream")
  func cancelledReceive() async throws {
    let (viewer, host, _) = LaneStream<ControlMessage>.memoryPair()
    let waiting = Task {
      try await host.receive()
    }
    waiting.cancel()
    _ = try? await waiting.value
    await #expect(throws: LinkError.closed) {
      try await viewer.send(.hello(Hello(name: "Home")))
    }
  }

  @Test(
    "a first message of another version says whether the other Mac's Echo is newer or older",
    arguments: [
      (WireVersion.current + 1, true),
      (WireVersion.current - 1, false),
    ]
  )
  func otherVersion(version: UInt16, newer: Bool) async {
    var bytes = ControlMessage.welcome(Welcome(name: "work", paired: false))
      .encoded()
    bytes[Framing.headerSize + 4] = UInt8(version)
    let welcome = bytes
    let lane = LaneStream<ControlMessage>(
      send: { _ in },
      receive: { _ in (welcome[4], welcome.dropFirst(Framing.headerSize)) }
    )
    await #expect(throws: LinkError.otherVersion(newer: newer)) {
      try await lane.receive()
    }
  }
}

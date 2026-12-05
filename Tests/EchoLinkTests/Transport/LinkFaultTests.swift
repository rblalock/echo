#if DEBUG
  import CryptoKit
  import EchoTestSupport
  import EchoWire
  import Foundation
  import Testing

  @testable import EchoLink

  struct LinkFaultTests {
    private let keys = (
      viewer: KeyHash(bytes: Data(SHA256.hash(data: Data("viewer".utf8)))),
      host: KeyHash(bytes: Data(SHA256.hash(data: Data("host".utf8))))
    )

    @Test("a held link carries nothing either way until it is let go, and a link made during the hold isn't held")
    func holds() async throws {
      let (viewer, host, close) = Link.memoryPair(viewer: keys.viewer, host: keys.host)
      let (later, laterHost, closeLater) = Link.memoryPair(viewer: keys.viewer, host: keys.host)
      let fault = LinkFault()
      let held = viewer.held(by: fault)
      fault.hold()
      let fresh = later.held(by: fault)
      try await host.control.send(.clockProbe(ClockProbe(id: 1, sent: 0)))
      let reading = Task { try await held.control.receive() }
      let sending = Task { try await held.control.send(.clockProbe(ClockProbe(id: 2, sent: 0))) }
      await eventually { fault.parked == 2 }
      try await fresh.control.send(.clockProbe(ClockProbe(id: 3, sent: 0)))
      guard case .clockProbe(let passed) = try await laterHost.control.receive() else {
        Issue.record("the link made during the hold was held")
        return
      }
      fault.release()
      try await sending.value
      guard case .clockProbe(let read) = try await reading.value,
        case .clockProbe(let sent) = try await host.control.receive()
      else {
        Issue.record("nothing came through once let go")
        return
      }
      #expect(passed.id == 3)
      #expect(read.id == 1)
      #expect(sent.id == 2)
      close()
      closeLater()
    }

    @Test("a session that gives up on a held link stops waiting, as one on a stalled connection does")
    func givesUp() async {
      let (viewer, _, close) = Link.memoryPair(viewer: keys.viewer, host: keys.host)
      let fault = LinkFault()
      let held = viewer.held(by: fault)
      fault.hold()
      let sending = Task { try await held.control.send(.clockProbe(ClockProbe(id: 1, sent: 0))) }
      await eventually { fault.parked == 1 }
      sending.cancel()
      await #expect(throws: LinkError.closed) {
        try await sending.value
      }
      #expect(fault.parked == 0)
      close()
    }
  }
#endif

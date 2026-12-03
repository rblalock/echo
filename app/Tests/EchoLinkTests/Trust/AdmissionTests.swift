import CryptoKit
import EchoTestSupport
import EchoWire
import Foundation
import Synchronization
import Testing

@testable import EchoLink

struct AdmissionTests {
  private let viewerKey = KeyHash(bytes: Data(SHA256.hash(data: Data("viewer".utf8))))
  private let hostKey = KeyHash(bytes: Data(SHA256.hash(data: Data("host".utf8))))

  @Test("paired Macs get in without pairing, each learning the other's name")
  func paired() async throws {
    let (viewer, host, _) = Link.memoryPair(viewer: viewerKey, host: hostKey)
    async let viewerName = Admission.admit(
      host,
      as: "isswork",
      paired: true,
      approval: .allowing,
      pause: ManualClock.never
    )
    let hostName = try await Admission.enter(
      viewer,
      calling: "isswork",
      as: "issBook",
      knowsMac: true,
      pause: ManualClock.never
    ) { _ in true }
    #expect(hostName == "isswork")
    #expect(try await viewerName == "issBook")
  }

  @Test("a Mac that says it is paired with a viewer that doesn't know it isn't trusted without a code")
  func forgotten() async {
    let (viewer, host, _) = Link.memoryPair(viewer: viewerKey, host: hostKey)
    async let viewerName = try? Admission.admit(
      host,
      as: "isswork",
      paired: true,
      approval: .allowing,
      pause: ManualClock.never
    )
    await #expect(throws: LinkError.forgotten("isswork")) {
      try await Admission.enter(viewer, calling: "isswork", as: "issBook", knowsMac: false, pause: ManualClock.never) {
        _ in true
      }
    }
    _ = await viewerName
  }

  @Test("pairing shows both Macs the same code, and lets the viewer in once both people say yes")
  func allowed() async throws {
    let (viewer, host, _) = Link.memoryPair(viewer: viewerKey, host: hostKey)
    let shown = Mutex<PairingCode?>(nil)
    let asked = Mutex<PairingRequest?>(nil)
    let saved = Mutex<String?>(nil)
    let approval = Approval(
      begin: { true },
      ask: { request in
        asked.withLock { $0 = request }
        return true
      },
      remember: { name in saved.withLock { $0 = name } }
    )
    async let viewerName = Admission.admit(
      host,
      as: "isswork",
      paired: false,
      approval: approval,
      pause: ManualClock.never
    )
    _ = try await Admission.enter(viewer, calling: "isswork", as: "issBook", knowsMac: false, pause: ManualClock.never)
    { code in
      shown.withLock { $0 = code }
      return true
    }
    #expect(try await viewerName == "issBook")
    #expect(asked.withLock { $0?.code } == shown.withLock { $0 })
    #expect(saved.withLock { $0 } == "issBook")
  }

  @Test("a declined pairing refuses the viewer on both Macs, and nothing is saved")
  func declined() async {
    let (viewer, host, _) = Link.memoryPair(viewer: viewerKey, host: hostKey)
    let saved = Mutex(false)
    let approval = Approval(begin: { true }, ask: { _ in false }, remember: { _ in saved.withLock { $0 = true } })
    async let hostSide: Void = {
      await #expect(throws: LinkError.declined("issBook")) {
        try await Admission.admit(host, as: "isswork", paired: false, approval: approval, pause: ManualClock.never)
      }
    }()
    await #expect(throws: LinkError.declined("isswork")) {
      try await Admission.enter(viewer, calling: "isswork", as: "issBook", knowsMac: false, pause: ManualClock.never) {
        _ in true
      }
    }
    await hostSide
    #expect(!saved.withLock { $0 })
  }

  @Test("the viewer isn't let in when the person there allows a code the person here said doesn't match")
  func viewerSaysNo() async {
    let (viewer, host, close) = Link.memoryPair(viewer: viewerKey, host: hostKey)
    async let hostSide = try? Admission.admit(
      host,
      as: "isswork",
      paired: false,
      approval: .allowing,
      pause: ManualClock.never
    )
    await #expect(throws: LinkError.declined("isswork")) {
      try await Admission.enter(viewer, calling: "isswork", as: "issBook", knowsMac: false, pause: ManualClock.never) {
        _ in false
      }
    }
    close()
    _ = await hostSide
  }

  @Test("a Mac refused another exchange is told so before it learns this Mac's value")
  func noExchange() async {
    let (viewer, host, _) = Link.memoryPair(viewer: viewerKey, host: hostKey)
    let approval = Approval(begin: { false }, ask: { _ in true }, remember: { _ in })
    async let hostSide = try? Admission.admit(
      host,
      as: "isswork",
      paired: false,
      approval: approval,
      pause: ManualClock.never
    )
    await #expect(throws: LinkError.declined("isswork")) {
      try await Admission.enter(viewer, calling: "isswork", as: "issBook", knowsMac: false, pause: ManualClock.never) {
        _ in true
      }
    }
    #expect(await hostSide == nil)
  }

  @Test("an allowed viewer that can't be saved is told no, so neither Mac remembers the other")
  func unsaved() async {
    let (viewer, host, _) = Link.memoryPair(viewer: viewerKey, host: hostKey)
    let approval = Approval(
      begin: { true },
      ask: { _ in true },
      remember: { _ async throws(LinkError) in throw .pairedMacsUnsaved }
    )
    async let hostSide: Void = {
      await #expect(throws: LinkError.pairedMacsUnsaved) {
        try await Admission.admit(host, as: "isswork", paired: false, approval: approval, pause: ManualClock.never)
      }
    }()
    await #expect(throws: LinkError.declined("isswork")) {
      try await Admission.enter(viewer, calling: "isswork", as: "issBook", knowsMac: false, pause: ManualClock.never) {
        _ in true
      }
    }
    await hostSide
  }

  @Test("a viewer that reveals another value than it committed to is refused")
  func changedValue() async throws {
    let (viewer, host, _) = Link.memoryPair(viewer: viewerKey, host: hostKey)
    async let hostSide: Void = {
      await #expect(throws: LinkError.garbled) {
        try await Admission.admit(host, as: "isswork", paired: false, approval: .allowing, pause: ManualClock.never)
      }
    }()
    try await viewer.control.send(.hello(Hello(name: "issBook")))
    _ = try await viewer.control.receive()
    try await viewer.control.send(.pairCommit(PairCommit(commitment: PairingCode.commitment(to: .random()))))
    _ = try await viewer.control.receive()
    try await viewer.control.send(.pairReveal(PairReveal(value: .random())))
    await hostSide
  }

  @Test("the person's request ends when the viewer leaves before they decide")
  func viewerLeaves() async {
    let (viewer, host, close) = Link.memoryPair(viewer: viewerKey, host: hostKey)
    let approval = Approval(begin: { true }, ask: { _ in await Self.untilCancelled() }, remember: { _ in })
    async let hostSide: Void = {
      await #expect(throws: LinkError.closed) {
        try await Admission.admit(host, as: "isswork", paired: false, approval: approval, pause: ManualClock.never)
      }
    }()
    await #expect(throws: LinkError.closed) {
      try await Admission.enter(viewer, calling: "isswork", as: "issBook", knowsMac: false, pause: ManualClock.never) {
        _ in
        close()
        return true
      }
    }
    await hostSide
  }

  @Test("a viewer of another version is welcomed with this version, so it can say which Mac to update")
  func otherVersion() async {
    var bytes = ControlMessage.hello(Hello(name: "issBook"))
      .encoded()
    bytes[Framing.headerSize + 4] = UInt8(WireVersion.current + 1)
    let hello = bytes
    let received = Mutex<[ControlMessage]>([])
    let control = LaneStream<ControlMessage>(
      send: { message in
        let decoded = try? ControlMessage.decode(kind: message[4], body: message.dropFirst(Framing.headerSize))
        received.withLock { $0.append(contentsOf: decoded.map { [$0] } ?? []) }
      },
      receive: { _ in (hello[4], hello.dropFirst(Framing.headerSize)) }
    )
    let other = Link.memoryPair(viewer: viewerKey, host: hostKey).host
    let host = Link(
      local: hostKey,
      peer: viewerKey,
      control: control,
      input: other.input,
      video: other.video,
      ending: Ending()
    )
    await #expect(throws: LinkError.otherVersion) {
      try await Admission.admit(host, as: "isswork", paired: true, approval: .allowing, pause: ManualClock.never)
    }
    #expect(received.withLock { $0 } == [.welcome(Welcome(name: "isswork", paired: false))])
  }

  private static func untilCancelled() async -> Bool {
    let (never, _) = AsyncStream<Void>.makeStream()
    for await _ in never {}
    return false
  }

  @Test("a Mac that connects and says nothing is turned away once the answer's limit passes, by the clock it is given")
  func quietTurnedAway() async {
    let (_, host, close) = Link.memoryPair(viewer: viewerKey, host: hostKey)
    let clock = ManualClock()
    async let admitted = Result { () async throws(LinkError) -> String in
      try await Admission.admit(
        host,
        as: "isswork",
        paired: false,
        approval: .allowing,
        pause: { try await clock.sleep(for: $0) }
      )
    }
    await eventually { clock.sleeping > 0 }
    clock.advance(by: Admission.answerLimit)
    let outcome = await admitted
    #expect(throws: LinkError.closed) { try outcome.get() }
    close()
  }

  @Test("a Mac that gives no name, or only spaces, is called A Mac, as nothing would show")
  func unnamed() {
    #expect(Admission.named("") == Admission.unnamed)
    #expect(Admission.named("   ") == Admission.unnamed)
    #expect(Admission.named("isswork") == "isswork")
  }
}

extension Approval {
  fileprivate static let allowing = Approval(begin: { true }, ask: { _ in true }, remember: { _ in })
}

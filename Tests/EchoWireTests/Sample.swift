import EchoWire
import Foundation
import Testing

/// One message and the fixture file it must be, for any lane.
struct Sample: Sendable, CustomTestStringConvertible {
  static let all: [Sample] = [
    Sample("control-hello") { ControlMessage.hello(Hello(name: "Studio’s MacBook")) },
    Sample("control-welcome") { ControlMessage.welcome(Welcome(name: "Studio’s iMac", paired: true)) },
    Sample("control-pair-commit") { ControlMessage.pairCommit(PairCommit(commitment: bytes(0))) },
    Sample("control-pair-value") { ControlMessage.pairValue(PairValue(value: bytes(32))) },
    Sample("control-pair-reveal") { ControlMessage.pairReveal(PairReveal(value: bytes(64))) },
    Sample("control-pair-result") { ControlMessage.pairResult(PairResult(allowed: true)) },
    Sample("control-displays") {
      ControlMessage.displays(
        Displays(firstOf: [
          DisplayInfo(
            id: 1,
            name: "Built-in Retina Display",
            pixelWidth: 3456,
            pixelHeight: 2234,
            pointWidth: 1728,
            pointHeight: 1117
          ),
          DisplayInfo(
            id: 2,
            name: "Studio Display",
            pixelWidth: 5120,
            pixelHeight: 2880,
            pointWidth: 2560,
            pointHeight: 1440
          ),
        ])
      )
    },
    Sample("control-viewport") { ControlMessage.viewport(Viewport(display: 1, width: 3024, height: 1964)) },
    Sample("control-stream-started") {
      ControlMessage.streamStarted(StreamStarted(generation: 7, display: 1, width: 3024, height: 1964))
    },
    Sample("control-key-frame-request") { ControlMessage.keyFrameRequest(KeyFrameRequest(generation: 7)) },
    Sample("control-notice") { ControlMessage.notice(.locked) },
    Sample("control-files-offered") {
      ControlMessage.filesOffered(
        try #require(FilesOffered(id: 7, purpose: .pastedFiles, items: 3, bytes: 5_000_000_123, name: "report.pdf"))
      )
    },
    Sample("control-drag-offered") {
      let file = try #require(DragItem(.file, named: "report.pdf"))
      let folder = try #require(DragItem(.folder, named: "Photos"))
      return ControlMessage.dragOffered(try #require(DragOffered(id: 8, items: [file, folder])))
    },
    Sample("control-clock-probe") { ControlMessage.clockProbe(ClockProbe(id: 9, sent: 1_000_000_123)) },
    Sample("control-clock-reply") {
      ControlMessage.clockReply(ClockReply(id: 9, sent: 1_000_000_123, received: 2_000_000_456, replied: 2_000_000_789))
    },
    Sample("video-frame") {
      try #require(
        Frame(
          id: 42,
          generation: 7,
          flags: .keyFrame,
          qp: 22,
          capturedAt: 5_000_000_000,
          encodedAt: 5_015_500_000,
          parameterSets: [Data([1, 2, 3]), Data([4, 5])],
          units: Data([0, 0, 0, 2, 0x26, 0x01])
        )
      )
    },
    Sample("input-frame-ack") {
      InputMessage.frameAck(FrameAck(id: 42, received: 6_000_000_000))
    },
    Sample("input-key") {
      InputMessage.key(try #require(Key(code: 0x31, down: true, modifiers: [.command, .shift])))
        .stamped(7_000_000_001)
    },
    Sample("input-pointer") {
      InputMessage.pointer(try #require(Pointer(x: 32768, y: 16384, buttons: .left)))
        .stamped(7_000_000_002)
    },
    Sample("input-click") {
      InputMessage.click(try #require(Click(button: 1, down: true, count: 2, x: 100, y: 65535)))
        .stamped(7_000_000_003)
    },
    Sample("input-scroll") {
      InputMessage.scroll(Scroll(dx: -250, dy: 1200, lines: false, phase: .changed, momentum: .none))
        .stamped(7_000_000_004)
    },
    Sample("input-let-go") { InputMessage.letGo(LetGo()) },
    Sample("input-dragged-out") { InputMessage.draggedOut(DraggedOut()) },
    Sample("control-clipboard") { ControlMessage.clipboard(try #require(ClipboardText("hi é\n"))) },
    Sample("input-clipboard") { InputMessage.clipboard(try #require(ClipboardText("hi é\n"))) },
    Sample("file-offer") {
      FileMessage.offer(
        try #require(
          FileOffer(purpose: .dropped, x: 32768, y: 16384, items: 3, bytes: 5_000_000_123, name: "report.pdf")
        )
      )
    },
    Sample("file-offer-dragged") {
      FileMessage.offer(try #require(FileOffer(purpose: .dragged, items: 2, bytes: 4096, name: "report.pdf")))
    },
    Sample("file-accept") { FileMessage.accept },
    Sample("file-refuse") { FileMessage.refuse(.noRoom) },
    Sample("file-entry-file") {
      FileMessage.entry(
        try #require(FileEntry(path: try path("project", "run.sh"), changed: changed, item: .file(size: 5, runs: true)))
      )
    },
    Sample("file-entry-folder") {
      FileMessage.entry(try #require(FileEntry(path: try path("project"), changed: changed, item: .folder)))
    },
    Sample("file-entry-link") {
      FileMessage.entry(
        try #require(
          FileEntry(
            path: try path("project", "docs", "latest"),
            changed: changed,
            item: .link(up: 1, path: try path("run.sh"))
          )
        )
      )
    },
    Sample("file-data") { FileMessage.data(try #require(FileData(Data("hello".utf8)))) },
    Sample("file-fetch") { FileMessage.fetch(try #require(FileFetch(id: 7))) },
    Sample("file-done") { FileMessage.done },
    Sample("file-landed") { FileMessage.landed(FileLanding(outcome: .opened, name: "report 2.pdf")) },
    Sample("file-failed") { FileMessage.failed(.cancelled) },
    Sample("file-credit") { FileMessage.credit(try #require(FileCredit(bytes: 65536))) },
    Sample("file-packed") {
      FileMessage.packed(try #require(FilePacked(Data("bvx-".utf8) + Data([5, 0, 0, 0]) + Data("hellobvx$".utf8))))
    },
    Sample("file-block") {
      FileMessage.block(try #require(FileBlock(method: .lzma, unpacked: 1_048_656, packed: 262_144)))
    },
    Sample("file-resume") {
      let offer = try #require(FileOffer(purpose: .pastedFiles, items: 3, bytes: 5_000_000_123, name: "report.pdf"))
      return FileMessage.resume(FileResume(offer: offer))
    },
    Sample("file-held") {
      FileMessage.held(FileHeld(item: 2, offset: 1_048_576, digest: FileDigest(InlineArray { UInt8($0) })))
    },
    Sample("file-from") { FileMessage.from(FileFrom(offset: 1_048_576)) },
  ]

  // 2025-12-04, in seconds since 1970.
  private static let changed: UInt64 = 1_764_806_400

  let name: String
  let lane: Lane
  let encoded: @Sendable () throws -> Data
  let readsBack: @Sendable (UInt8, Data) throws -> Bool

  var testDescription: String {
    name
  }

  private init<Message: LaneMessage>(_ name: String, _ make: @escaping @Sendable () throws -> Message) {
    self.name = name
    lane = Message.lane
    encoded = {
      let message = try make()
      return message.encoded()
    }
    readsBack = { kind, body in try Message.decode(kind: kind, body: body) == make() }
  }

  private static func path(_ parts: String...) throws -> WirePath {
    try #require(WirePath(parts))
  }

  private static func bytes(_ first: UInt8) -> PairingBytes {
    PairingBytes(InlineArray { first + UInt8($0) })
  }
}

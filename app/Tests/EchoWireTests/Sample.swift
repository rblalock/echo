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
    Sample("control-clipboard") { ControlMessage.clipboard(try #require(ClipboardText("hi é\n"))) },
    Sample("input-clipboard") { InputMessage.clipboard(try #require(ClipboardText("hi é\n"))) },
  ]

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

  private static func bytes(_ first: UInt8) -> PairingBytes {
    PairingBytes(InlineArray { first + UInt8($0) })
  }
}

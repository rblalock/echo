import Foundation

extension ControlMessage: LaneMessage {
  /// The control lane.
  public static let lane = Lane.control

  /// Reads a control message from its kind and body.
  ///
  /// - Parameters:
  ///   - kind: The kind from its header.
  ///   - body: The bytes after its header.
  /// - Returns: The message.
  /// - Throws: ``WireError`` when the kind or the body isn't a control message.
  public static func decode(kind: UInt8, body: Data) throws(WireError) -> ControlMessage {
    switch kind {
    case Hello.kind: .hello(try Framing.decode(Hello.self, from: body))
    case Welcome.kind: .welcome(try Framing.decode(Welcome.self, from: body))
    case PairCommit.kind: .pairCommit(try Framing.decode(PairCommit.self, from: body))
    case PairValue.kind: .pairValue(try Framing.decode(PairValue.self, from: body))
    case PairReveal.kind: .pairReveal(try Framing.decode(PairReveal.self, from: body))
    case PairResult.kind: .pairResult(try Framing.decode(PairResult.self, from: body))
    case Displays.kind: .displays(try Framing.decode(Displays.self, from: body))
    case Viewport.kind: .viewport(try Framing.decode(Viewport.self, from: body))
    case StreamStarted.kind: .streamStarted(try Framing.decode(StreamStarted.self, from: body))
    case KeyFrameRequest.kind: .keyFrameRequest(try Framing.decode(KeyFrameRequest.self, from: body))
    case Notice.kind: .notice(try Framing.decode(Notice.self, from: body))
    case ClockProbe.kind: .clockProbe(try Framing.decode(ClockProbe.self, from: body))
    case ClockReply.kind: .clockReply(try Framing.decode(ClockReply.self, from: body))
    case ClipboardText.kind: .clipboard(try Framing.decode(ClipboardText.self, from: body))
    case FilesOffered.kind: .filesOffered(try Framing.decode(FilesOffered.self, from: body))
    case DragOffered.kind: .dragOffered(try Framing.decode(DragOffered.self, from: body))
    default: throw .unknownKind(kind)
    }
  }

  /// The message as it goes on the control lane.
  public func encoded() -> Data {
    switch self {
    case .hello(let message): Framing.encode(message)
    case .welcome(let message): Framing.encode(message)
    case .pairCommit(let message): Framing.encode(message)
    case .pairValue(let message): Framing.encode(message)
    case .pairReveal(let message): Framing.encode(message)
    case .pairResult(let message): Framing.encode(message)
    case .displays(let message): Framing.encode(message)
    case .viewport(let message): Framing.encode(message)
    case .streamStarted(let message): Framing.encode(message)
    case .keyFrameRequest(let message): Framing.encode(message)
    case .notice(let message): Framing.encode(message)
    case .clockProbe(let message): Framing.encode(message)
    case .clockReply(let message): Framing.encode(message)
    case .clipboard(let message): Framing.encode(message)
    case .filesOffered(let message): Framing.encode(message)
    case .dragOffered(let message): Framing.encode(message)
    }
  }

  /// Which Mac may send it.
  public var sender: Sender {
    switch self {
    case .hello, .pairCommit, .pairReveal, .viewport, .keyFrameRequest: .viewer
    case .welcome, .pairValue, .pairResult, .displays, .streamStarted, .notice, .clipboard, .filesOffered, .dragOffered:
      .sharedMac
    case .clockProbe, .clockReply: .either
    }
  }
}

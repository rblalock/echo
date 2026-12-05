/// Every message the control lane carries.
public enum ControlMessage: Sendable, Equatable {
  /// The viewer's first message.
  case hello(Hello)
  /// The shared Mac's answer to it.
  case welcome(Welcome)
  /// The viewer's commitment to its pairing value.
  case pairCommit(PairCommit)
  /// The shared Mac's pairing value.
  case pairValue(PairValue)
  /// The viewer's pairing value.
  case pairReveal(PairReveal)
  /// The person's decision about pairing.
  case pairResult(PairResult)
  /// The shared Mac's displays.
  case displays(Displays)
  /// What the viewer shows.
  case viewport(Viewport)
  /// The picture the shared Mac now sends.
  case streamStarted(StreamStarted)
  /// The viewer asks for a key frame.
  case keyFrameRequest(KeyFrameRequest)
  /// A change on the shared Mac.
  case notice(Notice)
  /// A clock reading.
  case clockProbe(ClockProbe)
  /// The answer to a clock reading.
  case clockReply(ClockReply)
  /// Text copied on the shared Mac, sent when the viewer lets go.
  case clipboard(ClipboardText)
  /// Files or a picture copied on the shared Mac, offered when the viewer lets go.
  case filesOffered(FilesOffered)
  /// The files a drag there carries, offered as the pointer left the picture with its press.
  case dragOffered(DragOffered)
}

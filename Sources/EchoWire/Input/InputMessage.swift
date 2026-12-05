/// Every message the input lane carries.
public enum InputMessage: Sendable, Equatable {
  /// The viewer received a frame.
  case frameAck(FrameAck)
  /// A key went down or up.
  case key(Key)
  /// The pointer moved.
  case pointer(Pointer)
  /// A pointer button went down or up.
  case click(Click)
  /// A scroll.
  case scroll(Scroll)
  /// Everything held goes up.
  case letGo(LetGo)
  /// The pointer left the picture with the primary button held.
  case draggedOut(DraggedOut)
  /// Text copied on the viewer, sent just before the ⌘V that pastes it.
  case clipboard(ClipboardText)
}

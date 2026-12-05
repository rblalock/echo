import EchoLink

/// How a session running gives way to a newer one, and whether the newer one may take its picture. The same viewer
/// coming back on a new link, as it does when a standby takes over from a silent link, takes the running picture, so
/// its first frame comes without a new capture and encoder (1.0–2.1 s from a session's start to its first frame,
/// cold); only with the pointer shown as it was, as that is part of the capture. For anyone else the picture stops:
/// another viewer never sees what the first was shown.
enum HandoverRule {
  /// How the session running is ended for a newcomer.
  ///
  /// - Parameters:
  ///   - current: Whose session runs, and whether its picture shows the pointer.
  ///   - newcomer: The viewer let in now.
  ///   - showingPointer: Whether the newcomer's picture shows the pointer.
  /// - Returns: How it ends.
  static func closing(
    _ current: (key: KeyHash, showingPointer: Bool),
    for newcomer: KeyHash,
    showingPointer: Bool
  ) -> Closing {
    takes(current, for: newcomer, showingPointer: showingPointer) ? .handOver : .goodbye
  }

  /// Whether a session may take a picture left running: the same viewer's, with the pointer shown as it would be.
  ///
  /// - Parameters:
  ///   - left: Whose picture it is, and whether it shows the pointer.
  ///   - key: The session's viewer.
  ///   - showingPointer: Whether its picture shows the pointer.
  /// - Returns: Whether it may.
  static func takes(_ left: (key: KeyHash, showingPointer: Bool), for key: KeyHash, showingPointer: Bool) -> Bool {
    left.key == key && left.showingPointer == showingPointer
  }
}

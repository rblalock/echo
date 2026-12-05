/// The viewer's first message of a stream that takes up a transfer the link cut, in place of an offer or a fetch: the
/// offer the transfer began with, which must be exactly the one the other Mac holds. It names no file. Its purpose
/// says which way the transfer goes: a drop from the viewer, or copied files or a picture from the shared Mac; never a
/// drag out of the picture, which neither Mac holds, so one naming it isn't read.
public struct FileResume: WireMessage {
  static let kind: UInt8 = 13

  /// The offer the transfer began with.
  public let offer: FileOffer

  /// Creates a resume.
  ///
  /// - Parameter offer: The offer the transfer began with.
  public init(offer: FileOffer) {
    self.offer = offer
  }

  init(from reader: inout ByteReader) throws(WireError) {
    offer = try FileOffer(from: &reader)
    guard offer.purpose != .dragged else {
      throw .unknownValue
    }
  }

  func write(to writer: inout ByteWriter) {
    offer.write(to: &writer)
  }

  /// Whether the shared Mac may refuse it so: a drop it takes up only as it would take the offer, room among it; a copy
  /// it sends only while the viewer may control it, and while it holds it.
  ///
  /// - Parameter refusal: The refusal.
  /// - Returns: Whether it may answer this resume.
  public func allows(_ refusal: FileRefusal) -> Bool {
    switch refusal {
    case .notAllowed, .locked, .gone: true
    case .noRoom: offer.purpose == .dropped
    case .cantUseFolder, .tooManyItems: false
    }
  }

  /// Whether the shared Mac is the receiver, taking up a drop, and so answers it, with where it stands, a refusal, or
  /// the last word of a drop that had ended there; else the viewer is, and the shared Mac answers its `held`.
  public var sharedMacReceives: Bool {
    offer.purpose == .dropped
  }
}

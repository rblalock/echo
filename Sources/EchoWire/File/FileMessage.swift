/// Every message the file lane carries. One stream is one transfer: the sender offers, unasked or answering the
/// viewer's fetch, and the receiver accepts or refuses; then entries and each file's data, as they are or packed in
/// blocks, and done, under the receiver's credit; then the receiver says where it landed. Either Mac may fail it at any
/// time. A stream may instead take up a transfer the link cut: the viewer resumes it, the receiver says where it
/// stands, and the sender says where it goes on from.
public enum FileMessage: Sendable, Equatable {
  /// What is coming, from the sender.
  case offer(FileOffer)
  /// The viewer asks for what the shared Mac offered, in place of an offer.
  case fetch(FileFetch)
  /// The receiver takes the offer; the sender may send ``FileCredit/window`` bytes before any credit.
  case accept
  /// The receiver won't take the offer, the shared Mac won't serve the fetch, or the other Mac won't take up the
  /// transfer resumed.
  case refuse(FileRefusal)
  /// One item, from the sender.
  case entry(FileEntry)
  /// The next bytes of the file before, from the sender.
  case data(FileData)
  /// The next bytes of the block before, from the sender.
  case packed(FilePacked)
  /// A packed block of entries and data, whose bytes follow, from the sender.
  case block(FileBlock)
  /// Everything offered was sent.
  case done
  /// What became of what arrived, from the receiver.
  case landed(FileLanding)
  /// The transfer ended before it landed, from either Mac.
  case failed(FileFailure)
  /// More room for the sender, from the receiver.
  case credit(FileCredit)
  /// The viewer takes up a transfer the link cut, in place of an offer or a fetch.
  case resume(FileResume)
  /// Where the receiver stands in a transfer taken up; the sender may then send ``FileCredit/window`` bytes before any
  /// credit.
  case held(FileHeld)
  /// Where the sender goes on from in a transfer taken up.
  case from(FileFrom)
}

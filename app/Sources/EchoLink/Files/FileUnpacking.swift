import EchoWire
import Foundation

/// One packed block as its slices arrive. The slices are the other Mac's, so they are trusted for nothing: what is
/// kept never passes the packed length the block's header named, and the block counts only once it unpacks, in one
/// call, to exactly its unpacked length, and those bytes are whole entries and data.
///
/// One thing isn't refused: bytes after an LZFSE stream's end, inside the packed length. Apple's decoder reads up to
/// 768 KiB of input in all, its stream and what follows it, a whole second stream among them, and doesn't say so
/// (macOS 27). They never reach the output, stay within the block's packed length, which is under its unpacked one,
/// and cost the sender's own credit; finding them would mean reading LZFSE's own block headers. After an LZMA stream
/// every byte left is refused.
struct FileUnpacking {
  /// The block's header.
  let block: FileBlock
  private var bytes: Data

  /// A block whose header just came.
  ///
  /// - Parameter block: Its header.
  init(_ block: FileBlock) {
    self.block = block
    bytes = Data(capacity: block.packed)
  }

  /// Whether every packed byte has come.
  var isWhole: Bool {
    bytes.count == block.packed
  }

  /// Keeps the next slice.
  ///
  /// - Parameter slice: Its bytes.
  /// - Returns: False when it passes the block's packed length; then nothing of it is kept.
  mutating func take(_ slice: Data) -> Bool {
    guard slice.count <= block.packed - bytes.count else {
      return false
    }
    bytes.append(slice)
    return true
  }

  /// The entries and data the block holds, once it is whole.
  ///
  /// - Returns: The messages, in order; nil when the block isn't whole, doesn't unpack to exactly its length, or its
  ///   bytes aren't whole entries and data.
  func messages() -> [FileMessage]? {
    guard isWhole, let unpacked = FilePacking.unpack(bytes, with: block.method, to: block.unpacked) else {
      return nil
    }
    return try? FileBlock.messages(in: unpacked)
  }
}

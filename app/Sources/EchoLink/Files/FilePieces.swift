import Compression
import EchoWire
import Foundation

/// One file's bytes as the messages that carry them, exactly the size it was offered at: a file that ends before it
/// can't be sent, and past it nothing is read. They go as they are, as data, unless LZFSE packs the file's start to
/// under nine tenths of its size; then the whole file goes as one LZFSE stream, in packed slices. A file never mixes
/// the two, so a photo, a video or an archive costs one trial of its start and nothing more.
struct FilePieces {
  /// The file couldn't be read, or it ended before its size.
  struct Unreadable: Error {}

  /// How much of a file's start is packed to judge it: about 1–2 ms at the 140–280 MB/s LZFSE packed text, logs,
  /// binaries and random bytes at on this Mac, under the 5 ms of one piece.
  static let trial = 256 * 1024
  // Packed to this many tenths of the trial or more, the file goes as it is: the saving wouldn't pay for the work.
  private static let worthTenths = 9

  private let bytes: Bytes
  private let stream: InputFilter<Data>?

  /// Opens the file's pieces, reading and judging its start.
  ///
  /// - Parameters:
  ///   - file: The file, open from its start.
  ///   - size: The size it was offered at.
  /// - Throws: ``Unreadable`` when the file couldn't be read, or is shorter than its start.
  init(_ file: FileRead, size: UInt64) throws(Unreadable) {
    let head = try Self.head(of: file, size: size)
    let bytes = Bytes(file, head: head, size: size)
    self.bytes = bytes
    // A packer that can't start leaves the file as it is, which always works.
    stream =
      Self.packs(head)
      ? try? InputFilter<Data>(.compress, using: .lzfse) { count in try bytes.next(count) }
      : nil
  }

  /// Whether the file goes packed.
  var isPacked: Bool {
    stream != nil
  }

  /// The file's bytes taken so far: sent as data, or handed to the stream.
  var taken: UInt64 {
    bytes.taken
  }

  /// The next message: data of up to `count` bytes of the file, or a packed slice of up to `count` bytes of its
  /// stream.
  ///
  /// - Parameter count: The most bytes the message carries; at most ``FileData/longest``.
  /// - Returns: The message; nil once the whole file is sent.
  /// - Throws: ``Unreadable`` when the file couldn't be read, or ended before its size.
  func next(_ count: Int) throws(Unreadable) -> FileMessage? {
    let count = min(max(count, 1), FileData.longest)
    guard let stream else {
      guard let piece = try bytes.next(count) else {
        return nil
      }
      guard let data = FileData(piece) else {
        throw Unreadable()
      }
      return .data(data)
    }
    let slice: Data?
    do {
      slice = try stream.readData(ofLength: count)
    } catch {
      throw Unreadable()
    }
    // The stream ends only once the file's bytes ran out at its size.
    guard let slice, !slice.isEmpty else {
      return nil
    }
    guard let packed = FilePacked(slice) else {
      throw Unreadable()
    }
    return .packed(packed)
  }

  private static func head(of file: FileRead, size: UInt64) throws(Unreadable) -> Data {
    let count = Int(min(UInt64(trial), size))
    var head = Data(capacity: count)
    while head.count < count {
      guard let read = file.read(count - head.count), !read.isEmpty else {
        throw Unreadable()
      }
      head.append(read)
    }
    return head
  }

  // Packs the start with a stream of its own, given up as soon as it is too big to be worth it.
  private static func packs(_ head: Data) -> Bool {
    let most = head.count * worthTenths / 10
    var offset = head.startIndex
    do {
      let trial = try InputFilter<Data>(.compress, using: .lzfse) { count in
        let end = min(offset + count, head.endIndex)
        defer { offset = end }
        return end > offset ? head[offset..<end] : nil
      }
      var packed = 0
      while let slice = try trial.readData(ofLength: FileData.longest) {
        packed += slice.count
        guard packed < most else {
          return false
        }
      }
      return true
    } catch {
      return false
    }
  }

  // The file's bytes up to its size, the start already read first: a class, as the stream's closure reads it and so
  // do the pieces.
  private final class Bytes {
    private let file: FileRead
    private let head: Data
    private let size: UInt64
    private(set) var taken: UInt64 = 0

    init(_ file: FileRead, head: Data, size: UInt64) {
      self.file = file
      self.head = head
      self.size = size
    }

    // The next bytes, up to `count`; nil at the size. Shorter than offered, the file shrank as it was read; longer,
    // only what was offered goes.
    func next(_ count: Int) throws(Unreadable) -> Data? {
      guard taken < size else {
        return nil
      }
      let count = Int(min(UInt64(count), size - taken))
      let piece: Data
      if taken < UInt64(head.count) {
        let start = head.startIndex + Int(taken)
        piece = Data(head[start..<min(start + count, head.endIndex)])
      } else {
        guard let read = file.read(count), !read.isEmpty else {
          throw Unreadable()
        }
        piece = read
      }
      taken += UInt64(piece.count)
      return piece
    }
  }
}

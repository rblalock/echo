import Compression
import EchoWire
import Foundation

/// One packed file as its slices arrive: one LZFSE stream, unpacked and written out as it comes, which must end
/// exactly at the file's size. The slices are the other Mac's, so they are trusted for nothing: output past the size
/// stops the filter before it is written, a stream that ends short or not at all, or doesn't read as LZFSE, fails, and
/// so do bytes that make nothing, such as more after the stream's end. What is held stays within the filter's buffers
/// and ``starving``, however far a slice would unpack.
struct FileUnpacking {
  /// Why the transfer fails.
  struct Failed: Error {
    /// The failure.
    let failure: FileFailure
  }

  /// The most packed bytes taken while nothing comes out. LZFSE's blocks made their first byte from at most 64 KB
  /// in, measured on this Mac on logs, binaries, zeros and random bytes fed 1 byte to 64 KiB at a time; past this,
  /// the bytes make nothing, as bytes after the stream's end don't. The filter keeps those, and once it held 768 KiB
  /// unused a write spun at full CPU without end (macOS 27, any buffer size), so this stays well under that.
  static let starving = 256 * 1024
  // The filter's buffers: it gives out at most one output buffer for each write, and keeps the input it hasn't used.
  private static let buffer = 64 * 1024
  // Input handed to the filter at once while it keeps up; after a full buffer out it gets one byte at a time, as only
  // a write lets out more, so what waits in it is never more than a step. Measured unpacking logs at 2.8 GB/s and
  // random bytes at 650 MB/s this way, against hundreds of KB/s of slices.
  static let step = 4 * 1024

  private let filter: OutputFilter
  private let state: State

  /// Starts a packed file.
  ///
  /// - Parameters:
  ///   - file: Where its bytes are written.
  ///   - size: Its size, which the stream must unpack to exactly.
  /// - Throws: ``Failed`` with a write failure when the filter can't be made.
  init(into file: FileWrite, size: UInt64) throws(Failed) {
    let state = State(size: size)
    do {
      filter = try OutputFilter(.decompress, using: .lzfse, bufferCapacity: Self.buffer) { out in
        try state.write(out, to: file)
      }
    } catch {
      throw Failed(failure: .couldntWrite)
    }
    self.state = state
  }

  /// Takes the next slice of the stream.
  ///
  /// - Parameter bytes: The slice.
  /// - Returns: The bytes of the file it wrote.
  /// - Throws: ``Failed`` when the transfer fails.
  func take(_ bytes: Data) throws(Failed) -> Int {
    let before = state.written
    var at = bytes.startIndex
    while at < bytes.endIndex {
      let end = min(at + (state.full ? 1 : Self.step), bytes.endIndex)
      try feed(bytes[at..<end])
      at = end
    }
    return Int(state.written - before)
  }

  /// No more slices come: lets out what the filter holds.
  ///
  /// - Returns: The bytes of the file it wrote.
  /// - Throws: ``Failed`` when the stream didn't end exactly at the file's size.
  func finish() throws(Failed) -> Int {
    let before = state.written
    do {
      try filter.finalize()
    } catch {
      throw state.failed(error)
    }
    guard state.ended, state.written == state.size else {
      throw Failed(failure: .badEntry)
    }
    return Int(state.written - before)
  }

  private func feed(_ bytes: Data) throws(Failed) {
    let before = state.written
    state.full = false
    do {
      try filter.write(bytes)
    } catch {
      throw state.failed(error)
    }
    state.starved = state.written > before ? 0 : state.starved + bytes.count
    guard state.starved <= Self.starving else {
      throw Failed(failure: .badEntry)
    }
  }

  // What the filter's closure and the file share: a class, as the closure the filter keeps changes it.
  private final class State {
    let size: UInt64
    var written: UInt64 = 0
    var full = false
    var ended = false
    var starved = 0

    init(size: UInt64) {
      self.size = size
    }

    // The filter's output, written as it comes, or its end; throwing stops the filter.
    func write(_ out: Data?, to file: FileWrite) throws(Failed) {
      guard let out else {
        ended = true
        return
      }
      guard !ended, UInt64(out.count) <= size - written else {
        throw Failed(failure: .badEntry)
      }
      guard file.write(out) else {
        throw Failed(failure: .couldntWrite)
      }
      written += UInt64(out.count)
      full = out.count == FileUnpacking.buffer
    }

    // What the filter threw: a failure from the output, or a stream that isn't LZFSE.
    func failed(_ error: any Error) -> Failed {
      error as? Failed ?? Failed(failure: .badEntry)
    }
  }
}

import Compression
import EchoWire
import Foundation

/// Packs and unpacks one block, each in one call to Apple's compression library into room of a size known before it
/// starts, so nothing the other Mac sends can make it write, hold or loop past what a block's header says.
///
/// Foundation's filters can't be given a limit: unpacking without one let 16 MiB of zeros out whole, and an
/// `OutputFilter` holding 768 KiB it hadn't used spun without end inside a write (macOS 27).
enum FilePacking {
  // The six bytes an xz stream starts with. Apple's LZMA decoder also reads the legacy .lzma format, which the wire
  // doesn't name, so anything else is refused before it gets there.
  private static let xzMagic: [UInt8] = [0xFD, 0x37, 0x7A, 0x58, 0x5A, 0x00]

  /// Packs a block into at most `room` bytes.
  ///
  /// - Parameters:
  ///   - bytes: The block.
  ///   - method: How it is packed.
  ///   - room: The most bytes the packed block may take.
  /// - Returns: The packed bytes; nil when they don't fit in `room`.
  static func pack(_ bytes: Data, with method: FileMethod, room: Int) -> Data? {
    guard !bytes.isEmpty, room > 0 else {
      return nil
    }
    var out = [UInt8](repeating: 0, count: room)
    // Unsafe: each buffer's own address and count go to C for the length of the call, and the library writes no more
    // than the count it was given; neither pointer is kept after it returns.
    let count = out.withUnsafeMutableBufferPointer { out in
      unsafe bytes.withUnsafeBytes { (input: UnsafeRawBufferPointer) in
        guard let into = out.baseAddress, let from = unsafe input.bindMemory(to: UInt8.self).baseAddress else {
          return 0
        }
        return unsafe compression_encode_buffer(into, out.count, from, input.count, nil, algorithm(method))
      }
    }
    // 0 is what the library returns when the result doesn't fit. A copy of exactly the packed bytes, so a block
    // waiting to be sent doesn't hold the whole room.
    return count > 0 ? Data(out.prefix(count)) : nil
  }

  /// Unpacks a block, all of it in one call into room for exactly `count` bytes.
  ///
  /// - Parameters:
  ///   - packed: The packed bytes, whole.
  ///   - method: How they were packed.
  ///   - count: The bytes they must unpack to.
  /// - Returns: The block; nil unless the stream reached its end, filled the room exactly and used every byte given,
  ///   and for LZMA unless it is an xz stream. LZFSE reads up to 768 KiB of input in all, its stream and what follows,
  ///   a whole second stream among it, without saying so: bytes after its end are left over only past that.
  static func unpack(_ packed: Data, with method: FileMethod, to count: Int) -> Data? {
    guard !packed.isEmpty, count > 0, method != .lzma || packed.starts(with: xzMagic) else {
      return nil
    }
    var out = Data(count: count)
    // Unsafe: the stream is made, run once and destroyed inside both closures, so the addresses it is handed never
    // outlive their buffers, and the library writes no more than the room's count.
    let whole = unsafe out.withUnsafeMutableBytes { (room: UnsafeMutableRawBufferPointer) in
      unsafe packed.withUnsafeBytes { (input: UnsafeRawBufferPointer) in
        guard let into = unsafe room.bindMemory(to: UInt8.self).baseAddress,
          let from = unsafe input.bindMemory(to: UInt8.self).baseAddress
        else {
          return false
        }
        // Made with the buffers' addresses, as Swift needs every field. They are set again after init, which may reset
        // them (LZFSE's does).
        var stream = unsafe compression_stream(dst_ptr: into, dst_size: 0, src_ptr: from, src_size: 0, state: nil)
        guard
          unsafe compression_stream_init(&stream, COMPRESSION_STREAM_DECODE, algorithm(method))
            == COMPRESSION_STATUS_OK
        else {
          return false
        }
        defer { unsafe compression_stream_destroy(&stream) }
        unsafe stream.dst_ptr = into
        unsafe stream.dst_size = room.count
        unsafe stream.src_ptr = from
        unsafe stream.src_size = input.count
        let status = unsafe compression_stream_process(&stream, Int32(COMPRESSION_STREAM_FINALIZE.rawValue))
        return unsafe status == COMPRESSION_STATUS_END && stream.dst_size == 0 && stream.src_size == 0
      }
    }
    return whole ? out : nil
  }

  private static func algorithm(_ method: FileMethod) -> compression_algorithm {
    switch method {
    case .lzfse: COMPRESSION_LZFSE
    case .lzma: COMPRESSION_LZMA
    }
  }
}

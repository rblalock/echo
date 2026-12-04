import EchoTestSupport
import EchoWire
import Foundation
import Testing

@testable import EchoLink

struct FilePackingTests {
  // The largest block: sixteen data messages of the largest size, headers included.
  private static let longest = 1_048_656

  // Prose and a log's lines, exactly this long.
  private static func prose(_ count: Int) -> Data {
    let text = Data.prose(count)
    return Data(text.prefix(count))
  }

  private static func log(_ count: Int) -> Data {
    let lines = Data.logLines(count)
    return Data(lines.prefix(count))
  }

  // Text, a log, zeros and a repeated byte, exactly this long.
  private static func samples(_ count: Int) -> [Data] {
    [
      Self.prose(count), Self.log(count), Data(count: count),
      Data(repeating: 0x61, count: count),
    ]
  }

  private static func packed(_ bytes: Data, with method: FileMethod) throws -> Data {
    try #require(FilePacking.pack(bytes, with: method, room: bytes.count + 1_024))
  }

  @Test(
    "text, a log, zeros and a repeated byte unpack byte for byte with both methods, and from 4 KiB up pack smaller",
    arguments: FileMethod.allCases
  )
  func roundTrips(_ method: FileMethod) throws {
    for count in [2, 3, 64, 4_096, 65_536, 1_048_576, Self.longest] {
      for bytes in Self.samples(count) {
        let packed = try Self.packed(bytes, with: method)
        #expect(count < 4_096 || packed.count < count)
        #expect(FilePacking.unpack(packed, with: method, to: count) == bytes)
      }
    }
  }

  @Test("packing gives nothing rather than more than its room", arguments: FileMethod.allCases)
  func room(_ method: FileMethod) throws {
    let noise = Data.noise(65_536)
    #expect(FilePacking.pack(noise, with: method, room: PackChoice.most(for: noise.count)) == nil)
    let text = Self.prose(65_536)
    #expect(FilePacking.pack(text, with: method, room: 1) == nil)
    let packed = try Self.packed(text, with: method)
    for room in [packed.count / 2, packed.count - 1] {
      #expect(FilePacking.pack(text, with: method, room: room) == nil)
    }
  }

  @Test("a block unpacks only into exactly its length", arguments: FileMethod.allCases)
  func exactLength(_ method: FileMethod) throws {
    let bytes = Self.log(Self.longest)
    let packed = try Self.packed(bytes, with: method)
    #expect(FilePacking.unpack(packed, with: method, to: bytes.count - 1) == nil)
    #expect(FilePacking.unpack(packed, with: method, to: bytes.count + 1) == nil)
    #expect(FilePacking.unpack(packed, with: method, to: bytes.count) == bytes)
  }

  @Test("a block cut short is refused wherever it is cut", arguments: FileMethod.allCases)
  func cutShort(_ method: FileMethod) throws {
    let bytes = Self.log(Self.longest)
    let packed = try Self.packed(bytes, with: method)
    for cut in [1, 4, 12, packed.count / 2, packed.count - 13, packed.count - 1] {
      #expect(FilePacking.unpack(packed.prefix(cut), with: method, to: bytes.count) == nil)
    }
  }

  @Test("bytes that were never packed, and the other method's, are refused", arguments: FileMethod.allCases)
  func notPacked(_ method: FileMethod) throws {
    #expect(FilePacking.unpack(.noise(200_000), with: method, to: Self.longest) == nil)
    #expect(FilePacking.unpack(Data(count: 200_000), with: method, to: Self.longest) == nil)
    let bytes = Self.prose(65_536)
    let other: FileMethod = method == .lzfse ? .lzma : .lzfse
    #expect(FilePacking.unpack(try Self.packed(bytes, with: other), with: method, to: bytes.count) == nil)
  }

  @Test("a block that would unpack to far more than its length is refused", arguments: FileMethod.allCases)
  func bomb(_ method: FileMethod) throws {
    let packed = try Self.packed(Data(count: 8 * 1_048_576), with: method)
    #expect(packed.count < Self.longest)
    #expect(FilePacking.unpack(packed, with: method, to: Self.longest) == nil)
  }

  // What it guards is the C decoder on hostile bytes: a trap or a hang here would take the receiver down. The length
  // holds by construction, as the room is exactly the block's.
  @Test(
    "500 one-byte corruptions of a block each return without a trap, refused or at exactly its length",
    arguments: FileMethod.allCases
  )
  func corrupt(_ method: FileMethod) throws {
    let bytes = Self.log(65_536)
    let packed = try Self.packed(bytes, with: method)
    // Each change: four bytes for where, one for what it is turned by, never zero.
    let changes = Data.noise(500 * 5, seed: 7)
    for start in stride(from: changes.startIndex, to: changes.endIndex, by: 5) {
      let place = changes[start..<start + 4]
        .reduce(0) { $0 << 8 | Int($1) }
      var corrupt = packed
      let at = corrupt.startIndex + place % corrupt.count
      corrupt[at] ^= max(changes[start + 4], 1)
      let out = FilePacking.unpack(corrupt, with: method, to: bytes.count)
      #expect(out == nil || out?.count == bytes.count)
    }
  }

  @Test("bytes after an LZMA stream's end are refused")
  func afterLZMA() throws {
    let bytes = Self.log(65_536)
    let packed = try Self.packed(bytes, with: .lzma)
    for after in [Data([0]), Data(count: 4), try Self.packed(bytes, with: .lzma)] {
      #expect(FilePacking.unpack(packed + after, with: .lzma, to: bytes.count) == nil)
    }
  }

  @Test("bytes after an LZFSE stream's end, a second stream among them, never reach the output")
  func afterLZFSE() throws {
    let bytes = Self.prose(Self.longest)
    let packed = try Self.packed(bytes, with: .lzfse)
    // The decoder reads up to 768 KiB in all, its stream and what follows, and says nothing of what follows it
    // (macOS 27): within a block, what follows is bounded by the block's packed length and costs the sender's credit.
    for after in [Data.noise(1), Data.noise(64), packed, Data.noise(400_000)] {
      let out = FilePacking.unpack(packed + after, with: .lzfse, to: bytes.count)
      #expect(out == nil || out == bytes)
    }
    let past = FilePacking.unpack(packed + Data.noise(Self.longest - packed.count), with: .lzfse, to: bytes.count)
    #expect(past == nil)
  }

  @Test("an xz stream made elsewhere unpacks to what it held")
  func madeElsewhere() throws {
    // `printf 'hello, echo\n' | xz`, with its CRC64 check.
    let packed = try #require(
      Data(
        base64Encoded: "/Td6WFoAAATm1rRGBMAQDCEBFgAAAAAAAAAAAHuwVCgBAAtoZWxsbywgZWNobwoAhLzYuBf/HVQAASwMrpIBEB+2830B"
          + "AAAAAARZWg=="
      )
    )
    #expect(FilePacking.unpack(packed, with: .lzma, to: 12) == Data("hello, echo\n".utf8))
  }

  @Test("an xz stream that names a 1.5 GiB dictionary unpacks into its length and no more")
  func hugeDictionary() throws {
    // 1 MiB of zeros by `xz -9e --check=none`, its block header then set to a 1.5 GiB dictionary, its CRC32 made again.
    let packed = try #require(
      Data(
        base64Encoded:
          "/Td6WFoAAAD/EtlBBMDhAYCAQCEBJQAAAAAAALYJ+L7v//8A2V0AAG/9//+jt/9HPkgVcjlhUbiSKOajhgf57uQegtMvxTo8"
          + "AUuxfsmKik0vow3Zf6bjjCMRU+BZGMV1iuJ3+LaUfwxqwN50SWTi6VxTsgTY90QMq18NbUbp5cN2iLeWV6y2TeFpHW/7S4gQbELLiD9cAI/Q"
          + "Tq8mKJRxHz2PJOFwnqcjX+woy4XRlZiKfiqR8id19xnABphNmP3Yr9WQD8QlU/j1kTYxBaWw7m/BcE1HDNGREaqtYB26zrEnGFxZhulmUli+"
          + "6XasWeTlWwUI+cfarfz7Uir35JUlAAAAAAAAAfUBgIBAAHmXf0eoAAr8AgAAAAAAWVo="
      )
    )
    let count = 1_048_576
    #expect(FilePacking.unpack(packed, with: .lzma, to: count) == Data(count: count))
    #expect(FilePacking.unpack(packed, with: .lzma, to: count - 1) == nil)
    #expect(FilePacking.unpack(packed, with: .lzma, to: count + 1) == nil)
  }

  @Test("LZMA bytes in the legacy .lzma format, which Apple's decoder reads, are refused as not xz")
  func notXZ() throws {
    // `printf 'hello, echo\n' | xz --format=lzma`, which Apple's decoder would read.
    let legacy = try #require(Data(base64Encoded: "XQAAgAD//////////wA0GUnuje+MaWkOWFbziQ0O//6o6AA="))
    #expect(FilePacking.unpack(legacy, with: .lzma, to: 12) == nil)
  }
}

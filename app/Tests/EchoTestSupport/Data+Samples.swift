import Foundation

extension Data {
  /// Bytes no compressor shrinks, the same for a seed on every run.
  ///
  /// - Parameters:
  ///   - count: How many.
  ///   - seed: Picks them.
  /// - Returns: The bytes.
  public static func noise(_ count: Int, seed: UInt64 = 1) -> Data {
    var state = seed
    var bytes = Data(capacity: count)
    while bytes.count < count {
      state &+= 0x9E37_79B9_7F4A_7C15
      var mixed = state
      mixed = (mixed ^ (mixed >> 30)) &* 0xBF58_476D_1CE4_E5B9
      mixed = (mixed ^ (mixed >> 27)) &* 0x94D0_49BB_1331_11EB
      mixed ^= mixed >> 31
      for shift in stride(from: 0, to: 64, by: 8) where bytes.count < count {
        bytes.append(UInt8(truncatingIfNeeded: mixed >> shift))
      }
    }
    return bytes
  }

  /// Lines like a log's, which pack many times smaller: a time, a process, and counts that change from line to line.
  ///
  /// - Parameter count: About how many bytes; at least this many.
  /// - Returns: The bytes.
  public static func logLines(_ count: Int) -> Data {
    var text = ""
    var line = 0
    while text.utf8.count < count {
      text += "2026-12-04 17:45:\(line % 60).\(line * 37 % 1000) echo[\(line % 977)] notice: frame \(line) sent "
      text += "\(line * 7 % 10007) bytes, glass \(40 + line % 23) ms\n"
      line += 1
    }
    return Data(text.utf8)
  }

  /// Prose, which packs a few times smaller.
  ///
  /// - Parameter count: About how many bytes; at least this many.
  /// - Returns: The bytes.
  public static func prose(_ count: Int) -> Data {
    let words = [
      "the", "viewer", "sends", "files", "to", "shared", "Mac", "over", "a", "link", "that", "carries", "picture",
      "and", "input", "while", "each", "piece", "waits", "for", "credit", "pace", "lets", "it", "go", "on", "time",
    ]
    var text = ""
    var index: UInt64 = 7
    while text.utf8.count < count {
      index = index &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
      text += words[Int(index >> 33) % words.count]
      text += index >> 60 == 0 ? ".\n" : " "
    }
    return Data(text.utf8)
  }
}

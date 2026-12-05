import EchoWire

@testable import EchoLink

/// A transfer in virtual time, a block at a time: the maker packs each block as ``PackChoice`` says, hands it on and
/// waits while a block's worth waits, and the sender takes the blocks in order and sends them at the pace.
struct PackModel {
  /// What a block holds, as LZFSE's and LZMA's ratios on it and each method's speed on this Mac (M5 Pro, macOS 27), in
  /// bytes in a second, as measured in blocks of 1 MiB.
  struct Content {
    let lzfse: Double
    let lzma: Double
    let lzfseSpeed: Double
    let lzmaSpeed: Double

    /// A zip: nothing packs, and LZFSE took 17 ms to find that in 5.5 MB.
    static let nothing = Content(lzfse: 1, lzma: 1, lzfseSpeed: 323e6, lzmaSpeed: 18e6)
    /// The person's video, a block of it that packs.
    static let video = Content(lzfse: 1.37, lzma: 1.6, lzfseSpeed: 315e6, lzmaSpeed: 18.4e6)
    /// Echo's sources.
    static let code = Content(lzfse: 3.7, lzma: 4.5, lzfseSpeed: 195e6, lzmaSpeed: 11.8e6)
    /// A system log.
    static let log = Content(lzfse: 20, lzma: 28, lzfseSpeed: 404e6, lzmaSpeed: 27e6)
  }

  /// How a transfer went.
  struct Outcome {
    /// When its last byte left.
    var seconds = 0.0
    /// When its last byte would have left, sent as it is.
    var raw = 0.0
    /// Each block's method; nil for one that went as it is.
    var methods: [FileMethod?] = []
    /// Each block's making, in seconds.
    var making: [Double] = []
    /// The seconds spent on methods the rule skipped and tried again anyway.
    var retrying = 0.0
    /// How many times a method was tried again so.
    var retries = 0
  }

  /// The bytes of each block: the largest.
  static let block = 1_048_656

  /// Sends blocks of these contents at a pace.
  ///
  /// - Parameters:
  ///   - contents: Each block's content.
  ///   - rate: The pace, in bytes a second.
  ///   - mac: How fast the Mac is against this one, as each block is made.
  ///   - choice: The choice it starts from.
  /// - Returns: How it went.
  static func send(
    _ contents: [Content],
    at rate: Double,
    mac: (Int) -> Double = { _ in 1 },
    choice: PackChoice = PackChoice()
  ) -> Outcome {
    var choice = choice
    var outcome = Outcome()
    // When each step was handed on, taken by the sender, and its size; when the sender is free again.
    var steps: [(taken: Double, size: Int)] = []
    var free = 0.0
    var start = 0.0
    for (index, content) in contents.enumerated() {
      var making = 0.0
      var retrying = 0.0
      var retries = 0
      let before = choice
      let picked = choice.pick(block, at: Int(rate)) { method, room in
        let (ratio, speed) = method == .lzfse ? (content.lzfse, content.lzfseSpeed) : (content.lzma, content.lzmaSpeed)
        let took = Double(block) / (speed * mac(index))
        making += took
        // LZMA's room is a byte under what LZFSE left, which is what the rule judged it against.
        let standing = method == .lzfse ? block : room + 1
        if !before.tries(method, on: block, standing: standing, at: Int(rate)) {
          retrying += took
          retries += 1
        }
        let size = Int(Double(block) / ratio)
        return (size <= room ? repeatElement(UInt8(0), count: size) : nil, .nanoseconds(Int64(took * 1e9)))
      }
      let size = picked.map { $0.packed.count + 14 } ?? block
      let made = start + making
      let taken = max(made, free)
      free = taken + Double(size) / rate
      steps.append((taken, size))
      outcome.methods.append(picked?.method)
      outcome.making.append(making)
      outcome.retrying += retrying
      outcome.retries += retries
      outcome.raw += Double(block) / rate
      // The maker goes on once less than a block's worth waits, untaken.
      let moments =
        [made]
        + steps.map(\.taken)
        .filter { $0 > made }
        .sorted()
      start =
        moments.first { moment in
          steps.filter { $0.taken > moment }
            .reduce(0) { $0 + $1.size } < block
        } ?? made
    }
    outcome.seconds = free
    return outcome
  }
}

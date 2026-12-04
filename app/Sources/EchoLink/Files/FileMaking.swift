import EchoWire
import Foundation

/// The maker of one transfer's steps: it walks the entries, reads each file to exactly the size it was offered at, and
/// fills blocks of whole entry and data messages, across files, up to ``FileBlock/longest`` bytes. Each block goes
/// packed as ``PackChoice`` says, or as it is. It runs beside the sender, so packing works while the sender waits on
/// the pace.
struct FileMaking {
  /// What the maker did, for the transfer's log line: counts, sizes and times, never a name.
  struct Tally: Sendable {
    /// Blocks that went as they are.
    var plain = 0
    /// Blocks packed with LZFSE.
    var lzfse = 0
    /// Blocks packed with LZMA.
    var lzma = 0
    /// The bytes of every block, as they would have gone on the lane.
    var bytes = 0
    /// What those bytes took as they went, packed or not.
    var sent = 0
    /// Each method's calls: the bytes they took in and how long they took.
    var tried: [FileMethod: (bytes: Int, took: Duration)] = [:]

    /// The line for the log.
    var line: String {
      let methods = FileMethod.allCases.map { method in
        guard let tried = tried[method] else {
          return "\(method) not tried"
        }
        let seconds = tried.took / .seconds(1)
        let speed = seconds > 0 ? Double(tried.bytes) / seconds / 1e6 : 0
        let milliseconds = Int(tried.took / .milliseconds(1))
        return "\(method) \(milliseconds) ms at \(Int(speed)) MB/s"
      }
      return "\(plain + lzfse + lzma) blocks, \(plain) as they are, \(lzfse) LZFSE, \(lzma) LZMA; "
        + "\(bytes) bytes as \(sent); " + methods.joined(separator: ", ")
    }
  }

  private let walk: FileWalk
  private let source: FileSource
  private let rate: @Sendable () -> Int
  private var choice = PackChoice()
  private var tally = Tally()
  // The block being filled: its messages, the same as parts to go as they are, their bytes on the lane, and the bytes
  // of files among them.
  private var messages: [FileMessage] = []
  private var parts: [FileStep.Part] = []
  private var filled = 0
  private var files = 0

  /// A maker for one transfer.
  ///
  /// - Parameters:
  ///   - walk: The entries.
  ///   - source: Where files are read.
  ///   - rate: The link's speed now, in bytes a second: the side pace's rate.
  init(_ walk: FileWalk, source: FileSource, rate: @escaping @Sendable () -> Int) {
    self.walk = walk
    self.source = source
    self.rate = rate
  }

  /// Makes every step and hands it on, until the last, a file that can't be read, the sender closing the way, or the
  /// task being cancelled.
  ///
  /// - Parameter maker: The way ahead's maker end.
  /// - Returns: What it did.
  mutating func make(into maker: inout FileAhead.Maker) async -> Tally {
    defer { maker.finish() }
    for item in walk.items {
      guard await add(.entry(item.entry), as: .entry(item.entry), into: &maker) else {
        return tally
      }
      guard case .file(let size, _) = item.entry.item, size > 0 else {
        continue
      }
      guard let url = item.source, let file = source.open(url) else {
        _ = await maker.hand(.unreadable)
        return tally
      }
      defer { file.close() }
      var left = size
      while left > 0 {
        if FileBlock.longest - filled < FileBlock.shortest, !(await flush(into: &maker)) {
          return tally
        }
        let room = FileBlock.longest - filled - Framing.headerSize
        let count = Int(min(UInt64(min(room, FileData.longest)), left))
        guard let piece = Self.read(count, from: file), let data = FileData(piece) else {
          _ = await maker.hand(.unreadable)
          return tally
        }
        left -= UInt64(count)
        files += count
        guard await add(.data(data), as: .bytes(piece), into: &maker) else {
          return tally
        }
      }
    }
    _ = await flush(into: &maker)
    return tally
  }

  // Exactly `count` bytes, or nil when the file couldn't be read or ended first.
  private static func read(_ count: Int, from file: FileRead) -> Data? {
    var piece = Data(capacity: count)
    while piece.count < count {
      guard let read = file.read(count - piece.count), !read.isEmpty else {
        return nil
      }
      piece.append(read)
    }
    return piece
  }

  // Adds a message to the block, and the part it is when the block goes as it is, handing the block on first when it
  // wouldn't fit.
  private mutating func add(
    _ message: FileMessage,
    as part: FileStep.Part,
    into maker: inout FileAhead.Maker
  ) async -> Bool {
    let cost = SideCredit.cost(of: message)
    if filled + cost > FileBlock.longest, !(await flush(into: &maker)) {
      return false
    }
    messages.append(message)
    FileStep.add(part, to: &parts)
    filled += cost
    return true
  }

  // Hands the block on, packed or as it is, and starts the next; false when the maker is to stop.
  private mutating func flush(into maker: inout FileAhead.Maker) async -> Bool {
    guard !messages.isEmpty else {
      return true
    }
    guard !Task.isCancelled else {
      return false
    }
    let step = pack()
    messages = []
    parts = []
    filled = 0
    files = 0
    return await maker.hand(step)
  }

  private mutating func pack() -> FileStep {
    let messages = messages
    // The block's bytes are made only once a method is tried.
    var bytes: Data?
    var tried = tally.tried
    let picked = choice.pick(filled, at: rate()) { method, room in
      let whole = bytes ?? FileBlock.bytes(of: messages)
      bytes = whole
      let began = ContinuousClock.now
      let packed = FilePacking.pack(whole, with: method, room: room)
      let took = ContinuousClock.now - began
      let before = tried[method] ?? (0, .zero)
      tried[method] = (before.bytes + whole.count, before.took + took)
      return (packed, took)
    }
    tally.tried = tried
    tally.bytes += filled
    if let picked, let block = FileBlock(method: picked.method, unpacked: filled, packed: picked.packed.count) {
      if picked.method == .lzfse {
        tally.lzfse += 1
      } else {
        tally.lzma += 1
      }
      tally.sent += picked.packed.count
      return .packed(block, picked.packed, files: files)
    }
    tally.plain += 1
    tally.sent += filled
    return .plain(parts, size: filled)
  }
}

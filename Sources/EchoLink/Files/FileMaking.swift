import EchoWire
import Foundation

/// The maker of one transfer's steps: it walks the entries, reads each file to exactly the size it was offered at, and
/// fills blocks of whole entry and data messages, across files, up to ``FileBlock/longest`` bytes. Each block goes
/// packed as ``PackChoice`` says, or as it is. It runs beside the sender, so packing works while the sender waits on
/// the pace. A transfer taken up starts at the item the receiver held, in new blocks.
struct FileMaking {
  /// Where a transfer taken up starts: the receiver's place, and the digest of the bytes it holds there.
  struct Start: Sendable {
    /// The item the receiver held, by its place in the walk.
    let item: Int
    /// The bytes of it the receiver holds.
    let offset: UInt64
    /// Their SHA-256.
    let digest: FileDigest

    /// The receiver's place, when the walk has it: an item at most the item count, and an offset under its size for a
    /// file, else 0. Nil otherwise: a bad entry.
    ///
    /// - Parameters:
    ///   - held: Where the receiver stands.
    ///   - walk: The entries.
    init?(_ held: FileHeld, in walk: FileWalk) {
      let item = Int(held.item)
      guard item <= walk.items.count else {
        return nil
      }
      let size: UInt64 =
        if item < walk.items.count, case .file(let size, _) = walk.items[item].entry.item { size } else { 0 }
      guard held.offset == 0 || held.offset < size else {
        return nil
      }
      self.item = item
      offset = held.offset
      digest = held.digest
    }
  }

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
  private let start: Start?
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
  ///   - start: Where a transfer taken up starts; nil for one from the beginning.
  init(_ walk: FileWalk, source: FileSource, rate: @escaping @Sendable () -> Int, from start: Start? = nil) {
    self.walk = walk
    self.source = source
    self.rate = rate
    self.start = start
  }

  /// Makes every step and hands it on, until the last, a file that can't be read, the sender closing the way, or the
  /// task being cancelled. A transfer taken up first says where it goes on from.
  ///
  /// - Parameter maker: The way ahead's maker end.
  /// - Returns: What it did.
  mutating func make(into maker: inout FileAhead.Maker) async -> Tally {
    defer { maker.finish() }
    // The file the receiver held part of, open where it goes on, taken by the first item.
    var resumed: (file: FileRead, offset: UInt64)?
    defer { resumed?.file.close() }
    if let start {
      guard let (step, file) = goOn(from: start) else {
        _ = await maker.hand(.unreadable(root: root(of: start.item)))
        return tally
      }
      resumed = file
      guard await maker.hand(step) else {
        return tally
      }
    }
    for item in walk.items[(start?.item ?? 0)...] {
      guard await add(.entry(item.entry), as: .entry(item.entry), into: &maker) else {
        return tally
      }
      guard case .file(let size, _) = item.entry.item, size > 0 else {
        continue
      }
      let opened = resumed.take() ?? fresh(item)
      guard let (file, offset) = opened else {
        _ = await maker.hand(.unreadable(root: item.entry.path.parts.first))
        return tally
      }
      defer { file.close() }
      var left = size - offset
      while left > 0 {
        if FileBlock.longest - filled < FileBlock.shortest, !(await flush(into: &maker)) {
          return tally
        }
        let room = FileBlock.longest - filled - Framing.headerSize
        let count = Int(min(UInt64(min(room, FileData.longest)), left))
        guard let piece = Self.read(count, from: file), let data = FileData(piece) else {
          _ = await maker.hand(.unreadable(root: item.entry.path.parts.first))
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

  // The name of what was dropped that holds the item at `index`, if the walk has one there.
  private func root(of index: Int) -> String? {
    walk.items.indices.contains(index) ? walk.items[index].entry.path.parts.first : nil
  }

  // Where a transfer taken up goes on: the step that says so, with the bytes of files held before it, and the file the
  // receiver held part of, open where it goes on. Nil when that file can't be read as it was offered.
  private func goOn(from start: Start) -> (step: FileStep, file: (file: FileRead, offset: UInt64)?)? {
    var file: (file: FileRead, offset: UInt64)?
    if start.item < walk.items.count, case .file(let size, _) = walk.items[start.item].entry.item, size > 0 {
      guard let opened = resumedFile(walk.items[start.item], at: start) else {
        return nil
      }
      file = opened
    }
    let offset = file?.offset ?? 0
    let before = walk.items.prefix(start.item)
      .reduce(UInt64(0)) { sum, item in
        if case .file(let size, _) = item.entry.item { sum + size } else { sum }
      }
    return (.from(FileFrom(offset: offset), handed: before + offset), file)
  }

  private func fresh(_ item: FileWalk.Item) -> (file: FileRead, offset: UInt64)? {
    item.source
      .flatMap(source.open)
      .map { ($0, 0) }
  }

  // Opens the file the receiver holds part of, after the bytes it holds when the file still looks as it was walked and
  // the digest of its first bytes is the receiver's; else at its start, to be sent whole again. Nil when it can't be
  // opened, or is no longer a file of the size offered, which can't be sent as offered.
  private func resumedFile(_ item: FileWalk.Item, at start: Start) -> (file: FileRead, offset: UInt64)? {
    guard let url = item.source, case .file(let size, let runs) = item.entry.item else {
      return nil
    }
    guard start.offset > 0 else {
      return fresh(item)
    }
    let look = source.look(url)
    guard case .file(size, _, _)? = look, let file = source.open(url) else {
      return nil
    }
    if look == .file(size: size, runs: runs, changed: item.entry.changed),
      FilePrefix.digest(of: file, count: start.offset) == start.digest
    {
      return (file, start.offset)
    }
    file.close()
    return fresh(item)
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

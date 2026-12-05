import EchoWire
import Foundation

/// The receiver's rules for one transfer, decided before anything is written: more items or bytes than offered, a path
/// whose folder hasn't come, a second entry at one place, anything under a link, data past a file's size, and a link
/// to something that didn't come with it are each a bad entry. Two names are one place when the file system would
/// take them as one: alike but for case, or for how an accent is composed. A transfer the link cut goes on under the
/// same rules: where it stands is ``held``, the sender's choice is taken by ``resume(from:)``, and a file held must
/// come again as it was.
public struct FileIntake: Sendable {
  /// A link to make once every file is written, by the path it holds.
  public struct Link: Sendable, Equatable {
    /// Where it goes.
    public let path: [String]
    /// What it holds: `..` for each folder up, then the path down.
    public let target: String
    // Where it points, inside the transfer.
    let reaches: [String]
  }

  /// The file whose data is arriving: its path, what is still to come, and how it is to be left.
  public struct Open: Sendable, Equatable {
    /// Where it goes.
    public let path: [String]
    /// Whether it may be run.
    public let runs: Bool
    /// When it last changed, in seconds since 1970.
    public let changed: UInt64
    // Its size, as its entry said.
    let size: UInt64
    /// The bytes still to come.
    public fileprivate(set) var left: UInt64
  }

  private let offer: FileOffer
  private var items: UInt32 = 0
  private var bytes: UInt64 = 0
  private var taken: Set<String> = []
  private var folders: Set<String> = []
  /// The names of the items at the top, in the order they came.
  public private(set) var roots: [String] = []
  /// The links to make once every file is written.
  public private(set) var links: [Link] = []
  /// The file whose data is arriving now.
  public private(set) var open: Open?
  /// Whether the open file was taken up again after a cut, and waits for its entry to come again before its bytes.
  private(set) var reopened = false

  /// A transfer just accepted.
  ///
  /// - Parameter offer: What was offered.
  public init(_ offer: FileOffer) {
    self.offer = offer
  }

  /// How the file system tells names apart: without case and with accents decomposed, as APFS compares them.
  ///
  /// - Parameter name: A name.
  /// - Returns: What two names that are one place share.
  public static func key(_ name: String) -> String {
    name.decomposedStringWithCanonicalMapping
      .folding(options: .caseInsensitive, locale: nil)
  }

  private static func key(_ path: [String]) -> String {
    path.map(key)
      .joined(separator: "/")
  }

  /// Where the transfer stands, should the link cut it now: every item before `item` came whole, and `offset` bytes of
  /// it, the open file, were taken.
  public var held: (item: UInt32, offset: UInt64) {
    guard let open else {
      return (items, 0)
    }
    return (items - 1, open.size - open.left)
  }

  /// The sender goes on with a transfer cut here, at the item held: from the offset held or from its start, and
  /// nowhere else. The open file keeps only that many of its bytes, and its entry must come again.
  ///
  /// - Parameter offset: Where the item's bytes go on from.
  /// - Returns: Why the transfer fails, or nil to go on.
  public mutating func resume(from offset: UInt64) -> FileFailure? {
    guard offset == held.offset || offset == 0 else {
      return .badEntry
    }
    guard var file = open else {
      return nil
    }
    file.left = file.size - offset
    open = file
    reopened = true
    return nil
  }

  /// An entry came.
  ///
  /// - Parameter entry: The entry.
  /// - Returns: Why the transfer fails, or nil to make it; for the open file's entry come again, nil to go on with it.
  public mutating func take(_ entry: FileEntry) -> FileFailure? {
    if reopened {
      return again(entry)
    }
    let path = entry.path.parts
    let place = Self.key(path)
    guard open == nil, items < offer.items, !taken.contains(place) else {
      return .badEntry
    }
    // Only the folder it is in is looked up: that folder was let in only once every folder above it had come, and a
    // place taken by a folder can't be taken again, by a link or anything else. Looking up every folder above
    // normalized each name once per level below it, so a block of the deepest paths cost 0.78 s of CPU per MiB.
    let folder = Array(path.dropLast())
    guard folder.isEmpty || folders.contains(Self.key(folder)) else {
      return .badEntry
    }
    switch entry.item {
    case .file(let size, let runs):
      let (total, over) = bytes.addingReportingOverflow(size)
      guard !over, total <= offer.bytes else {
        return .badEntry
      }
      bytes = total
      open = size > 0 ? Open(path: path, runs: runs, changed: entry.changed, size: size, left: size) : nil
    case .folder:
      folders.insert(place)
    case .link(let up, let target):
      let reaches = Array(folder.dropLast(Int(up))) + target.parts
      let written = Array(repeating: "..", count: Int(up)) + target.parts
      links.append(Link(path: path, target: written.joined(separator: "/"), reaches: reaches))
    }
    items += 1
    taken.insert(place)
    if path.count == 1 {
      roots.append(path[0])
    }
    return nil
  }

  /// Data came for the open file.
  ///
  /// - Parameter count: How many bytes.
  /// - Returns: Why the transfer fails, or nil to write it.
  public mutating func take(data count: Int) -> FileFailure? {
    guard !reopened, var file = open, UInt64(count) <= file.left else {
      return .badEntry
    }
    file.left -= UInt64(count)
    open = file.left > 0 ? file : nil
    return nil
  }

  // The open file's entry came again after a cut: it must be the one taken before, field for field.
  private mutating func again(_ entry: FileEntry) -> FileFailure? {
    guard let open, entry.path.parts == open.path, entry.changed == open.changed,
      entry.item == .file(size: open.size, runs: open.runs)
    else {
      return .badEntry
    }
    reopened = false
    return nil
  }

  /// Done came: everything offered must have come, and every link must point at something that came with it.
  ///
  /// - Returns: Why the transfer fails, or nil to make the links and land it.
  public func done() -> FileFailure? {
    let tops = Set(roots.map(Self.key))
    guard open == nil, items == offer.items, bytes == offer.bytes,
      links.allSatisfy({ $0.reaches.first.map { tops.contains(Self.key($0)) } ?? false })
    else {
      return .badEntry
    }
    return nil
  }
}

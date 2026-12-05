import EchoWire
import Foundation

/// What was dropped, as the entries of one transfer: each folder before what is inside it, in name order, a file's
/// bytes counted, and a link kept only when what it points at goes too, so no link can reach outside what was sent.
/// Devices, pipes and sockets are left out. It looks no further than one item past the most a transfer carries.
public struct FileWalk: Sendable {
  /// One entry, and for a file where its bytes are read from.
  public struct Item: Sendable {
    /// The entry.
    public let entry: FileEntry
    /// Where a file's bytes are read from; nil for a folder or a link.
    public let source: URL?
  }

  /// The entries, in the order they go.
  public private(set) var items: [Item] = []
  /// The bytes of every file.
  public private(set) var bytes: UInt64 = 0
  /// The names of what was dropped, as they go: two of one name, from different folders, get a number as Finder's
  /// copies do.
  public private(set) var roots: [String] = []
  /// Links left out, as what they point at doesn't go.
  public private(set) var linksLeftOut = 0
  /// Whether there were more items than one transfer carries; the walk stopped there.
  public private(set) var tooMany = false
  /// The first item that couldn't be looked at or listed, or is too deep or oddly named to send; nil when none.
  public private(set) var unreadable: String?

  private let limit: Int
  private let source: FileSource
  // Each dropped item's place on this Mac, standardized, and its name as it goes: how a link's target is found.
  private var places: [(parts: [String], root: String)] = []

  /// Walks what was dropped.
  ///
  /// - Parameters:
  ///   - dropped: The items dropped, each a file, a folder or a link to one; a dropped link is followed.
  ///   - source: Where they are read.
  ///   - limit: The most items a transfer carries.
  public init(_ dropped: [URL], source: FileSource, limit: Int = Int(FileOffer.mostItems)) {
    self.limit = limit
    self.source = source
    var reals: [URL] = []
    for (real, name) in Self.named(dropped) {
      guard let name else {
        unreadable = unreadable ?? real.lastPathComponent
        continue
      }
      roots.append(name)
      reals.append(real)
      places.append((real.pathComponents, name))
    }
    for (real, root) in zip(reals, roots) {
      walk(real, as: [root])
    }
  }

  /// The names what was dropped goes by, as ``roots`` will hold them once walked, without looking inside anything.
  ///
  /// - Parameter dropped: The items dropped.
  /// - Returns: The names, in order; nil when one has no name that may be sent.
  public static func names(of dropped: [URL]) -> [String]? {
    let names = named(dropped)
      .compactMap(\.name)
    return names.count == dropped.count ? names : nil
  }

  // Each item followed to what it is, with the name it goes by: its own, or numbered as Finder numbers a second copy
  // when an item before it took it; none when it has no name that may be sent.
  private static func named(_ dropped: [URL]) -> [(real: URL, name: String?)] {
    var taken: Set<String> = []
    return dropped.map { url in
      let real = url.resolvingSymlinksInPath()
        .standardizedFileURL
      let fitted = WireText.fitted(real.lastPathComponent)
      guard !fitted.isEmpty, let name = FreeName.free(fitted, taken: { taken.contains(FileIntake.key($0)) }) else {
        return (real, nil)
      }
      taken.insert(FileIntake.key(name))
      return (real, name)
    }
  }

  private mutating func walk(_ url: URL, as path: [String]) {
    guard !tooMany, unreadable == nil else {
      return
    }
    guard let look = source.look(url), let wirePath = WirePath(path) else {
      unreadable = url.lastPathComponent
      return
    }
    switch look {
    case .file(let size, let runs, let changed):
      add(FileEntry(path: wirePath, changed: changed, item: .file(size: size, runs: runs)), source: url)
      bytes = bytes.addingReportingOverflow(size).overflow ? .max : bytes + size
    case .folder(let changed):
      add(FileEntry(path: wirePath, changed: changed, item: .folder), source: nil)
      guard let names = source.list(url) else {
        unreadable = url.lastPathComponent
        return
      }
      for name in names.sorted() {
        walk(url.appending(path: name, directoryHint: .notDirectory), as: path + [WireText.fitted(name)])
      }
    case .link(let target, let changed):
      guard let (up, to) = place(of: target, from: url, as: path), let toPath = WirePath(to) else {
        linksLeftOut += 1
        return
      }
      add(FileEntry(path: wirePath, changed: changed, item: .link(up: up, path: toPath)), source: nil)
    case .other:
      break
    }
  }

  private mutating func add(_ entry: FileEntry?, source: URL?) {
    guard let entry else {
      return
    }
    guard items.count < limit else {
      tooMany = true
      return
    }
    items.append(Item(entry: entry, source: source))
  }

  // Where a link at `url`, which goes as `path`, points among what was sent: as folders up from its own and a path
  // down from there, read as the file system would read its target, without following anything. Nil for a target
  // outside what was dropped.
  private func place(of target: String, from url: URL, as path: [String]) -> (up: UInt8, path: [String])? {
    let folder = url.deletingLastPathComponent()
      .pathComponents
    let written = target.split(separator: "/", omittingEmptySubsequences: true)
      .map(String.init)
    guard let real = Self.resolved(target.hasPrefix("/") ? ["/"] : folder, written),
      let inside = into(real)
    else {
      return nil
    }
    return Self.steps(from: Array(path.dropLast()), to: inside)
  }

  // The real path as the transfer names it: under one of the dropped items, by its name as it goes.
  private func into(_ real: [String]) -> [String]? {
    for (parts, root) in places where real.count >= parts.count && Array(real.prefix(parts.count)) == parts {
      let inner = real.dropFirst(parts.count)
        .map(WireText.fitted)
      return [root] + inner
    }
    return nil
  }

  /// A path read from `start`, a list of components from the root, through `steps`, as the file system reads one: `.`
  /// stays, `..` goes up; nil when it would go above the root.
  ///
  /// - Parameters:
  ///   - start: Where it is read from, its first component "/".
  ///   - steps: The components of the path read.
  /// - Returns: The components from the root.
  static func resolved(_ start: [String], _ steps: [String]) -> [String]? {
    var parts = start
    for step in steps {
      switch step {
      case ".":
        continue
      case "..":
        guard parts.count > 1 else {
          return nil
        }
        parts.removeLast()
      default:
        parts.append(step)
      }
    }
    return parts
  }

  /// How a link in `folder` reaches `target`, both paths inside the transfer: as folders up, then a path down, never
  /// empty, so a link to a folder it is in climbs one more and names it.
  ///
  /// - Parameters:
  ///   - folder: The link's folder, empty at the top.
  ///   - target: What it points at.
  /// - Returns: The steps up and the path down.
  static func steps(from folder: [String], to target: [String]) -> (up: UInt8, path: [String])? {
    guard !target.isEmpty else {
      return nil
    }
    var shared = zip(folder, target)
      .prefix { $0 == $1 }
      .count
    if shared == target.count {
      shared -= 1
    }
    guard let up = UInt8(exactly: folder.count - shared) else {
      return nil
    }
    return (up, Array(target.dropFirst(shared)))
  }
}

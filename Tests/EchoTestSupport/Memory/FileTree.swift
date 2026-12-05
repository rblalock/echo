import EchoLink
import EchoWire
import Foundation
import Synchronization

/// Files, folders and links in memory, by path from "/": what a sender reads, through ``source``, and where a receiver
/// writes, through ``store(at:)``, with every change recorded in order.
public final class FileTree: Sendable {
  /// One thing in the tree.
  public enum Node: Sendable, Equatable {
    /// A file's bytes, and whether it may be run.
    case file(Data, runs: Bool)
    /// A folder.
    case folder
    /// A link, holding a path.
    case link(String)
    /// A device, a pipe or a socket.
    case device
  }

  private struct State {
    var nodes: [String: Node]
    var settled: [String: FileItem] = [:]
    var events: [String] = []
  }

  private let state: Mutex<State>

  /// A tree of these nodes.
  ///
  /// - Parameter nodes: Each node, by its path from "/".
  public init(_ nodes: [String: Node] = [:]) {
    state = Mutex(State(nodes: nodes))
  }

  /// The node at a path.
  public func node(_ path: String) -> Node? {
    state.withLock { $0.nodes[path] }
  }

  /// Puts a node at a path, replacing what is there, as a file changing does: an open made after sees it.
  public func put(_ node: Node, at path: String) {
    state.withLock { $0.nodes[path] = node }
  }

  /// Moves a node and everything under it to another path; false when nothing is there or something is at the other.
  public func move(_ path: String, to place: String) -> Bool {
    state.withLock { state in
      guard state.nodes[path] != nil, state.nodes[place] == nil else {
        return false
      }
      for (key, node) in state.nodes where key == path || key.hasPrefix(path + "/") {
        state.nodes[key] = nil
        state.nodes[place + key.dropFirst(path.count)] = node
      }
      state.events.append("move \(path) to \(place)")
      return true
    }
  }

  /// Every path, sorted.
  public var paths: [String] {
    state.withLock { $0.nodes.keys.sorted() }
  }

  /// What the store did, in order: "folder /x", "file /x/a", "reopen /x/a at 4", "link /x/l", "settle /x/a",
  /// "discard /x".
  public var events: [String] {
    state.withLock { $0.events }
  }

  /// How each item was left by the store, by path.
  public func settled(_ path: String) -> FileItem? {
    state.withLock { $0.settled[path] }
  }

  /// The tree as a sender reads it; a URL's path is the node's.
  public var source: FileSource {
    FileSource(
      look: { url in
        switch self.node(url.path(percentEncoded: false)) {
        case .file(let data, let runs): .file(size: UInt64(data.count), runs: runs, changed: 0)
        case .folder: .folder(changed: 0)
        case .link(let target): .link(to: target, changed: 0)
        case .device: .other
        case nil: nil
        }
      },
      list: { url in
        let path = url.path(percentEncoded: false)
        guard self.node(path) == .folder else {
          return nil
        }
        return self.children(of: path)
      },
      // Each open reads the file as it is then, from its start, as a file handle of its own would.
      open: { url in
        guard case .file(let data, _) = self.node(url.path(percentEncoded: false)) else {
          return nil
        }
        return .bytes(data)
      }
    )
  }

  /// A store writing under a folder of the tree, which it makes.
  ///
  /// - Parameter root: The folder's path.
  /// - Returns: The store.
  public func store(at root: String) -> FileStore {
    state.withLock { $0.nodes[root] = .folder }
    let place: @Sendable ([String]) -> String = { path in
      let parts = [root] + path
      return parts.joined(separator: "/")
    }
    return FileStore(
      folder: { path in self.make(.folder, at: place(path), "folder") },
      file: { path in
        let at = place(path)
        guard self.make(.file(Data(), runs: false), at: at, "file") else {
          return nil
        }
        return self.writing(at)
      },
      reopen: { path, length in
        let at = place(path)
        let kept = self.state.withLock { state in
          guard case .file(let data, let runs) = state.nodes[at], UInt64(data.count) >= length else {
            return false
          }
          state.nodes[at] = .file(data.prefix(Int(length)), runs: runs)
          state.events.append("reopen \(at) at \(length)")
          return true
        }
        return kept ? self.writing(at) : nil
      },
      read: { path in
        guard case .file(let data, _) = self.node(place(path)) else {
          return nil
        }
        return .bytes(data)
      },
      link: { path, target in self.make(.link(target), at: place(path), "link") },
      settle: { path, item, _ in
        let at = place(path)
        return self.state.withLock { state in
          state.settled[at] = item
          state.events.append("settle \(at)")
          if case .file(let data, _) = state.nodes[at], case .file(_, let runs) = item {
            state.nodes[at] = .file(data, runs: runs)
          }
          return true
        }
      },
      discard: {
        self.state.withLock { state in
          state.nodes = state.nodes.filter { $0.key != root && !$0.key.hasPrefix(root + "/") }
          state.events.append("discard \(root)")
        }
      }
    )
  }

  private func writing(_ path: String) -> FileWrite {
    FileWrite(
      write: { bytes in self.append(bytes, at: path) },
      close: { true }
    )
  }

  private func children(of path: String) -> [String] {
    let prefix = path == "/" ? "/" : path + "/"
    return state.withLock { state in
      state.nodes.keys
        .filter { key in
          let rest = key.dropFirst(prefix.count)
          return key.hasPrefix(prefix) && !rest.contains("/") && key != path
        }
        .map { String($0.dropFirst(prefix.count)) }
    }
  }

  // Never replaces, and never makes anything whose folder isn't there.
  private func make(_ node: Node, at path: String, _ what: String) -> Bool {
    state.withLock { state in
      let folder = String(path[..<(path.lastIndex(of: "/") ?? path.startIndex)])
      guard state.nodes[path] == nil, state.nodes[folder] == .folder else {
        return false
      }
      state.nodes[path] = node
      state.events.append("\(what) \(path)")
      return true
    }
  }

  private func append(_ bytes: Data, at path: String) -> Bool {
    state.withLock { state in
      guard case .file(let data, let runs) = state.nodes[path] else {
        return false
      }
      state.nodes[path] = .file(data + bytes, runs: runs)
      return true
    }
  }
}

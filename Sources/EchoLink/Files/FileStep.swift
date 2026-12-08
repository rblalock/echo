import EchoWire
import Foundation

/// What the maker hands the sender, in the order it goes on the lane.
enum FileStep: Sendable, Equatable {
  /// One thing that goes as it is.
  enum Part: Sendable, Equatable {
    /// An entry.
    case entry(FileEntry)
    /// Bytes of the file whose entry came before: a run of its data, cut again into data as the pace says.
    case bytes(Data)
  }

  /// Where a transfer taken up goes on from, first, and the bytes of files the receiver holds from there.
  case from(FileFrom, handed: UInt64)
  /// Entries and file bytes that go as they are, and the bytes they come to on the lane.
  case plain([Part], size: Int)
  /// A block's header and its packed bytes, and how many bytes of files it holds.
  case packed(FileBlock, Data, files: Int)
  /// A file couldn't be read, or ended before its size, in what was dropped of this name: the transfer fails here,
  /// after the steps handed on before; the block being filled is dropped, as nothing of a failed transfer is kept.
  case unreadable(root: String?)

  /// The bytes it holds, which the way ahead bounds.
  var size: Int {
    switch self {
    case .plain(_, let size): size
    case .packed(_, let bytes, _): bytes.count
    case .from, .unreadable: 0
    }
  }

  /// Adds a part, joining file bytes to the run before them, so data between two entries is one run of bytes.
  ///
  /// - Parameters:
  ///   - part: The part.
  ///   - parts: The parts so far.
  static func add(_ part: Part, to parts: inout [Part]) {
    guard case .bytes(let more) = part, case .bytes = parts.last, case .bytes(var run) = parts.removeLast() else {
      parts.append(part)
      return
    }
    // Taken out first, so the run is appended to in place rather than copied whole for each piece.
    run.append(more)
    parts.append(.bytes(run))
  }

  /// Entries and data as parts, each run of data between two entries joined.
  ///
  /// - Parameter messages: The messages.
  /// - Returns: The parts; nil when a message is neither an entry nor data.
  static func parts(of messages: [FileMessage]) -> [Part]? {
    var parts: [Part] = []
    for message in messages {
      switch message {
      case .entry(let entry):
        add(.entry(entry), to: &parts)
      case .data(let data):
        add(.bytes(data.bytes), to: &parts)
      case .offer, .fetch, .accept, .refuse, .packed, .block, .done, .landed, .failed, .credit, .resume, .held, .from:
        return nil
      }
    }
    return parts
  }
}

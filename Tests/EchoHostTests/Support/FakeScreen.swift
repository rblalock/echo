import EchoWire
import Foundation
import Synchronization

@testable import EchoHost

/// A screen that sends the frames a test hands it, and counts what the session tells it.
final class FakeScreen: Sendable {
  let finished = Mutex(false)
  let acknowledged = Mutex(0)
  let probes = Mutex<[UInt64]>([])
  let dropped = Mutex<[UInt32]>([])
  let blocked = Mutex<[UInt64]>([])
  let sideSent = Mutex(0)
  let keyFrames = Mutex<[UInt32]>([])
  let starts = Mutex(0)
  /// How many times the picture was kept for a next session, and how many sessions took it over.
  let kept = Mutex(0)
  let handedOver = Mutex(0)
  private let keeps: Bool
  /// How many listings of the displays fail, as a busy capture service may, before they work.
  let failedListings = Mutex(0)
  /// How many listings find no display, as while the display sleeps, before they find one.
  let emptyListings = Mutex(0)
  private let output: AsyncStream<EncodedFrame>.Continuation
  private let frames: AsyncStream<EncodedFrame>
  private let notify: AsyncStream<Notice>.Continuation
  private let notices: AsyncStream<Notice>
  private let ids = Mutex<UInt32>(0)
  private let changes: AsyncStream<Void>
  private let change: AsyncStream<Void>.Continuation

  /// A screen, whose picture can be kept for the next session when `keeps`.
  init(keeps: Bool = false) {
    self.keeps = keeps
    (frames, output) = AsyncStream.makeStream()
    (notices, notify) = AsyncStream.makeStream()
    (changes, change) = AsyncStream.makeStream()
  }

  /// The displays changed, as a display is plugged in.
  func displaysChanged() {
    change.yield()
  }

  var capturing: Capturing {
    Capturing(
      displays: { () throws(HostError) in
        if Self.spend(self.failedListings) {
          throw .captureFailed
        }
        if Self.spend(self.emptyListings) {
          return Displays(firstOf: [])
        }
        return Displays(firstOf: [
          DisplayInfo(id: 1, name: "", pixelWidth: 3456, pixelHeight: 2234, pointWidth: 1728, pointHeight: 1117)
        ])
      },
      start: { viewport in
        self.starts.withLock { $0 += 1 }
        return StreamStarted(generation: 1, display: viewport.display, width: viewport.width, height: viewport.height)
      },
      acknowledged: { _, _ in self.acknowledged.withLock { $0 += 1 } },
      probed: { trip, _, _ in self.probes.withLock { $0.append(trip) } },
      dropped: { id in self.dropped.withLock { $0.append(id) } },
      blocked: { at in self.blocked.withLock { $0.append(at) } },
      sideSent: { bytes, _ in self.sideSent.withLock { $0 += bytes } },
      keyFrame: { generation in self.keyFrames.withLock { $0.append(generation) } },
      finish: {
        self.finished.withLock { $0 = true }
        self.output.finish()
        self.notify.finish()
        self.change.finish()
      },
      frames: frames,
      notices: notices,
      displayChanges: changes,
      keep: keeps ? keep : nil
    )
  }

  // Takes one of the listings a count holds back, if any are left.
  private static func spend(_ left: borrowing Mutex<Int>) -> Bool {
    left.withLock { left in
      defer { left = max(0, left - 1) }
      return left > 0
    }
  }

  // The same screen kept for the next session, counted.
  private var keep: @Sendable () async -> Kept {
    {
      self.kept.withLock { $0 += 1 }
      return Kept(
        finish: { self.finished.withLock { $0 = true } },
        handOver: {
          self.handedOver.withLock { $0 += 1 }
          return self.capturing
        }
      )
    }
  }

  func send(isKey: Bool, units: Data = Data([0, 0, 0, 1, 2])) {
    let id = ids.withLock { id in
      id += 1
      return id
    }
    output.yield(
      EncodedFrame(
        id: id,
        generation: 1,
        qp: 30,
        isKey: isKey,
        isSharpening: false,
        parameterSets: isKey ? [Data([1])] : [],
        units: units,
        capturedAt: 1,
        encodedAt: 2
      )
    )
  }

  func stop(with notice: Notice) {
    notify.yield(notice)
  }
}

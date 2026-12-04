/// Where one transfer's time went, for its log line, so a slow transfer says what held it.
///
/// On the sender: waiting for credit, waiting for the pace, inside a send, waiting for the maker's blocks, and how
/// long credit took to come back for the last byte it covered, which is exact only while credit holds the sender back:
/// credit is read only while it waits for it. On the receiver: waiting for the next message, writing, unpacking
/// blocks, and how many credits went back.
struct FileTimes {
  private let began = ContinuousClock.now
  /// Waiting: for credit on the sender, for the next message on the receiver.
  var waiting = Duration.zero
  /// Waiting for the pace, on the sender.
  var pacing = Duration.zero
  /// Inside a send on the sender, writing on the receiver.
  var handing = Duration.zero
  /// Waiting for the maker's next step, on the sender.
  var making = Duration.zero
  /// Unpacking blocks, on the receiver; part of handing.
  var unpacking = Duration.zero
  /// Credits sent back, on the receiver.
  var credits = 0
  private var loops: [Duration] = []
  // What was sent, as a running total of credit cost, and when each piece left, until credit covers it.
  private var out: [(total: Int, at: ContinuousClock.Instant)] = []
  private var sent = 0
  private var credited = 0

  /// A message of this cost was handed to the link.
  ///
  /// - Parameter cost: Its credit cost; nothing for messages that cost none.
  mutating func left(_ cost: Int) {
    guard cost > 0 else {
      return
    }
    sent += cost
    out.append((sent, .now))
  }

  /// Credit came back: the time since the last byte it covers left is one loop.
  ///
  /// - Parameter bytes: The credit.
  mutating func given(_ bytes: Int) {
    credited += bytes
    var last: ContinuousClock.Instant?
    while let first = out.first, first.total <= credited {
      last = first.at
      out.removeFirst()
    }
    if let last {
      loops.append(.now - last)
    }
  }

  /// The sender's line: what it waited on, and how long credit took to come back.
  var sending: String {
    let sorted = loops.sorted()
    let middle = sorted.isEmpty ? Duration.zero : sorted[sorted.count / 2]
    let high = sorted.isEmpty ? Duration.zero : sorted[sorted.count * 95 / 100]
    return "in \(Self.ms(.now - began)) ms: credit \(Self.ms(waiting)) ms, pace \(Self.ms(pacing)) ms, "
      + "send \(Self.ms(handing)) ms, blocks \(Self.ms(making)) ms; "
      + "credit back p50 \(Self.ms(middle)) ms, p95 \(Self.ms(high)) ms, "
      + "\(loops.count) loops"
  }

  /// The receiver's line: what it waited on, how long it wrote, and how much of that was unpacking.
  var receiving: String {
    "in \(Self.ms(.now - began)) ms: waiting \(Self.ms(waiting)) ms, writing \(Self.ms(handing)) ms, "
      + "unpacking \(Self.ms(unpacking)) ms, \(credits) credits"
  }

  private static func ms(_ duration: Duration) -> Int {
    Int(duration / .milliseconds(1))
  }
}

import EchoWire

/// Tells input that waited out a stall from input sent now. The two Macs' clocks differ, so an arrival's delay (its
/// arrival here minus its send time there) means something only against the quickest delay seen: input that arrives
/// more than a second behind that waited somewhere, and the person has moved on, so posting it now would type into
/// whatever is in front by then. Letting go of a key or a button, or ending a scroll, is always posted, so nothing
/// stays down. Frame acknowledgements set the quickest delay too: they ride the same lane from the same clock, and a
/// picture always comes before control, so the first input is already judged.
struct InputFreshness {
  // A queue on a bad Wi-Fi link adds a few hundred milliseconds; a stall adds seconds.
  static let late: UInt64 = 1_000_000_000
  // The two clocks drift apart by a few milliseconds a minute, so each minute the quickest becomes the quickest
  // fresh delay of that minute, which also follows a path that has become slower for good.
  private static let renewEvery: UInt64 = 60_000_000_000

  private var quickest: (delay: UInt64, at: UInt64)?
  private var quickestThisMinute: UInt64?
  // An unbroken run of late arrivals: when it began, and its quickest delay. A stall's backlog arrives at once, so a
  // run that goes on for longer than `late` is no backlog: the viewer's clock jumped, as it does when its Mac sleeps
  // and wakes, and the run's quickest delay becomes the usual one.
  private var lateRun: (since: UInt64, last: UInt64, quickest: UInt64)?

  /// Notes a frame acknowledgement, which says how long the lane takes without being posted.
  ///
  /// - Parameters:
  ///   - ack: The acknowledgement; its receive time is on the viewer's clock.
  ///   - arrived: When it arrived, in nanoseconds of this Mac's host time.
  mutating func heard(_ ack: FrameAck, arrived: UInt64) {
    _ = isLate(delay: arrived &- ack.received, at: arrived)
  }

  /// Whether to post a message that arrived now.
  ///
  /// - Parameters:
  ///   - message: The message.
  ///   - arrived: When it arrived, in nanoseconds of this Mac's host time.
  /// - Returns: False only for late input that doesn't let go of anything.
  mutating func admits(_ message: InputMessage, arrived: UInt64) -> Bool {
    guard let sent = message.sent else {
      return true
    }
    return !isLate(delay: arrived &- sent, at: arrived) || message.releases
  }

  // Delays are compared by their signed difference, which stays right when one wraps around zero.
  private mutating func isLate(delay: UInt64, at: UInt64) -> Bool {
    guard let quickest else {
      self.quickest = (delay, at)
      return false
    }
    let behind = Int64(bitPattern: delay &- quickest.delay)
    guard behind <= Int64(Self.late) else {
      return stillLate(delay: delay, at: at)
    }
    lateRun = nil
    if behind < 0 {
      self.quickest = (delay, at)
      quickestThisMinute = nil
    } else if at >= quickest.at + Self.renewEvery {
      self.quickest = (quickestThisMinute ?? delay, at)
      quickestThisMinute = nil
    } else if Int64(bitPattern: delay &- (quickestThisMinute ?? delay)) <= 0 {
      quickestThisMinute = delay
    }
    return false
  }

  private mutating func stillLate(delay: UInt64, at: UInt64) -> Bool {
    // A run is unbroken only while its arrivals keep coming: two lates more than `late` apart, as two stalls on a still
    // screen, are two runs, not one clock jump.
    guard let run = lateRun, at < run.last + Self.late else {
      lateRun = (at, at, delay)
      return true
    }
    let runQuickest = Int64(bitPattern: delay &- run.quickest) < 0 ? delay : run.quickest
    guard at >= run.since + Self.late else {
      lateRun = (run.since, at, runQuickest)
      return true
    }
    lateRun = nil
    quickest = (runQuickest, at)
    quickestThisMinute = nil
    return Int64(bitPattern: delay &- runQuickest) > Int64(Self.late)
  }
}

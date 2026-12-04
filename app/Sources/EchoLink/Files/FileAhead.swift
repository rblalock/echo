import EchoWire

/// The way from the maker to the sender: steps one way, the bytes the sender took the other. The maker hands a step
/// on, then waits while a block's worth of bytes waits untaken, so what waits made ahead holds under two blocks' worth
/// of bytes: two blocks that go as they are, or many packed ones, such as about twenty of a log packed twentyfold.
/// Credit, inside one Mac, with no lock and no continuation of its own.
struct FileAhead: Sendable {
  /// The maker's end, used in its task alone.
  struct Maker {
    private let stepping: AsyncStream<FileStep>.Continuation
    private var taken: AsyncStream<Int>.Iterator
    private var waiting = 0

    fileprivate init(stepping: AsyncStream<FileStep>.Continuation, taken: AsyncStream<Int>) {
      self.stepping = stepping
      self.taken = taken.makeAsyncIterator()
    }

    /// Hands a step on, then waits until less than a block's worth waits untaken.
    ///
    /// - Parameter step: The step.
    /// - Returns: False once the sender closed the way, or this task was cancelled: the maker stops.
    mutating func hand(_ step: FileStep) async -> Bool {
      guard case .enqueued = stepping.yield(step) else {
        return false
      }
      waiting += step.size
      while waiting >= FileAhead.most {
        guard let took = await taken.next(isolation: #isolation) else {
          return false
        }
        waiting -= took
      }
      return true
    }

    /// Every step was handed on.
    func finish() {
      stepping.finish()
    }
  }

  /// The sender's end, used in its task alone.
  struct Taker {
    private var steps: AsyncStream<FileStep>.Iterator
    private let taking: AsyncStream<Int>.Continuation

    fileprivate init(steps: AsyncStream<FileStep>, taking: AsyncStream<Int>.Continuation) {
      self.steps = steps.makeAsyncIterator()
      self.taking = taking
    }

    /// Takes the next step, waiting for the maker.
    ///
    /// - Returns: The step; nil once the maker finished, or this task was cancelled.
    mutating func next() async -> FileStep? {
      guard let step = await steps.next(isolation: #isolation) else {
        return nil
      }
      taking.yield(step.size)
      return step
    }
  }

  /// The bytes of steps that may wait untaken before the maker stops to wait: one block's worth, of however many
  /// steps.
  static let most = FileBlock.longest

  private let steps: AsyncStream<FileStep>
  private let stepping: AsyncStream<FileStep>.Continuation
  private let taken: AsyncStream<Int>
  private let taking: AsyncStream<Int>.Continuation

  /// An empty way.
  init() {
    (steps, stepping) = AsyncStream.makeStream()
    (taken, taking) = AsyncStream.makeStream()
  }

  /// The maker's end; take it once.
  func maker() -> Maker {
    Maker(stepping: stepping, taken: taken)
  }

  /// The sender's end; take it once.
  func taker() -> Taker {
    Taker(steps: steps, taking: taking)
  }

  /// The sender is done with the way: a maker waiting for room stops at once, and one packing stops at its next step.
  func close() {
    stepping.finish()
    taking.finish()
  }
}

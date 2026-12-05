/// The two Macs' clocks lined up from recent probes: the one with the shortest round trip decides, since the less
/// time a probe spent travelling, the less its two halves can differ.
struct ClockAlignment {
  // Three seconds of probes at one every 50 ms: enough to ride out a busy moment, short enough that the round trip
  // shown is the link's now.
  private static let kept = 60

  private var samples: [ClockSample] = []

  /// Adds a probe's reply.
  ///
  /// - Parameter sample: The sample.
  mutating func add(_ sample: ClockSample) {
    samples.append(sample)
    if samples.count > Self.kept {
      samples.removeFirst(samples.count - Self.kept)
    }
  }

  private var best: ClockSample? {
    samples.min { $0.roundTrip < $1.roundTrip }
  }

  /// The typical round trip lately: the median, which is what a frame or an acknowledgement meets.
  var roundTrip: Duration? {
    let trips = samples.map(\.roundTrip)
      .sorted()
    return trips.isEmpty ? nil : trips[trips.count / 2]
  }

  /// How far the other Mac's clock is ahead of this one's, once known.
  var offset: Int64? {
    best?.offset
  }
}

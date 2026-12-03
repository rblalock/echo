extension StatsSummary {
  /// One line for the log: frames a second, screen to screen, each stage, data a second, the QP and late frames.
  var logLine: String {
    let stages: [(String, Duration?)] = [
      ("glass", glass),
      ("slowest", glassSlowest),
      ("encode", encode),
      ("network", network),
      ("decode", decode),
      ("present", present),
    ]
    let times = stages.map { name, time in "\(name) " + (time.map { "\(Self.milliseconds($0)) ms" } ?? "-") }
    return
      "\(framesPerSecond) fps, \(times.joined(separator: ", ")), \(bytesPerSecond / 1_000) KB/s, QP \(qp), late \(late)"
  }

  private static func milliseconds(_ duration: Duration) -> Int {
    let count = duration / .milliseconds(1)
    return Int(count.rounded())
  }
}

import Darwin

/// This Mac's host time in nanoseconds: the clock ScreenCaptureKit stamps frames with, which stops while the Mac
/// sleeps. Every time on the wire is on it.
public enum HostTime {
  /// Now.
  public static func now() -> UInt64 {
    clock_gettime_nsec_np(CLOCK_UPTIME_RAW)
  }
}

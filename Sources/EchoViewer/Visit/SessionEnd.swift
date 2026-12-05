import EchoLink

/// How one of a visit's sessions ended, and how long it had lasted once the Mac let this one in.
public enum SessionEnd: Sendable {
  /// Its link ended, and why; `inFor` is nil when the Mac never let this one in.
  case ended(LinkError, inFor: Duration?)
  /// Its link stayed silent past every standby dialled each second, and was given up.
  case givenUp(inFor: Duration)
  /// Its link went silent and a standby link to the same Mac connected meanwhile: the next session runs on it.
  case handedOver(Link, inFor: Duration)
}

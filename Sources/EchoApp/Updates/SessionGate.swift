import EchoHost

/// What the updater asks of the app's sessions and of the person: whether it may install now, to close Echo to new
/// sessions once it may, and to open it again if the install doesn't happen.
struct SessionGate {
  /// Whether no session is open or winding down, here or from here. Observable, so an install waits on it without
  /// asking again and again.
  let isIdle: () -> Bool
  /// Whether the person is at this Mac: its screen unlocked and awake, and this account in front. Observable.
  let isPresent: () -> Bool
  /// Closes Echo to new sessions if it is still idle, or says when to ask again.
  let close: () async -> IdleAnswer
  /// Opens Echo to sessions again, with sharing as the person left it.
  let resume: () -> Void
}

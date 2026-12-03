import EchoWire

extension Admission {
  /// The shared Mac's side: answers the hello and, for a viewer it doesn't know, pairs once the person allows it.
  ///
  /// When the viewer is of another version, it is welcomed with this one, so it can say which to update, and refused.
  ///
  /// - Parameters:
  ///   - link: The new link.
  ///   - name: This Mac's name.
  ///   - paired: Whether the viewer may already connect here.
  ///   - approval: Decides about a new viewer.
  ///   - pause: The clock's sleep, which every deadline here waits on.
  /// - Returns: The viewer's name.
  /// - Throws: ``LinkError/declined(_:)`` when pairing isn't allowed, ``LinkError/otherVersion(newer:)``,
  ///   ``LinkError/garbled`` or ``LinkError/closed`` when the viewer can't be let in, ``LinkError/pairedMacsUnsaved``
  ///   when it was allowed but couldn't be saved, and was told no.
  public static func admit(
    _ link: Link,
    as name: String,
    paired: Bool,
    approval: Approval,
    pause: @escaping @Sendable (Duration) async throws -> Void
  ) async throws(LinkError) -> String {
    let first: ControlMessage
    do {
      first = try await nextMessage(on: link, pause: pause)
    } catch .otherVersion(let newer) {
      try await link.control.send(.welcome(Welcome(name: name, paired: false)))
      throw .otherVersion(newer: newer)
    }
    guard case .hello(let hello) = first else {
      throw .garbled
    }
    // A Mac that gives no name is still named in the prompt, the banner and the list.
    let viewer = Self.named(hello.name)
    try await link.control.send(.welcome(Welcome(name: name, paired: paired)))
    guard !paired else {
      link.cleared()
      return viewer
    }
    guard case .pairCommit(let commit) = try await nextMessage(on: link, pause: pause) else {
      throw .garbled
    }
    guard await approval.begin() else {
      try await link.control.send(.pairResult(PairResult(allowed: false)))
      throw .declined(viewer)
    }
    // The one exchange at a time, which `begin` limited: it waits on the person, not at the door.
    link.cleared()
    let value = PairingBytes.random()
    try await link.control.send(.pairValue(PairValue(value: value)))
    guard case .pairReveal(let reveal) = try await nextMessage(on: link, pause: pause),
      PairingCode.reveals(reveal.value, commit.commitment)
    else {
      throw .garbled
    }
    let code = PairingCode(host: link.local, viewer: link.peer, hostValue: value, viewerValue: reveal.value)
    guard try await decision(PairingRequest(name: viewer, code: code), approval.ask, while: link) else {
      try await link.control.send(.pairResult(PairResult(allowed: false)))
      throw .declined(viewer)
    }
    do {
      try await approval.remember(viewer)
    } catch {
      try await link.control.send(.pairResult(PairResult(allowed: false)))
      throw error
    }
    try await link.control.send(.pairResult(PairResult(allowed: true)))
    return viewer
  }

  private static func nextMessage(
    on link: Link,
    pause: @escaping @Sendable (Duration) async throws -> Void
  ) async throws(LinkError) -> ControlMessage {
    try await withDeadline(answerLimit, failure: .closed, pause: pause) { () async throws(LinkError) in
      try await link.control.receive(longest: unpairedLongest)
    }
  }

  // The viewer leaving ends the request. Nothing reads the lane meanwhile: a cancelled receive would end it.
  private static func decision(
    _ request: PairingRequest,
    _ ask: @escaping @Sendable (PairingRequest) async -> Bool,
    while link: Link
  ) async throws(LinkError) -> Bool {
    do {
      return try await withThrowingTaskGroup(of: Bool.self) { group in
        group.addTask {
          await ask(request)
        }
        group.addTask {
          await link.untilClosed()
          throw LinkError.closed
        }
        defer { group.cancelAll() }
        guard let allowed = try await group.next() else {
          throw LinkError.closed
        }
        return allowed
      }
    } catch let error as LinkError {
      throw error
    } catch {
      throw .closed
    }
  }
}

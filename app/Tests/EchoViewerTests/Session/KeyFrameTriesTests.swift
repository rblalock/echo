import Testing

@testable import EchoViewer

struct KeyFrameTriesTests {
  @Test("a frame that fails asks for a key frame once, and only a key frame is drawn until one decodes")
  func asksOnce() {
    var tries = KeyFrameTries()
    tries.arrived(1)
    #expect(tries.failed(isKey: false) == .ask)
    #expect(tries.failed(isKey: false) == .wait)
    #expect(!tries.draws(isKey: false))
    #expect(tries.draws(isKey: true))
    tries.decoded(isKey: false)
    #expect(tries.awaiting)
    tries.decoded(isKey: true)
    #expect(!tries.awaiting)
    #expect(tries.draws(isKey: false))
  }

  @Test("a key frame that fails asks again, and five in one stream give the picture up")
  func givesUp() {
    var tries = KeyFrameTries()
    tries.arrived(1)
    for _ in 1..<KeyFrameTries.attempts {
      #expect(tries.failed(isKey: true) == .ask)
    }
    #expect(tries.failed(isKey: true) == .giveUp)
    #expect(!tries.draws(isKey: false))
  }

  @Test("a new stream gets its own tries, read off its frames; the same stream again keeps its count")
  func newStream() {
    var tries = KeyFrameTries()
    tries.arrived(1)
    for _ in 1..<KeyFrameTries.attempts {
      _ = tries.failed(isKey: true)
    }
    tries.arrived(1)
    #expect(tries.failed(isKey: true) == .giveUp)
    tries.arrived(2)
    #expect(tries.failed(isKey: true) == .ask)
  }

  @Test("a key frame that decodes starts the count again")
  func decodedResets() {
    var tries = KeyFrameTries()
    tries.arrived(1)
    for _ in 1..<KeyFrameTries.attempts {
      _ = tries.failed(isKey: true)
    }
    tries.decoded(isKey: true)
    #expect(tries.failed(isKey: true) == .ask)
  }
}

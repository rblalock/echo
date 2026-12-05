import CryptoKit
import EchoLink
import EchoTestSupport
import Foundation
import Testing

@testable import EchoHost

struct WarmCaptureTests {
  private let viewer = KeyHash(bytes: Data(SHA256.hash(data: Data("viewer".utf8))))
  private let other = KeyHash(bytes: Data(SHA256.hash(data: Data("other".utf8))))

  @Test("a kept picture goes once to its viewer's next session, and is given back to stop for anyone else")
  func taken() async {
    var warm = WarmCapture()
    let (first, firstStopped) = Self.kept()
    _ = warm.keep(first, for: viewer, showingPointer: false, timer: Task {})
    let (taken, unfit) = warm.take(for: viewer, showingPointer: false)
    #expect(taken != nil && unfit == nil)
    #expect(warm.take(for: viewer, showingPointer: false).taken == nil)
    _ = warm.keep(first, for: viewer, showingPointer: false, timer: Task {})
    let unfitForOther = warm.take(for: other, showingPointer: false).unfit
    await unfitForOther?.finish()
    #expect(firstStopped.last == true)
  }

  @Test("a newer keeping gives back the picture it takes the place of, and cancels its timer")
  func replaced() async {
    var warm = WarmCapture()
    let (first, firstStopped) = Self.kept()
    let (second, secondStopped) = Self.kept()
    let timer = Task {}
    _ = warm.keep(first, for: viewer, showingPointer: false, timer: timer)
    let replaced = warm.keep(second, for: viewer, showingPointer: false, timer: Task {})
    await replaced?.finish()
    #expect(firstStopped.last == true)
    #expect(secondStopped.last != true)
    #expect(timer.isCancelled)
  }

  @Test("the person stopping or forgetting a viewer stops only the picture kept for that viewer")
  func cleared() {
    var warm = WarmCapture()
    let (first, _) = Self.kept()
    _ = warm.keep(first, for: viewer, showingPointer: false, timer: Task {})
    #expect(warm.clear(for: other) == nil)
    #expect(warm.clear(for: viewer) != nil)
  }

  private static func kept() -> (Kept, Recorder<Bool>) {
    let screen = FakeScreen()
    let stopped = Recorder<Bool>()
    return (Kept(finish: { stopped.record(true) }, handOver: { screen.capturing }), stopped)
  }
}

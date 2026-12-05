import Foundation
import Testing

@testable import EchoViewer

struct PromiseKeepingTests {
  private static func url(_ path: String) -> URL {
    URL(filePath: path)
  }

  @Test("the first promise asked for starts the fetch, and those after it wait for it")
  func firstStarts() {
    var keeping = PromiseKeeping<Int>()
    guard case .wait(true) = keeping.ask(0, at: Self.url("/to/a"), handler: 0),
      case .wait(false) = keeping.ask(1, at: Self.url("/to/b"), handler: 1)
    else {
      Issue.record("the asks didn't wait, the first starting the fetch")
      return
    }
  }

  @Test("what came is kept for each promise asked for, in order, and one asked for later is kept at once")
  func keptAsItCame() {
    var keeping = PromiseKeeping<Int>()
    _ = keeping.ask(1, at: Self.url("/to/b"), handler: 11)
    _ = keeping.ask(0, at: Self.url("/to/a"), handler: 10)
    let kept = keeping.arrive([Self.url("/in/a"), Self.url("/in/b"), Self.url("/in/c")])
    #expect(kept.map(\.handler) == [10, 11])
    #expect(kept.map(\.item) == [Self.url("/in/a"), Self.url("/in/b")])
    #expect(kept.map(\.place) == [Self.url("/to/a"), Self.url("/to/b")])
    guard case .keep(let late) = keeping.ask(2, at: Self.url("/to/c"), handler: 12) else {
      Issue.record("a promise asked for after what came wasn't kept at once")
      return
    }
    #expect(late == Self.url("/in/c"))
    guard case .fail = keeping.ask(3, at: Self.url("/to/d"), handler: 13) else {
      Issue.record("a promise nothing came for didn't fail")
      return
    }
  }

  @Test("once the fetch fails, each promise asked for fails, once, and any asked for later fails at once")
  func failsOnce() {
    var keeping = PromiseKeeping<Int>()
    _ = keeping.ask(0, at: Self.url("/to/a"), handler: 10)
    #expect(keeping.fail() == [10])
    #expect(keeping.fail().isEmpty)
    guard case .fail = keeping.ask(1, at: Self.url("/to/b"), handler: 11) else {
      Issue.record("a promise asked for after the fetch failed didn't fail")
      return
    }
  }
}

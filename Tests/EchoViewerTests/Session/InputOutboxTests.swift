import EchoWire
import Testing

@testable import EchoViewer

struct InputOutboxTests {
  @Test("a waiting pointer move is replaced by a newer one, but never jumps a key, and acknowledgements stay")
  func merges() async throws {
    let outbox = InputOutbox()
    let first = try #require(Pointer(x: 1, y: 1, buttons: []))
    let second = try #require(Pointer(x: 2, y: 2, buttons: []))
    let third = try #require(Pointer(x: 3, y: 3, buttons: []))
    let key = try #require(Key(code: 0, down: true, modifiers: []))
    let ack = FrameAck(id: 1, received: 1)
    outbox.put(.pointer(first))
    outbox.put(.pointer(second))
    outbox.put(.key(key))
    outbox.put(.pointer(third))
    outbox.put(.frameAck(ack))
    var sent: [InputMessage] = []
    for _ in 0..<4 {
      if let message = await outbox.next() {
        sent.append(message)
      }
    }
    #expect(sent == [.pointer(second), .key(key), .pointer(third), .frameAck(ack)])
  }

  @Test("a closed outbox ends the reader")
  func closes() async {
    let outbox = InputOutbox()
    outbox.close()
    #expect(await outbox.next() == nil)
  }

  @Test("a waiting pointer move is replaced across acknowledgements queued after it")
  func acrossAcks() async throws {
    let outbox = InputOutbox()
    let first = try #require(Pointer(x: 1, y: 1, buttons: []))
    let second = try #require(Pointer(x: 2, y: 2, buttons: []))
    let ack = FrameAck(id: 1, received: 1)
    outbox.put(.pointer(first))
    outbox.put(.frameAck(ack))
    outbox.put(.pointer(second))
    var sent: [InputMessage] = []
    for _ in 0..<2 {
      if let message = await outbox.next() {
        sent.append(message)
      }
    }
    #expect(sent == [.pointer(second), .frameAck(ack)])
  }

  @Test("replacing what waits drops it, and the replacement goes before anything put after, even to a reader waiting")
  func replaceWaiting() async throws {
    let outbox = InputOutbox()
    outbox.put(.key(try #require(Key(code: 1, down: true, modifiers: []))))
    outbox.replaceWaiting(with: .letGo(LetGo()))
    outbox.put(.key(try #require(Key(code: 2, down: true, modifiers: []))))
    guard case .letGo = await outbox.next(), case .key(let key) = await outbox.next() else {
      Issue.record("the replacement didn't go first")
      return
    }
    #expect(key.code == 2)
    async let waiting = outbox.next()
    await Task.yield()
    outbox.replaceWaiting(with: .letGo(LetGo()))
    guard case .letGo = await waiting else {
      Issue.record("a waiting reader didn't get the replacement")
      return
    }
  }
}

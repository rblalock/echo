import Foundation
import Testing

@testable import EchoWire

struct WireTextTests {
  @Test("a name longer than the field is cut at a character boundary and still reads back")
  func longName() throws {
    let hello = ControlMessage.hello(Hello(name: String(repeating: "é", count: 200)))
    let bytes = hello.encoded()
    let decoded = try ControlMessage.decode(kind: Hello.kind, body: bytes.dropFirst(Framing.headerSize))
    #expect(decoded == .hello(Hello(name: String(repeating: "é", count: 127))))
  }

  @Test("what a reader would refuse is dropped when written, so every name sent reads back")
  func cleaned() throws {
    let hello = ControlMessage.hello(Hello(name: "Work\u{202E}\nMac"))
    let bytes = hello.encoded()
    let decoded = try ControlMessage.decode(kind: Hello.kind, body: bytes.dropFirst(Framing.headerSize))
    #expect(decoded == .hello(Hello(name: "WorkMac")))
  }
}

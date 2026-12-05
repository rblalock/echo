#if DEBUG
  import Testing

  @testable import EchoApp

  struct RelayTests {
    @Test("a relay is named as a host and a port, and anything else names none")
    func named() {
      #expect(Relay("127.0.0.1:7679")?.host == "127.0.0.1")
      #expect(Relay("127.0.0.1:7679")?.port == 7679)
      #expect(Relay("127.0.0.1") == nil)
      #expect(Relay(":7679") == nil)
      #expect(Relay("127.0.0.1:0") == nil)
      #expect(Relay("127.0.0.1:port") == nil)
    }
  }
#endif

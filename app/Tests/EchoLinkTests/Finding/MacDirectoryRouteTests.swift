import Testing

@testable import EchoLink

struct MacDirectoryRouteTests {
  @Test(
    "a Mac found on the tailnet is reached over it, one found on this network over that, and one not found has none"
  )
  func routes() {
    let directory = MacDirectory(
      paired: [],
      onTailnet: [FoundMac(name: "work", address: "work.ts.net", online: true)],
      onNetwork: [FoundMac(name: "studio", address: "Studio.local", online: true)]
    )
    #expect(directory.route(to: "work.ts.net") == .tailnet)
    #expect(directory.route(to: "Studio.local") == .network)
    #expect(directory.route(to: "away.ts.net") == nil)
  }
}

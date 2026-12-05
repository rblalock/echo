import Testing

@testable import EchoLink

struct NearbyTests {
  @Test("this Mac is left out of the Macs nearby, whatever the case of its host name")
  func leavesOutThisMac() {
    let found = [
      FoundMac(advertised: "Home", host: "Home.local"),
      FoundMac(advertised: "studio", host: "studio.local"),
    ]
    .compactMap { $0 }
    let others = Nearby.others(found, skipping: "Home.local")
    #expect(others.map(\.address) == ["studio.local"])
  }

  @Test("at most 32 Macs nearby are listed, however many adverts a network sends")
  func most() {
    let found = (0..<100)
      .map { FoundMac(name: "mac\($0)", address: "mac\($0).local", online: true) }
    #expect(Nearby.others(found, skipping: nil).count == Nearby.most)
  }
}

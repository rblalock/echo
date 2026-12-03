import Foundation
import Testing

@testable import EchoLink

struct FoundMacTests {
  private let status = Data(
    """
    {"Self": {"DNSName": "viewer.example.ts.net."},
     "Peer": {
       "a": {"DNSName": "studio.example.ts.net.", "OS": "macOS", "Online": false, "HostName": "Someone"},
       "b": {"DNSName": "phone.example.ts.net.", "OS": "iOS", "Online": true},
       "c": {"DNSName": "work.example.ts.net.", "OS": "macOS", "Online": true},
       "d": {"DNSName": "", "OS": "macOS", "Online": true}
     }}
    """.utf8
  )

  @Test("only Macs are listed, by their tailnet name, online first, ready to dial")
  func macs() {
    #expect(
      FoundMac.macs(inTailscaleStatus: status) == [
        FoundMac(name: "work", address: "work.example.ts.net", online: true),
        FoundMac(name: "studio", address: "studio.example.ts.net", online: false),
      ]
    )
  }

  @Test("this Mac is left out of the Macs nearby, whatever the case of its host name")
  func leavesOutThisMac() {
    let found = [
      FoundMac(advertised: "issBook", host: "issBook.local"),
      FoundMac(advertised: "studio", host: "studio.local"),
    ]
    .compactMap { $0 }
    let others = Nearby.others(found, skipping: "issBook.local")
    #expect(others.map(\.address) == ["studio.local"])
  }
}

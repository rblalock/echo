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

  @Test("a tailnet peer missing a field is left out or read as offline, and the other Macs are still listed")
  func missingFields() {
    let status = Data(
      """
      {"Peer": {
         "a": {"DNSName": "studio.example.ts.net.", "OS": "macOS"},
         "b": {"DNSName": "unknown.example.ts.net.", "Online": true},
         "c": {"OS": "macOS", "Online": true},
         "d": {"DNSName": "work.example.ts.net.", "OS": "macOS", "Online": true}
       }}
      """.utf8
    )
    #expect(
      FoundMac.macs(inTailscaleStatus: status) == [
        FoundMac(name: "work", address: "work.example.ts.net", online: true),
        FoundMac(name: "studio", address: "studio.example.ts.net", online: false),
      ]
    )
  }

  @Test("a tailnet name that isn't a host name is left out, as an advert's would be")
  func badTailnetNames() {
    let status = Data(
      """
      {"Peer": {
         "a": {"DNSName": "my studio.example.ts.net.", "OS": "macOS", "Online": true},
         "b": {"DNSName": "studio/work.example.ts.net.", "OS": "macOS", "Online": true},
         "c": {"DNSName": "work.example.ts.net.", "OS": "macOS", "Online": true}
       }}
      """.utf8
    )
    #expect(
      FoundMac.macs(inTailscaleStatus: status) == [
        FoundMac(name: "work", address: "work.example.ts.net", online: true)
      ]
    )
  }

  @Test("an advert whose host isn't a host name is left out: empty, with a slash, or longer than 253 characters")
  func badHosts() {
    #expect(FoundMac(advertised: "studio", host: "") == nil)
    #expect(FoundMac(advertised: "studio", host: "studio/local") == nil)
    #expect(FoundMac(advertised: "studio", host: String(repeating: "a", count: 254)) == nil)
    #expect(FoundMac(advertised: "studio", host: String(repeating: "a", count: 253)) != nil)
  }

  @Test("an advert's name is cleaned as any name shown before the Mac is trusted, and its host is lowercased")
  func cleanedName() {
    let found = FoundMac(advertised: "\u{202E}Studio", host: "Studio.local")
    #expect(found == FoundMac(name: "Studio", address: "studio.local", online: true))
  }
}

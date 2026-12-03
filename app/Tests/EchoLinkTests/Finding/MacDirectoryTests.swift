import Foundation
import Testing

@testable import EchoLink

struct MacDirectoryTests {
  private static let key = KeyHash(bytes: Data(repeating: 3, count: 32))
  private static let other = KeyHash(bytes: Data(repeating: 4, count: 32))

  private static func directory(
    paired: [PairedMac] = [],
    tailnet: [FoundMac] = [],
    network: [FoundMac] = [],
    answers: [String: KeyHash?] = [:]
  ) -> MacDirectory {
    var directory = MacDirectory(paired: paired, onTailnet: tailnet, onNetwork: network)
    for (address, key) in answers {
      directory.answered(address, with: key)
    }
    return directory
  }

  private static func opened(_ name: String, at address: String, key: KeyHash = key) -> PairedMac {
    PairedMac(name: name, address: address, key: key, mayConnectHere: false)
  }

  @Test("paired Macs are asked first, found or at the address each was opened at, then the others found online")
  func toAsk() {
    let found = [
      FoundMac(name: "isswork", address: "isswork.ts.net", online: true),
      FoundMac(name: "studio", address: "studio.ts.net", online: true),
      FoundMac(name: "phone", address: "phone.ts.net", online: false),
    ]
    let paired = [Self.opened("studio", at: "studio.ts.net"), Self.opened("air", at: "air.local")]
    let directory = Self.directory(paired: paired, tailnet: found)
    #expect(directory.toAsk() == ["studio.ts.net", "air.local", "isswork.ts.net"])
  }

  @Test("a look asks only so many Macs that aren't paired, also over its two rounds, so none holds a paired one back")
  func capped() {
    let numbers = 0..<100
    let many = numbers.map { FoundMac(name: "m\($0)", address: "m\($0).ts.net", online: true) }
    var directory = Self.directory(paired: [Self.opened("air", at: "air.local")], tailnet: many)
    let first = directory.toAsk()
    #expect(first.first == "air.local")
    #expect(first.count == MacDirectory.othersAsked + 1)
    directory.onNetwork = [FoundMac(name: "mini", address: "mini.local", online: true)]
    #expect(directory.toAsk(besides: Set(first)).isEmpty)
  }

  @Test("a Mac answering under its tailnet name and its local one is listed once, by the tailnet's")
  func unique() {
    let tailnet = [
      FoundMac(name: "isswork", address: "isswork.ts.net", online: true),
      FoundMac(name: "studio", address: "studio.ts.net", online: true),
    ]
    let network = [FoundMac(name: "IsmailShahverdiev", address: "ismailshahverdiev.local", online: true)]
    let answers = ["isswork.ts.net": Self.key, "ismailshahverdiev.local": Self.key, "studio.ts.net": Self.other]
    let directory = Self.directory(tailnet: tailnet, network: network, answers: answers)
    #expect(directory.found.map(\.name) == ["isswork", "studio"])
  }

  @Test("a Mac on the tailnet and on the local network is listed once, by the tailnet")
  func merged() {
    let tailnet = [FoundMac(name: "isswork", address: "isswork.tail1234.ts.net", online: true)]
    let network = [
      FoundMac(name: "Work MacBook", address: "isswork.local", online: true),
      FoundMac(name: "Studio", address: "studio.local", online: true),
    ]
    let directory = Self.directory(tailnet: tailnet, network: network)
    #expect(directory.found.map(\.address) == ["isswork.tail1234.ts.net", "studio.local"])
  }

  @Test("a Mac paired at its local name is the one found on the tailnet, by the first label of its host name")
  func sameAcrossNames() {
    let paired = Self.opened("isswork", at: "isswork.local")
    let directory = Self.directory(paired: [paired])
    #expect(directory.same(paired, FoundMac(name: "isswork", address: "isswork.tail1234.ts.net", online: true)))
    #expect(!directory.same(paired, FoundMac(name: "studio", address: "studio.tail1234.ts.net", online: true)))
  }

  @Test("two Macs of one name that answered with different keys are two Macs; one that answered with its own is one")
  func sameNameTwoMacs() {
    let paired = Self.opened("MacBook Pro", at: "macbook-pro.ts.net")
    let tailnet = [FoundMac(name: "MacBook Pro", address: "macbook-pro.ts.net", online: true)]
    let network = [FoundMac(name: "MacBook-Pro", address: "MacBook-Pro.local", online: true)]
    let two = Self.directory(
      paired: [paired],
      tailnet: tailnet,
      network: network,
      answers: ["macbook-pro.ts.net": Self.key, "MacBook-Pro.local": Self.other]
    )
    #expect(two.found.count == 2)
    #expect(!two.same(paired, network[0]))
    let one = Self.directory(
      paired: [paired],
      tailnet: tailnet,
      network: network,
      answers: ["macbook-pro.ts.net": Self.key, "MacBook-Pro.local": Self.key]
    )
    #expect(one.found.count == 1)
    #expect(one.same(paired, network[0]))
  }

  @Test("opening an address means the paired Mac that answered there, else the one stored there, else by name")
  func openingPaired() {
    let a = Self.opened("MacBook Pro", at: "macbook-pro.local")
    let b = Self.opened("MacBook Pro", at: "macbook-pro-2.local", key: Self.other)
    let found = [FoundMac(name: "MacBook Pro", address: "macbook-pro.local", online: true)]
    let swapped = Self.directory(paired: [a, b], tailnet: found, answers: ["macbook-pro.local": Self.other])
    #expect(swapped.opening("macbook-pro.local").expecting == Self.other)
    let unanswered = Self.directory(paired: [a, b], tailnet: found)
    #expect(unanswered.opening("macbook-pro.local").expecting == Self.key)
    #expect(unanswered.opening("studio.local").expecting == nil)
  }

  @Test("opening a Mac never paired dials it by the name it was found by, expecting no key")
  func openingFound() {
    let found = [FoundMac(name: "Studio", address: "studio.local", online: true)]
    let directory = Self.directory(network: found)
    #expect(directory.opening("studio.local") == ("Studio", nil))
  }

  @Test("a paired Mac and the same Mac on the tailnet are one Mac, named as paired, opened at the tailnet's address")
  func oneListed() {
    let paired = PairedMac(name: "Work", address: "isswork", key: Self.key, mayConnectHere: false)
    let found = FoundMac(name: "isswork", address: "isswork.tail.ts.net", online: true)
    let directory = Self.directory(paired: [paired], tailnet: [found], answers: ["isswork.tail.ts.net": Self.key])
    let listed = directory.listed
    #expect(listed.map(\.name) == ["Work"])
    #expect(listed.map(\.address) == ["isswork.tail.ts.net"])
    #expect(listed.first?.sharing == true)
    #expect(listed.first?.otherKey == false)
  }

  @Test("paired Macs are listed whether or not they answer; any other Mac only once it answers as sharing")
  func listedWhenSharing() {
    let paired = [Self.opened("air", at: "air"), Self.opened("studio", at: "studio", key: Self.other)]
    let found = [
      FoundMac(name: "air", address: "air.ts.net", online: false),
      FoundMac(name: "studio", address: "studio.ts.net", online: true),
      FoundMac(name: "isswork-rex", address: "isswork-rex.ts.net", online: true),
      FoundMac(name: "mini", address: "mini.ts.net", online: true),
    ]
    let mini = KeyHash(bytes: Data(repeating: 9, count: 32))
    let answers: [String: KeyHash?] = ["studio.ts.net": nil, "isswork-rex.ts.net": nil, "mini.ts.net": mini]
    let listed = Self.directory(paired: paired, tailnet: found, answers: answers).listed
    #expect(listed.map(\.name) == ["air", "studio", "mini"])
    #expect(listed.map(\.online) == [false, true, true])
    #expect(listed.map(\.sharing) == [nil, false, true])
  }

  @Test("another Mac with a paired Mac's name, which answered with its own key, is listed as itself")
  func sameNameOtherKey() {
    let paired = Self.opened("MacBook Pro", at: "macbook-pro.ts.net")
    let stranger = FoundMac(name: "MacBook-Pro", address: "MacBook-Pro.local", online: true)
    let directory = Self.directory(paired: [paired], network: [stranger], answers: ["MacBook-Pro.local": Self.other])
    #expect(directory.listed.map(\.id) == ["macbook-pro.ts.net", "MacBook-Pro.local"])
  }

  @Test("a Mac remembered only as one that opens this one is listed as found once it answers, with its own key")
  func rememberedHereOnly() {
    let visitor = PairedMac(name: "issBook", address: nil, key: Self.key, mayConnectHere: true)
    let found = FoundMac(name: "issBook", address: "issbook.ts.net", online: true)
    let directory = Self.directory(paired: [visitor], tailnet: [found], answers: ["issbook.ts.net": Self.key])
    #expect(directory.listed.map(\.id) == ["issbook.ts.net"])
  }

  @Test("a paired Mac answering at its own address with another key keeps its row, and says so")
  func otherKey() {
    let paired = Self.opened("isswork", at: "isswork.ts.net")
    let found = FoundMac(name: "isswork", address: "isswork.ts.net", online: true)
    let directory = Self.directory(paired: [paired], tailnet: [found], answers: ["isswork.ts.net": Self.other])
    #expect(directory.listed.map(\.id) == ["isswork.ts.net"])
    #expect(directory.listed.first?.otherKey == true)
  }

  @Test("a paired Mac whose address another paired Mac now answers at is away, and no two rows share an identity")
  func addressSwapped() {
    let a = Self.opened("MacBook Pro", at: "macbook-pro.local")
    let b = Self.opened("MacBook Pro", at: "macbook-pro-2.local", key: Self.other)
    let found = [FoundMac(name: "MacBook Pro", address: "macbook-pro.local", online: true)]
    let listed = Self.directory(paired: [a, b], tailnet: found, answers: ["macbook-pro.local": Self.other]).listed
    #expect(Set(listed.map(\.id)).count == listed.count)
    #expect(listed.compactMap(\.address) == ["macbook-pro.local"])
    #expect(listed.allSatisfy { !$0.otherKey })
  }

  @Test("Settings' other Macs leave out a Mac allowed here, by the key it answered with")
  func unpaired() {
    let visitor = PairedMac(name: "issBook", address: nil, key: Self.key, mayConnectHere: true)
    let found = [
      FoundMac(name: "issBook", address: "issbook.ts.net", online: true),
      FoundMac(name: "issBook", address: "issbook.local", online: true),
      FoundMac(name: "Studio", address: "studio.local", online: true),
    ]
    let answers: [String: KeyHash?] = [
      "issbook.ts.net": Self.key,
      "issbook.local": Self.other,
      "studio.local": KeyHash(bytes: Data(repeating: 9, count: 32)),
    ]
    let directory = Self.directory(paired: [visitor], tailnet: found, answers: answers)
    #expect(directory.unpaired.map(\.id) == ["issbook.local", "studio.local"])
  }

  @Test("a paired Mac off the tailnet but sharing on the local network is listed there, where it can be opened")
  func offTailnetOnNetwork() {
    let paired = Self.opened("isswork", at: "isswork.tail1234.ts.net")
    let offline = Self.directory(
      paired: [paired],
      tailnet: [FoundMac(name: "isswork", address: "isswork.tail1234.ts.net", online: false)],
      network: [FoundMac(name: "isswork", address: "isswork.local", online: true)],
      answers: ["isswork.local": Self.key]
    )
    #expect(offline.listed.map(\.address) == ["isswork.local"])
    #expect(offline.listed.first?.sharing == true)
    let silent = Self.directory(
      paired: [paired],
      tailnet: [FoundMac(name: "isswork", address: "isswork.tail1234.ts.net", online: true)],
      network: [FoundMac(name: "isswork", address: "isswork.local", online: true)],
      answers: ["isswork.tail1234.ts.net": nil, "isswork.local": Self.key]
    )
    #expect(silent.listed.map(\.address) == ["isswork.local"])
  }

  @Test("while the tailnet's address hasn't answered yet, the tailnet still lists the Mac")
  func tailnetFirst() {
    let directory = Self.directory(
      tailnet: [FoundMac(name: "isswork", address: "isswork.tail1234.ts.net", online: true)],
      network: [FoundMac(name: "isswork", address: "isswork.local", online: true)],
      answers: ["isswork.local": Self.key]
    )
    #expect(directory.found.map(\.address) == ["isswork.tail1234.ts.net"])
  }

  @Test("answers from addresses the last look didn't ask are forgotten, so no old Sharing stays")
  func forgetsAnswers() {
    var directory = Self.directory(answers: ["a.local": Self.key, "b.local": Self.other])
    directory.forgetAnswers(besides: ["a.local"])
    #expect(directory.isSharing("a.local") == true)
    #expect(directory.isSharing("b.local") == nil)
  }
}

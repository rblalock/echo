import Foundation
import Testing

@testable import EchoLink

struct ListChoiceTests {
  private let work = PairedMacs([
    PairedMac(name: "work", address: "work", key: KeyHash(bytes: Data(repeating: 1, count: 32)), mayConnectHere: true)
  ])

  @Test("a newer list in the Keychain is the list, and the file is saved again")
  func newerKept() {
    let choice = ListChoice(latest: 4, kept: .trusted(work, serial: 5), file: .trusted(PairedMacs(), serial: 4))
    #expect(choice == ListChoice(latest: 5, kept: .trusted(work, serial: 5), file: .absent))
    #expect(choice.start == .list(work, serial: 5))
  }

  @Test("a list an older Echo saved only to the file is the list, and the Keychain is saved again")
  func newerFile() {
    let choice = ListChoice(latest: 5, kept: .refused, file: .trusted(work, serial: 5))
    #expect(choice.start == .list(work, serial: 5))
    #expect(choice.behind)
  }

  @Test("copies that hold the same save agree, and one copy alone does when Echo keeps no file")
  func agree() {
    #expect(!ListChoice(latest: 3, kept: .trusted(work, serial: 3), file: .trusted(work, serial: 3)).behind)
    #expect(!ListChoice(latest: 3, kept: .trusted(work, serial: 3), file: nil).behind)
  }

  @Test("two saves under one serial go by the file's, the later one, and both copies are saved again")
  func sameSerial() {
    let choice = ListChoice(latest: 3, kept: .trusted(work, serial: 3), file: .trusted(PairedMacs(), serial: 3))
    #expect(choice.start == .list(PairedMacs(), serial: 3))
    #expect(choice.behind)
  }

  @Test("a file an uninstaller moved away, or one put back from before a change, gets the Keychain's list back")
  func fileBehind() {
    for file in [ListReading.absent, .refused] {
      let choice = ListChoice(latest: 3, kept: .trusted(work, serial: 3), file: file)
      #expect(choice.start == .list(work, serial: 3))
      #expect(choice.behind)
    }
  }

  @Test("a list gone from both copies while the serial says one was saved is lost, not read as no Macs")
  func missing() {
    #expect(ListChoice(latest: 3, kept: .absent, file: .absent).start == .lost(.missing))
  }

  @Test("no copy and no serial is a Mac that never saved a list")
  func neverSaved() {
    #expect(ListChoice(latest: 0, kept: .absent, file: .absent).start == .empty)
  }

  @Test("a copy that can't be trusted, with no trusted copy beside it, loses the list, and neither copy is written")
  func damaged() {
    #expect(ListChoice(latest: 3, kept: .refused, file: .absent).start == .lost(.damaged))
    let choice = ListChoice(latest: 3, kept: .absent, file: .refused)
    #expect(choice.start == .lost(.damaged))
    #expect(!choice.behind)
  }

  @Test("while the Keychain can't say what it holds, no Mac is let in, even by a trusted file, and nothing is saved")
  func keychainUnknown() {
    #expect(ListChoice(latest: 3, kept: .unknown, file: .trusted(work, serial: 3)) == .unanswered)
  }

  @Test("a file that can't be read now, with no trusted copy beside it, gives nothing up")
  func copyUnknown() {
    #expect(ListChoice(latest: 3, kept: .absent, file: .unknown) == .unanswered)
  }

  @Test("a file that can't be read now beside a trusted Keychain list is left for a launch that can read it")
  func fileUnknown() {
    let choice = ListChoice(latest: 3, kept: .trusted(work, serial: 3), file: .unknown)
    #expect(choice.start == .list(work, serial: 3))
    #expect(!choice.behind)
  }
}

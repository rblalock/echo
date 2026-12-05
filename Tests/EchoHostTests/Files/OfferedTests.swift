import EchoLink
import EchoTestSupport
import Foundation
import Testing

@testable import EchoHost

struct OfferedTests {
  @Test("files that can't all be looked at are unreadable, and a picture larger than one is held isn't offered")
  func limits() {
    let files = FileTree(["/d": .folder, "/d/a": .file(Data("a".utf8), runs: false)])
    let missing = ClipboardCopy.files([URL(filePath: "/d/a"), URL(filePath: "/d/gone")])
    guard case .unreadable = Offered.look(at: missing, files: files.source) else {
      Issue.record("a copy with a file gone was offered")
      return
    }
    let largest = ClipboardCopy.picture(Data(count: Int(HeldPicture.longest)))
    guard case .offered = Offered.look(at: largest, files: files.source) else {
      Issue.record("a picture of the most held wasn't offered")
      return
    }
    let over = ClipboardCopy.picture(Data(count: Int(HeldPicture.longest) + 1))
    guard case .none = Offered.look(at: over, files: files.source) else {
      Issue.record("a picture over the most held was offered")
      return
    }
  }
}

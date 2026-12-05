import EchoWire
import Testing
import UniformTypeIdentifiers

@testable import EchoViewer

struct PromiseTypeTests {
  @Test("no name makes a promised type that is neither data nor a directory, which AppKit refuses")
  func alwaysDataOrDirectory() throws {
    for name in ["report.pdf", "notes", "App.app", "odd.zzzq", ".zshrc", "archive.tar.gz", "Photos.photoslibrary"] {
      let item = try #require(DragItem(.file, named: name))
      let type = try #require(UTType(PromiseType.identifier(for: item)))
      #expect(type.conforms(to: .data) || type.conforms(to: .directory))
    }
    let folder = try #require(DragItem(.folder, named: "Photos"))
    #expect(PromiseType.identifier(for: folder) == UTType.folder.identifier)
    #expect(PromiseType.identifier(for: try #require(DragItem(.file, named: "report.pdf"))) == UTType.pdf.identifier)
  }
}

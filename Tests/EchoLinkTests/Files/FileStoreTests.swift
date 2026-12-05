import EchoLink
import Foundation
import Testing

struct FileStoreTests {
  @Test("a path longer than macOS takes doesn't fit, so writing it fails rather than being cut")
  func longPath() {
    let folder = "/Users/someone/Library/Application Support/Echo/Arriving/1"
    #expect(FileStore.fits(folder, ["proj", "a.txt"]))
    #expect(!FileStore.fits(folder, Array(repeating: String(repeating: "n", count: 200), count: 5)))
  }

  // A folder of its own on the disk for one test, and the store writing in it; the caller removes the folder.
  private static func folder() throws -> (root: URL, store: FileStore) {
    let root = FileManager.default.temporaryDirectory
      .appending(path: UUID().uuidString)
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false)
    return (root, FileStore.disk(at: root))
  }

  @Test("a file made earlier opens again cut back to the bytes held, and never past what it has")
  func reopen() throws {
    let (root, store) = try Self.folder()
    defer { try? FileManager.default.removeItem(at: root) }
    let made = try #require(store.file(["a"]))
    #expect(made.write(Data("123456".utf8)) && made.close())
    #expect(store.reopen(["a"], 7) == nil)
    let again = try #require(store.reopen(["a"], 4))
    #expect(again.write(Data("x".utf8)) && again.close())
    let read = try #require(store.read(["a"]))
    #expect(read.read(16) == Data("1234x".utf8))
    read.close()
  }

  @Test("a link put where a file was made is never followed, to write or to read")
  func reopenLink() throws {
    let (root, store) = try Self.folder()
    defer { try? FileManager.default.removeItem(at: root) }
    let outside = root.appending(path: "outside")
    let kept = Data("keep".utf8)
    try kept.write(to: outside)
    try FileManager.default.createSymbolicLink(at: root.appending(path: "l"), withDestinationURL: outside)
    #expect(store.reopen(["l"], 0) == nil && store.read(["l"]) == nil)
    #expect(try Data(contentsOf: outside) == kept)
  }
}

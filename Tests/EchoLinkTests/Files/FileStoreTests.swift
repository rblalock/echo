import EchoLink
import Testing

struct FileStoreTests {
  @Test("a path longer than macOS takes doesn't fit, so writing it fails rather than being cut")
  func longPath() {
    let folder = "/Users/someone/Library/Application Support/Echo/Arriving/1"
    #expect(FileStore.fits(folder, ["proj", "a.txt"]))
    #expect(!FileStore.fits(folder, Array(repeating: String(repeating: "n", count: 200), count: 5)))
  }
}

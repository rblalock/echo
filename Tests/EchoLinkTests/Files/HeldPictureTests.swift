import EchoLink
import Foundation
import Testing

struct HeldPictureTests {
  @Test("a picture goes on the clipboard only when it starts as a PNG does")
  func png() {
    let signature = Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])
    #expect(HeldPicture.isPNG(signature + Data(count: 4)))
    #expect(!HeldPicture.isPNG(Data("\u{89}PNG picture".utf8)))
    #expect(!HeldPicture.isPNG(Data()))
  }

  @Test("a picture held in part opens again cut back to the bytes held, and reads back as it came")
  func reopen() throws {
    let picture = HeldPicture(expecting: 8)
    let store = picture.store
    #expect(store.reopen(["p"], 0) == nil)
    let made = try #require(store.file(["p"]))
    #expect(made.write(Data("123456".utf8)))
    #expect(store.reopen(["p"], 7) == nil)
    let again = try #require(store.reopen(["p"], 4))
    #expect(again.write(Data("x".utf8)))
    #expect(picture.bytes == Data("1234x".utf8))
    let read = try #require(store.read(["p"]))
    #expect(read.read(16) == Data("1234x".utf8))
  }
}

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
}

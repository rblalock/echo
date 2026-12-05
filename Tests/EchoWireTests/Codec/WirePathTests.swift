import Foundation
import Testing

@testable import EchoWire

struct WirePathTests {
  @Test("a path has no empty part, no dot, no two dots and no slash, made or read")
  func parts() {
    for bad in ["", ".", "..", "a/b"] {
      #expect(WirePath(["project", bad]) == nil)
      var reader = ByteReader(Data([2, 7]) + Data("project".utf8) + Data([UInt8(bad.utf8.count)]) + Data(bad.utf8))
      #expect(throws: WireError.unknownValue) {
        try WirePath(from: &reader)
      }
    }
  }

  @Test("a slash or two dots with a mark after them still count, as the file system reads the bytes, made or read")
  func marked() {
    for bad in ["../\u{301}", "x/\u{301}"] {
      #expect(WirePath(["project", bad]) == nil)
      var reader = ByteReader(Data([1, UInt8(bad.utf8.count)]) + Data(bad.utf8))
      #expect(throws: WireError.unknownValue) {
        try WirePath(from: &reader)
      }
    }
    #expect(WirePath([".\u{301}"])?.parts == [".\u{301}"])
  }

  @Test("a path of no parts, or of thirty-three, can't be made or read, and a count over the most is refused at once")
  func count() {
    #expect(WirePath([]) == nil)
    #expect(WirePath(Array(repeating: "a", count: WirePath.longest + 1)) == nil)
    #expect(WirePath(Array(repeating: "a", count: WirePath.longest)) != nil)
    for count: UInt8 in [0, UInt8(WirePath.longest + 1)] {
      var reader = ByteReader(Data([count]))
      #expect(throws: WireError.unknownValue) {
        try WirePath(from: &reader)
      }
    }
  }

  @Test("a name loses invisible and direction characters on the way, and can't go once that leaves nothing or two dots")
  func fitted() throws {
    let path = try #require(WirePath(["evil\u{202E}fdp.exe"]))
    #expect(path.parts == ["evilfdp.exe"])
    #expect(WirePath(["\u{200B}\u{202E}"]) == nil)
    #expect(WirePath([".\u{200B}."]) == nil)
  }
}

import EchoLink
import Testing

struct FreeNameTests {
  @Test("a name in use gets the next free number, before the extension")
  func next() {
    let taken: Set = ["report.pdf", "report 2.pdf"]
    #expect(FreeName.free("report.pdf") { taken.contains($0) } == "report 3.pdf")
    #expect(FreeName.free("notes") { $0 == "notes" } == "notes 2")
    #expect(FreeName.free(".zshrc") { $0 == ".zshrc" } == ".zshrc 2")
    #expect(FreeName.free("free.txt") { _ in false } == "free.txt")
  }

  @Test("a numbered name is cut to 255 bytes before its number, never after")
  func fits() {
    let long = String(repeating: "é", count: 127) + ".txt"
    let numbered = FreeName.numbered(long, 12)
    #expect(numbered.utf8.count <= 255)
    #expect(numbered.hasSuffix(" 12.txt"))
  }
}

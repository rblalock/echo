import Foundation
import Testing

@testable import EchoApp

struct DropReaderTests {
  @Test("every file promised is waited for, as an older app's promise may hand over several")
  func severalPerPromise() async {
    let (results, result) = AsyncStream<URL?>.makeStream()
    let names = ["a.jpg", "b.jpg", "c.jpg"]
    for name in names {
      result.yield(URL(filePath: "/promised/\(name)"))
    }
    let gathered = await DropReader.gather(results) { names.count }
    #expect(gathered.files.map(\.lastPathComponent) == names)
    #expect(gathered.missed == 0)
  }

  @Test("files an app fails to hand over, or never hands over in time, are counted as missed")
  func missed() async {
    let (results, result) = AsyncStream<URL?>.makeStream()
    result.yield(URL(filePath: "/promised/a.jpg"))
    result.yield(nil)
    result.finish()
    let gathered = await DropReader.gather(results) { 3 }
    #expect(gathered.files.count == 1)
    #expect(gathered.missed == 2)
  }
}

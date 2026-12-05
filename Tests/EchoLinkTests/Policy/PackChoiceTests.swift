import EchoWire
import Testing

@testable import EchoLink

struct PackChoiceTests {
  // The largest block, and the pace last measured on the path between the two Macs.
  private static let block = 1_048_656
  private static let slowPath = 1_328_000

  @Test("a method is tried when it takes at most half the time the link needs for the block as it stands")
  func half() {
    let choice = PackChoice()
    #expect(choice.tries(.lzfse, on: 1_048_576, standing: 1_048_576, at: 150_000_000))
    #expect(!choice.tries(.lzfse, on: 1_048_576, standing: 1_048_576, at: 150_000_001))
  }

  @Test("LZMA is tried on the 1.3 MB/s path after LZFSE left three quarters, and not after it left a seventh")
  func lzmaWhereLZFSELeftMuch() {
    let choice = PackChoice()
    #expect(choice.tries(.lzma, on: Self.block, standing: Self.block * 3 / 4, at: Self.slowPath))
    #expect(!choice.tries(.lzma, on: Self.block, standing: Self.block / 7, at: Self.slowPath))
  }

  @Test("nothing is tried at a pace over half of what LZFSE packs at")
  func fastLink() {
    var choice = PackChoice()
    var tried: [FileMethod] = []
    let picked = choice.pick(1_048_576, at: 150_000_001) { method, room in
      tried.append(method)
      return (repeatElement(UInt8(0), count: room), .milliseconds(1))
    }
    #expect(picked == nil)
    #expect(tried.isEmpty)
  }

  @Test("the first measured speed replaces the guess, and each one after counts half")
  func measured() {
    var choice = PackChoice()
    #expect(choice.speed(of: .lzma) == PackChoice.lzmaGuess)
    choice.took(.lzma, bytes: 10_000_000, in: .seconds(1))
    #expect(choice.speed(of: .lzma) == 10_000_000)
    choice.took(.lzma, bytes: 20_000_000, in: .seconds(1))
    #expect(choice.speed(of: .lzma) == 15_000_000)
    #expect(choice.speed(of: .lzfse) == PackChoice.lzfseGuess)
  }

  @Test("a Mac half as fast stops trying LZMA at half the pace")
  func halfAsFast() {
    var fast = PackChoice()
    fast.took(.lzma, bytes: 16_000_000, in: .seconds(1))
    var slow = PackChoice()
    slow.took(.lzma, bytes: 8_000_000, in: .seconds(1))
    let standing = Self.block * 3 / 4
    // Half of the link's time for three quarters of a block: a pace of 3/8 of LZMA's speed.
    #expect(fast.tries(.lzma, on: Self.block, standing: standing, at: 5_999_000))
    #expect(!fast.tries(.lzma, on: Self.block, standing: standing, at: 6_001_000))
    #expect(slow.tries(.lzma, on: Self.block, standing: standing, at: 2_999_000))
    #expect(!slow.tries(.lzma, on: Self.block, standing: standing, at: 3_001_000))
  }

  @Test("a block goes packed only when it saves one part in 32")
  func leastSaving() {
    #expect(PackChoice.most(for: 2) == 1)
    #expect(PackChoice.most(for: 32) == 31)
    #expect(PackChoice.most(for: Self.block) == 1_015_886)
    for (size, packs) in [(1_015_886, true), (1_015_887, false)] {
      var choice = PackChoice()
      let picked = choice.pick(Self.block, at: Self.slowPath) { method, room in
        (method == .lzfse && size <= room ? repeatElement(UInt8(0), count: size) : nil, .milliseconds(3))
      }
      #expect((picked?.method == .lzfse) == packs)
    }
  }

  @Test(
    "LZMA is tried only after LZFSE saved one part in 32, into a byte less than LZFSE's, and LZFSE stands without it"
  )
  func order() {
    // LZFSE packs to these sizes, LZMA to these, or doesn't fit.
    let cases: [(lzfse: Int, lzma: Int?, expected: FileMethod?, rooms: [Int])] = [
      (1_015_887, 100, nil, [1_015_886]),
      (700_000, 600_000, .lzma, [1_015_886, 699_999]),
      (700_000, nil, .lzfse, [1_015_886, 699_999]),
    ]
    for (lzfse, lzma, expected, rooms) in cases {
      var choice = PackChoice()
      var given: [Int] = []
      let picked = choice.pick(Self.block, at: Self.slowPath) { method, room in
        given.append(room)
        let size = method == .lzfse ? lzfse : lzma
        let fits = size.map { $0 <= room } ?? false
        return (fits ? repeatElement(UInt8(0), count: size ?? 0) : nil, .milliseconds(3))
      }
      #expect(picked?.method == expected)
      #expect(given == rooms)
    }
  }

  @Test("a method measured too slow is tried again after 8 blocks, then 16 more, and kept once it measures fast")
  func retried() {
    for fastAgain in [false, true] {
      var choice = PackChoice()
      // A first LZMA block that took a second: far too slow for the path, as a pre-empted maker can measure.
      choice.took(.lzma, bytes: Self.block, in: .seconds(1))
      var tried: [Int] = []
      for index in 0..<40 {
        _ = choice.pick(Self.block, at: Self.slowPath) { method, room in
          if method == .lzma {
            tried.append(index)
          }
          let took: Duration = method == .lzma && !fastAgain ? .seconds(1) : .milliseconds(3)
          return (repeatElement(UInt8(0), count: method == .lzfse ? Self.block / 2 : room), took)
        }
      }
      #expect(tried == (fastAgain ? Array(8..<40) : [8, 25]))
    }
  }
}

import EchoWire
import Testing

@testable import EchoLink

struct PackModelTests {
  // A transfer of 35 blocks: the person's 35 MB video.
  private static let blocks = 35
  private static let paces: [Double] = [64e3, 300e3, 1.328e6, 3e6, 6e6, 20e6, 50e6, 150e6, 200e6]
  private static let contents: [PackModel.Content] = [.nothing, .video, .code, .log]
  // Seconds added up as doubles over a transfer differ from their sum taken at once by this much at most.
  private static let rounding = 1e-6

  // The most retries one method may make in this many blocks: after 9 blocks, then 17 more, 33 more, each wait
  // twice the one before.
  private static func retries(in blocks: Int) -> Int {
    var count = 0
    var at = 0
    var wait = PackChoice.retryAfter
    while at + wait + 1 <= blocks {
      at += wait + 1
      wait *= 2
      count += 1
    }
    return count
  }

  private static func repeated(_ content: PackModel.Content) -> [PackModel.Content] {
    Array(repeating: content, count: blocks)
  }

  @Test("packing never makes a transfer slower than sending it as it is, at any pace, on any Mac")
  func neverSlower() {
    for content in Self.contents {
      for speed in [1, 0.5, 0.2] {
        for pace in Self.paces {
          let outcome = PackModel.send(Self.repeated(content), at: pace, mac: { _ in speed })
          // Within one block's making, as the first has nothing to overlap it and a guess may be off once, and the
          // making of each retry of a method the rule skipped, which come no oftener than the doubling wait allows.
          let allowed = (outcome.making.max() ?? 0) + outcome.retrying + Self.rounding
          #expect(outcome.seconds <= outcome.raw + allowed)
          #expect(outcome.retries <= FileMethod.allCases.count * Self.retries(in: Self.blocks))
        }
      }
    }
  }

  @Test("on a path of 1.3 MB/s the video goes LZMA, code and a log LZFSE until LZMA's first retry, and a zip as it is")
  func slowPath() {
    let expected: [(PackModel.Content, FileMethod?)] = [
      (.video, .lzma), (.code, .lzfse), (.log, .lzfse), (.nothing, nil),
    ]
    for (content, method) in expected {
      let outcome = PackModel.send(Self.repeated(content), at: 1.328e6)
      let first = outcome.methods.prefix(PackChoice.retryAfter)
      #expect(first.allSatisfy { $0 == method })
      #expect(outcome.seconds < outcome.raw || method == nil)
    }
    // Retried, LZMA measures what a log costs it here, too slow for the link's time, so it stays off between retries.
    let log = PackModel.send(Self.repeated(.log), at: 1.328e6)
    #expect(log.methods.filter { $0 == .lzma }.count == 2)
  }

  @Test(
    "a Mac that slows to a tenth part-way stops trying LZMA within two blocks but for its retries, and the transfer stays ahead of raw"
  )
  func slowsDown() {
    // At 2.5 MB/s LZMA's guess is first tried on the video, and what it measures here goes on being tried.
    let slowing = 10
    let outcome = PackModel.send(Self.repeated(.video), at: 2.5e6, mac: { $0 < slowing ? 1 : 0.1 })
    let before = outcome.methods.prefix(slowing)
    let after = outcome.methods.dropFirst(slowing + 2)
    #expect(before.allSatisfy { $0 == .lzma })
    // Its retries come after 8 blocks skipped, then 16 more: the slowed Mac's 23 blocks hold two.
    #expect(after.filter { $0 == .lzma }.count <= 2)
    #expect(outcome.seconds < outcome.raw)
  }

  @Test("a guess four times too fast costs one block's making and no more")
  func wrongGuess() {
    let content = PackModel.Content.video
    // A Mac where LZMA packs the video at a quarter of the guess.
    let speed = PackChoice.lzmaGuess / 4 / content.lzmaSpeed
    let guessed = PackModel.send(Self.repeated(content), at: 1.328e6, mac: { _ in speed })
    let known = PackModel.send(
      Self.repeated(content),
      at: 1.328e6,
      mac: { _ in speed },
      choice: PackChoice(lzfse: content.lzfseSpeed * speed, lzma: content.lzmaSpeed * speed)
    )
    // The guess tries LZMA on the first block; past it, both try it only on the same retries.
    let tried = [guessed, known].map { outcome in outcome.methods.filter { $0 == .lzma }.count }
    #expect(guessed.methods.first == .lzma)
    #expect(tried[0] == tried[1] + 1)
    #expect(guessed.seconds - known.seconds <= Double(PackModel.block) / (PackChoice.lzmaGuess / 4))
  }
}

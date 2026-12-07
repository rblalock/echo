import Testing

@testable import EchoApp

@MainActor
struct CornerCardWordsTests {
  @Test("a card shows the whole percent its work has reached, never rounding up")
  func percent() {
    #expect(CornerCardWords.percent(of: 0.019) == CornerCardWords.percent(1))
    #expect(CornerCardWords.percent(of: 0.999) == CornerCardWords.percent(99))
    #expect(CornerCardWords.percent(of: 1) == CornerCardWords.widestPercent)
  }
}

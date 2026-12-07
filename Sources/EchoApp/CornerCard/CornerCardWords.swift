/// The words every corner card shares: how far its work has got.
enum CornerCardWords {
  // A share from 0 to 1 is shown in whole percent.
  private static let percentScale = 100

  /// The widest percent a card shows, which its layout keeps room for.
  static let widestPercent = percent(percentScale)

  /// `value` percent.
  static func percent(_ value: Int) -> String {
    String(localized: "\(value)%", comment: "A corner card: how far its work has got")
  }

  /// The percent shown for `share`, from 0 to 1: whole, and rounded down, so 100% means done.
  static func percent(of share: Double) -> String {
    let whole = share * Double(percentScale)
    return percent(Int(whole.rounded(.down)))
  }
}

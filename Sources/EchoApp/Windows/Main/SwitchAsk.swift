/// The Mac picked while another is open, which the window asks about before leaving the open one: asked only over the
/// visit it was picked during, so it never comes back over a later one.
struct SwitchAsk: Equatable {
  /// The Mac picked, by its ``ListedMac/choiceID``.
  let choiceID: String
  /// The serial of the visit it was picked during.
  let visit: Int
}

extension GlyphState {
  /// What VoiceOver says of the menu bar item, after its name.
  var spoken: String {
    switch self {
    case .idle:
      MenuWords.off
    case .sharing:
      MenuWords.sharing
    case .inUse:
      MenuWords.inUse
    case .connecting:
      MenuWords.connecting
    }
  }
}

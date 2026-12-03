/// What the menu bar glyph says at a glance.
enum GlyphState: Equatable {
  /// Running, not shared.
  case idle
  /// Approved Macs can open this one.
  case sharing
  /// Someone is watching or controlling this Mac: the one coloured state.
  case inUse
  /// Opening another Mac, or a Mac is asking: the ring breathes.
  case connecting
}

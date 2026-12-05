extension PictureRenderer {
  /// This renderer as the session draws through it, each picture sent to the screen only through `gate`.
  ///
  /// - Parameter gate: Runs the step that sends a picture to the screen, or doesn't, and says whether it did.
  /// - Returns: The sink.
  public func sink(through gate: @escaping @Sendable (_ present: () -> Void) -> Bool) -> PictureSink {
    PictureSink { picture, presented in draw(picture, through: gate, presented: presented) }
  }
}

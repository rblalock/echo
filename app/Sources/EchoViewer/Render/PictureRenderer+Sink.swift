extension PictureRenderer {
  /// This renderer as the session draws through it.
  public var sink: PictureSink {
    PictureSink { picture, presented in draw(picture, presented: presented) }
  }
}

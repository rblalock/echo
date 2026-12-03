extension ViewerMessage {
  /// Nothing to say: the stage before a message, or for the first moments of connecting.
  public static let blank = ViewerMessage(symbol: nil, isBusy: false, title: "", body: "")
}

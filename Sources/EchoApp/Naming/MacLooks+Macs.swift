import EchoLink

extension MacLooks {
  /// A listed Mac's look.
  ///
  /// - Parameter mac: The Mac.
  /// - Returns: Its look.
  func look(of mac: ListedMac) -> MacLook {
    look(mac.choiceID)
  }

  /// A paired Mac's look.
  ///
  /// - Parameter mac: The Mac.
  /// - Returns: Its look.
  func look(of mac: PairedMac) -> MacLook {
    look(ListedMac.choiceID(key: mac.key))
  }

  /// The look of the Mac paired with `key`, as for the Mac using this one.
  ///
  /// - Parameter key: Its key.
  /// - Returns: Its look.
  func look(ofKey key: KeyHash) -> MacLook {
    look(ListedMac.choiceID(key: key))
  }
}

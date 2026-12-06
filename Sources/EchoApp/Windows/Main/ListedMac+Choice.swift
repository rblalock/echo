import EchoLink

extension ListedMac {
  /// What the main window keeps the Mac chosen by, when it was last opened, and the name and icon chosen for it: the
  /// key it was paired with, the same wherever a look finds it, else its address.
  var choiceID: String {
    Self.choiceID(key: pairedKey, address: id)
  }

  /// The id of a Mac paired with `key`, else found at `address`.
  ///
  /// - Parameters:
  ///   - key: The key it was paired with, if it was.
  ///   - address: Where it was found.
  /// - Returns: The id.
  static func choiceID(key: KeyHash?, address: String) -> String {
    key.map(choiceID(key:)) ?? address
  }

  /// The id of a Mac paired with `key`, wherever it is found.
  ///
  /// - Parameter key: The key it was paired with.
  /// - Returns: The id.
  static func choiceID(key: KeyHash) -> String {
    "key " + key.bytes.base64EncodedString()
  }
}

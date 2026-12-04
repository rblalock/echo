/// A name not taken yet, as Finder names a second copy: `report 2.pdf`, then `report 3.pdf`; a folder or a name with
/// no extension, `notes 2`; a name whose only dot is its first, `.zshrc 2`.
public enum FreeName {
  /// How far the numbers go before giving up: a folder with that many copies of one name is no place to add another.
  public static let most = 9_999
  // A name is at most this many bytes on APFS, and in a message.
  private static let longest = 255

  /// The name numbered, before its extension, cut to fit at a character boundary.
  ///
  /// - Parameters:
  ///   - name: The name.
  ///   - number: The number, 2 or more.
  /// - Returns: The numbered name.
  public static func numbered(_ name: String, _ number: Int) -> String {
    var (stem, suffix) = split(name)
    let tail = " \(number)" + suffix
    while (stem + tail).utf8.count > longest, !stem.isEmpty {
      stem.removeLast()
    }
    return stem + tail
  }

  /// The name, then each numbered one in turn, until one that `taken` says is free.
  ///
  /// - Parameters:
  ///   - name: The name wanted.
  ///   - taken: Whether a name is taken.
  /// - Returns: The first free name; nil once ``most`` are taken.
  public static func free(_ name: String, taken: (String) -> Bool) -> String? {
    guard taken(name) else {
      return name
    }
    return (2...most).lazy
      .map { numbered(name, $0) }
      .first { !taken($0) }
  }

  // The extension is from the last dot, unless that dot starts the name.
  private static func split(_ name: String) -> (stem: String, suffix: String) {
    guard let dot = name.lastIndex(of: "."), dot != name.startIndex else {
      return (name, "")
    }
    return (String(name[..<dot]), String(name[dot...]))
  }
}

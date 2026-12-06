import EchoLink

/// Every name and icon chosen on this Mac: this Mac's own, and each other Mac's by its ``ListedMac/choiceID``, its
/// paired key once paired, else its address.
struct MacLooks: Equatable, Codable {
  /// This Mac's.
  var thisMac = MacLook()
  private var others: [String: MacLook] = [:]

  /// A Mac's look.
  ///
  /// - Parameter id: Its ``ListedMac/choiceID``.
  /// - Returns: Its look; empty when nothing is chosen.
  func look(_ id: String) -> MacLook {
    others[id] ?? MacLook()
  }

  /// Keeps a Mac's look; an empty look is none.
  ///
  /// - Parameters:
  ///   - look: The look.
  ///   - id: Its ``ListedMac/choiceID``.
  mutating func keep(_ look: MacLook, for id: String) {
    others[id] = look.isEmpty ? nil : look
  }

  /// Forgets a Mac's look, and any chosen at its address before it was paired.
  ///
  /// - Parameters:
  ///   - id: Its ``ListedMac/choiceID``.
  ///   - address: Where it was opened, if anywhere.
  mutating func forget(_ id: String, at address: String?) {
    others[id] = nil
    if let address {
      others[address] = nil
    }
  }

  /// Gives each paired Mac with no look of its own the one chosen at the address it was opened at, as it was named
  /// there before it was paired, and paired there from that row. From then on it is read by its key alone, so another
  /// Mac found at that address later, or Echo there installed again with a new key, never takes the name.
  ///
  /// - Parameter paired: The paired Macs.
  mutating func adopt(_ paired: [PairedMac]) {
    for mac in paired {
      let id = ListedMac.choiceID(key: mac.key)
      guard others[id] == nil, let address = mac.address, let named = others.removeValue(forKey: address) else {
        continue
      }
      others[id] = named
    }
  }
}

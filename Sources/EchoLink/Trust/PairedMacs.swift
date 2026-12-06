/// Every Mac this one is paired with, at most one per key.
public struct PairedMacs: Equatable, Sendable, Codable {
  /// The Macs, in the order they were paired.
  public private(set) var macs: [PairedMac]

  /// Creates the list.
  ///
  /// - Parameter macs: The Macs.
  public init(_ macs: [PairedMac] = []) {
    self.macs = macs
  }

  /// The Mac with this key, if it is paired.
  ///
  /// - Parameter key: A key's hash from a connection.
  /// - Returns: The Mac, or nil.
  public func mac(with key: KeyHash) -> PairedMac? {
    macs.first { $0.key == key }
  }

  /// Adds a Mac, replacing one with the same key. What is already known stays: an address when the new one has
  /// none, and leave to connect here. An address belongs to one Mac: another Mac stored there loses it, and goes if
  /// nothing is left.
  ///
  /// - Parameter mac: The Mac.
  public mutating func remember(_ mac: PairedMac) {
    if let address = mac.address {
      for other in macs where other.key != mac.key && other.address == address {
        stopOpening(other.key)
      }
    }
    if let index = macs.firstIndex(where: { $0.key == mac.key }) {
      let known = macs[index]
      macs[index] = mac
      macs[index].address = mac.address ?? known.address
      macs[index].mayConnectHere = mac.mayConnectHere || known.mayConnectHere
      // Leave to control is the person here's to give: a Mac that only connected there keeps what it had here.
      macs[index].mayControl = mac.mayConnectHere ? mac.mayControl : known.mayControl
    } else {
      macs.append(mac)
    }
  }

  /// The Mac with this key may no longer open this one without asking. This Mac's own pairing with it, to open it,
  /// stays; a Mac with nothing left is removed.
  ///
  /// - Parameter key: Its key's hash.
  public mutating func stopAllowing(_ key: KeyHash) {
    change(key) { $0.mayConnectHere = false }
  }

  /// This Mac no longer opens the Mac with this key at its address, as for a Mac whose Echo was installed again:
  /// opening that address then pairs with the new key. Its leave to open this one stays, and its key stays known as
  /// one the person verified, so a Mac that still allows this one opens again without a code; a Mac with nothing left
  /// is removed.
  ///
  /// - Parameter key: Its key's hash.
  public mutating func stopOpening(_ key: KeyHash) {
    change(key) { $0.address = nil }
  }

  /// The Mac with this key now goes by `name`; nothing changes for a key not paired.
  ///
  /// - Parameters:
  ///   - key: Its key's hash.
  ///   - name: Its name now.
  public mutating func rename(_ key: KeyHash, to name: String) {
    change(key) { $0.name = name }
  }

  private mutating func change(_ key: KeyHash, _ apply: (inout PairedMac) -> Void) {
    guard let index = macs.firstIndex(where: { $0.key == key }) else {
      return
    }
    apply(&macs[index])
    if macs[index].address == nil, !macs[index].mayConnectHere {
      macs.remove(at: index)
    }
  }
}

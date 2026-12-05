extension MacDirectory {
  /// The list of Macs: the paired Macs this one opens, always, then any other Mac found once it answers as sharing,
  /// so a tailnet's phones, servers and other devices never crowd it. A Mac only remembered as one that opens this one
  /// has no row of its own, so it is listed as found. A paired Mac answering at its own address with another key keeps
  /// its row and says so: opening it then explains, where a "Not sharing" would be a dead end.
  public var listed: [ListedMac] {
    let opened = openedMacs
    return opened + others(besides: opened)
  }

  /// The Macs found and sharing that are neither opened as paired nor allowed to open this one: Settings lists the
  /// paired ones on their own. Every Mac here answered as sharing, so its key says whether it is allowed.
  public var unpaired: [ListedMac] {
    let allowedHere = paired.filter(\.mayConnectHere)
    let allowed = Set(allowedHere.map(\.key))
    return others(besides: openedMacs)
      .filter { mac in
        guard let key = mac.address.flatMap({ key(at: $0) }) else {
          return true
        }
        return !allowed.contains(key)
      }
  }

  // Each paired Mac at the address it answers at. One whose address another paired Mac now answers at, or that would
  // share a row with one listed before it, isn't there: its row says so, under an identity of its own, and can't be
  // opened, so no click on one Mac's row dials another.
  private var openedMacs: [ListedMac] {
    let pairedKeys = Set(paired.map(\.key))
    let found = found
    var listed: Set<String> = []
    return paired.compactMap { mac in
      mac.address.map { address in
        let seen = found.first { same(mac, $0) } ?? found.first { $0.address == address }
        let shown = seen?.online == true ? seen?.address ?? address : address
        let answered = key(at: shown)
        let elsewhere = answered.map { $0 != mac.key && pairedKeys.contains($0) } ?? false
        guard !elsewhere, listed.insert(shown).inserted else {
          let away = "away " + mac.key.bytes.base64EncodedString()
          return ListedMac(
            id: away,
            name: mac.name,
            address: nil,
            online: false,
            sharing: nil,
            otherKey: false,
            pairedKey: mac.key
          )
        }
        return ListedMac(
          id: shown,
          name: mac.name,
          address: shown,
          online: seen?.online,
          sharing: isSharing(shown),
          otherKey: answered.map { $0 != mac.key } ?? false,
          pairedKey: mac.key
        )
      }
    }
  }

  private func others(besides opened: [ListedMac]) -> [ListedMac] {
    let listed = Set(opened.map(\.id))
    let pinned = paired.filter { $0.address != nil }
    return found.filter { mac in
      !listed.contains(mac.address) && !pinned.contains { same($0, mac) } && isSharing(mac.address) == true
    }
    .map { mac in
      ListedMac(
        id: mac.address,
        name: mac.name,
        address: mac.address,
        online: mac.online,
        sharing: true,
        otherKey: false
      )
    }
  }
}

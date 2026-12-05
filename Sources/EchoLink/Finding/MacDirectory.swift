/// The Macs one look knows of, and which of them are one Mac: the paired Macs, the Macs found on the tailnet and on
/// the local network, and what each address answered when asked whether it is sharing. Once an address has answered,
/// its key says which Mac it is, so another Mac of the same name is never taken for a paired one; until then its name
/// does.
public struct MacDirectory: Equatable, Sendable {
  /// Macs not paired that one look asks: more than a person has, few enough to answer in seconds.
  public static let othersAsked = 24

  /// The paired Macs.
  public var paired: [PairedMac]
  /// The Macs on the tailnet, from the last look.
  public var onTailnet: [FoundMac]
  /// The Macs on the local network, from the last look.
  public var onNetwork: [FoundMac]
  // What each address asked answered: its key when it is sharing, nil when it isn't.
  private var answers: [String: KeyHash?] = [:]

  /// Creates a directory.
  ///
  /// - Parameters:
  ///   - paired: The paired Macs.
  ///   - onTailnet: The Macs on the tailnet.
  ///   - onNetwork: The Macs on the local network.
  public init(paired: [PairedMac] = [], onTailnet: [FoundMac] = [], onNetwork: [FoundMac] = []) {
    self.paired = paired
    self.onTailnet = onTailnet
    self.onNetwork = onNetwork
  }

  /// Notes what an address answered.
  ///
  /// - Parameters:
  ///   - address: The address asked.
  ///   - key: The key it answered with when it is sharing; nil when it isn't.
  public mutating func answered(_ address: String, with key: KeyHash?) {
    answers[address] = .some(key)
  }

  /// Forgets what addresses not asked in the last look answered, so a Mac beyond those asked doesn't keep an old
  /// answer.
  ///
  /// - Parameter asked: The addresses asked in the last look.
  public mutating func forgetAnswers(besides asked: Set<String>) {
    answers = answers.filter { asked.contains($0.key) }
  }

  /// Whether the Mac at `address` answered as sharing.
  ///
  /// - Parameter address: The address.
  /// - Returns: Whether it is sharing; nil until it has been asked.
  public func isSharing(_ address: String) -> Bool? {
    answers[address].map { $0 != nil }
  }

  /// The key the Mac at `address` answered with.
  ///
  /// - Parameter address: The address.
  /// - Returns: The key; nil until it answered as sharing.
  public func key(at address: String) -> KeyHash? {
    answers[address] ?? nil
  }

  /// The Macs found, each once. The same Mac on both lists, as "work.tail1234.ts.net" and "work.local", is
  /// listed once, by the tailnet, which reaches it anywhere, unless the tailnet can't reach it now (offline there, or
  /// not answering as sharing while its local address does): then by the local network, where it is. Two that share a
  /// name but answered with different keys are two Macs; two addresses that answered with one key are one Mac, listed
  /// by the first.
  public var found: [FoundMac] {
    var shadowed: Set<String> = []
    let network = onNetwork.filter { mac in
      for known in onTailnet where Self.host(known.address) == Self.host(mac.address) {
        if let one = key(at: known.address), let other = key(at: mac.address), one != other {
          continue
        }
        let unreachable = !known.online || (isSharing(known.address) == false && isSharing(mac.address) == true)
        guard unreachable else {
          return false
        }
        shadowed.insert(known.address)
      }
      return true
    }
    let both = onTailnet.filter { !shadowed.contains($0.address) } + network
    var seen: Set<KeyHash> = []
    return both.filter { mac in
      guard let key = key(at: mac.address) else {
        return true
      }
      return seen.insert(key).inserted
    }
  }

  /// The addresses to ask whether they are sharing, each once: the paired Macs first, found or at the address each
  /// was opened at, then the other Macs found online, at most ``othersAsked`` of them, so a large tailnet or a busy
  /// network never holds a paired Mac back or sends this Mac's certificate to everything on it. Every address is
  /// asked, also one that shares another's name, so two Macs of one name are told apart. The others are chosen
  /// before those already asked are left out, so a look's second round never asks more of them.
  ///
  /// - Parameter asked: Addresses already asked in this look.
  /// - Returns: Each address once.
  public func toAsk(besides asked: Set<String> = []) -> [String] {
    let everyFound = onTailnet + onNetwork
    var asking: [String] = []
    func add(_ address: String) {
      guard !address.isEmpty, !asking.contains(address) else {
        return
      }
      asking.append(address)
    }
    let online = everyFound.filter(\.online)
    let isPaired = { (mac: FoundMac) in paired.contains { Self.sameByName($0, mac) } }
    for mac in online where isPaired(mac) {
      add(mac.address)
    }
    for mac in paired where !everyFound.contains(where: { Self.sameByName(mac, $0) }) {
      if let address = mac.address {
        add(address)
      }
    }
    for mac in online.filter({ !isPaired($0) })
      .prefix(Self.othersAsked)
    {
      add(mac.address)
    }
    return asking.filter { !asked.contains($0) }
  }

  /// What opening `address` dials: the paired Mac's name and key when it is one, so the dial refuses any other key;
  /// else the name it was found by.
  ///
  /// - Parameter address: The address being opened.
  /// - Returns: The name to show, and the key to expect.
  public func opening(_ address: String) -> (name: String, expecting: KeyHash?) {
    let mac = pairedMac(at: address)
    let seen = found.first { $0.address == address }
    return (mac?.name ?? seen?.name ?? address, mac?.key)
  }

  /// The paired Mac that opening `address` means: the one whose key the address answered with, else the one stored
  /// at it, as for a Mac whose key changed, so its dial explains; else the one found there by name.
  ///
  /// - Parameter address: The address being opened.
  /// - Returns: The paired Mac, or nil for one never paired.
  private func pairedMac(at address: String) -> PairedMac? {
    if let answered = key(at: address), let mac = paired.first(where: { $0.key == answered }) {
      return mac
    }
    if let mac = paired.first(where: { $0.address == address }) {
      return mac
    }
    let seen = found.first { $0.address == address }
    return seen.flatMap { seen in paired.first { same($0, seen) } }
  }

  /// Whether `paired` is `found`: by the key `found` answered with, once it has, so another Mac of the same name is
  /// never taken for it; until then by name.
  ///
  /// - Parameters:
  ///   - paired: A paired Mac.
  ///   - found: A Mac found.
  /// - Returns: Whether they are one Mac.
  public func same(_ paired: PairedMac, _ found: FoundMac) -> Bool {
    if let answered = key(at: found.address) {
      return answered == paired.key
    }
    return Self.sameByName(paired, found)
  }

  // By the host's first label, so a Mac paired at "work.local" is the one found as "work.tail1234.ts.net".
  private static func sameByName(_ paired: PairedMac, _ found: FoundMac) -> Bool {
    guard let address = paired.address else {
      return false
    }
    return address == found.name || host(address) == host(found.address)
  }

  // A host name's first label, lowercased: "Work.local" and "work.tail1234.ts.net" are both "work".
  static func host(_ address: String) -> String {
    let labels = address.split(separator: ".")
    let label = labels.first.map(String.init) ?? address
    return label.lowercased()
  }
}

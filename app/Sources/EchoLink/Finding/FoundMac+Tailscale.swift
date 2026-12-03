import Foundation

extension FoundMac {
  private struct Status: Decodable {
    enum CodingKeys: String, CodingKey {
      case peers = "Peer"
    }

    let peers: [String: Peer]?
  }

  private struct Peer: Decodable {
    enum CodingKeys: String, CodingKey {
      case dnsName = "DNSName"
      case system = "OS"
      case online = "Online"
    }

    let dnsName: String
    let system: String
    let online: Bool
  }

  /// The Macs in `tailscale status --json`, online first, then by name.
  ///
  /// - Parameter status: The command's output.
  /// - Returns: The Macs, or none when the output isn't a status.
  static func macs(inTailscaleStatus status: Data) -> [FoundMac] {
    let decoder = JSONDecoder()
    guard let peers = try? decoder.decode(Status.self, from: status).peers else {
      return []
    }
    return peers.values
      .filter { $0.system == "macOS" && !$0.dnsName.isEmpty }
      .map { peer in
        let address = peer.dnsName.hasSuffix(".") ? String(peer.dnsName.dropLast()) : peer.dnsName
        let labels = address.split(separator: ".")
        let name = labels.first.map(String.init) ?? address
        return FoundMac(name: name, address: address, online: peer.online)
      }
      .sorted { ($0.online ? 0 : 1, $0.name) < ($1.online ? 0 : 1, $1.name) }
  }
}

import Network
import Synchronization

extension Nearby {
  // Bonjour answers within a moment on a local network; what hasn't answered by then isn't listed this time.
  private static let listening = Duration.milliseconds(1500)
  // A local network has a few Macs: more adverts than this, as a hostile network could send, are not listed.
  static let most = 32

  /// Browses for Echo's service for a moment, when the list is opened; never left running. Each Mac found is
  /// listed by its name, to be dialled at the host name its advert gives.
  ///
  /// - Parameter own: This Mac's own host name, left out.
  /// - Returns: The neighbourhood.
  public static func live(skipping own: String?) -> Nearby {
    Nearby {
      let browser = NetworkBrowser(for: .bonjour(Advert.type, includeTxtRecord: true))
      let latest = Mutex<[FoundMac]>([])
      // Unstructured: the browse is stopped after a moment and not waited for, as a browse that hasn't started,
      // such as one waiting on Local Network consent, can be slow to stop.
      let browsing = Task {
        do {
          try await browser.run { endpoints in
            let macs = endpoints.compactMap { endpoint in
              endpoint.txtRecord.dictionary[Advert.hostKey]
                .flatMap { FoundMac(advertised: endpoint.name, host: $0) }
            }
            latest.withLock { $0 = macs }
          }
        } catch {
          // Stopping the browse after its moment ends it with an error too.
          if !Task.isCancelled {
            Log.link.error("The local network wasn't browsed: \(String(describing: error), privacy: .public)")
          }
        }
      }
      try? await Task.sleep(for: listening)
      browsing.cancel()
      return others(latest.withLock { $0 }, skipping: own)
    }
  }

  /// The Macs found, without this one, at most ``most``: host names are compared without regard to case, as
  /// Bonjour's are.
  ///
  /// - Parameters:
  ///   - macs: The Macs found.
  ///   - own: This Mac's own host name, such as `Home.local`.
  /// - Returns: The other Macs.
  static func others(_ macs: [FoundMac], skipping own: String?) -> [FoundMac] {
    let own = own?.lowercased()
    return Array(
      macs.filter { $0.address != own }
        .prefix(most)
    )
  }
}

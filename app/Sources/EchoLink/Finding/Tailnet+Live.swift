import Foundation

extension Tailnet {
  private static let tailscale = URL(filePath: "/Applications/Tailscale.app/Contents/MacOS/Tailscale")
  private static let limit = Duration.seconds(2)

  /// Whether the Tailscale app is installed where Echo looks for it.
  public static var isInstalled: Bool {
    FileManager.default.isExecutableFile(atPath: tailscale.path(percentEncoded: false))
  }

  /// Asks the Tailscale app once, when the list is opened; never polled. No Tailscale, or no answer within two
  /// seconds, is an empty list.
  public static let live = Tailnet {
    // Without Tailscale there is no list, and nothing went wrong.
    guard isInstalled else {
      return []
    }
    let process = Process()
    let output = Pipe()
    process.executableURL = tailscale
    process.arguments = ["status", "--json"]
    // Started by an app rather than from a terminal, Tailscale's binary starts its app instead of answering, unless
    // told it is the command line; it needs nothing else from the environment.
    process.environment = ["TAILSCALE_BE_CLI": "1"]
    process.standardOutput = output
    process.standardError = FileHandle.nullDevice
    do {
      try process.run()
    } catch {
      Log.link.error("Tailscale wasn't asked: \(String(describing: error), privacy: .public)")
      return []
    }
    let status = await withTaskGroup(of: Data?.self) { group in
      group.addTask {
        var data = Data()
        do {
          for try await byte in output.fileHandleForReading.bytes {
            data.append(byte)
          }
        } catch {
          return nil
        }
        return data
      }
      group.addTask {
        try? await Task.sleep(for: limit)
        return nil
      }
      let first = await group.next() ?? nil
      process.terminate()
      group.cancelAll()
      return first
    }
    return status.map(FoundMac.macs(inTailscaleStatus:)) ?? []
  }
}

import Foundation

@testable import EchoApp

extension UpdateTransport {
  /// A network that answers every request with `body`, as status `status`, from the address asked or `server`.
  static func serving(_ body: Data, status: Int = 200, from server: URL? = nil) -> Self {
    Self(
      fetch: { url, _ in (body, response(server ?? url, status)) },
      download: { url, _, received in
        let file = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try body.write(to: file)
        received(Int64(body.count))
        return (file, response(server ?? url, status))
      }
    )
  }

  private static func response(_ url: URL, _ status: Int) -> URLResponse {
    HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil) ?? URLResponse()
  }
}

import CryptoKit
import EchoTestSupport
import Foundation
import Synchronization
import Testing

@testable import EchoLink

struct EndingTests {
  private let viewerKey = KeyHash(bytes: Data(SHA256.hash(data: Data("viewer".utf8))))
  private let hostKey = KeyHash(bytes: Data(SHA256.hash(data: Data("host".utf8))))

  @Test("a link whose session the other Mac ended is kept as it goes, its pings stopped; one ended here goes as usual")
  func keptWhenEndedThere() {
    let quieted = Mutex(0)
    let (viewer, _, _) = Link.memoryPair(
      viewer: viewerKey,
      host: hostKey,
      quiet: { quieted.withLock { $0 += 1 } }
    )
    #expect(!viewer.letGo(endedHere: true))
    #expect(quieted.withLock { $0 } == 0)
    #expect(viewer.letGo(endedHere: false))
    #expect(quieted.withLock { $0 } == 1)
  }
}

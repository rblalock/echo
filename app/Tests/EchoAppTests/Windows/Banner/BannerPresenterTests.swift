import EchoHost
import Foundation
import Testing

@testable import EchoApp

@MainActor
struct BannerPresenterTests {
  @Test("the banner shows only while a Mac is connected, saying whether it controls or watches")
  func banner() {
    var host = HostState()
    #expect(BannerPresenter.banner(host, since: .now) == nil)
    let since = Date(timeIntervalSinceReferenceDate: 0)
    let time = since.formatted(date: .omitted, time: .shortened)
    host.viewer = "isswork"
    host.viewerMayControl = true
    let controls = BannerPresenter.banner(host, since: since)
    #expect(controls?.title == BannerWords.connected("isswork"))
    #expect(controls?.detail == BannerWords.controlling(since: time))
    host.viewerMayControl = false
    #expect(BannerPresenter.banner(host, since: since)?.detail == BannerWords.watching(since: time))
  }
}

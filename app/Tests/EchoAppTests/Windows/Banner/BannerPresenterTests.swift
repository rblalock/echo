import EchoHost
import EchoUI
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
    host.viewer = "work"
    host.viewerMayControl = true
    let controls = BannerPresenter.banner(host, since: since)
    #expect(controls?.title == BannerWords.connected("work"))
    #expect(controls?.detail == BannerWords.controlling(since: time))
    host.viewerMayControl = false
    #expect(BannerPresenter.banner(host, since: since)?.detail == BannerWords.watching(since: time))
  }

  @Test("the banner names what arrived, one then a count, and shows again for each arrival")
  func arrived() {
    var host = HostState()
    host.viewer = "work"
    host.viewerMayControl = true
    host.received = Received(name: "report.pdf", count: 1, number: 1)
    let one = BannerPresenter.banner(host, since: .now)
    #expect(one?.detail == BannerWords.arrived("report.pdf", count: 1))
    #expect(one?.title == BannerWords.connected("work"))
    host.received = Received(name: "report.pdf", count: 1, number: 2)
    #expect(BannerPresenter.banner(host, since: .now) != one)
    host.received = Received(name: "a.txt", count: 12, number: 3)
    #expect(BannerPresenter.banner(host, since: .now)?.detail == BannerWords.arrived("a.txt", count: 12))
  }

  @Test("with Screen Recording off here the banner says the Mac can't see this screen, with the permission's next step")
  func noPicture() {
    let since = Date(timeIntervalSinceReferenceDate: 0)
    let time = since.formatted(date: .omitted, time: .shortened)
    var host = HostState()
    host.viewer = "work"
    host.viewerMayControl = true
    host.pictureBlocked = true
    host.controlBlocked = true
    let first = BannerPresenter.banner(host, since: since)
    #expect(first?.title == BannerWords.cantSeeScreen("work"))
    #expect(first?.detail == BannerWords.connected(since: time))
    #expect(first?.fix?.line == BannerWords.needsScreenRecording)
    #expect(first?.fix?.isPrimary == true)
    let allow = RowAction(title: SettingsWords.allow, event: .allow(Permission.screenRecording.rawValue))
    #expect(first?.fix?.action == allow)
    let asked = BannerPresenter.banner(host, since: since, asked: [.screenRecording])
    #expect(asked?.fix?.action == RowAction(title: SettingsWords.reopen, event: .reopen))
    let reopening = BannerPresenter.banner(host, since: since, asked: [.screenRecording], reopening: true)
    #expect(reopening?.fix?.line == BannerWords.needsScreenRecording)
    #expect(reopening?.fix?.action == nil)
    let onNotSeen = BannerPresenter.banner(host, since: since, permissions: [.screenRecording: true])
    #expect(onNotSeen?.fix?.action == RowAction(title: SettingsWords.reopen, event: .reopen))
  }

  @Test("with Accessibility off, a Mac allowed to control is said to be watching only, with Allow… plain")
  func watchingOnly() {
    let since = Date(timeIntervalSinceReferenceDate: 0)
    let time = since.formatted(date: .omitted, time: .shortened)
    var host = HostState()
    host.viewer = "work"
    host.viewerMayControl = true
    host.controlBlocked = true
    let banner = BannerPresenter.banner(host, since: since, asked: [.accessibility])
    #expect(banner?.title == BannerWords.connected("work"))
    #expect(banner?.detail == BannerWords.watchingOnly(since: time))
    #expect(banner?.fix?.line == BannerWords.needsAccessibility)
    #expect(banner?.fix?.isPrimary == false)
    let allow = RowAction(title: SettingsWords.allow, event: .allow(Permission.accessibility.rawValue))
    #expect(banner?.fix?.action == allow)
    let seenOn = BannerPresenter.banner(host, since: since, permissions: [.accessibility: true])
    #expect(seenOn?.fix?.action == nil)
  }

  @Test("a Mac only allowed to watch gets no fix line")
  func watchOnlyNoFix() {
    var host = HostState()
    host.viewer = "work"
    host.viewerMayControl = false
    host.controlBlocked = true
    #expect(BannerPresenter.banner(host, since: .now)?.fix == nil)
  }
}

import AppKit
import EchoUI
import SwiftUI

/// The permission guide: a card beside System Settings that shows how to allow Echo, one permission at a time,
/// Accessibility first. It opens the permission's list, follows what Echo can see (a drag that landed, macOS's notice,
/// the permission on), moves on once one is on, and keeps a mark so a guide cut short by Quit & Reopen picks up
/// again. It never asks macOS itself and never touches System Settings: the person allows Echo there.
final class GuideController {
  /// How long a permission's tick shows before the guide moves on: long enough to see it land.
  static let tickShown = Duration.milliseconds(1200)
  /// The card's opacity while the person drags Echo, so it steps back from the list.
  static let dimmed: CGFloat = 0.5

  private let echo: EchoController
  private let permissions: PermissionWatch
  private let preferences: Preferences
  private let configuration: Configuration
  private let reopen: @MainActor () -> Void
  private let bringBack: @MainActor (GuideMark.Origin) -> Void
  private let pause: @MainActor (Duration) async throws -> Void
  private let hosting: CardHostingView<GuideView<AppDragIcon>>
  private let window: CardWindow
  private let fade: CardFade
  private let ghost = DragGhost()
  private lazy var dock = GuideDock(
    card: window,
    ghost: ghost,
    showsGhost: { [weak self] in self?.showsGhost == true },
    placed: { [weak self] in self?.fade.show() },
    lost: { [weak self] in self?.close() },
    looked: { [weak self] in self?.looked() }
  )
  private var progress: GuideProgress?
  private var origin = GuideMark.Origin.settings
  private var following: Following?
  // The quiet notices already counted, so only one that comes while this permission is guided marks an old entry.
  private var quietSeen = 0
  private var moving: Task<Void, Never>?

  /// Creates the guide, closed.
  ///
  /// - Parameters:
  ///   - echo: Whether this Mac is shared, which decides what Setup needs, and whether Echo is reopening.
  ///   - permissions: Where each permission stands.
  ///   - preferences: Where the guide's mark is kept.
  ///   - configuration: This copy of Echo, and this Mac's macOS.
  ///   - reopen: Reopens Echo, as Settings' Reopen does.
  ///   - bringBack: Brings the window the guide was opened from back in front once everything is on.
  ///   - pause: Waits; the clock's sleep outside tests.
  init(
    echo: EchoController,
    permissions: PermissionWatch,
    preferences: Preferences,
    configuration: Configuration,
    reopen: @escaping @MainActor () -> Void,
    bringBack: @escaping @MainActor (GuideMark.Origin) -> Void,
    pause: @escaping @MainActor (Duration) async throws -> Void = { try await Task.sleep(for: $0) }
  ) {
    self.echo = echo
    self.permissions = permissions
    self.preferences = preferences
    self.configuration = configuration
    self.reopen = reopen
    self.bringBack = bringBack
    self.pause = pause
    // The first drawing's icon does nothing yet: each drawing after hands it the guide's own.
    let icon = AppDragIcon(app: configuration.app, ghost: ghost, dragging: { _ in }, landed: {})
    hosting = CardHostingView(rootView: GuideView(state: Self.idle, icon: icon) { _ in })
    hosting.sizingOptions = [.intrinsicContentSize]
    window = CardWindow(content: hosting.pinnedToTop(), keyboard: .never)
    // Beside System Settings and over other apps' windows, under System Settings' own sheets and its list's + panel.
    window.level = .floating
    fade = CardFade(window)
    hosting.resized = { [weak self] in
      self?.fit($0)
    }
  }

  /// Opens the guide on `permission`, and its list in System Settings.
  ///
  /// - Parameters:
  ///   - permission: The permission to allow.
  ///   - origin: Where the person asked, which counts what it needs and comes back once all is on.
  func open(_ permission: Permission, from origin: GuideMark.Origin) {
    self.origin = origin
    guide(GuideProgress(permission: permission))
  }

  /// Picks up a guide cut short by Echo reopening.
  ///
  /// - Parameter mark: Where it was.
  func resume(_ mark: GuideMark) {
    origin = mark.origin
    guide(GuideProgress.resumed(mark, on: permissions.states[mark.permission] == true))
  }

  /// Closes the guide; the rows go on saying what's left, and nothing else asks.
  func close() {
    moving?.cancel()
    moving = nil
    dock.stop()
    // A card taken off the screen under the pointer never hears it leave the icon: the next guide's ghost isn't held.
    ghost.pause(false)
    fade.hide()
    following?.stop()
    if following != nil {
      permissions.end()
    }
    following = nil
    progress = nil
    preferences.guideMark = nil
  }

  private var state: GuideState {
    progress.map(state(of:)) ?? Self.idle
  }

  private var showsGhost: Bool {
    progress.map { state(of: $0).showsGhost } ?? false
  }

  private func state(of progress: GuideProgress) -> GuideState {
    GuidePresenter.state(
      progress: progress,
      needed: origin.needs(sharing: echo.sharing),
      states: permissions.states,
      macOS: configuration.macOS,
      translocated: configuration.isTranslocated,
      reopening: echo.reopening
    )
  }

  // A permission to guide: its list opens, the ghost starts over, and the card follows macOS from here.
  private func guide(_ next: GuideProgress) {
    moving?.cancel()
    moving = nil
    progress = next
    quietSeen = permissions.quietNotices
    note()
    dock.restartGhost()
    if following == nil {
      permissions.begin()
      following = follow { [permissions, echo] in
        (permissions.states, permissions.quietNotices, echo.sharing, echo.reopening)
      } apply: { [weak self] now in
        self?.followed(now.0, quiet: now.1)
      }
      dock.start()
    } else {
      draw()
    }
    if let list = next.permission.settingsURL {
      NSWorkspace.shared.open(list)
    }
    if next.done {
      turnedOn()
    }
  }

  // What macOS says now: the permission on, or a notice that left it off, which means an old entry.
  private func followed(_ states: [Permission: Bool], quiet: Int) {
    guard var next = progress else {
      return
    }
    next.read(on: states[next.permission] == true, quietNotice: quiet > quietSeen)
    quietSeen = max(quietSeen, quiet)
    changed(to: next)
  }

  private func dropLanded() {
    guard var next = progress, !next.done else {
      return
    }
    next.dropLanded()
    changed(to: next)
  }

  private func changed(to next: GuideProgress) {
    guard let before = progress else {
      return
    }
    progress = next
    if next != before {
      note()
    }
    if next.stale != before.stale {
      dock.restartGhost()
    }
    draw()
    if next.done, !before.done {
      turnedOn()
    }
  }

  // Once on: VoiceOver hears it, the tick shows a moment, then the next permission still off, or the window the
  // guide came from.
  private func turnedOn() {
    if case .on(let text) = state.status {
      AccessibilityNotification.Announcement(text)
        .post()
    }
    moving?.cancel()
    // Unstructured: the tick's moment, owned by the guide and cancelled as it closes or guides another permission.
    moving = Task { [weak self, pause] in
      guard (try? await pause(Self.tickShown)) != nil, let self else {
        return
      }
      self.moveOn()
    }
  }

  private func moveOn() {
    guard let done = progress else {
      return
    }
    let next = GuideProgress.next(
      after: done.permission,
      needed: origin.needs(sharing: echo.sharing),
      states: permissions.states
    )
    guard let next else {
      let origin = origin
      close()
      bringBack(origin)
      return
    }
    guide(GuideProgress(permission: next))
  }

  // The mark is written before anything can make Echo quit, and again on each change; a permission on needs none.
  private func note() {
    guard let progress, !progress.done else {
      preferences.guideMark = nil
      return
    }
    preferences.guideMark = GuideMark(
      permission: progress.permission,
      origin: origin,
      dropped: progress.dropped,
      at: .now
    )
  }

  // macOS's notice can come late or not at all: while Accessibility is guided, each look reads it too.
  private func looked() {
    if progress?.permission == .accessibility {
      permissions.refresh(.accessibility)
    }
  }

  // While a drag of Echo runs, the card steps back, so the list beside it shows.
  private func dim(_ dragging: Bool) {
    NSAnimationContext.runAnimationGroup { context in
      context.duration = Motion.crossFade
      context.timingFunction = .strong
      window.animator().alphaValue = dragging ? Self.dimmed : 1
    }
  }

  private func handle(_ event: GuideEvent) {
    switch event {
    case .close:
      close()
    case .reopen:
      reopen()
    case .showInFinder:
      NSWorkspace.shared.activateFileViewerSelecting([configuration.app])
    }
  }

  // The card redrawn. Before it shows it takes its size at once, for the dock to place it by.
  private func draw() {
    let icon = AppDragIcon(app: configuration.app, ghost: ghost) { [weak self] in
      self?.dim($0)
    } landed: { [weak self] in
      self?.dropLanded()
    }
    hosting.rootView = GuideView(state: state, icon: icon) { [weak self] in self?.handle($0) }
    guard !window.isVisible else {
      return
    }
    let size = hosting.fittingSize
    var card = window.card
    card.origin.y += card.height - size.height
    card.size = size
    window.setCard(card, display: true)
  }

  // A card on the screen keeps its top edge beside System Settings as a step's line or a third step changes its
  // height, resizing in step with them.
  private func fit(_ size: NSSize) {
    guard window.isVisible else {
      return
    }
    window.fitCard(size, over: Motion.crossFade)
  }

  private static let idle = GuidePresenter.state(
    progress: GuideProgress(permission: .accessibility),
    needed: [],
    states: [:],
    macOS: OperatingSystemVersion(majorVersion: 0, minorVersion: 0, patchVersion: 0),
    translocated: false,
    reopening: false
  )
}

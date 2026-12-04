import SwiftUI

/// The menu bar panel: a glass card under the glyph with only what matters. Arrow keys move through the Macs that
/// can be opened, Return opens one, Esc closes the panel.
public struct PanelView: View {
  let state: PanelState
  /// Counts the panel's openings: each one starts with nothing lit.
  let opening: Int
  let send: (PanelEvent) -> Void
  @State private var highlighted: PanelRow?
  // The Mac row the pointer is on, lit or not: a row that can't be opened says under it what would open it. Kept here,
  // as `highlighted` is, because a panel closing under the pointer never hears it leave.
  @State private var pointed: String?
  @FocusState private var focused: Bool
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  /// Creates the panel.
  ///
  /// - Parameters:
  ///   - state: What it draws.
  ///   - opening: Which opening this is.
  ///   - send: Receives what the person does.
  public init(state: PanelState, opening: Int, send: @escaping (PanelEvent) -> Void) {
    self.state = state
    self.opening = opening
    self.send = send
  }

  /// The view's content.
  public var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      PanelHeader(title: state.shareTitle, detail: state.shareDetail, isOn: state.isSharing) {
        send(.share($0))
      }
      if let callout = state.callout {
        PanelCalloutView(callout: callout, send: send)
          .padding(PanelLayout.calloutMargin)
          .transition(entrance)
      }
      if let problem = state.problemLine {
        Label(problem, systemImage: "exclamationmark.triangle.fill")
          .font(Typography.caption)
          .foregroundStyle(.secondary)
          .symbolRenderingMode(.multicolor)
          .padding(.horizontal, PanelLayout.rowPadding)
          .padding(.bottom, Spacing.s)
          .transition(entrance)
      }
      if let person = state.person {
        PanelPersonRow(person: person) { send(.stop) }
          .transition(entrance)
      }
      separator
      Text(state.section)
        .font(Typography.section)
        .foregroundStyle(.secondary)
        .padding(
          EdgeInsets(top: PanelLayout.sectionGap, leading: PanelLayout.rowPadding, bottom: Spacing.xs, trailing: 0)
        )
      if state.isLooking {
        looking
          .transition(.opacity)
      }
      if state.isEmpty {
        PanelEmpty(title: state.emptyTitle, detail: state.emptyDetail, openSetup: state.openSetup) {
          send(.openSetup)
        }
        .transition(.opacity)
      }
      ForEach(state.macs) { mac in
        PanelMacRow(
          mac: mac,
          isHighlighted: highlighted == .mac(mac.id),
          isPointed: pointed == mac.id,
          hover: point(mac)
        ) {
          send(.open(id: mac.id))
        }
        .transition(entrance)
      }
      separator
      PanelMenuRow(
        title: state.settings,
        keys: state.settingsKeys,
        shortcut: state.settingsKey,
        isLit: highlighted == .settings,
        hover: light(.settings)
      ) { send(.settings) }
      PanelMenuRow(
        title: state.quit,
        keys: state.quitKeys,
        shortcut: state.quitKey,
        isLit: highlighted == .quit,
        hover: light(.quit)
      ) { send(.quit) }
    }
    .padding(PanelLayout.inset)
    .frame(width: PanelLayout.width)
    .glassCard(radius: Radius.panel)
    // Rows come and go, and change, in one soft motion, and the card's height follows them: outside the glass, so its
    // shape moves with them.
    .animation(Motion.strong(Motion.panelChange), value: state)
    .focusable()
    .focused($focused)
    .focusEffectDisabled()
    .onKeyPress(.downArrow) { move(by: 1) }
    .onKeyPress(.upArrow) { move(by: -1) }
    .onKeyPress(.return) {
      guard let event = PanelSelection.event(for: highlighted, in: state.macs) else {
        return .ignored
      }
      send(event)
      return .handled
    }
    .onKeyPress(.escape) {
      send(.close)
      return .handled
    }
    .onAppear { focused = true }
    // A lit Mac that can no longer be opened, as when its check says it isn't sharing, goes dark.
    .onChange(of: state.macs) {
      let rows = PanelSelection.rows(state.macs)
      if let highlighted, !rows.contains(highlighted) {
        self.highlighted = nil
      }
    }
    .onChange(of: opening) {
      highlighted = nil
      pointed = nil
      focused = true
    }
    .topOfWindow()
  }

  // A row of its own while the list is empty and a look is under way: Echo's mark swapping in the tile's place.
  private var looking: some View {
    HStack(spacing: PanelLayout.rowGap) {
      ConnectingMark(side: ControlLayout.tile)
        // On glass the mark's secondary style resolves from a vibrant one, which its canvas can't draw, and it
        // vanishes; from a plain colour it draws.
        .foregroundStyle(Color.primary)
      Text(state.lookingTitle)
        .font(Typography.small)
        .foregroundStyle(.secondary)
    }
    .padding(.horizontal, PanelLayout.rowPadding)
    .frame(height: PanelLayout.row)
    .accessibilityElement(children: .combine)
  }

  private var separator: some View {
    Divider()
      .padding(.vertical, PanelLayout.sectionGap)
  }

  // A row comes in from a little above, fading; with Reduce Motion it only fades.
  private var entrance: RowEntrance {
    RowEntrance(travel: reduceMotion ? 0 : PanelLayout.rowEntrance)
  }

  private func move(by step: Int) -> KeyPress.Result {
    guard let next = PanelSelection.next(after: highlighted, step: step, in: PanelSelection.rows(state.macs)) else {
      return .ignored
    }
    // The arrows move the light at once, both ways, as in a menu: a soft let-go would trail behind a held key.
    withTransaction(\.disablesAnimations, true) {
      highlighted = next
    }
    return .handled
  }

  // The pointer on a Mac's row: the row says its hint while the pointer stays, and is lit when it can be opened.
  private func point(_ mac: PanelMac) -> (Bool) -> Void {
    let lights = light(.mac(mac.id), if: mac.canOpen)
    return { hovering in
      withAnimation(Motion.strong(hovering ? Motion.lightIn : Motion.lightOut)) {
        if hovering {
          pointed = mac.id
        } else if pointed == mac.id {
          pointed = nil
        }
      }
      lights(hovering)
    }
  }

  // The pointer lights the row it is on, as in a menu, and only one row at a time: a row that can't be opened isn't
  // lit, but leaving any row lets it go.
  private func light(_ row: PanelRow, if canLight: Bool = true) -> (Bool) -> Void {
    { hovering in
      if hovering, canLight {
        highlighted = row
      } else if !hovering, highlighted == row {
        highlighted = nil
      }
    }
  }
}

#if DEBUG
  #Preview("Someone is using this Mac") {
    PanelView(state: PreviewStates.panelInUse, opening: 0) { _ in }
      .padding()
  }

  #Preview("Someone is using this Mac, dark") {
    PanelView(state: PreviewStates.panelInUse, opening: 0) { _ in }
      .padding()
      .preferredColorScheme(.dark)
  }

  #Preview("Opening a Mac") {
    PanelView(state: PreviewStates.panelOpening, opening: 0) { _ in }
      .padding()
  }

  #Preview("No other Macs yet") {
    PanelView(state: PreviewStates.panelEmpty, opening: 0) { _ in }
      .padding()
  }

  #Preview("No other Macs yet, dark") {
    PanelView(state: PreviewStates.panelEmpty, opening: 0) { _ in }
      .padding()
      .preferredColorScheme(.dark)
  }

  #Preview("Looking for your Macs") {
    PanelView(state: PreviewStates.panelLooking, opening: 0) { _ in }
      .padding()
  }

  #Preview("Looking for your Macs, dark") {
    PanelView(state: PreviewStates.panelLooking, opening: 0) { _ in }
      .padding()
      .preferredColorScheme(.dark)
  }

  #Preview("Sharing couldn't start") {
    PanelView(state: PreviewStates.panelCantListen, opening: 0) { _ in }
      .padding()
  }

  #Preview("Sharing couldn't start, dark") {
    PanelView(state: PreviewStates.panelCantListen, opening: 0) { _ in }
      .padding()
      .preferredColorScheme(.dark)
  }

  #Preview("Pair your Macs again") {
    PanelView(state: PreviewStates.panelPairAgain, opening: 0) { _ in }
      .padding()
  }

  #Preview("Pair your Macs again, dark") {
    PanelView(state: PreviewStates.panelPairAgain, opening: 0) { _ in }
      .padding()
      .preferredColorScheme(.dark)
  }

  #Preview("Echo couldn't reopen") {
    PanelView(state: PreviewStates.panelReopenFailed, opening: 0) { _ in }
      .padding()
  }

  #Preview("Echo couldn't reopen, dark") {
    PanelView(state: PreviewStates.panelReopenFailed, opening: 0) { _ in }
      .padding()
      .preferredColorScheme(.dark)
  }

  #Preview("A Mac in a window") {
    PanelView(state: PreviewStates.panelVisiting, opening: 0) { _ in }
      .padding()
  }

  #Preview("A Mac in a window, dark") {
    PanelView(state: PreviewStates.panelVisiting, opening: 0) { _ in }
      .padding()
      .preferredColorScheme(.dark)
  }
#endif

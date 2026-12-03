import SwiftUI

/// The menu bar panel: a glass card under the glyph with only what matters. Arrow keys move through the Macs that
/// can be opened, Return opens one, Esc closes the panel.
public struct PanelView: View {
  let state: PanelState
  /// Counts the panel's openings: each one starts with nothing lit.
  let opening: Int
  let send: (PanelEvent) -> Void
  @State private var highlighted: PanelRow?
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
    // Read here, on the main actor, for the opening motion's closure, which may run elsewhere.
    let still = reduceMotion
    VStack(alignment: .leading, spacing: 0) {
      PanelHeader(title: state.shareTitle, detail: state.shareDetail, isOn: state.isSharing) {
        send(.share($0))
      }
      if let problem = state.problem {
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
      if state.macs.isEmpty {
        Text(state.empty)
          .font(Typography.caption)
          .foregroundStyle(.secondary)
          .padding(.horizontal, PanelLayout.rowPadding)
          .padding(.vertical, Spacing.s)
          .transition(.opacity)
      }
      ForEach(state.macs) { mac in
        PanelMacRow(mac: mac, isHighlighted: highlighted == .mac(mac.id), hover: light(.mac(mac.id), if: mac.canOpen)) {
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
    // Rows come and go, and change, in one soft motion, and the card's height follows them.
    .animation(Motion.strong(Motion.panelChange), value: state)
    .glassCard(radius: Radius.panel)
    .keyframeAnimator(initialValue: PanelLayout.opened, trigger: opening) { card, shown in
      card
        .opacity(shown)
        .scaleEffect(still ? 1 : PanelLayout.openingScale + (1 - PanelLayout.openingScale) * shown, anchor: .top)
    } keyframes: { _ in
      KeyframeTrack {
        // A jump, not a zero-length step: a step of no time divides by zero.
        MoveKeyframe(0)
        CubicKeyframe(1, duration: Motion.panelOpen)
      }
    }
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
      focused = true
    }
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
    highlighted = next
    return .handled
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
#endif

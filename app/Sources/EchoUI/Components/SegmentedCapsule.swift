import SwiftUI

/// Two or three choices in one capsule, such as Watch · Control or Fit · 100%: the chosen one raised, or filled with
/// the accent where choosing it matters, as Control does. One highlight glides to the chosen segment on a spring,
/// taking on its colour as it goes; with Reduce Motion it moves at once. Read by VoiceOver as a segmented control.
///
/// The highlight is one shape behind the segments, placed from where each segment sits, and it follows a copy of the
/// choice changed in its own animation: so it travels however the choice arrives, from a click, a shortcut or the
/// menu, and whether or not the window around it animates.
struct SegmentedCapsule<Value: Hashable>: View {
  struct Item {
    let value: Value
    let title: String
    var symbol: String?
    var accent = false
    /// What the pointer resting on it shows, when it isn't the title alone.
    var help: String?
  }

  /// What VoiceOver calls the choice, such as "Watch or control".
  let label: String
  let items: [Item]
  let selected: Value
  /// Whether segments with a symbol show it alone, as the toolbar does when the window is narrow.
  var iconsOnly = false
  /// Bumped to make the accent segment's symbol bounce, as when Control is refused.
  var pulse = 0
  let choose: (Value) -> Void

  // The choice the highlight shows: the selection, changed inside an animation. It starts as the selection, so the
  // first change glides as later ones do.
  @State private var shown: Value
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  init(
    label: String,
    items: [Item],
    selected: Value,
    iconsOnly: Bool = false,
    pulse: Int = 0,
    choose: @escaping (Value) -> Void
  ) {
    self.label = label
    self.items = items
    self.selected = selected
    self.iconsOnly = iconsOnly
    self.pulse = pulse
    self.choose = choose
    _shown = State(initialValue: selected)
  }

  var body: some View {
    HStack(spacing: 0) {
      ForEach(items, id: \.value) { item in
        segment(item)
          .anchorPreference(key: SegmentBounds<Value>.self, value: .bounds) { [item.value: $0] }
      }
    }
    .backgroundPreferenceValue(SegmentBounds<Value>.self) { bounds in
      GeometryReader { proxy in
        if let anchor = bounds[shown] {
          let place = proxy[anchor]
          highlight
            .frame(width: place.width, height: place.height)
            .offset(x: place.minX, y: place.minY)
        }
      }
    }
    .onChange(of: selected) { _, next in
      withAnimation(reduceMotion ? nil : Motion.segmentSlide) {
        shown = next
      }
    }
    .padding(Spacing.xxs)
    .glassEffect(.regular.interactive(), in: .capsule)
    .accessibilityRepresentation {
      Picker(label, selection: Binding(get: { selected }, set: { choose($0) })) {
        ForEach(items, id: \.value) { item in
          Text(item.title)
            .tag(item.value)
        }
      }
      .pickerStyle(.segmented)
    }
  }

  private var highlight: some View {
    let chosen = items.first { $0.value == shown }
    let accent = chosen?.accent ?? false
    return Capsule()
      .fill(accent ? Color.accentColor : Palette.segment)
      .shadow(
        color: Palette.shadow.opacity(accent ? 0 : ControlLayout.segmentShadow),
        radius: ControlLayout.buttonShadowRadius,
        y: ControlLayout.shadowDrop
      )
  }

  private func segment(_ item: Item) -> some View {
    let chosen = item.value == shown
    return Button {
      choose(item.value)
    } label: {
      HStack(spacing: ControlLayout.segmentGap) {
        if let symbol = item.symbol {
          Image(systemName: symbol)
            .symbolEffect(.bounce, value: item.accent ? pulse : 0)
        }
        if !iconsOnly || item.symbol == nil {
          Text(item.title)
        }
      }
      .font(Typography.callout)
      .lineLimit(1)
      .foregroundStyle(chosen ? (item.accent ? Palette.onAccent : .primary) : .secondary)
      .padding(.horizontal, Spacing.m)
      .frame(height: ControlLayout.segment)
      .contentShape(Capsule())
    }
    .buttonStyle(.plain)
    .help(item.help ?? item.title)
  }
}

#if DEBUG
  #Preview("Watch or control, chosen by a click") {
    @Previewable @State var mode = ViewerMode.watching
    let chrome = PreviewStates.controlling
    SegmentedCapsule(
      label: chrome.modeLabel,
      items: [
        .init(value: ViewerMode.watching, title: chrome.watch, symbol: "eye", help: chrome.watchHelp),
        .init(
          value: ViewerMode.controlling,
          title: chrome.control,
          symbol: "cursorarrow",
          accent: true,
          help: chrome.controlHelp
        ),
      ],
      selected: mode
    ) { mode = $0 }
    .padding()
  }
#endif

import SwiftUI

/// Two or three choices in one capsule, such as Watch · Control or Fit · 100%: the chosen one raised, or filled with
/// the accent where choosing it matters, as Control does. One highlight slides to the chosen segment, taking on its
/// colour as it goes; with Reduce Motion it moves at once. Read by VoiceOver as a segmented control.
struct SegmentedCapsule<Value: Hashable>: View {
  struct Item {
    let value: Value
    let title: String
    var symbol: String?
    var accent = false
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

  @Namespace private var highlight
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  var body: some View {
    HStack(spacing: 0) {
      ForEach(items, id: \.value) { item in
        segment(item)
      }
    }
    .animation(reduceMotion ? nil : Motion.segmentSlide, value: selected)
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

  private func segment(_ item: Item) -> some View {
    let chosen = item.value == selected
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
      .background {
        if chosen {
          Capsule()
            .fill(item.accent ? Color.accentColor : Palette.segment)
            .shadow(
              color: Palette.shadow.opacity(item.accent ? 0 : ControlLayout.segmentShadow),
              radius: ControlLayout.buttonShadowRadius,
              y: ControlLayout.shadowDrop
            )
            .matchedGeometryEffect(id: "highlight", in: highlight)
        }
      }
      .contentShape(Capsule())
    }
    .buttonStyle(.plain)
    .help(item.title)
  }
}

import SwiftUI

/// A problem under the panel's switch: a warning, a short title, one line, and its buttons.
struct PanelCalloutView: View {
  let callout: PanelCallout
  let send: (PanelEvent) -> Void

  var body: some View {
    HStack(alignment: .top, spacing: PanelLayout.rowGap) {
      Image(systemName: "exclamationmark.triangle.fill")
        .font(.system(size: PanelLayout.calloutSymbol))
        .symbolRenderingMode(.multicolor)
        .accessibilityHidden(true)
      VStack(alignment: .leading, spacing: Spacing.xxs) {
        Text(callout.title)
          .font(Typography.calloutTitle)
          .accessibilityAddTraits(.isHeader)
        Text(callout.detail)
          .font(Typography.caption)
          .lineSpacing(Typography.captionLeading)
          .foregroundStyle(.secondary)
          .fixedSize(horizontal: false, vertical: true)
        HStack(spacing: Spacing.xs + Spacing.xxs) {
          ForEach(callout.actions, id: \.title) { action in
            Button(action.title) { send(action.event) }
              .buttonStyle(.capsule(action.isPrimary ? .primary : .plain, .small))
          }
        }
        .padding(.top, Spacing.s)
      }
      Spacer(minLength: 0)
    }
    .padding(PanelLayout.rowPadding)
    .background(Palette.fillSoft, in: RoundedRectangle(cornerRadius: Radius.row))
    .overlay {
      RoundedRectangle(cornerRadius: Radius.row)
        .strokeBorder(Palette.controlStroke, lineWidth: ControlLayout.hairline)
    }
    .accessibilityElement(children: .contain)
  }
}

#if DEBUG
  #Preview("Sharing couldn't start") {
    if let callout = PreviewStates.panelCantListen.callout {
      PanelCalloutView(callout: callout) { _ in }
        .frame(width: PanelLayout.width)
        .padding()
    }
  }

  #Preview("Pair your Macs again, dark") {
    if let callout = PreviewStates.panelPairAgain.callout {
      PanelCalloutView(callout: callout) { _ in }
        .frame(width: PanelLayout.width)
        .padding()
        .preferredColorScheme(.dark)
    }
  }
#endif

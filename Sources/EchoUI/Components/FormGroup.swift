import SwiftUI

/// Rows on a rounded group with thin lines between them, as in Setup and Settings, drawn in its look (``FormLook``).
struct FormGroup<Content: View>: View {
  var title: String?
  var footnote: String?
  var look = FormLook.window
  @ViewBuilder let content: Content

  var body: some View {
    VStack(alignment: .leading, spacing: Spacing.s) {
      if let title {
        Text(title)
          .font(look.title)
          .foregroundStyle(look.titleStyle)
          .padding(.leading, Spacing.xs)
          .accessibilityAddTraits(.isHeader)
      }
      VStack(spacing: 0) {
        Group(subviews: content) { rows in
          // Each row keeps its own identity, so one coming in fades in at its place as the rows after it make room,
          // rather than the rows trading content by position.
          ForEach(rows) { row in
            if row.id != rows.first?.id {
              Divider()
                .padding(.leading, look.separator.leading)
                .padding(.trailing, look.separator.trailing)
            }
            row
          }
        }
      }
      .environment(\.formLook, look)
      .background(look.ground, in: RoundedRectangle(cornerRadius: Radius.group))
      .overlay {
        RoundedRectangle(cornerRadius: Radius.group)
          .strokeBorder(Palette.groupStroke, lineWidth: ControlLayout.hairline)
      }
      if let footnote {
        Text(footnote)
          .font(Typography.caption)
          .lineSpacing(Typography.captionLeading)
          .foregroundStyle(.secondary)
          .fixedSize(horizontal: false, vertical: true)
          .padding(.horizontal, Spacing.xs)
      }
    }
  }
}

#if DEBUG
  #Preview("On the window and on the card, with a title and a footnote") {
    let sharing = PreviewStates.settingsSharing
    HStack(spacing: 0) {
      ForEach([FormLook.window, .card], id: \.self) { look in
        FormGroup(title: sharing.sharingTitle, footnote: PreviewStates.settingsMacs.allowed.footnote, look: look) {
          FormRow(symbol: sharing.share.symbol, title: sharing.share.title, detail: sharing.share.detail) {}
          FormRow(
            symbol: sharing.openAtLogin.symbol,
            title: sharing.openAtLogin.title,
            detail: sharing.openAtLogin.detail
          ) {}
        }
        .padding()
        .frame(width: SettingsLayout.setupWidth)
        .background(look == .window ? Palette.window : Palette.card)
      }
    }
  }
#endif

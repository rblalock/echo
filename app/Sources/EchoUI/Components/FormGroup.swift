import SwiftUI

/// Rows on a rounded card with thin lines between them, as in Setup and Settings.
struct FormGroup<Content: View>: View {
  var title: String?
  var footnote: String?
  /// Where the lines between rows start and end: under the text, past the tile, as in System Settings.
  var separator = EdgeInsets(top: 0, leading: Spacing.l, bottom: 0, trailing: Spacing.l)
  @ViewBuilder let content: Content

  var body: some View {
    VStack(alignment: .leading, spacing: Spacing.s) {
      if let title {
        Text(title)
          .font(Typography.headline)
          .padding(.leading, Spacing.xs)
      }
      VStack(spacing: 0) {
        Group(subviews: content) { rows in
          // Each row keeps its own identity, so one coming in fades in at its place as the rows after it make room,
          // rather than the rows trading content by position.
          ForEach(rows) { row in
            if row.id != rows.first?.id {
              Divider()
                .padding(.leading, separator.leading)
                .padding(.trailing, separator.trailing)
            }
            row
          }
        }
      }
      .background(Palette.group, in: RoundedRectangle(cornerRadius: Radius.group))
      .overlay {
        RoundedRectangle(cornerRadius: Radius.group)
          .strokeBorder(Palette.groupStroke, lineWidth: ControlLayout.hairline)
      }
      if let footnote {
        Text(footnote)
          .font(Typography.caption)
          .lineSpacing(Typography.captionLeading)
          .foregroundStyle(.secondary)
          .padding(.horizontal, Spacing.xs)
      }
    }
  }
}

#if DEBUG
  #Preview("Two rows, with a title and a footnote") {
    let settings = PreviewStates.settings
    FormGroup(title: settings.newMacsTitle, footnote: settings.rememberedFootnote) {
      FormRow(title: settings.share.title, detail: settings.share.detail) {}
      FormRow(title: settings.openAtLogin.title, detail: settings.openAtLogin.detail) {}
    }
    .padding()
    .frame(width: SettingsLayout.setupWidth)
  }
#endif

import SwiftUI

/// The title band over Settings' card: "Settings / Sharing", on the window buttons' line. It moves in to sit after the
/// toggle as the sidebar folds away, with the card's edge, as the main window's header does. The window can be dragged
/// by it.
struct SettingsHeader: View {
  /// "Settings".
  let title: String
  /// The section's name.
  let section: String
  /// The inset before its words: its own beside the sidebar, clear of the window buttons and the toggle without it.
  let leading: CGFloat
  /// How much of its room its words hold back while the sidebar moves (``SidebarSlide``).
  let hold: CGFloat

  var body: some View {
    HStack(spacing: SettingsLayout.crumbGap) {
      Text(title)
        .font(Typography.headline)
      Text(verbatim: SettingsLayout.crumbSeparator)
        .font(Typography.body)
        .foregroundStyle(.tertiary)
        .accessibilityHidden(true)
      Text(section)
        .font(Typography.body)
        .foregroundStyle(.secondary)
      Spacer(minLength: 0)
    }
    .lineLimit(1)
    .padding(.trailing, hold)
    .padding(.leading, leading)
    .frame(height: WindowChrome.titleBand)
    .background {
      Color.clear
        .contentShape(Rectangle())
        .gesture(WindowDragGesture())
    }
    .accessibilityElement(children: .combine)
    .accessibilityAddTraits(.isHeader)
  }
}

#if DEBUG
  #Preview("Beside the sidebar, and after the toggle") {
    let settings = PreviewStates.settingsHome
    VStack(spacing: 0) {
      SettingsHeader(title: settings.title, section: settings.sectionTitle, leading: MainLayout.headerInset, hold: 0)
      SettingsHeader(
        title: settings.title,
        section: settings.sectionTitle,
        leading: PreviewStates.headerBesideToggle,
        hold: 0
      )
    }
    .frame(width: SettingsLayout.size.width - MainLayout.sidebarWidth)
    .background(Palette.groundRecessed)
  }
#endif

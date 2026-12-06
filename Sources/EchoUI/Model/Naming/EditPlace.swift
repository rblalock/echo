/// Where a Mac's name and icon are being changed: its name in place, or the editor on its row or on its page.
public enum EditPlace: Equatable, Sendable {
  /// The name, in place in its row, as Finder renames.
  case inPlace
  /// The editor, from the Mac's row: in the sidebar, or in Settings for this Mac.
  case onRow
  /// The editor, from the pencil on the Mac's page.
  case onPage
}

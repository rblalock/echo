import SwiftUI

/// What the sidebar draws and how it stands: this Mac, the other Macs, "Add a Mac…" and the gear.
public struct SidebarState: Equatable, Sendable {
  /// Beside the card or hidden.
  public var mode: SidebarMode
  /// Whether it shows over the card, as the person asks with the toggle while the card has no room beside it.
  public var overlay: Bool
  /// The band above its first row, which keeps clear of the title bar: the window's title band, or in full screen
  /// over the picture, the title bar macOS slides down there.
  public var topBand: CGFloat
  /// This Mac.
  public var thisMac: ThisMacState
  /// "Your Macs".
  public var macsHeading: String
  /// The other Macs, in the panel's words.
  public var macs: [PanelMac]
  /// The row chosen, whose page the card shows.
  public var selected: SidebarItem?
  /// Whether no Mac is listed yet while a look is under way.
  public var isLooking: Bool
  /// "Looking for your Macs…".
  public var lookingTitle: String
  /// "Add a Mac…".
  public var add: String
  /// "Settings".
  public var settings: String
  /// A Mac's name and icon while they are being changed, if one is.
  public var editor: MacEditorState?
  /// "Rename", in a row's menu.
  public var rename: String
  /// "Edit Name and Icon…", in a row's menu.
  public var editLook: String
  /// "Show Sidebar".
  public var showSidebar: String
  /// "Hide Sidebar".
  public var hideSidebar: String
  /// The toggle's shortcut, as written: "⌃⌘S".
  public var sidebarKeys: String

  /// Creates the state.
  public init(
    mode: SidebarMode,
    overlay: Bool,
    topBand: CGFloat,
    thisMac: ThisMacState,
    macsHeading: String,
    macs: [PanelMac],
    selected: SidebarItem?,
    isLooking: Bool,
    lookingTitle: String,
    add: String,
    settings: String,
    editor: MacEditorState?,
    rename: String,
    editLook: String,
    showSidebar: String,
    hideSidebar: String,
    sidebarKeys: String
  ) {
    self.mode = mode
    self.overlay = overlay
    self.topBand = topBand
    self.thisMac = thisMac
    self.macsHeading = macsHeading
    self.macs = macs
    self.selected = selected
    self.isLooking = isLooking
    self.lookingTitle = lookingTitle
    self.add = add
    self.settings = settings
    self.editor = editor
    self.rename = rename
    self.editLook = editLook
    self.showSidebar = showSidebar
    self.hideSidebar = hideSidebar
    self.sidebarKeys = sidebarKeys
  }

  /// The sidebar as it stands beside the card: while it shows over the card the editor is that copy's alone, so a Mac's
  /// name and icon are never changed from two places at once.
  public var besideCard: SidebarState {
    var beside = self
    if overlay {
      beside.editor = nil
    }
    return beside
  }

  /// What the toggle says it does: show the sidebar while it is away, else hide it.
  ///
  /// - Parameter shown: Whether the sidebar shows now, beside the card or over it.
  /// - Returns: The toggle's name.
  public func toggleName(shown: Bool) -> String {
    shown ? hideSidebar : showSidebar
  }

  /// The toggle's name with its shortcut, as the pointer resting on it shows.
  ///
  /// - Parameter shown: Whether the sidebar shows now.
  /// - Returns: The help.
  public func toggleHelp(shown: Bool) -> String {
    "\(toggleName(shown: shown)) (\(sidebarKeys))"
  }
}

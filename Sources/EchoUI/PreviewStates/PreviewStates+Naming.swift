#if DEBUG
  import SwiftUI

  extension PreviewStates {
    /// One of the other Macs, renamed "Studio" and drawn as a Mac Studio.
    static let editorNamed = editor(
      .mac("studio"),
      name: "Studio",
      own: "Kaan's Mac",
      icon: .macStudio,
      note: otherNote
    )
    /// This Mac with nothing chosen: its own name in the empty field, and the icon its name suggests.
    static let editorOwnName = editor(.thisMac, name: "", own: "MacBook Pro", icon: .laptop, note: thisMacNote)

    /// This Mac renamed in place, its field emptied to its own name.
    static var editorThisMacInPlace: MacEditorState {
      var editor = editorOwnName
      editor.place = .inPlace
      return editor
    }

    /// Settings with the editor of this Mac's name and icon open.
    static var settingsEditingThisMac: SettingsState {
      var state = settings
      state.editor = editorOwnName
      return state
    }

    private static let otherNote = "Only this Mac uses this name."
    private static let thisMacNote = "Other Macs see this name."

    private static func editor(
      _ target: EditTarget,
      name: String,
      own: String,
      icon: MacIcon,
      note: String
    ) -> MacEditorState {
      MacEditorState(
        target: target,
        place: .onRow,
        name: name,
        placeholder: own,
        nameLabel: "Name",
        note: note,
        icon: icon,
        choices: MacIcon.allCases.map { MacIconChoice(icon: $0, name: iconNames[$0] ?? "", isSelected: $0 == icon) },
        iconsLabel: "Icon",
        reset: "Reset",
        canReset: !name.isEmpty,
        cancel: "Cancel",
        save: "Save"
      )
    }

    private static let iconNames: [MacIcon: String] = [
      .laptop: "Laptop", .macBook: "MacBook", .iMac: "iMac", .macMini: "Mac mini", .macStudio: "Mac Studio",
      .macPro: "Mac Pro", .display: "Display",
    ]
  }
#endif

import EchoUI

/// The editor's state, from the draft.
enum MacEditorPresenter {
  /// The editor.
  ///
  /// - Parameters:
  ///   - edit: The draft.
  ///   - target: The Mac's row as the window draws it now.
  /// - Returns: What the editor draws.
  static func state(_ edit: MacEdit, target: EditTarget) -> MacEditorState {
    let look = edit.look
    let icon = look.shownIcon(own: edit.own)
    return MacEditorState(
      target: target,
      place: edit.place,
      name: edit.name,
      placeholder: edit.own,
      nameLabel: NamingWords.name,
      note: edit.mac == .thisMac ? NamingWords.othersSee : NamingWords.onlyHere,
      icon: icon,
      choices: MacIcon.allCases.map { MacIconChoice(icon: $0, name: NamingWords.icon($0), isSelected: $0 == icon) },
      iconsLabel: NamingWords.icon,
      reset: NamingWords.reset,
      canReset: !look.isEmpty,
      cancel: NamingWords.cancel,
      save: NamingWords.save
    )
  }
}

import SwiftUI

extension View {
  /// Presents the editor of a Mac's name and icon from this view while it is being changed here. A click away keeps
  /// what it shows; after Save or Cancel the popover's own closing keeps nothing more, as editing has ended.
  ///
  /// - Parameters:
  ///   - editor: The editor, if a Mac is being changed.
  ///   - target: The Mac this view stands for.
  ///   - place: Where this view is.
  ///   - arrowEdge: The side of this view the popover opens from.
  ///   - send: Receives what the person does in it.
  /// - Returns: The view, presenting the editor while it is changed here.
  func macEditor(
    _ editor: MacEditorState?,
    for target: EditTarget,
    at place: EditPlace,
    arrowEdge: Edge,
    send: @escaping (MacEditorEvent) -> Void
  ) -> some View {
    popover(
      isPresented: Binding(get: { editor?.shows(target, at: place) == true }, set: { if !$0 { send(.save) } }),
      arrowEdge: arrowEdge
    ) {
      if let editor {
        MacEditor(editor: editor, send: send)
      }
    }
  }
}

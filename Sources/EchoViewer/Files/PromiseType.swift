import EchoWire
import Foundation
import UniformTypeIdentifiers

/// The type a promised file is promised as, for an item dragged out of the picture: the type its name says, as long as
/// it is data or a directory, which AppKit insists on, else plain data; a plain folder as a folder.
public enum PromiseType {
  /// The type's identifier.
  ///
  /// - Parameter item: The item.
  /// - Returns: A type that conforms to data or to a directory.
  public static func identifier(for item: DragItem) -> String {
    guard item.kind == .file else {
      return UTType.folder.identifier
    }
    let named = UTType(filenameExtension: (item.name as NSString).pathExtension)
    let type = named.flatMap { $0.conforms(to: .data) || $0.conforms(to: .directory) ? $0 : nil } ?? .data
    return type.identifier
  }
}

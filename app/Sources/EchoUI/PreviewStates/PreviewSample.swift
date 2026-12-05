#if DEBUG
  /// A state for a preview, with the name it is shown by.
  struct PreviewSample<Value: Sendable>: Sendable {
    let name: String
    let state: Value
  }
#endif

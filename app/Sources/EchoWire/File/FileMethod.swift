/// How a block of a transfer is packed.
public enum FileMethod: UInt8, Sendable, CaseIterable {
  /// LZFSE: fast both ways, for most of what packs at all.
  case lzfse = 1
  /// LZMA: one xz stream, starting `FD 37 7A 58 5A 00`, as Apple's compression library reads it: with any of xz's
  /// checks (none, CRC32, CRC64, SHA-256) and LZMA2 after any of xz's filters it reads (x86, ARM64 and delta were
  /// tried). Its writer uses none of either. Slower than LZFSE, and smaller where LZFSE already saved.
  case lzma = 2
}

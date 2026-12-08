import Foundation

/// What a copy held of the signed list of paired Macs, checked against this Mac's key and the newest serial.
enum ListReading: Equatable {
  /// A list this Mac signed, no older than the newest it saved.
  case trusted(PairedMacs, serial: UInt64)
  /// No list.
  case absent
  /// Bytes that aren't a list this Mac signed, or a list older than the newest it saved, as a copy from before a Mac
  /// was forgotten would be.
  case refused
  /// The copy couldn't be read now.
  case unknown

  /// Checks what the Keychain held.
  ///
  /// - Parameters:
  ///   - read: What the Keychain gave.
  ///   - seal: Checks the signature.
  ///   - latest: The newest serial saved, read before the Keychain.
  init(_ read: KeychainRead, seal: Seal, latest: UInt64) {
    switch read {
    case .found(let data): self.init(sealed: data, seal: seal, latest: latest)
    case .absent: self = .absent
    case .unreadable: self = .unknown
    }
  }

  /// Checks saved bytes: the list, its serial and this Mac's signature of both.
  ///
  /// - Parameters:
  ///   - data: The bytes.
  ///   - seal: Checks the signature.
  ///   - latest: The newest serial saved, read before `data`.
  init(sealed data: Data, seal: Seal, latest: UInt64) {
    let decoder = JSONDecoder()
    guard let sealed = try? decoder.decode(SealedList.self, from: data),
      seal.verifies(sealed.seal, of: SealedList.signed(sealed.list, serial: sealed.serial)),
      sealed.serial >= latest,
      let macs = try? decoder.decode(PairedMacs.self, from: sealed.list)
    else {
      self = .refused
      return
    }
    self = .trusted(macs, serial: sealed.serial)
  }

  /// The list and its serial, when trusted; nil for anything else.
  var trusted: (macs: PairedMacs, serial: UInt64)? {
    guard case .trusted(let macs, let serial) = self else {
      return nil
    }
    return (macs, serial)
  }
}

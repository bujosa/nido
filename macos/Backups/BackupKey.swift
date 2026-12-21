import CommonCrypto
import CryptoKit
import Foundation
import Security

// Apply only when setting a password. Restoring an existing file uses the
// original password without enforcing today's creation rules.
enum BackupPassword {
  static let minimumLength = 8
  static let hint = "Use at least \(minimumLength) characters."

  static func problem(_ value: String, confirmation: String? = nil) -> String? {
    guard value.trimmingCharacters(in: .whitespacesAndNewlines).count >= minimumLength
    else { return hint }
    if let confirmation, value != confirmation { return "The passwords do not match." }
    return nil
  }
}

// Only the derived key for an active schedule can be remembered on this Mac.
// A new configuration gets a new salt. Each file uses its own HKDF subkey.
struct BackupKey: Sendable {
  let salt: Data
  let master: SymmetricKey

  init(password: String, salt: Data) throws {
    guard salt.count == 16, !password.isEmpty else {
      throw ClipError("Enter your backup password.")
    }
    let bytes = Array(password.precomposedStringWithCanonicalMapping.utf8)
    var derived = [UInt8](repeating: 0, count: 32)
    let result = bytes.withUnsafeBytes { raw in
      salt.withUnsafeBytes { s in
        CCKeyDerivationPBKDF(
          CCPBKDFAlgorithm(kCCPBKDF2), raw.baseAddress?.assumingMemoryBound(to: Int8.self),
          raw.count, s.baseAddress?.assumingMemoryBound(to: UInt8.self), s.count,
          CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256), 600_000, &derived, 32)
      }
    }
    guard result == kCCSuccess else { throw ClipError("Unable to prepare encryption.") }
    self.salt = salt
    master = SymmetricKey(data: derived)
  }

  init(stored: Data) throws {
    guard stored.count == 48 else { throw Self.unavailable }
    salt = stored.prefix(16)
    master = SymmetricKey(data: stored.suffix(32))
  }

  static func randomSalt() -> Data {
    SymmetricKey(size: .bits128).withUnsafeBytes { Data($0) }
  }

  func fileKey(_ identifier: Data) -> SymmetricKey {
    HKDF<SHA256>.deriveKey(
      inputKeyMaterial: master, salt: identifier,
      info: Data("Nido backup v1".utf8), outputByteCount: 32)
  }

  private static var unavailable: ClipError {
    ClipError("Keychain is unavailable. Unlock your Mac and set up automatic backups again.")
  }

  private static func query(_ id: UUID) -> [String: Any] {
    [
      kSecClass as String: kSecClassGenericPassword,
      kSecAttrService as String: (Bundle.main.bundleIdentifier ?? "local.onza.clips") + ".schedule",
      kSecAttrAccount as String: id.uuidString,
    ]
  }

  func remember(_ id: UUID) throws {
    var attributes = Self.query(id)
    attributes[kSecAttrLabel as String] = "Nido automatic backups"
    attributes[kSecValueData as String] = salt + master.withUnsafeBytes { Data($0) }
    attributes[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
    guard SecItemAdd(attributes as CFDictionary, nil) == errSecSuccess else {
      throw Self.unavailable
    }
  }

  static func recall(_ id: UUID) throws -> Self {
    var attributes = query(id)
    attributes[kSecReturnData as String] = true
    var item: CFTypeRef?
    guard SecItemCopyMatching(attributes as CFDictionary, &item) == errSecSuccess,
      let bytes = item as? Data
    else { throw unavailable }
    return try Self(stored: bytes)
  }

  static func forget(_ id: UUID) throws {
    let status = SecItemDelete(query(id) as CFDictionary)
    guard status == errSecSuccess || status == errSecItemNotFound else {
      throw ClipError(
        "Backups stopped. Remove the unused Nido automatic backups key in Keychain Access.")
    }
  }
}

// Exercise scheduling without changing the user’s Keychain during tests.
struct BackupKeyStore: Sendable {
  let remember: @Sendable (BackupKey, UUID) throws -> Void
  let recall: @Sendable (UUID) throws -> BackupKey
  let forget: @Sendable (UUID) throws -> Void

  static let keychain = Self(
    remember: { try $0.remember($1) }, recall: BackupKey.recall,
    forget: BackupKey.forget)
}

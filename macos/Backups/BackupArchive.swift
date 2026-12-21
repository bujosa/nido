import CryptoKit
import Foundation
import ImageIO

// NIDO v1: magic, KDF salt, random file ID, then length-prefixed AES-GCM
// records. The authenticated index fixes the complete set of expected PNGs.
// Each record binds its purpose and file header as additional authenticated data.
enum BackupArchive {
  private static let magic = Data("NIDO0001".utf8)
  private static let indexLimit = 64 * 1024 * 1024
  private static let imageLimit = 16 * 1024 * 1024
  private static let invalid = ClipError(
    "Invalid or incomplete backup. Choose an intact .nido file.")

  static func image(_ id: UUID, in folder: URL) -> URL {
    folder.appendingPathComponent(id.uuidString + ".png")
  }

  private static func images(_ library: Library) -> [UUID] {
    library.images.sorted { $0.uuidString < $1.uuidString }
  }

  private static func validatePNG(_ data: Data) throws {
    guard data.starts(with: [137, 80, 78, 71, 13, 10, 26, 10]),
      let source = CGImageSourceCreateWithData(data as CFData, nil),
      let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
      let w = props[kCGImagePropertyPixelWidth] as? Int,
      let h = props[kCGImagePropertyPixelHeight] as? Int,
      w > 0, h > 0, w <= 24_000_000 / h,
      CGImageSourceGetStatus(source) == .statusComplete
    else { throw ClipError("A saved image is damaged. No library changes were made.") }
  }

  static func write(_ library: Library, from source: URL, to folder: URL, key: BackupKey) throws
    -> URL
  {
    try library.validateBackup()
    let destination = folder.resolvingSymlinksInPath().standardizedFileURL
    let root = source.resolvingSymlinksInPath().standardizedFileURL.path
    guard destination.path != root, !destination.path.hasPrefix(root + "/"),
      (try? destination.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true
    else { throw ClipError("Choose an available folder outside the live library.") }

    let date = Date().ISO8601Format().replacingOccurrences(of: ":", with: "-")
    let basename = "Nido-\(date)-\(UUID().uuidString.prefix(8))"
    let file = destination.appendingPathComponent(basename + ".nido")
    let temp = destination.appendingPathComponent("." + basename + ".partial")
    try Data().write(to: temp, options: .withoutOverwriting)
    defer { unlink(temp.path) }
    let handle = try FileHandle(forWritingTo: temp)
    let identifier = BackupKey.randomSalt()
    let header = magic + key.salt + identifier
    let fileKey = key.fileKey(identifier)
    func record(_ bytes: Data, label: String, limit: Int) throws {
      guard bytes.count <= limit else {
        throw ClipError("This backup is too large. Choose fewer projects.")
      }
      let box = try AES.GCM.seal(bytes, using: fileKey, authenticating: header + Data(label.utf8))
      guard let data = box.combined else { throw invalid }
      var size = UInt32(data.count).bigEndian
      try withUnsafeBytes(of: &size) { try handle.write(contentsOf: $0) }
      try handle.write(contentsOf: data)
    }
    do {
      try handle.write(contentsOf: header)
      try record(JSONEncoder().encode(library), label: "library", limit: indexLimit)
      for id in images(library) {
        try autoreleasepool {
          let url = image(id, in: source)
          guard
            let attrs = try? url.resourceValues(forKeys: [
              .fileSizeKey, .isRegularFileKey, .isSymbolicLinkKey,
            ]),
            attrs.isRegularFile == true, attrs.isSymbolicLink != true,
            (attrs.fileSize ?? Int.max) <= imageLimit, let bytes = try? Data(contentsOf: url)
          else { throw ClipError("A saved image is unavailable. Check the library and try again.") }
          try validatePNG(bytes)
          try record(bytes, label: id.uuidString, limit: imageLimit)
        }
      }
      try handle.synchronize()
      try handle.close()
    } catch {
      try? handle.close()
      throw error
    }
    // Never replace a prior backup. Only expose complete files to Restore.
    guard renamex_np(temp.path, file.path, UInt32(RENAME_EXCL)) == 0 else {
      throw ClipError("Couldn’t finish the backup. Check the destination and free space.")
    }
    return file
  }

  static func read(_ file: URL, password: String, staging: URL) throws -> Library {
    let input = try FileHandle(forReadingFrom: file)
    defer { try? input.close() }
    func take(_ count: Int) throws -> Data {
      guard let piece = try input.read(upToCount: count), piece.count == count else {
        throw invalid
      }
      return piece
    }
    guard try take(magic.count) == magic else {
      throw ClipError("Choose a compatible Nido backup.")
    }
    let salt = try take(16)
    let identifier = try take(16)
    let header = magic + salt + identifier
    let fileKey = try BackupKey(password: password, salt: salt).fileKey(identifier)
    func record(_ label: String, limit: Int) throws -> Data {
      let size = try take(4).reduce(0) { ($0 << 8) | Int($1) }
      guard size >= 28, size <= limit + 28 else { throw invalid }
      let data = try take(size)
      do {
        return try AES.GCM.open(
          AES.GCM.SealedBox(combined: data), using: fileKey,
          authenticating: header + Data(label.utf8))
      } catch {
        throw ClipError("Incorrect password or damaged backup. Nothing was imported.")
      }
    }
    let index = try record("library", limit: indexLimit)
    guard let library = try? JSONDecoder().decode(Library.self, from: index) else { throw invalid }
    try library.validateBackup()
    for id in images(library) {
      try autoreleasepool {
        let data = try record(id.uuidString, limit: imageLimit)
        try validatePNG(data)
        try data.write(to: image(id, in: staging), options: .withoutOverwriting)
      }
    }
    guard (try input.read(upToCount: 1) ?? Data()).isEmpty else { throw invalid }
    return library
  }
}

import AppKit
import ImageIO

struct Clip: Codable {
  static let maxText = 256 * 1024
  var id = UUID()
  var name = ""
  var body: String
  var language = ""
  var stamp = Clip.timestamp()
  var image: UUID?
  var paths: [String]?
  // Optional so existing 0.1/0.2 libraries decode without a migration.
  var project: String?
  var links: [UUID]?

  private static let clock: DateFormatter = {
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "en_US_POSIX")
    formatter.dateFormat = "MMM d · HH:mm"
    return formatter
  }()

  static func timestamp() -> String { clock.string(from: Date()) }

  // Version 0.3 stored display strings in the index. Map only Nido's metadata,
  // leaving existing user content and the on-disk format untouched.
  private static let formats = [
    "Texto": "Plain text", "Archivos": "Files", "Imagen": "Image", "Otro código": "Other code",
  ]
  static func storedLanguage(_ format: String) -> String {
    formats.first { $0.value == format }?.key ?? format
  }

  private static let legacyMonths = [
    "ene": "Jan", "feb": "Feb", "mar": "Mar", "abr": "Apr", "may": "May", "jun": "Jun",
    "jul": "Jul", "ago": "Aug", "sept": "Sep", "sep": "Sep", "set": "Sep",
    "oct": "Oct", "nov": "Nov", "dic": "Dec",
  ]
  var displayStamp: String {
    let fields = stamp.split(separator: " ")
    guard fields.count == 4, let day = Int(fields[0]), fields[2] == "·",
      let month = Self.legacyMonths[fields[1].lowercased().replacingOccurrences(of: ".", with: "")]
    else { return stamp }
    return "\(month) \(day) · \(fields[3])"
  }

  // Derive a local label for a single web URL. Keep the original body for copy,
  // and never include query parameters or fragments in the compact label.
  var webLink: (url: URL, address: String)? {
    guard image == nil, paths == nil,
      language.isEmpty || language == "Texto" || language == "Plain text",
      body.utf8.count <= 16384
    else { return nil }
    let value = body.trimmingCharacters(in: .whitespacesAndNewlines)
    let prefix = value.prefix(8).lowercased()
    guard prefix == "https://" || prefix.hasPrefix("http://"),
      !value.contains("\\"),
      value.rangeOfCharacter(from: .whitespacesAndNewlines.union(.controlCharacters)) == nil,
      let url = URL(string: value), url.user == nil, url.password == nil,
      let host = url.host?.lowercased(), !host.isEmpty,
      host.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber || ".-_:".contains($0)) }),
      url.port.map({ (1...65535).contains($0) }) ?? true
    else { return nil }
    let domain = host.contains(":") ? "[\(host)]" : host
    let defaultPort = prefix == "https://" ? 443 : 80
    let port = url.port.flatMap { $0 == defaultPort ? nil : ":\($0)" } ?? ""
    return (url, domain + port + url.path(percentEncoded: true))
  }

  var quickTitle: String {
    let label: String
    if !name.isEmpty {
      label = project.map { "\(name) · \($0)" } ?? name
    } else if image != nil {
      label = "Image · " + body
    } else if let file = paths?.first {
      label = URL(fileURLWithPath: file).lastPathComponent
    } else if let link = webLink {
      label = link.address
    } else {
      label = String(body.prefix(120))
    }
    let line = label.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    if line.isEmpty { return "Text · " + displayStamp }
    return line.count > 50 ? String(line.prefix(49)) + "…" : line
  }

  var row: [String: Any] {
    [
      "id": id.uuidString, "name": name, "body": body,
      "language": Self.formats[language] ?? language, "stamp": displayStamp,
      "project": project ?? "", "links": (links ?? []).map(\.uuidString),
      "address": webLink?.address ?? "",
    ]
  }
}

struct Library: Codable {
  var recent: [Clip] = []
  var saved: [Clip] = []
  // Earlier indexes kept the project name only on each saved item.
  var projects: [String]?
  // Only IDs of images previously owned by this library. Never store file paths here.
  var pendingImageRemovals: Set<UUID>?
  var limit = 100
  var paused = true

  var projectNames: [String] {
    var names = Set(projects ?? [])
    names.formUnion(saved.compactMap(\.project))
    names.remove("")
    return names.sorted { $0.localizedStandardCompare($1) == .orderedAscending }
  }

  static func projectName(_ input: String) throws -> String {
    let name = input.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !name.isEmpty, name.count <= 60, name.rangeOfCharacter(from: .controlCharacters) == nil,
      name.rangeOfCharacter(from: .newlines) == nil
    else { throw ClipError("Enter a project name on one line, up to 60 characters.") }
    return name
  }

  mutating func changeProject(from original: String?, to proposed: String?) throws {
    var names = projectNames
    if let original {
      guard let index = names.firstIndex(of: original) else {
        throw ClipError("This project no longer exists.")
      }
      names.remove(at: index)
    }
    let name = try proposed.map(Self.projectName)
    if let name {
      guard !names.contains(where: { $0.caseInsensitiveCompare(name) == .orderedSame }) else {
        throw ClipError("A project with this name already exists.")
      }
      names.append(name)
    }
    if let original {
      for i in saved.indices where saved[i].project == original {
        saved[i].project = name
      }
    }
    projects = names
  }

  func find(_ id: String) -> Clip? {
    recent.first { $0.id.uuidString == id } ?? saved.first { $0.id.uuidString == id }
  }

  var images: Set<UUID> {
    Set((recent + saved).compactMap(\.image))
  }
}

struct ClipError: LocalizedError {
  let message: String
  init(_ message: String) { self.message = message }
  var errorDescription: String? { message }
}

extension Library {
  func snapshot(blocked: Bool, notice: String, wide: Bool, quick: Bool) -> [String: Any] {
    return [
      "recent": self.recent.map(\.row), "saved": self.saved.map(\.row),
      "limit": self.limit, "paused": self.paused, "blocked": blocked, "notice": notice,
      "wide": wide, "quick": quick, "projects": projectNames,
    ]
  }

  func pictureURL(_ id: String, folder: URL) throws -> URL {
    guard let asset = self.find(id)?.image else {
      throw ClipError("This image is no longer available.")
    }
    return folder.appendingPathComponent(asset.uuidString).appendingPathExtension("png")
  }

  func picture(_ id: String, folder: URL, thumbnail: Bool) throws -> Data {
    try Self.picture(at: pictureURL(id, folder: folder), thumbnail: thumbnail)
  }

  static func picture(at url: URL, thumbnail: Bool) throws -> Data {
    if !thumbnail { return try Data(contentsOf: url, options: .mappedIfSafe) }
    let options =
      [
        kCGImageSourceCreateThumbnailFromImageAlways: true,
        kCGImageSourceThumbnailMaxPixelSize: 96,
      ] as CFDictionary
    guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
      let frame = CGImageSourceCreateThumbnailAtIndex(source, 0, options),
      let png = NSBitmapImageRep(cgImage: frame).representation(using: .png, properties: [:])
    else { throw ClipError("Nido couldn’t create the thumbnail.") }
    return png
  }

}

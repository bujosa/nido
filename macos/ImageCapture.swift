import AppKit
import ImageIO

// No pasteboard access or library mutations on this actor. Only the encoded
// bytes and possible matches cross back to the menu process.
actor ImageCapture {
  typealias Prepare = @Sendable (Data, [Clip], URL) async throws -> Prepared?
  static let prepareImage: Prepare = { [worker = ImageCapture()] bytes, recent, folder in
    try await worker.prepare(bytes, recent: recent, folder: folder)
  }

  struct Prepared: Sendable {
    let dimensions: String
    let png: Data
    let match: UUID?
  }

  private let maxPNG = 16 * 1024 * 1024

  func prepare(_ bytes: Data, recent: [Clip], folder: URL) throws -> Prepared? {
    try autoreleasepool {
      guard let source = CGImageSourceCreateWithData(bytes as CFData, nil),
        let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
        let width = props[kCGImagePropertyPixelWidth] as? Int,
        let height = props[kCGImagePropertyPixelHeight] as? Int
      else { return nil }
      guard width > 0, height > 0, width <= 24_000_000 / height,
        let frame = CGImageSourceCreateImageAtIndex(source, 0, nil),
        let png = NSBitmapImageRep(cgImage: frame).representation(using: .png, properties: [:]),
        png.count <= maxPNG
      else { throw ClipError("Image skipped. Images must be under 24 MP and 16 MB.") }
      let dimensions = "\(width) × \(height) px"
      let duplicate = recent.first { clip in
        guard clip.body == dimensions, let image = clip.image else { return false }
        let url = folder.appendingPathComponent(image.uuidString).appendingPathExtension("png")
        guard (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) == png.count else {
          return false
        }
        return (try? Data(contentsOf: url, options: .mappedIfSafe)) == png
      }
      return Prepared(dimensions: dimensions, png: png, match: duplicate?.image)
    }
  }
}

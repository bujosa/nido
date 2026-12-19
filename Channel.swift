import Foundation

// A private, inherited pair of pipes. No network listener, named socket or shared
// pasteboard for IPC. Only the menu process can change the library.
struct Message: Codable, Sendable {
  var action: String
  var request: Int?
  var id: String?
  var name: String?
  var body: String?
  var language: String?
  var limit: Int?
  var project: String?
  var otherID: String?
  var folder: String?
  var x: Double?
  var y: Double?
  var owner: Int32?
  var blocked: Bool?
  var quick: Bool?
  var notice: String?
  var failure: String?
}

@MainActor
final class Channel {
  private let input: FileHandle
  private let output: FileHandle
  private let writer = DispatchQueue(label: "local.onza.clips.writer")
  private var buffer = Data()
  private var connected = true
  var receive: ((Message) -> Void)?
  var disconnected: (() -> Void)?

  init(input: FileHandle, output: FileHandle) {
    self.input = input
    self.output = output
    _ = fcntl(output.fileDescriptor, F_SETNOSIGPIPE, 1)
    input.readabilityHandler = { [weak self] handle in
      let bytes = handle.availableData
      if bytes.isEmpty { handle.readabilityHandler = nil }
      DispatchQueue.main.async { self?.consume(bytes) }
    }
  }

  func send(_ message: Message) {
    guard connected else { return }
    writer.async { [weak self, output] in
      do {
        var bytes = try JSONEncoder().encode(message)
        bytes.append(10)
        try output.write(contentsOf: bytes)
      } catch {
        DispatchQueue.main.async { self?.close() }
      }
    }
  }

  private func consume(_ bytes: Data) {
    guard connected else { return }
    guard !bytes.isEmpty else {
      close()
      return
    }
    let previousCount = buffer.count
    buffer.append(bytes)
    var start = buffer.startIndex + previousCount
    while let end = buffer[start...].firstIndex(of: 10) {
      guard let message = try? JSONDecoder().decode(Message.self, from: buffer[..<end]) else {
        close()
        return
      }
      buffer.removeSubrange(...end)
      start = buffer.startIndex
      receive?(message)
    }
    if buffer.count > 4 * 1024 * 1024 { close() }
    if buffer.isEmpty { buffer = Data() }
  }

  func close() {
    guard connected else { return }
    connected = false
    input.readabilityHandler = nil
    writer.async { [output] in try? output.close() }
    disconnected?()
  }
}

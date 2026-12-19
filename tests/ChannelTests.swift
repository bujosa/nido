import Foundation

@main
struct ChannelTests {
  @MainActor static func main() async throws {
    let requests = Pipe()
    let responses = Pipe()
    let menu = Channel(input: requests.fileHandleForReading, output: responses.fileHandleForWriting)
    let ui = Channel(input: responses.fileHandleForReading, output: requests.fileHandleForWriting)
    let code = String(repeating: "🌿\n", count: 50000)
    let sequence = ["read", "save", "link", "copy", "idle"]
    var seen = 0
    var replies = 0
    var ended = false
    menu.receive = { message in
      precondition(message.request == seen && message.action == sequence[seen])
      if message.action == "save" {
        precondition(message.body == code && message.project == "Café")
      }
      seen += 1
      menu.send(Message(action: "reply", request: message.request, blocked: false))
    }
    ui.receive = { message in
      precondition(message.request == replies && message.blocked == false)
      replies += 1
      if replies == sequence.count { menu.close() }
    }
    ui.disconnected = { ended = true }
    for (number, action) in sequence.enumerated() {
      ui.send(
        Message(
          action: action, request: number, body: action == "save" ? code : nil, project: "Café"))
    }
    for _ in 0..<500 {
      if ended { break }
      try await Task.sleep(for: .milliseconds(10))
    }
    precondition(ended && seen == sequence.count && replies == sequence.count)
    print("PASS ordered requests, split multiline payload, reply correlation and clean disconnect")
  }
}

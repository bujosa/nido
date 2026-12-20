import AppKit

// Exercise the generated Onza calls with the same actor and store as production.
@main
struct BindingTests {
  static func value<T>(_ result: OzResult<T, String>) -> T {
    switch result {
    case .ok(let item): return item
    case .err(let message): preconditionFailure(message)
    }
  }

  @MainActor static func main() async throws {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    let board = NSPasteboard.withUniqueName()
    let suite = UUID().uuidString
    let defaults = UserDefaults(suiteName: suite)!
    defer {
      board.releaseGlobally()
      defaults.removePersistentDomain(forName: suite)
      try? FileManager.default.removeItem(at: folder)
    }
    let clipboard = try Clipboard(board: board, folder: folder)
    let session = NativeSession(clipboard: clipboard, defaults: defaults)
    OzBindings.session = session
    let initial = value(await oz_readLibrary())
    precondition(initial.oz_paused && initial.oz_recent.isEmpty)
    _ = value(await oz_setPaused(false))
    board.clearContents()
    board.setString("https://github.com/example/notes/pull/42?foo=bar", forType: .string)
    let capture = value(await oz_importClip())
    let clip = capture.oz_recent[0]
    precondition(clip.oz_address == "github.com/example/notes/pull/42")
    let saved = value(await oz_saveClip(clip.oz_id, "Review", clip.oz_body, "Plain text", "Work"))
    let original = saved.oz_saved[0].oz_id
    let peer = value(await oz_saveClip("", "Greeting", "print(42)", "Onza", "Work")).oz_saved[0]
    let linked = value(await oz_setLink(original, peer.oz_id, true))
    precondition(oz_connected(linked, linked.oz_saved[0]).first?.oz_id == original)
    let change = board.changeCount
    let cleared = value(await oz_clearHistory())
    precondition(cleared.oz_recent.isEmpty && cleared.oz_saved.count == 2)
    precondition(board.changeCount == change)
    let renamed = value(await oz_editProject("Work", "Studio"))
    precondition(renamed.oz_projects == ["Studio"])
    precondition(renamed.oz_saved.allSatisfy { $0.oz_project == "Studio" })
    // The snippet "print(42)" also matches both substrings. A numbered
    // pull request has a more specific label with a leading #.
    precondition(oz_results(renamed, "Saved", "PR 42", "Studio").count == 2)
    precondition(oz_results(renamed, "Saved", "PR #42", "Studio").map(\.oz_id) == [original])
    let removed = value(await oz_removeClip(original))
    precondition(removed.oz_saved.count == 1 && removed.oz_saved[0].oz_links.isEmpty)
    _ = value(await oz_copyClip(peer.oz_id))
    precondition(board.string(forType: .string) == "print(42)")
    guard case .err = await oz_setLimitValue(7) else {
      preconditionFailure("Invalid limit accepted")
    }
    let reopened = try Clipboard(board: board, folder: folder)
    precondition(reopened.library.limit == 100 && reopened.library.saved.first?.name == "Greeting")
    print(
      "PASS typed native calls, private capture, persistence, search, projects, links, deletion, copy and errors"
    )
    let listener = Task { await oz_nextEvent() }
    await Task.yield()
    listener.cancel()
    let event = await listener.value
    precondition(event == "cancelled")
    print("PASS cancellation releases the suspended change listener")
  }
}

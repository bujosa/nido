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
    var opened: [URL] = []
    var browserAvailable = true
    let session = NativeSession(clipboard: clipboard, defaults: defaults) { url in
      opened.append(url)
      return browserAvailable
    }
    OzBindings.session = session
    let initial = value(await oz_readLibrary())
    precondition(initial.oz_paused && initial.oz_recent.isEmpty)
    _ = value(await oz_setPaused(false))
    board.clearContents()
    let destination = "https://github.com/example/notes/pull/42?foo=bar#changes"
    board.setString(destination, forType: .string)
    let capture = value(await oz_importClip())
    let clip = capture.oz_recent[0]
    precondition(clip.oz_address == "github.com/example/notes/pull/42")
    let beforeOpen = board.changeCount
    precondition(opened.isEmpty)
    let didOpen = value(await oz_openUrl(clip.oz_id))
    precondition(didOpen && opened.map(\.absoluteString) == [destination])
    precondition(board.changeCount == beforeOpen)
    let saved = value(await oz_saveClip(clip.oz_id, "Review", clip.oz_body, "Plain text", "Work"))
    let original = saved.oz_saved[0].oz_id
    let peer = value(await oz_saveClip("", "Greeting", "print(42)", "Onza", "Work")).oz_saved[0]
    let linked = value(await oz_setLink(original, peer.oz_id, true))
    precondition(oz_connected(linked, linked.oz_saved[0]).first?.oz_id == original)
    let change = board.changeCount
    let cleared = value(await oz_clearHistory())
    precondition(cleared.oz_recent.isEmpty && cleared.oz_saved.count == 2)
    precondition(board.changeCount == change)
    for id in [clip.oz_id, peer.oz_id, "missing"] {
      guard case .err = await oz_openUrl(id) else {
        preconditionFailure("Opened a stale or non-web item")
      }
    }
    precondition(opened.count == 1)
    _ = value(await oz_openUrl(original))
    precondition(opened.map(\.absoluteString) == [destination, destination])
    browserAvailable = false
    guard case .err(let reason) = await oz_openUrl(original), reason.contains("browser") else {
      preconditionFailure("Missing browser error")
    }
    browserAvailable = true
    precondition(opened.count == 3 && board.changeCount == change)
    let renamed = value(await oz_editProject("Work", "Studio", "Code"))
    precondition(renamed.oz_projects == ["Studio"])
    precondition(renamed.oz_cards.first?.oz_icon == "Code" && renamed.oz_cards.first?.oz_count == 2)
    precondition(renamed.oz_cards.first?.oz_latest == "Greeting")
    precondition(renamed.oz_saved.allSatisfy { $0.oz_project == "Studio" })
    // The snippet "print(42)" also matches both substrings. A numbered
    // pull request has a more specific label with a leading #.
    precondition(oz_results(renamed, "Saved", "PR 42", "Studio").count == 2)
    precondition(oz_results(renamed, "Saved", "PR #42", "Studio").map(\.oz_id) == [original])
    let ranked = oz_listing(renamed, "All", "PR 42", "", "", "Any time")
    precondition(ranked.oz_items.count == 2 && ranked.oz_preview.oz_id == original)
    precondition(oz_listing(renamed, "All", "greetign", "", "", "Today").oz_similar)
    let removed = value(await oz_removeClip(original))
    precondition(removed.oz_saved.count == 1 && removed.oz_saved[0].oz_links.isEmpty)
    guard case .err = await oz_openUrl(original), opened.count == 3 else {
      preconditionFailure("Deleted bookmark still opens")
    }
    print(
      "PASS explicit browser actions preserve URL and clipboard, reject stale items and report failures"
    )
    _ = value(await oz_copyClip(peer.oz_id))
    precondition(board.string(forType: .string) == "print(42)")
    guard case .err = await oz_setLimitValue(7) else {
      preconditionFailure("Invalid limit accepted")
    }
    let reopened = try Clipboard(board: board, folder: folder)
    precondition(reopened.library.limit == 100 && reopened.library.saved.first?.name == "Greeting")
    precondition(reopened.library.projectIcons == ["Studio": "Code"])
    let styled = value(await oz_editProject("Studio", "Studio", "Launch"))
    precondition(styled.oz_cards.first?.oz_icon == "Launch")
    guard case .err = await oz_editProject("Studio", "Studio", "Invalid") else {
      preconditionFailure("Unexpected project icon accepted")
    }
    let created = value(await oz_editProject("", "Empty", "Web"))
    precondition(created.oz_cards.first?.oz_count == 0 && created.oz_cards.first?.oz_icon == "Web")
    _ = value(await oz_editProject("Empty", "", ""))
    precondition(clipboard.library.projectIcons == ["Studio": "Launch"])
    print("PASS create, persist, restyle and remove project cards")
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

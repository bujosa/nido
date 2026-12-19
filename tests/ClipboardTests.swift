import AppKit

// Use real NSPasteboard representations in a private pasteboard and a fresh library.
@main
struct ClipboardTests {
  // Run the real conversion, then let the menu act before the result reaches the store.
  @MainActor static func checkInterruptedImage(board: NSPasteboard, folder: URL, bytes: Data)
    async throws
  {
    @MainActor final class Interruption {
      weak var clipboard: Clipboard?
      var action = "clear"

      func interrupt() throws {
        guard let clipboard else { preconditionFailure("Missing clipboard") }
        try clipboard.update(action)
        if action == "pause" { try clipboard.update("resume") }
      }
    }
    let interruption = Interruption()
    let clips = try Clipboard(board: board, folder: folder) { data, recent, folder in
      let image = try await ImageCapture().prepare(data, recent: recent, folder: folder)
      try await interruption.interrupt()
      return image
    }
    interruption.clipboard = clips
    try clips.update("resume")
    for action in ["clear", "pause"] {
      interruption.action = action
      board.clearContents()
      precondition(board.setData(bytes, forType: .png))
      await expectPoll(clips, changed: false)
      await expectPoll(clips, changed: false)
      precondition(clips.library.recent.isEmpty)
      let files = try FileManager.default.contentsOfDirectory(atPath: folder.path)
      precondition(files == ["clips.json"])
    }
    print("PASS in-flight images stay cleared across Clear and Pause / Resume")
  }

  @MainActor static func expectPoll(
    _ clips: Clipboard, changed: Bool = true,
    now: TimeInterval = ProcessInfo.processInfo.systemUptime,
    file: StaticString = #file, line: UInt = #line
  ) async {
    let result = await clips.poll(now: now)
    precondition(result == changed, "Unexpected poll result", file: file, line: line)
  }

  @MainActor static func main() async throws {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    let board = NSPasteboard.withUniqueName()
    defer {
      board.releaseGlobally()
      try? FileManager.default.removeItem(at: folder)
    }

    func put(_ text: String) {
      board.clearContents()
      precondition(board.setString(text, forType: .string))
    }

    put("before launch")
    let clips = try Clipboard(board: board, folder: folder)
    precondition(clips.library.paused && clips.library.limit == 100)
    put("before consent")
    try clips.update("resume")
    await expectPoll(clips, changed: false)
    precondition(clips.library.recent.isEmpty)
    try await clips.importCurrent()
    precondition(clips.library.recent.first?.body == "before consent")
    await expectPoll(clips, changed: false)
    try clips.update("clear")
    try clips.update("pause")
    put("while paused")
    do {
      try await clips.importCurrent()
      preconditionFailure("must not read while paused")
    } catch is ClipError {}
    try clips.update("resume")
    await expectPoll(clips, changed: false)
    precondition(clips.library.recent.isEmpty)
    for marker in Clipboard.excluded {
      put("ignored")
      board.setData(Data(), forType: .init(marker))
      await expectPoll(clips, changed: false)
      precondition(clips.library.recent.isEmpty)
      do {
        try await clips.importCurrent()
        preconditionFailure("manual import bypassed an exclusion marker")
      } catch is ClipError {}
      precondition(clips.library.recent.isEmpty)
    }
    put(" \n\t")
    await expectPoll(clips, changed: false)
    put(String(repeating: "x", count: Clip.maxText + 1))
    await expectPoll(clips)
    precondition(!clips.notice.isEmpty && clips.library.recent.isEmpty)
    print("PASS paused startup, exclusion markers and size limits")

    // Some applications declare the new type and supply its bytes a tick later.
    board.declareTypes([.string], owner: nil)
    await expectPoll(clips, changed: false)
    precondition(board.setString("delayed", forType: .string))
    await expectPoll(clips)
    precondition(clips.library.recent.first?.body == "delayed")
    await expectPoll(clips, changed: false)
    try clips.update("clear")
    // Several empty polls can precede the promised bytes without a change of owner.
    board.declareTypes([.string], owner: nil)
    for tick in 0..<6 {
      await expectPoll(clips, changed: false, now: Double(tick) * 0.18)
    }
    precondition(board.setString("late delivery", forType: .string))
    await expectPoll(clips, now: 1.1)
    await expectPoll(clips, changed: false, now: 1.3)
    precondition(clips.library.recent.map(\.body) == ["late delivery"])
    board.declareTypes([.string], owner: nil)
    await expectPoll(clips, changed: false, now: 2)
    await expectPoll(clips, changed: false, now: 4.1)
    await expectPoll(clips, now: 12.2)
    precondition(!clips.notice.isEmpty)
    await expectPoll(clips, changed: false, now: 13)
    put("next owner")
    await expectPoll(clips, now: 13.1)
    precondition(clips.library.recent.first?.body == "next owner" && clips.notice.isEmpty)
    board.declareTypes([.string], owner: nil)
    await expectPoll(clips, changed: false)
    try clips.update("clear")
    precondition(board.setString("cleared", forType: .string))
    await expectPoll(clips, changed: false)
    precondition(clips.library.recent.isEmpty)
    print("PASS late delivery, timeout notice, owner changes and cancellation on Clear")

    let active = try Clipboard(board: board, folder: folder)
    await expectPoll(active, changed: false)
    precondition(!active.library.paused)
    put("after restart")
    await expectPoll(active)
    precondition(active.library.recent.first?.body == "after restart")
    try active.update("clear")
    print("PASS delayed contents, active relaunch and no replay")

    let address = "https://GitHub.com/fieldnotes/atlas/pull/42?tab=files#changes"
    put(address)
    await expectPoll(clips)
    let link = clips.library.recent[0]
    let display = "github.com/fieldnotes/atlas/pull/42"
    precondition(link.quickTitle == display && link.row["address"] as? String == display)
    precondition(link.webLink?.url.absoluteString == address)
    try clips.update(
      "save", id: link.id.uuidString, name: "Review", body: address, language: "Plain text")
    let savedLink = clips.library.saved[0]
    precondition(savedLink.quickTitle == "Review" && savedLink.webLink?.address == display)
    try clips.copy(savedLink.id.uuidString)
    await expectPoll(clips, changed: false)
    precondition(board.string(forType: .string) == address)
    try clips.update("remove", id: savedLink.id.uuidString)
    try clips.update("clear")
    for text in [
      "file:///tmp/example", "javascript:void(0)", "https://", "https://example.org:99999",
      "https://example.org/ and more", "https://example.org\nhttps://example.com",
      "https://github.com@example.org/project", "https://example.org\\elsewhere",
    ] {
      precondition(Clip(body: text).webLink == nil)
    }
    precondition(Clip(body: address, language: "Shell").webLink == nil)
    precondition(Clip(body: "https://github.com:443/a/b").webLink?.address == "github.com/a/b")
    precondition(
      Clip(body: " http://localhost:8080/path ").webLink?.address == "localhost:8080/path")
    precondition(Clip(body: "https://example.org/café").webLink?.address == "example.org/caf%C3%A9")
    print("PASS local link labels, original URL copies, saved titles and invalid destinations")

    for n in 1...105 {
      put("copy \(n)")
      await expectPoll(clips)
    }
    precondition(clips.library.recent.map(\.body) == (6...105).reversed().map { "copy \($0)" })
    let original = clips.library.recent[80]
    try clips.update(
      "save", id: original.id.uuidString, name: "Old", body: original.body, language: "Texto")
    try clips.update("limit", limit: 10)
    precondition(clips.library.recent.map(\.body) == (96...105).reversed().map { "copy \($0)" })
    precondition(clips.library.saved.first?.body == original.body)
    do {
      try clips.update("limit", limit: 0)
      preconditionFailure("invalid limit accepted")
    } catch is ClipError {}
    put("copy 98")
    await expectPoll(clips)
    precondition(clips.library.recent.first?.body == "copy 98")
    precondition(clips.library.recent.filter { $0.body == "copy 98" }.count == 1)
    put("new")
    await expectPoll(clips)
    precondition(clips.library.recent.count == 10)
    try clips.update("clear")
    await expectPoll(clips, changed: false)
    precondition(clips.library.recent.isEmpty)
    precondition(board.string(forType: .string) == "new")
    print("PASS 100 newest, shrink to 10, deduplication and independent saved copies")

    let code = "  fn greeting() -> String {\n    \"Hello, 🐆!\"\n  }\n"
    try clips.update("save", name: "Demo", body: code, language: "Onza")
    let id = clips.library.saved[0].id.uuidString
    try clips.update("save", id: id, name: "Greeting", body: code, language: "Onza")
    try clips.update("pause")
    put("paused")
    let loaded = try Clipboard(board: board, folder: folder)
    precondition(loaded.library.limit == 10 && loaded.library.paused)
    precondition(loaded.library.saved.count == 2 && loaded.library.saved[0].name == "Greeting")
    try loaded.update("resume")
    await expectPoll(loaded, changed: false)
    try loaded.copy(id)
    await expectPoll(loaded, changed: false)
    precondition(board.string(forType: .string) == code)
    try loaded.update("remove", id: id)
    precondition(loaded.library.saved.count == 1 && loaded.library.find(id) == nil)
    print("PASS relaunch, pause, edit, exact multiline Unicode copy, no self-capture and deletion")

    let legacy = Clip(
      name: "Mi nota", body: "Texto", language: "Texto", stamp: "18 dic · 21:30", project: "Código")
    precondition(legacy.row["stamp"] as? String == "Dec 18 · 21:30")
    precondition(legacy.row["language"] as? String == "Plain text")
    precondition(
      legacy.row["body"] as? String == "Texto" && legacy.row["project"] as? String == "Código")
    precondition(legacy.row["name"] as? String == "Mi nota")
    let oldIndex = try JSONEncoder().encode(Library(saved: [legacy]))
    var migrated = try JSONDecoder().decode(Library.self, from: oldIndex)
    precondition(migrated.projects == nil && migrated.projectNames == ["Código"])
    try migrated.changeProject(from: "Código", to: "Notes")
    precondition(migrated.saved[0].project == "Notes" && migrated.projectNames == ["Notes"])
    precondition(Clip(body: "", language: "Otro código").row["language"] as? String == "Other code")
    precondition(Clip(body: "", stamp: "Jan 2 · 08:00").displayStamp == "Jan 2 · 08:00")
    precondition(Clip.storedLanguage("Other code") == "Otro código")
    precondition(Clip.storedLanguage("Rust") == "Rust")
    print("PASS English metadata, legacy dates and untouched user content")

    let old = loaded.library.saved[0]
    precondition(old.project == nil && old.links == nil)
    try loaded.update("save", name: "Guide", body: "one", project: "  Workshop  ")
    let a = loaded.library.saved[0]
    try loaded.update("save", name: "Demo", body: "two", project: "workshop")
    let b = loaded.library.saved[0]
    precondition(a.project == "Workshop" && a.project == b.project)
    precondition(a.quickTitle == "Guide · Workshop")
    precondition(Clip(body: "  one\n\ttwo ").quickTitle == "one two")
    precondition(Clip(body: String(repeating: "n", count: 500)).quickTitle.count == 50)
    for _ in 0..<2 {
      try loaded.update("link", id: a.id.uuidString, otherID: b.id.uuidString)
    }
    try loaded.update(
      "save", id: a.id.uuidString, name: "Updated", body: "three", project: "Mobile")
    try loaded.update("clear")
    let persisted = try Clipboard(board: board, folder: folder)
    precondition(persisted.library.find(a.id.uuidString)?.links == [b.id])
    precondition(persisted.library.find(b.id.uuidString)?.links == [a.id])
    precondition(persisted.library.find(a.id.uuidString)?.project == "Mobile")
    do {
      try loaded.update("link", id: a.id.uuidString, otherID: a.id.uuidString)
      preconditionFailure("self-link accepted")
    } catch is ClipError {}
    do {
      try loaded.update(
        "save", name: "Long", body: "x", project: String(repeating: "a", count: 61))
      preconditionFailure("invalid project accepted")
    } catch is ClipError {}
    try loaded.update("unlink", id: b.id.uuidString, otherID: a.id.uuidString)
    precondition(loaded.library.find(a.id.uuidString)?.links == [])
    precondition(loaded.library.find(b.id.uuidString)?.links == [])
    try loaded.update("link", id: b.id.uuidString, otherID: a.id.uuidString)
    try loaded.update("remove", id: a.id.uuidString)
    precondition(loaded.library.find(b.id.uuidString)?.links == [])
    precondition(loaded.library.find(old.id.uuidString)?.body == old.body)
    print("PASS legacy entries, project reuse, editing, two-way links, relaunch and removal")

    let savedIDs = loaded.library.saved.map(\.id)
    let pasteboardVersion = board.changeCount
    try loaded.update("create-project", name: "  Studio  ")
    let reopened = try Clipboard(board: board, folder: folder)
    precondition(reopened.library.saved.map(\.id) == savedIDs)
    precondition(reopened.library.projectNames.contains("Studio"))
    let snapshot = reopened.library.snapshot(blocked: false, notice: "", wide: false, quick: false)
    precondition((snapshot["projects"] as? [String])?.contains("Studio") == true)
    for invalid in ["", "  ", "Studio", " studio ", "a\nb", String(repeating: "n", count: 61)] {
      do {
        try loaded.update("create-project", name: invalid)
        preconditionFailure("invalid or duplicate project accepted")
      } catch is ClipError {}
    }
    try loaded.update("save", name: "Note", body: "text", project: "STUDIO")
    let noteID = loaded.library.saved[0].id.uuidString
    precondition(loaded.library.saved[0].project == "Studio")
    try loaded.update("remove", id: noteID)
    try loaded.update("clear")
    let emptied = try Clipboard(board: board, folder: folder)
    precondition(emptied.library.projectNames.contains("Studio"))
    precondition(board.changeCount == pasteboardVersion)
    print("PASS empty projects, relaunch, duplicate names, assignment and last-item deletion")

    let firstID = old.id.uuidString
    let secondID = b.id.uuidString
    try loaded.update("link", id: firstID, otherID: secondID)
    do {
      try loaded.update("rename-project", name: "studio", project: "Workshop")
      preconditionFailure("conflicting rename accepted")
    } catch is ClipError {}
    precondition(loaded.library.find(secondID)?.project == "Workshop")
    try loaded.update("rename-project", name: "Team", project: "Workshop")
    precondition(loaded.library.find(secondID)?.project == "Team")
    precondition(!loaded.library.projectNames.contains("Workshop"))
    try loaded.update("remove-project", project: "Team")
    let ungrouped = try Clipboard(board: board, folder: folder)
    precondition(!ungrouped.library.projectNames.contains("Team"))
    precondition(ungrouped.library.saved.map(\.id) == savedIDs)
    precondition(ungrouped.library.find(secondID)?.project == nil)
    precondition(ungrouped.library.find(secondID)?.body == b.body)
    precondition(ungrouped.library.find(secondID)?.links == [old.id])
    precondition(ungrouped.library.find(firstID)?.links == [b.id])
    precondition(board.changeCount == pasteboardVersion)
    print("PASS rename and remove a project without losing saved items or links")

    let url = folder.appendingPathComponent("example file.txt")
    try Data("file".utf8).write(to: url)
    board.clearContents()
    precondition(board.writeObjects([url as NSURL]))
    await expectPoll(loaded)
    precondition(loaded.library.recent[0].paths == [url.path])
    let fileClip = loaded.library.recent[0]
    precondition(fileClip.row["language"] as? String == "Files")
    try loaded.update(
      "save", id: fileClip.id.uuidString, name: "PDF", body: fileClip.body, language: "Files")
    try loaded.copy(loaded.library.saved[0].id.uuidString)
    precondition(URL(string: board.string(forType: .fileURL)!)?.path == url.path)
    await expectPoll(loaded, changed: false)
    print("PASS Finder file reference round trip")

    let frame = NSBitmapImageRep(
      bitmapDataPlanes: nil, pixelsWide: 3, pixelsHigh: 2,
      bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
      colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    let bytes = frame.representation(using: .png, properties: [:])!
    board.clearContents()
    precondition(board.setData(bytes, forType: .png))
    await expectPoll(loaded)
    let image = loaded.library.recent[0]
    let preview = try loaded.picture(image.id.uuidString, thumbnail: true)
    precondition(!preview.isEmpty && image.language == "Imagen")
    try loaded.update(
      "save", id: image.id.uuidString, name: "PNG", body: image.body, language: "Image")
    precondition(image.row["language"] as? String == "Image")
    let imageID = loaded.library.saved[0].id.uuidString
    try loaded.update("clear")
    try loaded.copy(imageID)
    await expectPoll(loaded, changed: false)
    precondition(board.data(forType: .png) != nil)
    try loaded.update("remove", id: imageID)
    let files = try FileManager.default.contentsOfDirectory(atPath: folder.path)
    precondition(!files.contains { $0.hasSuffix(".png") })
    precondition(FileManager.default.fileExists(atPath: url.path))
    print(
      "PASS thumbnail, saved image survives clearing, final asset removal preserves original files")

    func capturePixel(_ red: UInt8) async -> Clip {
      frame.bitmapData![0] = red
      frame.bitmapData![3] = 255
      board.clearContents()
      precondition(
        board.setData(frame.representation(using: .png, properties: [:])!, forType: .png))
      await expectPoll(loaded)
      return loaded.library.recent[0]
    }
    func asset(_ clip: Clip) -> URL {
      folder.appendingPathComponent(clip.image!.uuidString + ".png")
    }
    let red = await capturePixel(255)
    let black = await capturePixel(0)
    let repeated = await capturePixel(255)
    precondition(loaded.library.recent.map(\.image) == [red.image, black.image])
    precondition(loaded.library.images.count == 2)
    let change = board.changeCount
    try loaded.update("remove", id: repeated.id.uuidString)
    precondition(!FileManager.default.fileExists(atPath: asset(red).path))
    precondition(FileManager.default.fileExists(atPath: asset(black).path))
    precondition(loaded.library.recent.map(\.id) == [black.id])
    await expectPoll(loaded, changed: false)
    precondition(board.changeCount == change)
    do {
      _ = try loaded.picture(repeated.id.uuidString, thumbnail: true)
      preconditionFailure("deleted thumbnail still available")
    } catch is ClipError {}
    try loaded.update("clear")
    let cleared = try Clipboard(board: board, folder: folder)
    precondition(cleared.library.recent.isEmpty && cleared.library.pendingImageRemovals == nil)
    await expectPoll(cleared, changed: false)
    precondition(board.changeCount == change)
    let cleanFiles = try FileManager.default.contentsOfDirectory(atPath: folder.path)
    precondition(Set(cleanFiles) == ["clips.json", url.lastPathComponent])
    print("PASS exact image deduplication, individual History deletion, Clear and relaunch")

    let evicted = await capturePixel(64)
    for n in 1...10 {
      put("eviction \(n)")
      await expectPoll(loaded)
    }
    precondition(!FileManager.default.fileExists(atPath: asset(evicted).path))
    let blocked = await capturePixel(192)
    let target = asset(blocked)
    let manager = FileManager.default
    let unrelated = folder.appendingPathComponent(UUID().uuidString + ".png")
    try manager.moveItem(at: target, to: unrelated)
    // A directory at the expected path blocks unlink even when tests run as root.
    try manager.createDirectory(at: target, withIntermediateDirectories: false)
    try loaded.update("clear")
    precondition(!loaded.notice.isEmpty && loaded.library.recent.isEmpty)
    precondition(loaded.library.pendingImageRemovals == [blocked.image!])
    precondition(manager.fileExists(atPath: target.path))
    try manager.removeItem(at: target)
    try manager.copyItem(at: unrelated, to: target)
    let recovered = try Clipboard(board: board, folder: folder)
    precondition(recovered.notice.isEmpty && recovered.library.pendingImageRemovals == nil)
    precondition(
      !manager.fileExists(atPath: target.path) && manager.fileExists(atPath: unrelated.path))
    print("PASS history eviction and retry only the failed image removal on restart")

    // Recover after unlink succeeded but the cleaned index was not written.
    // A queued ID that is now referenced by a saved item must be protected.
    var interrupted = recovered.library
    var kept = blocked
    kept.name = "Retained image"
    kept.image = UUID()
    try manager.copyItem(at: unrelated, to: asset(kept))
    interrupted.saved.append(kept)
    interrupted.pendingImageRemovals = [blocked.image!, kept.image!]
    let index = folder.appendingPathComponent("clips.json")
    try JSONEncoder().encode(interrupted).write(to: index, options: .atomic)
    let restarted = try Clipboard(board: board, folder: folder)
    precondition(restarted.notice.isEmpty && restarted.library.pendingImageRemovals == nil)
    let restored = try restarted.picture(kept.id.uuidString)
    precondition(!restored.isEmpty)
    let onDisk = try JSONDecoder().decode(Library.self, from: Data(contentsOf: index))
    precondition(onDisk.pendingImageRemovals == nil)
    print("PASS interrupted cleanup ignores missing files and rechecks saved references")
    try await checkInterruptedImage(
      board: board, folder: folder.appendingPathComponent("interrupted"), bytes: bytes)
  }
}

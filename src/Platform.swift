import AppKit

// Entry points for the Onza native ABI. The persistent Clip never exposes a file
// path or image identifier to a renderer as a resource URL.
extension Clip {
  var item: oz_Clip {
    oz_Clip(
      oz_id: id.uuidString, oz_name: name, oz_body: body,
      oz_language: displayLanguage, oz_stamp: displayStamp,
      oz_project: project ?? "", oz_links: (links ?? []).map(\.uuidString),
      oz_address: webLink?.address ?? "")
  }
}

@MainActor
enum OzBindings {
  typealias Snapshot = OzResult<oz_Library, String>
  static var session: NativeSession!
  private static var clipboard: Clipboard { session.clipboard }

  private static func failure(_ error: Error) -> String {
    (error as? ClipError)?.message
      ?? "Nido couldn’t save the change. Check the available storage on this Mac."
  }

  static func readLibrary() async -> Snapshot {
    let library = clipboard.library
    return .ok(
      oz_Library(
        oz_recent: library.recent.map(\.item), oz_saved: library.saved.map(\.item),
        oz_projects: library.projectNames, oz_limit: library.limit, oz_paused: library.paused,
        oz_blocked: clipboard.blocked, oz_notice: clipboard.notice, oz_wide: session.wide,
        oz_quick: session.quick))
  }

  static func nextEvent() async -> String { await session.nextEvent() }

  static func copyClip(_ id: String) async -> OzResult<Bool, String> {
    do {
      try clipboard.copy(id)
      if !session.wide { session.dismiss() }
      return .ok(true)
    } catch { return .err(failure(error)) }
  }

  static func openUrl(_ id: String) async -> OzResult<Bool, String> {
    guard let link = clipboard.library.find(id)?.webLink else {
      return .err("This link is no longer available.")
    }
    guard NSWorkspace.shared.open(link.url) else {
      return .err("Couldn’t open this link in your browser.")
    }
    return .ok(true)
  }

  private static func change(_ operation: () throws -> Void) async -> Snapshot {
    do {
      try operation()
      session.statusChanged()
      return await readLibrary()
    } catch { return .err(failure(error)) }
  }

  static func saveClip(
    _ id: String, _ name: String, _ body: String, _ language: String, _ project: String
  ) async -> Snapshot {
    await change {
      try clipboard.update(
        "save", id: id, name: name, body: body, language: language, project: project)
    }
  }

  static func editProject(_ original: String, _ name: String) async -> Snapshot {
    let action =
      original.isEmpty ? "create-project" : name.isEmpty ? "remove-project" : "rename-project"
    return await change { try clipboard.update(action, name: name, project: original) }
  }

  static func removeClip(_ id: String) async -> Snapshot {
    await change { try clipboard.update("remove", id: id) }
  }

  static func setLink(_ id: String, _ peer: String, _ linked: Bool) async -> Snapshot {
    await change { try clipboard.update(linked ? "link" : "unlink", id: id, otherID: peer) }
  }

  static func setLimitValue(_ limit: Int) async -> Snapshot {
    await change { try clipboard.update("limit", limit: limit) }
  }

  static func setPaused(_ paused: Bool) async -> Snapshot {
    await change { try clipboard.update(paused ? "pause" : "resume") }
  }

  static func clearHistory() async -> Snapshot {
    await change { try clipboard.update("clear") }
  }

  static func importClip() async -> Snapshot {
    do {
      try await clipboard.importCurrent()
      session.statusChanged()
      return await readLibrary()
    } catch { return .err(failure(error)) }
  }

  static func setQuick(_ enabled: Bool) async -> Snapshot {
    await change { session.quick = enabled }
  }

  static func setWide(_ enabled: Bool) async -> Snapshot {
    session.present(expanded: enabled)
    return await readLibrary()
  }

  static func quitApp() async -> Snapshot {
    NSApp.terminate(nil)
    return await readLibrary()
  }
}

import AppKit

// Entry points for the Onza native ABI. The persistent Clip never exposes a file
// path or image identifier to a renderer as a resource URL.
extension Clip {
  var item: oz_Clip {
    oz_Clip(
      oz_id: id.uuidString, oz_name: name, oz_body: body,
      oz_language: displayLanguage, oz_stamp: displayStamp, oz_age: age(),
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
    let backups = session.backups
    let config = backups.config
    let projects = library.projectNames
    var counts: [String: Int] = [:]
    var latest: [String: String] = [:]
    for item in library.saved {
      guard let group = item.project else { continue }
      counts[group, default: 0] += 1
      if latest[group] == nil { latest[group] = item.name }
    }
    let cards = projects.map { name in
      oz_ProjectCard(
        oz_name: name, oz_icon: library.projectIcons?[name] ?? "Folder",
        oz_count: counts[name, default: 0], oz_latest: latest[name] ?? "")
    }
    let info = oz_BackupInfo(
      oz_folder: config.folder, oz_frequency: config.frequency.rawValue,
      oz_all_projects: config.scope.selected == nil, oz_groups: config.scope.selected ?? [],
      oz_unfiled: config.scope.unfiled, oz_history: config.scope.history,
      oz_last: config.lastSuccess?.formatted(date: .abbreviated, time: .shortened) ?? "",
      oz_message: backups.message, oz_warning: config.warning, oz_running: backups.working)
    return .ok(
      oz_Library(
        oz_recent: library.recent.map(\.item), oz_saved: library.saved.map(\.item),
        oz_projects: projects, oz_cards: cards, oz_limit: library.limit, oz_paused: library.paused,
        oz_blocked: clipboard.blocked, oz_notice: clipboard.notice, oz_wide: session.wide,
        oz_quick: session.quick, oz_backup: info))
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
    do {
      try session.openLink(id)
      return .ok(true)
    } catch { return .err(failure(error)) }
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

  static func editProject(_ original: String, _ name: String, _ icon: String) async -> Snapshot {
    let action =
      original.isEmpty ? "create-project" : name.isEmpty ? "remove-project" : "rename-project"
    return await change { try clipboard.update(action, name: name, project: original, icon: icon) }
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

  static func googleDriveFolder() async -> OzResult<String, String> {
    do {
      return .ok(
        try await Task.detached(priority: .userInitiated) { try GoogleDrive.destination().path }
          .value)
    } catch { return .err(BackupCoordinator.reason(error)) }
  }

  static func chooseBackupFolder(_ current: String) async -> String {
    session.chooseBackupFolder(current)
  }

  static func writeBackup(
    _ folder: String, _ frequency: String, _ all: Bool, _ groups: [String],
    _ unfiled: Bool, _ history: Bool
  ) async -> Snapshot {
    guard let cadence = BackupSchedule.Frequency(rawValue: frequency) else {
      return .err("Choose a backup frequency.")
    }
    let scope = BackupScope(selected: all ? nil : groups, unfiled: unfiled, history: history)
    do {
      try await session.startBackup(
        BackupSchedule(folder: folder, frequency: cadence, scope: scope))
      return await readLibrary()
    } catch { return .err(BackupCoordinator.reason(error)) }
  }

  static func restoreBackup() async -> Snapshot {
    do {
      try await session.reviewBackup()
      return await readLibrary()
    } catch { return .err(BackupCoordinator.reason(error)) }
  }

  static func stopBackups() async -> Snapshot {
    do {
      try session.backups.stop()
      return await readLibrary()
    } catch {
      session.notify()
      return .err(BackupCoordinator.reason(error))
    }
  }
}

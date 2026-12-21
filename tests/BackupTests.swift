import AppKit
import os

@main @MainActor
struct BackupTests {
  static func reject(_ operation: () throws -> Void) {
    do {
      try operation()
      preconditionFailure("Expected a rejected backup")
    } catch {}
  }

  static func main() async throws {
    let fm = FileManager.default
    let root = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    let board = NSPasteboard.withUniqueName()
    let suite = UUID().uuidString
    let defaults = UserDefaults(suiteName: suite)!
    defer {
      board.releaseGlobally()
      defaults.removePersistentDomain(forName: suite)
      try? fm.removeItem(at: root)
    }
    func folder(_ name: String) throws -> URL {
      let path = root.appendingPathComponent(name)
      try fm.createDirectory(at: path, withIntermediateDirectories: true)
      return path
    }
    let cloud = try folder("CloudStorage")
    reject { _ = try GoogleDrive.destination(in: cloud) }
    let drive = try folder("CloudStorage/GoogleDrive-Example/My Drive")
    reject { _ = try GoogleDrive.destination(in: cloud) }
    let driveFolder = try folder("CloudStorage/GoogleDrive-Example/My Drive/Nido Backups")
    let located = try GoogleDrive.destination(in: cloud)
    precondition(
      located.resolvingSymlinksInPath().path == driveFolder.resolvingSymlinksInPath().path)
    _ = try folder("CloudStorage/GoogleDrive-Other")
    reject { _ = try GoogleDrive.destination(in: cloud) }
    let linked = try folder("redirect/GoogleDrive-Example/My Drive")
    try fm.createSymbolicLink(
      at: linked.appendingPathComponent("Nido Backups"), withDestinationURL: drive)
    reject { _ = try GoogleDrive.destination(in: root.appendingPathComponent("redirect")) }
    print("PASS Drive shortcut requires one account and a real writable backup folder")
    let origin = try folder("source")
    let backups = try folder("backups")
    let files = try folder("review")
    let source = try LibraryStore(folder: origin, limits: Clipboard.limits)
    let a = Clip(name: "Greeting", body: "print(42)", language: "Onza", project: "Café")
    let b = Clip(name: "Codebase", body: "https://example.org", project: "Studio")
    let c = Clip(name: "Orphan", body: "Not in a project")
    let id = UUID()
    let image = Clip(
      name: "Icon", body: "12 × 12 px", language: "Imagen", image: id, project: "Café")
    let file = Clip(
      name: "Guide", body: "/Sample/Guide.pdf", language: "Archivos", paths: ["/Sample/Guide.pdf"],
      project: "Studio")
    let recent = [
      Clip(body: "History only"), Clip(body: "Photo", language: "Imagen", image: UUID()),
    ]
    var original = Library(
      recent: recent, saved: [a, b, c, image, file], projects: ["Empty", "Studio", "Café"])
    original.projectIcons = ["Studio": "Code", "Café": "Notes"]
    try original.setLink(from: a.id.uuidString, to: b.id.uuidString, linked: true)
    try original.setLink(from: c.id.uuidString, to: a.id.uuidString, linked: true)
    let icon = NSBitmapImageRep(
      bitmapDataPlanes: nil, pixelsWide: 12, pixelsHigh: 12, bitsPerSample: 8,
      samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
      bytesPerRow: 0, bitsPerPixel: 0)!
    let png = icon.representation(using: .png, properties: [:])!
    try source.commit(original, image: (id, png))
    let subset = try BackupScope(selected: ["Café", "Empty"]).snapshot(of: original)
    precondition(subset.saved.count == 2 && subset.saved[0].links == [] && subset.recent.isEmpty)
    precondition(subset.images == [id] && subset.projectNames.contains("Empty"))
    precondition(subset.projectIcons == ["Café": "Notes"])
    var invalidIcons = subset
    invalidIcons.projectIcons = ["Studio": "Code"]
    reject { try invalidIcons.validateBackup() }
    invalidIcons.projectIcons = ["Café": "Unknown"]
    reject { try invalidIcons.validateBackup() }
    let full = try BackupScope(unfiled: true, history: true).snapshot(of: original)
    precondition(full.saved.count == 5 && full.recent.count == 2)
    reject { _ = try BackupScope(selected: ["Missing"]).snapshot(of: original) }
    reject { _ = try BackupScope(selected: []).snapshot(of: original) }
    let projects = try BackupScope().snapshot(of: original)
    precondition(projects.saved.count == 4 && projects.saved[0].links == [b.id])
    print("PASS selected and empty projects, opt-in history and unfiled items, link boundaries")
    let password = UUID().uuidString
    let key = try BackupKey(password: password, salt: BackupKey.randomSalt())
    let url = try BackupArchive.write(projects, from: origin, to: backups, key: key)
    let bytes = try Data(contentsOf: url)
    precondition(bytes.range(of: Data(a.body.utf8)) == nil && bytes.range(of: png) == nil)
    let decoded = try BackupArchive.read(url, password: password, staging: files)
    let asset = try Data(contentsOf: BackupArchive.image(id, in: files))
    precondition(asset == png && decoded.images == [id])
    precondition(decoded.saved.last?.paths == file.paths && decoded.recent.isEmpty)
    precondition(decoded.saved[0].body == a.body && decoded.saved[0].recordedAt == a.recordedAt)
    print("PASS encrypted archive reopened with exact code, one PNG, paths and timestamp")
    let rejected = try folder("rejected")
    reject { _ = try BackupArchive.read(url, password: UUID().uuidString, staging: rejected) }
    let truncated = root.appendingPathComponent("short.nido")
    try bytes.dropLast().write(to: truncated)
    reject { _ = try BackupArchive.read(truncated, password: password, staging: rejected) }
    var damaged = bytes
    damaged[damaged.count - 1] ^= 1
    try damaged.write(to: truncated)
    reject { _ = try BackupArchive.read(truncated, password: password, staging: rejected) }
    reject { _ = try BackupArchive.write(full, from: origin, to: backups, key: key) }
    let remaining = try fm.contentsOfDirectory(atPath: backups.path)
    precondition(remaining == [url.lastPathComponent])
    print("PASS wrong password, truncation, damaged image, missing source and partial file cleanup")

    var local = Library(
      recent: [Clip(body: "Local")], saved: [a], projects: ["CAFÉ"], limit: 10, paused: false)
    local.projectIcons = ["CAFÉ": "Work"]
    local.saved[0].body = "Local edit"
    local.saved[0].project = "CAFÉ"
    let recovery = try Recovery(decoded, into: local)
    precondition(recovery.newProjects == 2 && recovery.newSaved == 3 && recovery.newHistory == 0)
    let merged = recovery.library
    precondition(merged.projectIcons == ["CAFÉ": "Work", "Studio": "Code"])
    print("PASS project icons respect the selection and preserve local edits during restore")
    precondition(merged.saved[0].body == "Local edit" && merged.saved[0].links == [b.id])
    precondition(merged.saved[1].links == [a.id] && merged.saved[2].project == "CAFÉ")
    precondition(merged.limit == 10 && !merged.paused && merged.recent.first?.body == "Local")
    let repeatImport = try Recovery(decoded, into: merged)
    precondition(!repeatImport.hasChanges)
    var crowded = local
    crowded.recent = (0..<9).map { Clip(body: "Local \($0)") }
    let capped = try Recovery(full, into: crowded)
    precondition(capped.newHistory == 1 && capped.library.recent.last?.body == "History only")
    var invalid = decoded
    invalid.saved[0].links = [UUID()]
    reject { _ = try Recovery(invalid, into: local) }
    print("PASS merge keeps edits and settings, idempotency, reciprocal links and history limit")
    let collision = try LibraryStore(folder: try folder("collision"), limits: Clipboard.limits)
    let collisionFile = BackupArchive.image(id, in: collision.folder)
    try bytes.write(to: collisionFile)
    let empty = try Recovery(decoded, into: collision.library)
    reject { try collision.restore(empty, stagedAt: files) }
    let unchanged = try Data(contentsOf: collisionFile)
    precondition(unchanged == bytes && collision.library.saved.isEmpty)
    let target = try folder("new")
    let destination = try Clipboard(board: board, folder: target)
    let controller = BackupCoordinator(defaults: defaults)
    try await controller.restore(url, password: password, clipboard: destination) { _, _ in false }
    precondition(destination.library.saved.isEmpty)
    try await controller.restore(url, password: password, clipboard: destination) { plan, _ in
      plan.newSaved == 4
    }
    let restored = try Clipboard(board: board, folder: target)
    let data = try restored.picture(image.id.uuidString)
    precondition(
      data == png && restored.library.saved.count == 4 && restored.library.recent.isEmpty)
    let paths = try fm.contentsOfDirectory(atPath: target.path)
    precondition(paths.count == 2)
    print("PASS collision rollback, cancel, confirm, relaunch and staging cleanup")
    try await schedule(backups, restored, defaults, password)
    let legacy = try JSONDecoder().decode(
      Clip.self, from: JSONEncoder().encode(Clip(body: "legacy", recordedAt: nil)))
    precondition(legacy.age() == -1 && a.age(on: a.recordedAt!) == 0)
    print("PASS older clips keep their unknown year and new clips support date filters")
  }

  static func schedule(
    _ backups: URL, _ restored: Clipboard, _ defaults: UserDefaults, _ password: String
  ) async throws {
    let fm = FileManager.default
    let vault = OSAllocatedUnfairLock(initialState: [UUID: BackupKey]())
    let keys = BackupKeyStore(
      remember: { key, id in vault.withLock { $0[id] = key } },
      recall: { id in
        guard let stored = vault.withLock({ $0[id] }) else { throw ClipError("Missing key") }
        return stored
      }, forget: { id in vault.withLock { $0[id] = nil } })
    let scheduler = BackupCoordinator(defaults: defaults, keys: keys)
    let drive = backups.deletingLastPathComponent().appendingPathComponent("setup")
    let destination = drive.appendingPathComponent("GoogleDrive-Test/My Drive/Nido Backups")
    try fm.createDirectory(at: destination, withIntermediateDirectories: true)
    do {
      try await scheduler.setUpDrive(
        in: drive, clipboard: restored, password: password, confirmation: "")
      preconditionFailure("Missing confirmation was accepted")
    } catch {}
    precondition(scheduler.config == BackupSchedule() && vault.withLock { $0.isEmpty })
    let minimum = String(UUID().uuidString.prefix(8))
    let short = String(minimum.dropLast())
    precondition(BackupPassword.minimumLength == 8 && BackupPassword.problem(short) != nil)
    precondition(BackupPassword.problem(" " + short + " ") != nil)
    precondition(BackupPassword.problem(minimum, confirmation: minimum) == nil)
    precondition(BackupPassword.problem(minimum, confirmation: password) != nil)
    do {
      try await scheduler.write(
        BackupSchedule(folder: destination.path), password: short, clipboard: restored)
      preconditionFailure("Seven-character password was accepted for a manual backup")
    } catch {}
    do {
      try await scheduler.setUpDrive(
        in: drive, clipboard: restored, password: short, confirmation: short)
      preconditionFailure("Seven-character password was accepted for Drive")
    } catch {}
    precondition(scheduler.config == BackupSchedule() && vault.withLock { $0.isEmpty })
    try await scheduler.setUpDrive(
      in: drive, clipboard: restored, password: minimum, confirmation: minimum)
    print("PASS reject seven characters, accept eight, check confirmation and reopen Drive backup")
    let initial = scheduler.config
    precondition(
      initial.frequency == .daily && initial.scope == BackupScope() && initial.keyID != nil)
    do {
      try await scheduler.setUpDrive(
        in: drive, clipboard: restored, password: password, confirmation: password)
      preconditionFailure("Replaced an existing schedule")
    } catch {}
    let first = try fm.contentsOfDirectory(atPath: destination.path)
    precondition(first.count == 1 && first[0].hasSuffix(".nido") && initial == scheduler.config)
    try scheduler.stop()
    print(
      "PASS first Drive backup verifies by recovery, requires confirmation and protects existing settings"
    )
    let request = BackupSchedule(folder: backups.path, frequency: .daily)
    try await scheduler.write(request, password: password, clipboard: restored)
    let saved = BackupCoordinator(defaults: defaults, keys: keys)
    let last = saved.config.lastSuccess!
    precondition(!saved.config.due(at: last.addingTimeInterval(86399)))
    let next = last.addingTimeInterval(86400)
    precondition(saved.config.due(at: next))
    var weekly = saved.config
    weekly.frequency = .weekly
    precondition(!weekly.due(at: next) && weekly.due(at: last.addingTimeInterval(604800)))
    await saved.runIfDue(restored, now: next)
    let copies = try fm.contentsOfDirectory(at: backups, includingPropertiesForKeys: nil)
    precondition(copies.count == 3 && saved.config.warning.isEmpty)
    for copy in copies {
      let staging = backups.deletingLastPathComponent().appendingPathComponent(UUID().uuidString)
      try fm.createDirectory(at: staging, withIntermediateDirectories: false)
      let result = try BackupArchive.read(copy, password: password, staging: staging)
      precondition(result.saved.count == 4)
    }
    try fm.moveItem(
      at: backups, to: backups.deletingLastPathComponent().appendingPathComponent("offline"))
    await saved.runIfDue(restored, now: next.addingTimeInterval(10))
    precondition(
      !saved.config.warning.isEmpty && !saved.config.due(at: next.addingTimeInterval(60)))
    try saved.stop()
    precondition(saved.config.frequency == .manual && vault.withLock { $0.isEmpty })
    print(
      "PASS schedule survives restart, dated copies, offline retry delay and opt-out using a test key store"
    )
  }
}

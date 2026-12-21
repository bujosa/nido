import Foundation

struct BackupSchedule: Codable, Equatable {
  enum Frequency: String, Codable {
    case manual = "Manual"
    case daily = "Daily"
    case weekly = "Weekly"
    var interval: TimeInterval? {
      switch self {
      case .manual: nil
      case .daily: 86400
      case .weekly: 604800
      }
    }
  }

  var folder = ""
  var frequency: Frequency = .manual
  var scope = BackupScope()
  var keyID: UUID?
  var lastSuccess: Date?
  var retryAfter: Date?
  var warning = ""

  func due(at date: Date) -> Bool {
    guard keyID != nil, let period = frequency.interval, !folder.isEmpty else { return false }
    if let retryAfter, date < retryAfter { return false }
    guard let lastSuccess else { return true }
    return date.timeIntervalSince(lastSuccess) >= period
  }

  mutating func succeeded(at date: Date) {
    lastSuccess = date
    retryAfter = nil
    warning = ""
  }

  mutating func failed(_ reason: String, at date: Date) {
    retryAfter = date.addingTimeInterval(3600)
    warning = reason
  }
}

@MainActor
final class BackupCoordinator {
  private let keys: BackupKeyStore
  private let defaults: UserDefaults
  private let preference = "nido.backup.schedule.v1"
  private(set) var config: BackupSchedule
  private(set) var working = false
  private(set) var message = ""
  var changed: () -> Void = {}

  init(defaults: UserDefaults, keys: BackupKeyStore = .keychain) {
    self.keys = keys
    self.defaults = defaults
    config =
      defaults.data(forKey: preference).flatMap {
        try? JSONDecoder().decode(BackupSchedule.self, from: $0)
      } ?? BackupSchedule()
  }

  private func persist(_ value: BackupSchedule) throws {
    let data = try JSONEncoder().encode(value)
    defaults.set(data, forKey: preference)
    config = value
  }

  static func reason(_ error: Error) -> String {
    (error as? ClipError)?.message
      ?? "Check folder access, available storage and sync status. Try again."
  }

  func stop() throws {
    guard !working else { throw ClipError("Wait for the current backup to finish.") }
    let previous = config.keyID
    var disabled = config
    disabled.frequency = .manual
    disabled.keyID = nil
    disabled.retryAfter = nil
    disabled.warning = ""
    try persist(disabled)
    message = "Automatic backups are off. Previous copies are unchanged."
    if let previous { try keys.forget(previous) }
  }

  func runIfDue(_ clipboard: Clipboard, now: Date = Date()) async {
    guard !working, config.due(at: now) else { return }
    do {
      try await write(config, password: nil, clipboard: clipboard)
    } catch {
      var failed = config
      failed.failed(Self.reason(error), at: now)
      try? persist(failed)
      changed()
    }
  }

  @discardableResult
  func write(_ request: BackupSchedule, password: String?, clipboard: Clipboard) async throws -> URL
  {
    guard !working else { throw ClipError("Another backup is running.") }
    if let password, let problem = BackupPassword.problem(password) { throw ClipError(problem) }
    working = true
    message = ""
    changed()
    defer {
      working = false
      changed()
    }
    let snapshot = try request.scope.snapshot(of: clipboard.library)
    let source = clipboard.folder
    let previous = config.keyID
    let nextID = request.frequency == .manual ? nil : (password == nil ? previous : UUID())
    let file = try await Task.detached(priority: .utility) { [keys] in
      let key: BackupKey
      if let password {
        key = try BackupKey(password: password, salt: BackupKey.randomSalt())
      } else if let nextID {
        key = try keys.recall(nextID)
      } else {
        throw ClipError("Enter a password before starting backups.")
      }
      if let nextID, nextID != previous { try keys.remember(key, nextID) }
      do {
        // Verify scheduled access before reporting a successful first backup.
        if let nextID, nextID != previous { _ = try keys.recall(nextID) }
        return try BackupArchive.write(
          snapshot, from: source,
          to: URL(fileURLWithPath: request.folder, isDirectory: true), key: key)
      } catch {
        if let nextID, nextID != previous { try? keys.forget(nextID) }
        throw error
      }
    }.value
    var next = request
    next.keyID = nextID
    next.succeeded(at: Date())
    try persist(next)
    message = "Saved \(file.lastPathComponent)"
    if let previous, previous != nextID { try keys.forget(previous) }
    return file
  }

  func restore(
    _ url: URL, password: String, clipboard: Clipboard,
    confirm: (Recovery, Library) -> Bool
  ) async throws {
    guard !working else { throw ClipError("Wait for the current backup to finish.") }
    working = true
    message = ""
    changed()
    defer {
      working = false
      changed()
    }
    // Keep provisional PNGs out of the active library, on the same filesystem.
    let staging = try FileManager.default.url(
      for: .itemReplacementDirectory,
      in: .userDomainMask, appropriateFor: clipboard.folder, create: true)
    defer { try? FileManager.default.removeItem(at: staging) }
    let archive = try await Task.detached(priority: .userInitiated) {
      try BackupArchive.read(url, password: password, staging: staging)
    }.value
    let proposed = try Recovery(archive, into: clipboard.library)
    guard proposed.hasChanges else {
      message =
        "Nothing to add. Existing items stay on this Mac. History respects your current limit."
      return
    }
    guard confirm(proposed, archive) else { return }
    // A modal confirmation may have allowed a pasteboard event to finish.
    let final = try Recovery(archive, into: clipboard.library)
    guard proposed.newHistory == final.newHistory, proposed.newSaved == final.newSaved,
      proposed.newProjects == final.newProjects
    else {
      throw ClipError("Your library changed. Review this backup again.")
    }
    try clipboard.restore(final, stagedAt: staging)
    message =
      "Restored · Projects \(final.newProjects) · Saved \(final.newSaved) · History \(final.newHistory)"
  }
}

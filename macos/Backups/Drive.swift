import Foundation

// Drive for desktop owns sync and account permissions. Only offer the shortcut
// for a single account and an existing, writable folder in My Drive.
enum GoogleDrive {
  static var cloudStorage: URL {
    FileManager.default.homeDirectoryForCurrentUser
      .appendingPathComponent("Library/CloudStorage", isDirectory: true)
  }

  static func destination(in root: URL = cloudStorage) throws -> URL {
    let fm = FileManager.default
    let providers = (try? fm.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)) ?? []
    let accounts = providers.filter { $0.lastPathComponent.hasPrefix("GoogleDrive-") }
    guard accounts.count == 1, let account = accounts.first else {
      throw ClipError(
        accounts.isEmpty
          ? "Open Google Drive for desktop or choose a synced folder."
          : "Multiple Google Drive accounts found. Choose a folder in the account you want.")
    }
    let drive = account.appendingPathComponent("My Drive", isDirectory: true)
    let folder = drive.appendingPathComponent("Nido Backups", isDirectory: true)
    guard
      [root, account, drive, folder].allSatisfy({ url in
        guard let info = try? url.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
        else { return false }
        return info.isDirectory == true && info.isSymbolicLink != true
      }), fm.isWritableFile(atPath: folder.path)
    else {
      throw ClipError(
        "Choose a private folder in My Drive, or create Nido Backups there and try again.")
    }
    return folder
  }
}

extension BackupCoordinator {
  // The optional first-run setup shares the app's signing identity, preferences
  // and Keychain. It cannot change an existing backup or opt in to history.
  func setUpDrive(
    in root: URL = GoogleDrive.cloudStorage, clipboard: Clipboard,
    password: String, confirmation: String
  ) async throws {
    guard config == BackupSchedule() else { throw ClipError("Backups are already configured.") }
    if let problem = BackupPassword.problem(password, confirmation: confirmation) {
      throw ClipError(problem)
    }
    let folder = try GoogleDrive.destination(in: root)
    let request = BackupSchedule(folder: folder.path, frequency: .daily)
    let expected = try request.scope.snapshot(of: clipboard.library)
    let file = try await write(request, password: password, clipboard: clipboard)
    // Exercise the same recovery path a second Mac would use, without applying it.
    do {
      try await Task.detached(priority: .utility) {
        let fm = FileManager.default
        let staging = try fm.url(
          for: .itemReplacementDirectory, in: .userDomainMask,
          appropriateFor: fm.temporaryDirectory, create: true)
        defer { try? fm.removeItem(at: staging) }
        let decoded = try BackupArchive.read(file, password: password, staging: staging)
        let restored = try Recovery(decoded, into: Library()).library
        guard restored.projectNames == expected.projectNames,
          restored.projectIcons ?? [:] == expected.projectIcons ?? [:],
          restored.saved.map(\.id) == expected.saved.map(\.id),
          restored.images == expected.images, restored.recent.isEmpty
        else { throw ClipError("Backup verification failed.") }
      }.value
    } catch {
      try stop()
      throw ClipError("Verification failed. Automatic backups are off. Review the file in Drive.")
    }
  }
}

import AppKit
import UniformTypeIdentifiers

extension NativeSession {
  func chooseBackupFolder(_ current: String) -> String {
    let panel = NSOpenPanel()
    panel.title = "Backup location"
    panel.prompt = "Choose folder"
    panel.message = "Choose a private folder on this Mac, Google Drive or iCloud Drive."
    panel.canChooseDirectories = true
    panel.canChooseFiles = false
    panel.canCreateDirectories = true
    if !current.isEmpty { panel.directoryURL = URL(fileURLWithPath: current, isDirectory: true) }
    return dialog {
      panel.runModal() == .OK ? panel.url?.path ?? current : current
    }
  }

  private func password(for request: BackupSchedule?, file: String) -> String? {
    let restoring = request == nil
    let automatic = request.map { $0.frequency != .manual } ?? false
    let prompt = NSAlert()
    prompt.alertStyle = .informational
    prompt.messageText = restoring ? "Unlock backup" : "Protect your backup"
    let line =
      automatic
      ? "Nido will store a backup key in this Mac’s Keychain for scheduled copies."
      : "Nido won’t remember this password."
    let summary =
      restoring
      ? "Enter the password to review this backup before restoring."
      : BackupPassword.hint + " Keep this password safe. You’ll need it on another Mac. "
        + line
    prompt.informativeText = file + "\n\n" + summary
    prompt.addButton(withTitle: restoring ? "Review backup" : "Encrypt & back up")
    prompt.addButton(withTitle: "Cancel")
    let first = NSSecureTextField()
    let second = NSSecureTextField()
    first.placeholderString = "Backup password"
    second.placeholderString = "Confirm password"
    let fields = NSView(frame: NSRect(x: 0, y: 0, width: 306, height: restoring ? 32 : 74))
    for (index, field) in (restoring ? [first] : [first, second]).enumerated() {
      field.frame = NSRect(
        x: 0, y: fields.bounds.height - 32 - CGFloat(index) * 42,
        width: fields.bounds.width, height: 32)
      field.autoresizingMask = [.width]
      fields.addSubview(field)
      field.bezelStyle = .roundedBezel
      field.controlSize = .large
      field.setAccessibilityLabel(field.placeholderString)
    }
    prompt.accessoryView = fields
    prompt.window.initialFirstResponder = first
    if !restoring { first.nextKeyView = second }
    defer {
      first.stringValue = ""
      second.stringValue = ""
    }
    return dialog {
      while prompt.runModal() == .alertFirstButtonReturn {
        let value = first.stringValue
        if restoring {
          if !value.isEmpty { return value }
          prompt.informativeText = "Enter your backup password."
        } else if let problem = BackupPassword.problem(value, confirmation: second.stringValue) {
          prompt.informativeText = problem + "\n\n" + file
        } else {
          return value
        }
        prompt.window.initialFirstResponder = first
      }
      return nil
    }
  }

  func startBackup(_ request: BackupSchedule) async throws {
    let config = backups.config
    guard !request.folder.isEmpty else { throw ClipError("Choose a destination first.") }
    let selection = try request.scope.snapshot(of: clipboard.library)
    let projects = selection.projectNames.count
    let summary = """
      \(request.frequency.rawValue) · \(projects) \(projects == 1 ? "project" : "projects") · \(selection.saved.count) saved · \(selection.recent.count) recent
      \(request.folder)
      """
    let reuse =
      config.keyID != nil && request.frequency == config.frequency
      && request.scope == config.scope && request.folder == config.folder
    let secret = reuse ? nil : password(for: request, file: summary)
    guard reuse || secret != nil else { return }
    try await backups.write(request, password: secret, clipboard: clipboard)
  }

  func reviewBackup() async throws {
    let panel = NSOpenPanel()
    panel.prompt = "Open backup"
    panel.title = "Restore from a .nido file"
    panel.canChooseDirectories = false
    if let type = UTType(filenameExtension: "nido") { panel.allowedContentTypes = [type] }
    if !backups.config.folder.isEmpty {
      panel.directoryURL = URL(fileURLWithPath: backups.config.folder)
    }
    guard dialog({ panel.runModal() == .OK }), let file = panel.url,
      let secret = password(for: nil, file: file.lastPathComponent)
    else { return }
    try await backups.restore(file, password: secret, clipboard: clipboard) { plan, archive in
      let prompt = NSAlert()
      prompt.alertStyle = .informational
      prompt.messageText = "Add to your library?"
      let skipped = archive.recent.count - plan.newHistory
      let names = archive.projectNames.prefix(4).joined(separator: ", ")
      let projects = names.isEmpty ? "" : "\n" + names + (archive.projectNames.count > 4 ? "…" : "")
      prompt.informativeText = """
        New projects · \(plan.newProjects)\(projects)\n        Saved items · \(plan.newSaved)     Recent clips · \(plan.newHistory)

        Your edits and settings stay intact. Existing items are skipped. Recent clips skipped due to duplicates or your history limit · \(skipped)
        """
      prompt.addButton(withTitle: "Restore")
      prompt.addButton(withTitle: "Cancel")
      return dialog { prompt.runModal() == .alertFirstButtonReturn }
    }
  }
}

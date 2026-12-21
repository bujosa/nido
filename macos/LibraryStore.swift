import Foundation

// The menu process owns the only writable copy. Commit the index before retiring
// assets so that a crash never leaves a saved reference pointing at a removed PNG.
@MainActor
final class LibraryStore {
  let folder: URL
  private let index: URL
  private(set) var library: Library
  private(set) var cleanupNotice = ""

  init(folder: URL, limits: [Int]) throws {
    self.folder = folder
    index = folder.appendingPathComponent("clips.json")
    try FileManager.default.createDirectory(
      at: folder, withIntermediateDirectories: true,
      attributes: [.posixPermissions: 0o700])
    if FileManager.default.fileExists(atPath: index.path) {
      library = try JSONDecoder().decode(Library.self, from: Data(contentsOf: index))
      guard limits.contains(library.limit), library.recent.count <= library.limit else {
        throw ClipError("The clipboard history is invalid.")
      }
      try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: index.path)
      finishImageRemovals()
    } else {
      library = Library()
    }
  }

  private func path(_ id: UUID) -> URL {
    folder.appendingPathComponent(id.uuidString).appendingPathExtension("png")
  }

  func commit(_ next: Library, image: (id: UUID, data: Data)? = nil) throws {
    var next = next
    let unused = library.images.union(library.pendingImageRemovals ?? []).subtracting(next.images)
    next.pendingImageRemovals = unused.isEmpty ? nil : unused
    if let image {
      try image.data.write(to: path(image.id), options: .atomic)
    }
    do {
      try JSONEncoder().encode(next).write(to: index, options: .atomic)
    } catch {
      if let image { unlink(path(image.id).path) }
      throw error
    }
    library = next
    cleanupNotice = ""
    finishImageRemovals()
  }

  private func finishImageRemovals() {
    guard let pending = library.pendingImageRemovals else { return }
    var remaining = Set<UUID>()
    for id in pending.subtracting(library.images) {
      // Unlike removeItem, unlink never recursively deletes a directory.
      if unlink(path(id).path) != 0 && errno != ENOENT { remaining.insert(id) }
    }
    if !remaining.isEmpty {
      cleanupNotice =
        "Nido couldn’t remove a local image. It will retry on the next change or restart."
    }
    guard remaining != pending else { return }
    library.pendingImageRemovals = remaining.isEmpty ? nil : remaining
    // If this write fails, repeating the unlink on restart is safe.
    try? JSONEncoder().encode(library).write(to: index, options: .atomic)
  }
}

extension LibraryStore {
  // Stage images on the same volume, then link them into place without
  // overwriting existing assets. A failed index commit rolls back only new files.
  func restore(_ plan: Recovery, stagedAt staging: URL) throws {
    guard plan.hasChanges else { return }
    var installed: [URL] = []
    do {
      for id in plan.library.images.subtracting(library.images) {
        let source = BackupArchive.image(id, in: staging)
        let target = BackupArchive.image(id, in: folder)
        guard link(source.path, target.path) == 0 else {
          throw ClipError("Couldn’t install an image. Check available space and try again.")
        }
        installed.append(target)
      }
      try commit(plan.library)
    } catch {
      for url in installed { unlink(url.path) }
      throw error
    }
  }
}

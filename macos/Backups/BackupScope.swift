import Foundation

struct BackupScope: Codable, Equatable {
  var selected: [String]?  // nil includes future projects, [] includes none.
  var unfiled = false
  var history = false

  func snapshot(of library: Library) throws -> Library {
    let available = library.projectNames
    let projects = selected ?? available
    let names = Set(projects)
    guard names.isSubset(of: Set(available)) else {
      throw ClipError("A selected project was renamed or removed. Review your selection.")
    }
    var saved = library.saved.filter { clip in
      guard let project = clip.project, !project.isEmpty else { return unfiled }
      return names.contains(project)
    }
    let included = Set(saved.map(\.id))
    for index in saved.indices {
      saved[index].links = saved[index].links?.filter { included.contains($0) }
    }
    let recent = history ? library.recent : []
    guard !projects.isEmpty || !saved.isEmpty || !recent.isEmpty else {
      throw ClipError("Nothing to back up yet. Select a project or include other items.")
    }
    let icons = library.projectIcons?.filter { names.contains($0.key) }
    return Library(recent: recent, saved: saved, projects: projects, projectIcons: icons)
  }
}

extension Library {
  func validateBackup() throws {
    let invalid = ClipError("This backup has an invalid library. No changes were made.")
    let all = recent + saved
    let names = projects ?? []
    let savedIDs = Set(saved.map(\.id))
    let groups = Set(names)
    guard
      (projectIcons ?? [:]).allSatisfy({ groups.contains($0.key) && Self.icons.contains($0.value) }
      ),
      recent.count <= 100, Set(all.map(\.id)).count == all.count,
      names.count == Set(names.map { $0.lowercased() }).count,
      names.allSatisfy({ (try? Self.projectName($0)) == $0 }),
      pendingImageRemovals == nil, !all.isEmpty || !names.isEmpty
    else { throw invalid }
    var links: [UUID: Set<UUID>] = [:]
    for clip in all {
      guard clip.body.utf8.count <= Clip.maxText, !clip.body.isEmpty, clip.name.count <= 100,
        clip.stamp.utf8.count <= 128, clip.language.utf8.count <= 128,
        (clip.image != nil) == (clip.displayLanguage == "Image"),
        (clip.paths != nil) == (clip.displayLanguage == "Files"),
        clip.paths.map({
          !$0.isEmpty && $0.joined(separator: "\n") == clip.body
            && $0.allSatisfy { $0.hasPrefix("/") && !$0.contains("\0") }
        }) ?? true
      else { throw invalid }
      if savedIDs.contains(clip.id) {
        let peers = Set(clip.links ?? [])
        guard !clip.name.isEmpty, !peers.contains(clip.id), peers.isSubset(of: savedIDs),
          clip.project.map({ groups.contains($0) }) ?? true
        else { throw invalid }
        links[clip.id] = peers
      } else if clip.project != nil || !(clip.links ?? []).isEmpty {
        throw invalid
      }
    }
    for (id, peers) in links where !peers.allSatisfy({ links[$0]?.contains(id) == true }) {
      throw invalid
    }
  }
}

// Merge by persistent UUID. A local edit wins. Only reconnect edges that have a
// newly restored endpoint, so importing the same snapshot is a no-op.
struct Recovery {
  let library: Library
  let newProjects: Int
  let newSaved: Int
  let newHistory: Int

  init(_ archive: Library, into local: Library) throws {
    try archive.validateBackup()
    var next = local
    var names = local.projectNames
    var canonical: [String: String] = [:]
    for name in archive.projects ?? [] {
      if let current = names.first(where: { $0.caseInsensitiveCompare(name) == .orderedSame }) {
        canonical[name] = current
      } else {
        canonical[name] = name
        names.append(name)
        if let icon = archive.projectIcons?[name] {
          if next.projectIcons == nil { next.projectIcons = [:] }
          next.projectIcons?[name] = icon
        }
      }
    }
    newProjects = names.count - local.projectNames.count
    next.projects = names
    let used = Set((local.saved + local.recent).map(\.id))
    var added = archive.saved.filter { !used.contains($0.id) }
    let valid = Set((local.saved + added).map(\.id))
    for index in added.indices {
      added[index].project = added[index].project.flatMap { canonical[$0] }
      added[index].links = added[index].links?.filter { valid.contains($0) }
    }
    let addedIDs = Set(added.map(\.id))
    let inbound = Dictionary(uniqueKeysWithValues: archive.saved.map { ($0.id, $0.links ?? []) })
    for index in next.saved.indices {
      let peers = inbound[next.saved[index].id, default: []].filter { addedIDs.contains($0) }
      if !peers.isEmpty {
        let existing = next.saved[index].links ?? []
        next.saved[index].links = existing + peers.filter { !existing.contains($0) }
      }
    }
    next.saved.append(contentsOf: added)
    newSaved = added.count
    let room = max(0, local.limit - local.recent.count)
    let clips = archive.recent.filter { !used.contains($0.id) }.prefix(room)
    next.recent.append(contentsOf: clips)
    newHistory = clips.count
    library = next
  }

  var hasChanges: Bool { newProjects + newSaved + newHistory > 0 }
}

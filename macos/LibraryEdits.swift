import Foundation

extension Library {
  mutating func removeClip(_ id: String) {
    if projects == nil { projects = projectNames }
    recent.removeAll { $0.id.uuidString == id }
    saved.removeAll { $0.id.uuidString == id }
    if let removed = UUID(uuidString: id) {
      for i in saved.indices where saved[i].links?.contains(removed) == true {
        saved[i].links?.removeAll { $0 == removed }
      }
    }
  }

  mutating func setLink(from id: String, to otherID: String, linked: Bool) throws {
    guard let a = saved.firstIndex(where: { $0.id.uuidString == id }),
      let b = saved.firstIndex(where: { $0.id.uuidString == otherID }), a != b
    else { throw ClipError("Choose two different saved items.") }
    for (index, peer) in [(a, b), (b, a)] {
      let target = saved[peer].id
      var links = saved[index].links ?? []
      links.removeAll { $0 == target }
      if linked { links.append(target) }
      saved[index].links = links
    }
  }

  mutating func save(
    id: String, name: String, body: String, language: String, project: String
  ) throws {
    let title = name.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !title.isEmpty, title.count <= 100,
      !body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
      body.utf8.count <= Clip.maxText
    else {
      throw ClipError("Enter a title of up to 100 characters and content of up to 256 KB.")
    }
    let stored = Clip.storedLanguage(language)
    var saved = Clip(name: title, body: body, language: stored)
    var groups = self.projects ?? self.projectNames
    if !project.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
      let group = try Library.projectName(project)
      if let existing = groups.first(where: { $0.caseInsensitiveCompare(group) == .orderedSame }) {
        saved.project = existing
      } else {
        saved.project = group
        groups.append(group)
      }
    }
    self.projects = groups
    if stored == "Imagen" || stored == "Archivos" {
      guard let original = find(id), original.language == stored else {
        throw ClipError("The original clip is no longer available.")
      }
      saved.image = original.image
      saved.paths = original.paths
      saved.body = original.body
    }
    if let i = self.saved.firstIndex(where: { $0.id.uuidString == id }) {
      let original = self.saved.remove(at: i)
      saved.id = original.id
      saved.links = original.links
    }
    self.saved.insert(saved, at: 0)
  }
}

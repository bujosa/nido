import "./project-cards"
import "./backups"

fn section_icon(name: String) -> String {
  if name == "History" { return "symbol:clock.arrow.circlepath" }
  if name == "Saved" { return "symbol:bookmark.fill" }
  if name == "Code" { return "symbol:chevron.left.forwardslash.chevron.right" }
  "symbol:square.grid.2x2.fill"
}

fn section_count(data: Library, name: String) -> Int {
  if name == "History" { return data.recent.len() }
  if name == "Saved" { return data.saved.len() }
  if name == "All" { return data.recent.len() + data.saved.len() }
  // Code merges saved and recent snippets. Avoid another pass over clip bodies.
  return -1
}

view SidebarEntry(
  title: String, icon: String, count: Int, active: Bool, command: String, choose: Action
) uses [ui] {
  render {
    Button(title, class: icon, control_id: command, active: active,
      accessibility_label: if count > 0 { "{title}, {count}" } else { title }, on_click: choose)
  }
}

view LibrarySidebar(
  data: Library, tab: String, group: String, browse: Action<String>, open_group: Action<String>,
  projects: Action, create_project: Action, toggle: Action, settings: Action, backups: Action, resize: Action
) uses [ui] {
  derived warning = data.backup.warning != ""
  derived scheduled = data.backup.frequency != "Manual"
  derived destination = if drive_folder(data.backup.folder) { "Google Drive" } else { "Backups" }
  derived status = if data.paused { "Paused" } else if data.blocked { "Blocked" } else { "Active" }

  render {
    Column(class: "sidebar", gap: 18) {
      Row(class: "brand", gap: 9) {
        Image(src: "./nido.svg", alt: "", class: "tile")
        Heading("Nido")
        Button("Menu", class: "symbol:arrow.down.right.and.arrow.up.left", control_id: "expand",
          accessibility_label: "Back to menu (⌘L)", on_click: resize)
      }
      Column(class: "stretch", gap: 4) {
        Text("Library", class: "section")
        for name in ["History", "Saved", "Code", "All"] {
          SidebarEntry(
            title: if name == "Code" { "Code snippets" } else if name == "All" { "All items" } else { name },
            icon: section_icon(name), count: section_count(data, name), active: tab == name && group == "",
            command: "tab-{name}", choose: () => browse(name)
          )
        }
      }
      Column(class: "stretch fill", gap: 3) {
        Row(class: "stretch", gap: 0) {
          Text("Projects", class: "section")
          Button("Manage", class: "symbol:ellipsis", control_id: "projects", accessibility_label: "Manage projects (⌘P)", on_click: projects)
          if !data.cards.is_empty() {
            Button("New project", class: "symbol:plus", accessibility_label: "New project", on_click: create_project)
          }
        }
        Column(class: "scroll stretch fill", gap: 3) {
          if data.cards.is_empty() {
            Button("+ New project", class: "link", on_click: create_project)
          }
          for card in data.cards {
            SidebarEntry(key: card.name, title: card.name, icon: project_symbol(card.icon), count: card.count,
              active: group == card.name, command: "", choose: () => open_group(card.name))
          }
        }
      }
      Column(class: "sidebar-footer", gap: 5) {
        Row(class: "stretch", gap: 4) {
          Text("", class: if warning { "symbol:exclamationmark.triangle.fill orange" } else if scheduled { "symbol:lock.shield.fill" } else { "symbol:externaldrive" })
          Button(
            if warning { "Check backups" } else if data.backup.running { "Backing up…" } else if scheduled { "{destination}\n{data.backup.frequency} backups" } else { "Backups" },
            class: "summary stretch", accessibility_label: "Backup & Restore, " + backup_label(data.backup), on_click: backups
          )
        }
        Row(class: "stretch", gap: 4) {
          Text("", class: if data.paused { "symbol:pause.circle orange" } else if data.blocked { "symbol:exclamationmark.circle danger" } else { "symbol:waveform" })
          Button("{status}\n{data.recent.len()} / {data.limit}", class: "summary stretch",
            accessibility_label: if data.paused { "Resume capture" } else { "Pause capture" }, on_click: toggle)
          Button("Settings", class: "symbol:gearshape", accessibility_label: "Settings", on_click: settings)
        }
      }
    }
  }
}

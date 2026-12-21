import "./backups"

model Shortcut {
  action: String
  keys: String
}

let shortcuts = [
  Shortcut(action: "Switch menu and library", keys: "⌘ L"),
  Shortcut(action: "Open projects", keys: "⌘ P"),
  Shortcut(action: "Search", keys: "⌘ F"),
  Shortcut(action: "New item", keys: "⌘ N"),
  Shortcut(action: "Switch tabs", keys: "⌘ 1–4"),
  Shortcut(action: "Move through results", keys: "↑ ↓"),
  Shortcut(action: "Preview in menu", keys: "Space"),
  Shortcut(action: "Delete a focused item", keys: "⌫"),
  Shortcut(action: "Open link in browser", keys: "⌘ O"),
  Shortcut(action: "Copy selection", keys: "↵"),
  Shortcut(action: "Save item", keys: "⌘ ↵"),
  Shortcut(action: "Hide Nido", keys: "Esc  /  ⌘ W")
]

view Settings(
  data: Library, error: String, busy: Bool, back: Action, resize: Action, toggle: Action, backups: Action,
  set_limit: Action<Int>, add_current: Action, toggle_quick: Action, clear: Action, quit: Action
) uses [ui] {
  render {
    Sheet(page: "settings", heading: "Settings", data: data, error: error, back: back, resize: resize) {
      Column(class: "scroll stretch fill", key: "preferences", gap: 14) {
        Row(class: "section-card", gap: 12) {
          Text("", class: "tile symbol:lock.shield")
          Column(class: "stretch", gap: 3) {
            Subheading("Backup & Restore")
            Text(backup_label(data.backup), class: if data.backup.warning == "" { "helper" } else { "error" })
          }
          Button("Manage", accessibility_label: "Manage backups", class: "secondary", on_click: backups)
        }
        BackupLayout(wide: data.wide) {
          Column(class: "stretch", gap: 14) {
            Column(class: "section-card", gap: 11) {
              Row(gap: 10) {
                Text("", class: "tile symbol:doc.on.clipboard purple")
                Column(class: "stretch", gap: 2) {
                  Subheading("Clipboard history")
                  CaptureStatus(data: data)
                }
                Button(if data.paused { "Resume" } else { "Pause" }, class: "secondary", on_click: toggle)
              }
              Text("Your library is unencrypted on this Mac. Pause before copying sensitive data. Backups are encrypted separately.", class: "helper")
              if !data.paused && !data.blocked {
                Button("Add current clip", class: "secondary", disabled: busy, on_click: add_current)
              }
              Row(class: "ruled") {
                Text("History limit", class: "headline stretch")
                Text("{data.recent.len()} of {data.limit}", class: "counter")
              }
              Row(class: "segments", gap: 3) {
                for value in [10, 25, 50, 100] {
                  Button(
                    "{value}", class: "tab", accessibility_label: "Keep {value} clips", active: data.limit == value,
                    disabled: busy, on_click: () => set_limit(value)
                  )
                }
              }
              Text("Older clips drop off first. Saved items stay in your library.", class: "helper")
            }
            Column(class: "section-card", gap: 10) {
              Row(gap: 10) {
                Text("", class: "tile symbol:bolt.fill blue")
                Text("Quick Menu by default", class: "headline stretch")
                Checkbox(
                  checked: data.quick, class: "switch label-hidden", label: "Use Quick Menu by default",
                  disabled: busy, on_change: (value) => { if !busy && value != data.quick { toggle_quick() } }
                )
              }
              Text(
                if data.quick {
                  "Click Nido for your last 10 clips. Right-click for the full panel."
                } else {
                  "Right-click Nido to see your last 10 clips without loading the full panel."
                },
                class: "helper"
              )
            }
          }
          Column(class: "section-card", gap: 2) {
            Row(gap: 8) {
              Text("", class: "symbol:keyboard")
              Text("Keyboard shortcuts", class: "headline stretch")
            }
            for shortcut in shortcuts {
              Row(class: "shortcut") {
                Text(shortcut.action, class: "stretch")
                Text(shortcut.keys, class: "keycap")
              }
            }
          }
        }
      }
      Row(class: "sheet-actions") {
        Button("Clear history", class: "danger", disabled: data.recent.is_empty(), on_click: clear)
        Text(" ", class: "stretch")
        Button("Quit Nido", class: "secondary", on_click: quit)
      }
    }
  }
}

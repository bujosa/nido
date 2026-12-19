import "./shared"

model Shortcut {
  action: String
  keys: String
}

let shortcuts = [
  Shortcut(action: "Switch menu and library", keys: "⌘ L"),
  Shortcut(action: "Search", keys: "⌘ F"),
  Shortcut(action: "New item", keys: "⌘ N"),
  Shortcut(action: "Switch tabs", keys: "⌘ 1–4"),
  Shortcut(action: "Move through results", keys: "↑ ↓"),
  Shortcut(action: "Preview in menu", keys: "Space"),
  Shortcut(action: "Delete a focused item", keys: "⌫"),
  Shortcut(action: "Copy selection", keys: "↵"),
  Shortcut(action: "Save item", keys: "⌘ ↵"),
  Shortcut(action: "Hide Nido", keys: "Esc  /  ⌘ W")
]

view Settings(
  data: Library, error: String, busy: Bool, back: Action, resize: Action, toggle: Action,
  set_limit: Action<Int>, add_current: Action, toggle_quick: Action, clear: Action, quit: Action
) uses [ui] {
  render {
    Sheet(page: "settings", heading: "Settings", data: data, error: error, back: back, resize: resize) {
      Column(class: "content prefs", key: "preferences", gap: 16) {
        Column(class: "preferences", gap: 18) {
          Column(class: "setting", gap: 8) {
            Row(class: "setting-head", compact: "keep", gap: 8) {
              Text("", class: "glyph clipboard")
              Subheading("Clipboard capture")
              CaptureStatus(data: data)
              Button(if data.paused { "Resume" } else { "Pause" }, class: "secondary", on_click: toggle)
            }
            Text(
              "Clips stay on this Mac without extra encryption. Nido skips items marked as confidential. Pause before copying sensitive data.",
              class: "helper"
            )
            if !data.paused && !data.blocked {
              Button("Add current clip", class: "inline", disabled: busy, on_click: add_current)
            }
          }
          Column(class: "setting", gap: 9) {
            Row(class: "setting-head", compact: "keep", gap: 8) {
              Text("", class: "glyph history")
              Subheading("History limit")
              Text("{data.recent.len()} of {data.limit}", class: "limit")
            }
            Row(class: "limits", compact: "keep", gap: 4) {
              for value in [10, 25, 50, 100] {
                Button(
                  "{value}", class: "tab", accessibility_label: "Keep {value} clips", active: data.limit == value,
                  disabled: busy, on_click: () => set_limit(value)
                )
              }
            }
            Text("Older clips drop off first. Saved items stay in your library.", class: "helper")
          }
          Column(class: "setting", gap: 8) {
            Row(class: "setting-head", compact: "keep", gap: 8) {
              Text("", class: "glyph quick")
              Subheading("Use Quick Menu by default")
              Button(
                if data.quick { "On" } else { "Off" }, accessibility_label: "Use Quick Menu by default",
                class: "switch", active: data.quick, disabled: busy, on_click: toggle_quick
              )
            }
            Text(
              if data.quick {
                "Click Nido to see your last 10 clips. Right-click to open the full panel."
              } else {
                "Right-click Nido to see your last 10 clips without loading the full panel."
              },
              class: "helper"
            )
          }
        }
        Column(class: "shortcuts", gap: 0) {
          Row(class: "setting-head", compact: "keep", gap: 8) {
            Text("", class: "glyph keyboard")
            Subheading("Keyboard shortcuts")
          }
          for shortcut in shortcuts {
            Row(class: "key-row", compact: "keep", justify: "between") {
              Text(shortcut.action)
              Text(shortcut.keys, class: "keycap")
            }
          }
        }
      }
      Row(class: "bottom form-actions", compact: "keep", justify: "between") {
        Button("Clear history", class: "danger", disabled: data.recent.is_empty(), on_click: clear)
        Button("Quit Nido", class: "secondary", on_click: quit)
      }
    }
  }
}

import "./preview"

view Navigation(
  data: Library, tab: String, group: String, switch_tab: Action<String>, open_group: Action<String>,
  projects: Action, create_project: Action
) uses [ui] {
  derived groups = data.projects

  render {
    Column(class: "nav", gap: 0) {
      if data.wide { Text("Library", class: "eyebrow") }
      Row(class: "tabs", compact: "keep", gap: 0) {
        for name in ["History", "Saved", "Code", "All"] {
          Button(
            name,
            class: if name == "History" { "tab history" } else if name == "Saved" { "tab bookmark" } else if name == "Code" { "tab code" } else { "tab all" },
            active: tab == name && (group == "" || !data.wide), on_click: () => switch_tab(name)
          )
        }
      }
      if data.wide {
        Row(class: "project-heading", compact: "keep", justify: "between") {
          Text("Projects", class: "eyebrow")
          if !groups.is_empty() {
            Button("Manage", class: "manage", accessibility_label: "Manage projects", on_click: projects)
          }
        }
        Button("+ New project", class: "new-project", on_click: create_project)
        for p in groups {
          Button(p, class: "project files", active: group == p, on_click: () => open_group(p))
        }
      } else if tab == "Saved" {
        Row(class: "project-bar", compact: "keep", gap: 6) {
          Button(if group == "" { "All projects" } else { group }, class: "project picker files", on_click: projects)
          Button("+ New project", class: "new-project", on_click: create_project)
        }
      }
    }
  }
}

view EmptyResults(
  data: Library, tab: String, query: String, group: String, busy: Bool, clear_search: Action,
  search_all: Action, create: Action, from_history: Action, toggle: Action, add_current: Action
) uses [ui] {
  render {
    Column(class: "empty", align: "center", gap: 9) {
      if query != "" {
        Text("", class: "art search")
        Subheading("No matches")
        Text("Try a different word or another tab.")
        Button("Clear search", class: "link", on_click: clear_search)
        if tab != "All" { Button("Search all items", class: "link", on_click: search_all) }
      } else if group != "" {
        Text("", class: "art files")
        Subheading("This project is empty")
        Text("New items will be saved here automatically.")
        Button("+ New item", class: "primary", on_click: create)
        if !data.recent.is_empty() {
          Button("Add from History", class: "link", on_click: from_history)
        }
      } else {
        Row(class: "deck", compact: "keep", gap: 0) {
          Text("", class: "card link")
          Text("", class: if tab == "Code" { "card clipboard" } else { "card code" })
          Text(
            "",
            class: if tab == "Saved" { "card front bookmark" } else if tab == "Code" { "card front code" } else { "card front clipboard" }
          )
        }
      }
      if query == "" && tab == "History" {
        if data.paused {
          Subheading("History is paused")
          Text("Keep the last {data.limit} items you copy on this Mac.")
          Button("Enable history", class: "primary", on_click: toggle)
        } else if data.blocked {
          Subheading("Clipboard access needed")
          Text("Allow access, then copy again with ⌘ C.")
        } else {
          Subheading("Copy something with ⌘ C")
          Text("You can also add what’s already on the clipboard.")
          Button("Add current clip", class: "primary", disabled: busy, on_click: add_current)
        }
      } else if query == "" && group == "" && (tab == "Saved" || tab == "All") {
        Subheading("Keep your favorites here")
        Text("Saved items stay here when you clear history.")
        Button("+ New item", class: "primary", on_click: create)
      } else if query == "" && group == "" {
        Subheading("Your code snippets")
        Text("Search snippets by title, language or content.")
        Button("+ New snippet", class: "primary", on_click: create)
      }
    }
  }
}

view ClipRow(
  item: Clip, label: RowLabel, wide: Bool, chosen: Bool, busy: Bool,
  choose: Action, preview: Action, edit: Action, remove: Action
) uses [ui] {
  render {
    Row(key: item.id, class: if chosen { "item chosen" } else { "item" }, compact: "keep", gap: 0) {
      Row(class: "item-face", compact: "keep", gap: 3) {
        if label.icon == "image" {
          Image(src: "./thumb/{item.id}", alt: "Image", class: "tile thumb")
        } else {
          Text("", class: "tile {label.icon}")
        }
        Column(class: "summary", gap: 2) {
          if label.tag != "" {
            Row(class: "link-title", compact: "keep", gap: 6) {
              Text(label.title, class: "headline")
              Text(label.tag, class: "web-tag {label.icon}")
            }
          } else {
            Text(label.title, class: "headline")
          }
          Text(label.subtitle, class: "caption")
        }
        Button(
          if wide { "Select" } else { "Copy" }, class: "copy", control_id: "row-{item.id}",
          accessibility_label: if wide { "Select {label.title} {label.tag}" } else { "Copy {label.title} {label.tag}" },
          on_click: choose
        )
        if !wide {
          Button("Preview", class: "icon preview", accessibility_label: "Preview", on_click: preview)
          Button(
            if item.name == "" { "Save" } else { "Edit" },
            class: if item.name == "" { "icon bookmark" } else { "icon pencil" },
            accessibility_label: if item.name == "" { "Save as…" } else { "Edit" }, on_click: edit
          )
        }
      }
      Button(
        "Delete", class: "icon trash row-delete",
        accessibility_label: if item.name == "" { "Delete clip from History, {item.stamp}" } else { "Delete {item.name} from Saved" },
        disabled: busy, on_click: remove
      )
    }
  }
}

view Inspector(
  data: Library, item: Clip, copied: String, open_group: Action<String>, open_peer: Action<Clip>,
  link: Action, remove: Action, edit: Action, copy: Action
) uses [ui, client.clips] {
  render {
    Column(class: "inspector", gap: 15) {
      if item.id == "" {
        Column(class: "empty", align: "center", gap: 8) {
          Text("", class: "art preview")
          Subheading("Preview")
          Text("Select an item to preview it here.")
        }
      } else {
        Row(class: "metadata", compact: "keep") {
          Text(if item.address != "" { "Link" } else { format_of(item) }, class: "badge")
          Text(item.stamp, class: "caption")
        }
        if item.name != "" { Subheading(item.name) }
        if item.project != "" {
          Button(item.project, class: "project files", on_click: () => open_group(item.project))
        }
        Column(class: "reader", gap: 12, key: item.id) {
          ClipContent(item: item)
          if item.name != "" {
            Row(class: "relations", compact: "keep", justify: "between") {
              Text("Related items", class: "label")
              Button("Link", class: "link", on_click: link)
            }
            for peer in connected(data, item) {
              Button(peer.name, class: "project link", on_click: () => open_peer(peer))
            }
          }
        }
        Row(class: "tools", compact: "keep") {
          Button("Delete", class: "icon trash", accessibility_label: "Delete", on_click: remove)
          Button(if item.name == "" { "Save" } else { "Edit" }, class: "secondary", on_click: edit)
          Button(
            if copied == item.id { "Copied ✓" } else { "Copy  ↵" },
            class: if copied == item.id { "primary success" } else { "primary" },
            control_id: "copy-selected", on_click: copy
          )
        }
      }
    }
  }
}

view CaptureBar(data: Library, tab: String, query: String, count: Int, toggle: Action, clear: Action) uses [ui] {
  render {
    Row(class: "bottom capture", compact: "keep") {
      CaptureStatus(data: data)
      if !(data.paused && tab == "History" && data.recent.is_empty() && query == "") {
        Button(
          if data.paused { "Resume" } else { "Pause" },
          accessibility_label: if data.paused { "Resume capture" } else { "Pause capture" },
          class: "pause", on_click: toggle
        )
      }
      Text(
        if tab == "History" && query == "" { "{data.recent.len()} of {data.limit}" } else if count == 1 { "1 result" } else { "{count} results" },
        class: "counter"
      )
      if tab == "History" && !data.recent.is_empty() {
        Button("Clear", class: "link", on_click: clear)
      }
    }
  }
}

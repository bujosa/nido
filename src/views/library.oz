import "./preview"

view Navigation(
  data: Library, tab: String, group: String, switch_tab: Action<String>,
  projects: Action, create_project: Action
) uses [ui] {
  render {
    Column(gap: 0) {
      Row(gap: 0) {
        for name in ["History", "Saved", "Code", "All"] {
          Button(
            name,
            class: "tab",
            control_id: "tab-{name}", active: tab == name, on_click: () => switch_tab(name)
          )
        }
      }
      if tab == "Saved" || data.wide {
        Row(gap: 6) {
          Button(if group == "" { "All projects" } else { group }, on_click: projects)
          Button("+ New project", on_click: create_project)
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
    Column(class: "card stretch", align: "center", gap: 9) {
      if query != "" {
        Text("", class: "tile symbol:magnifyingglass")
        Subheading("No matches")
        Text("Try a different word or another tab.")
        Button("Clear search", class: "link", on_click: clear_search)
        if tab != "All" { Button("Search all items", class: "link", on_click: search_all) }
      } else if group != "" {
        Text("", class: "tile symbol:folder")
        Subheading("This project is empty")
        Text("New items will be saved here automatically.")
        Button("+ New item", class: "primary", on_click: create)
        if !data.recent.is_empty() {
          Button("Add from History", class: "link", on_click: from_history)
        }
      } else {
        Text("", class: "tile symbol:doc.on.clipboard")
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
    Row(key: item.id, class: if chosen { "inset swipe chosen" } else { "inset swipe divider" }, gap: 0) {
      Row(gap: 3) {
        if label.icon == "image" {
          Image(src: "./thumb/{item.id}", alt: "Image", class: "tile")
        } else {
          Text("", class: "tile {clip_symbol(label.icon)}")
        }
        Button(
          "{label.title} {label.tag}\n{label.subtitle}", class: "summary stretch", control_id: "row-{item.id}",
          accessibility_label: if wide { "Select {label.title} {label.tag}" } else { "Copy {label.title} {label.tag}" },
          on_click: choose
        )
        if !wide {
          Button("Preview", class: "symbol:eye", accessibility_label: "Preview", on_click: preview)
          Button(
            if item.name == "" { "Save" } else { "Edit" },
            class: if item.name == "" { "symbol:bookmark" } else { "symbol:pencil" },
            accessibility_label: if item.name == "" { "Save as…" } else { "Edit" }, on_click: edit
          )
        }
      }
      Button(
        "Delete", class: "symbol:trash danger reveal",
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
    Column(class: "card stretch fill", gap: 15) {
      if item.id == "" {
        Column(align: "center", gap: 8) {
          Text("", class: "tile symbol:eye")
          Subheading("Preview")
          Text("Select an item to preview it here.")
        }
      } else {
        Row {
          Text(if item.address != "" { "Link" } else { format_of(item) })
          Text(item.stamp, class: "caption stretch")
        }
        if item.name != "" { Subheading(item.name) }
        if item.project != "" {
          Button(item.project, class: "stretch", on_click: () => open_group(item.project))
        }
        Column(class: "scroll stretch fill", gap: 12, key: item.id) {
          ClipContent(item: item)
          if item.name != "" {
            Row {
              Text("Related items")
              Button("Link", class: "link", on_click: link)
            }
            for peer in connected(data, item) {
              Button(peer.name, class: "link", on_click: () => open_peer(peer))
            }
          }
        }
        Row {
          Button("Delete", class: "symbol:trash danger", accessibility_label: "Delete", on_click: remove)
          Button(if item.name == "" { "Save" } else { "Edit" }, class: "secondary", on_click: edit)
          Button(
            if copied == item.id { "Copied ✓" } else { "Copy  ↵" },
            class: "primary",
            control_id: "copy-selected", on_click: copy
          )
        }
      }
    }
  }
}

view CaptureBar(data: Library, tab: String, query: String, count: Int, toggle: Action, clear: Action) uses [ui] {
  render {
    Row {
      CaptureStatus(data: data)
      if !(data.paused && tab == "History" && data.recent.is_empty() && query == "") {
        Button(
          if data.paused { "Resume" } else { "Pause" },
          accessibility_label: if data.paused { "Resume capture" } else { "Pause capture" },
          on_click: toggle
        )
      }
      Text(
        if tab == "History" && query == "" { "{data.recent.len()} of {data.limit}" } else if count == 1 { "1 result" } else { "{count} results" },
        class: "stretch muted"
      )
      if tab == "History" && !data.recent.is_empty() {
        Button("Clear", class: "link", on_click: clear)
      }
    }
  }
}

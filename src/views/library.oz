import "./preview"
import "./sidebar"
import "./inspector"

fn period_short(period: String) -> String {
  if period == "Any time" { return "All" }
  if period == "7 days" { return "7d" }
  if period == "30 days" { return "30d" }
  period
}

view Navigation(
  data: Library, tab: String, group: String, switch_tab: Action<String>,
  projects: Action, create_project: Action
) uses [ui] {
  render {
    Column(gap: 0) {
      Row(class: "segments", gap: 2) {
        for name in ["History", "Saved", "Code", "All"] {
          Button(
            name,
            class: "tab",
            control_id: "tab-{name}", active: tab == name, on_click: () => switch_tab(name)
          )
        }
      }
      if tab == "Saved" {
        Row(class: "inset divider stretch", gap: 4) {
          Text("", class: project_symbol(project_icon(data.cards, group)))
          Button(if group == "" { "All projects  ·  {data.projects.len()}" } else { group }, class: "stretch", accessibility_label: "Choose project", on_click: projects)
          Button("+ New project", class: "link", on_click: create_project)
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
    Column(class: if data.wide { "library-empty" } else { "card stretch" }, align: "center", gap: 10) {
      if query != "" {
        Text("", class: "tile symbol:magnifyingglass")
        Subheading("No matches")
        Text("Try another search or switch collections.")
        Button("Clear search", class: "link", on_click: clear_search)
        if tab != "All" { Button("Search all items", class: "link", on_click: search_all) }
      } else if group != "" {
        Text("", class: "tile " + project_symbol(project_icon(data.cards, group)))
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
  choose: Action, open_web: Action<Clip>, preview: Action, edit: Action, remove: Action
) uses [ui] {
  render {
    Row(key: item.id, class: if chosen { "inset swipe chosen" } else if wide { "inset swipe" } else { "inset swipe divider" }, gap: 0) {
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
        if item.address != "" { OpenLinkButton(item: item, open_web: open_web) }
        if !wide {
          Button("Preview", class: "symbol:eye secondary", accessibility_label: "Preview", on_click: preview)
          Button(
            if item.name == "" { "Save" } else { "Edit" },
            class: if item.name == "" { "symbol:bookmark secondary" } else { "symbol:pencil secondary" },
            accessibility_label: if item.name == "" { "Save as…" } else { "Edit" }, on_click: edit
          )
        }
      }
      Button(
        "Delete", class: if wide { "symbol:trash reveal" } else { "symbol:trash danger reveal" },
        accessibility_label: if item.name == "" { "Delete clip from History, {item.stamp}" } else { "Delete {item.name} from Saved" },
        disabled: busy, on_click: remove
      )
    }
  }
}

view CaptureBar(data: Library, tab: String, filtered: Bool, count: Int, toggle: Action, clear: Action) uses [ui] {
  render {
    Row(class: "ruled", gap: 7) {
      CaptureStatus(data: data)
      if !(data.paused && tab == "History" && data.recent.is_empty() && !filtered) {
        Button(
          if data.paused { "Resume" } else { "Pause" },
          accessibility_label: if data.paused { "Resume capture" } else { "Pause capture" },
          on_click: toggle
        )
      }
      Text(
        if tab == "History" && !filtered { "{data.recent.len()} of {data.limit}" } else if count == 1 { "1 result" } else { "{count} results" },
        class: "stretch muted"
      )
      if tab == "History" && !data.recent.is_empty() {
        Button("Clear", class: "secondary", on_click: clear)
      }
    }
  }
}

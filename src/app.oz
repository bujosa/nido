import "./clips"
import "./clips.css"
import "./links.css"

extern fn transact(action: String, id: String, name: String, body: String, language: String, limit: Int, project: String, other: String) -> Result<Library, String> from "./bridge.mjs" uses [client.clips]
extern fn perform(action: String, id: String) -> Result<Bool, String> from "./bridge.mjs" uses [client.clips]
extern fn next_change() -> Bool from "./bridge.mjs" uses [client.clips]

view LinkCard(item: Clip) uses [ui, client.clips] {
  state revealed: Bool = false
  state error: String = ""

  fn open_link() uses [client.clips] {
    match perform("open-link", item.id) {
      ok(value) => { error = "" }
      err(reason) => { error = reason }
    }
  }

  render {
    for info in [describe_link(item.address)] {
      Column(class: "web-card {info.style}", gap: 0) {
        Column(class: "web-cover", gap: 12) {
          Row(class: "web-origin", compact: "keep", gap: 9) {
            Text("", class: "tile site {info.style}")
            Text(if info.title == info.host { item.body.trim().split("://")[0].to_upper() } else { info.host }, class: "web-host")
          }
          Text(info.title, class: "web-title")
          Text(if info.tag == "" { info.kind } else { "{info.kind} {info.tag}" }, class: "web-kind")
        }
        Row(class: "web-actions", compact: "keep", justify: "between", gap: 6) {
          Button(if revealed { "Hide URL" } else { "Show URL" }, class: "web-toggle", active: revealed, on_click: () => { revealed = !revealed })
          Button("Open in browser", class: "web-open", on_click: open_link)
        }
        if revealed { Text(item.body, class: "paths web-address") }
        if error != "" { Text(error, class: "error") }
      }
    }
  }
}

view Nido() uses [ui, client.clips] {
  state data: Library = Library(recent: [], saved: [], projects: [], limit: 100, paused: true, blocked: false, notice: "", wide: false, quick: false)
  state screen: String = "list"
  state tab: String = "History"
  state query: String = ""
  state group: String = ""
  state project: String = ""
  state project_name: String = ""
  state original_project: String = ""
  state project_back: String = "list"
  state project_query: String = ""
  state link_query: String = ""
  state selection: String = ""
  state current: Clip = empty_clip()
  state title: String = ""
  state content: String = ""
  state lang: String = "Plain text"
  state target_limit: Int = 100
  state error: String = ""
  state busy: Bool = false
  state unseen: Bool = false
  state copied: String = ""
  state discard: Bool = false
  state previous: String = "list"

  derived groups = data.projects
  derived duplicate_project = project_exists(groups, project_name, original_project)
  derived valid_project = project_name.trim() != "" && project_name.trim().len() <= 60 && project_name.trim() != original_project && !duplicate_project
  derived attachment = lang == "Image" || lang == "Files"
  derived numbered = lang != "Plain text" && content.len() < 32000
  derived scope_title = if group != "" { group } else { tab }

  on_mount {
    refresh(false)
    ui.focus("search")
    while true {
      let opened = next_change()
      refresh(opened)
    }
  }

  fn refresh(opened: Bool) uses [client.clips, ui] {
    match transact("read", "", "", "", "", 0, "", "") {
      ok(value) => {
        let changed = latest_id(value) != "" && latest_id(value) != latest_id(data)
        data = value
        if changed {
          copied = ""
          unseen = tab != "History" || query != "" || screen != "list"
        }
        if opened && (changed || unseen) && !data.wide && (screen == "list" || screen == "settings") {
          switch_tab("History")
        }
      }
      err(reason) => { error = reason }
    }
  }

  fn go(page: String) uses [ui] {
    error = ""
    copied = ""
    discard = false
    if page == "clear" || page == "reduce" || page == "remove" || page == "edit" {
      previous = screen
    }
    screen = page
    if page == "list" {
      current = empty_clip()
      title = ""
      content = ""
      if tab == "History" && query == "" { unseen = false }
      ui.focus("search")
    }
    if page == "edit" { ui.focus("name") }
    if page == "projects" || page == "assign" || page == "from-history" {
      project_query = ""
      ui.focus("project-search")
    }
    if page == "project-form" { ui.focus("project-name") }
    if page == "remove-project" || page == "remove" || page == "clear" || page == "reduce" {
      ui.focus("cancel-delete")
    }
    if page == "links" {
      link_query = ""
      ui.focus("link-search")
    }
  }

  fn back() uses [ui] {
    if busy { return }
    if screen == "project-form" {
      go(project_back)
      return
    }
    if screen == "remove-project" {
      go("project-form")
      return
    }
    if screen == "assign" {
      assign_project(project)
      return
    }
    if screen == "edit" {
      if discard {
        discard = false
        ui.focus("name")
        return
      }
      let initial_project = if current.id == "" || previous == "from-history" { group } else { current.project }
      let changed = title != current.name || content != current.body || project != initial_project || (current.id != "" && lang != format_of(current))
      if changed {
        discard = true
        ui.focus("keep")
        return
      }
    }
    if screen == "remove" && previous == "list" {
      go("list")
      ui.focus("row-{selection}")
    } else if screen == "edit" || screen == "remove" || screen == "clear" || screen == "reduce" {
      go(previous)
    } else {
      go(if screen == "links" { "detail" } else { "list" })
    }
  }

  fn switch_tab(value: String) uses [ui] {
    tab = value
    group = ""
    clear_search()
  }

  fn clear_search() uses [ui] {
    selection = ""
    query = ""
    go("list")
  }

  fn search_all() uses [ui] {
    group = ""
    tab = "All"
    selection = ""
    go("list")
  }

  fn open_group(value: String) uses [ui] {
    group = value
    tab = "Saved"
    clear_search()
  }

  fn start_project(name: String) uses [ui] {
    project_back = screen
    original_project = name
    project_name = name
    if name == "" && (screen == "projects" || screen == "assign") { project_name = project_query.trim() }
    go("project-form")
  }

  fn assign_project(value: String) uses [ui] {
    project = value
    screen = "edit"
    error = ""
    ui.focus("project")
  }

  fn add_from_history(item: Clip) uses [ui] {
    inspect(item, "edit")
    project = group
  }

  fn submit_project() uses [ui, client.clips] {
    if valid_project { run(if original_project == "" { "create-project" } else { "rename-project" }, "") }
  }

  fn inspect(item: Clip, page: String) uses [ui] {
    selection = item.id
    current = item
    title = item.name
    content = item.body
    lang = format_of(item)
    project = item.project
    go(page)
  }

  fn choose(item: Clip) uses [client.clips, ui] {
    if data.wide {
      selection = item.id
      copied = ""
    } else {
      copy_item(item.id)
    }
  }

  fn copy_item(id: String) uses [client.clips, ui] {
    if busy { return }
    busy = true
    error = ""
    let result = perform("copy", id)
    busy = false
    match result {
      ok(active) => {
        if active {
          if data.wide { copied = id } else { switch_tab("History") }
        }
      }
      err(reason) => { error = reason }
    }
  }

  fn create() uses [ui] {
    inspect(empty_clip(), "edit")
    project = group
    lang = if tab == "Code" { "Onza" } else { "Plain text" }
  }

  fn run(action: String, id: String) uses [client.clips, ui] {
    if busy { return }
    if action == "save" && (!can_save(title, content) || project.trim().len() > 60) {
      error = "Check the title, project name and content before saving."
      return
    }
    busy = true
    error = ""
    let text = if action == "save" { content } else { "" }
    let linking = action == "link" || action == "unlink"
    let managing = action == "create-project" || action == "rename-project" || action == "remove-project"
    let name = if managing { project_name.trim() } else { title.trim() }
    let destination = if managing { original_project } else { project.trim() }
    let result = transact(action, if linking { current.id } else { id }, name, text, lang, target_limit, destination, if linking { id } else { "" })
    busy = false
    if action == "quit" { return }
    match result {
      ok(value) => {
        data = value
        if managing {
          if action == "remove-project" {
            open_group("")
          } else if project_back == "assign" {
            assign_project(name)
          } else {
            open_group(name)
          }
        } else if action == "save" {
          let saved = value.saved[0]
          open_group(saved.project)
          selection = saved.id
        } else if action == "clear" || action == "import" || action == "resume" {
          switch_tab("History")
        } else if action == "remove" {
          if !value.projects.contains(group) { group = "" }
          selection = ""
          go("list")
        } else if action == "limit" {
          go("settings")
        } else if linking {
          current = selected(value.saved, current.id)
        } else if action == "expand" || action == "compact" {
          if screen == "list" { ui.focus("search") }
          if screen == "links" { ui.focus("link-search") }
          if screen == "project-form" { ui.focus("project-name") }
          if screen == "projects" || screen == "assign" || screen == "from-history" { ui.focus("project-search") }
          if screen == "edit" {
            if discard { ui.focus("keep") } else if attachment || title == "" { ui.focus("name") } else { ui.focus("content") }
          }
        }
      }
      err(reason) => { error = reason }
    }
  }

  fn set_limit(value: Int) uses [ui, client.clips] {
    target_limit = value
    if value < data.recent.len() {
      go("reduce")
    } else {
      run("limit", "")
    }
  }

  fn toggle() uses [ui, client.clips] {
    run(if data.paused { "resume" } else { "pause" }, "")
  }

  render {
    Page(title: "Nido", lang: "en", width: "full", class: if data.wide && screen == "list" { "panel wide" } else if data.wide { "panel spacious page-{screen}" } else { "panel page-{screen}" }, key: screen) {
      if screen == "list" {
        Row(class: "bar", compact: "keep") {
          Image(src: "./nido.svg", alt: "", class: "logo")
          Heading("Nido")
          Button(if data.wide { "Menu" } else { "Library" }, class: if data.wide { "resize collapse" } else { "resize expand" }, accessibility_label: if data.wide { "Back to menu (⌘L)" } else { "Open library (⌘L)" }, control_id: "expand", on_click: () => run(if data.wide { "compact" } else { "expand" }, ""))
          Button("Settings", class: "icon settings", accessibility_label: "Settings", on_click: () => go("settings"))
          Button("+ New", class: "primary", control_id: "new", on_click: create)
        }
      } else {
        Row(class: "bar", compact: "keep") {
          Button("Back", class: "icon back", accessibility_label: "Back", control_id: "back", on_click: back)
          if screen == "edit" {
            Heading(if current.name != "" { "Edit item" } else if current.id != "" { "Save clip" } else if tab == "Code" { "New snippet" } else { "New item" })
          } else if screen == "settings" {
            Heading("Settings")
          } else if screen == "projects" {
            Heading("Projects")
          } else if screen == "assign" {
            Heading("Choose project")
          } else if screen == "from-history" {
            Heading("Add from History")
          } else if screen == "project-form" {
            Heading(if original_project == "" { "New project" } else { "Edit project" })
          } else if screen == "links" {
            Heading("Link items")
          } else if screen == "detail" {
            Heading(if current.name == "" { "Preview" } else { current.name })
          } else {
            Heading("Confirm")
          }
          Button(if data.wide { "Menu" } else { "Library" }, class: if data.wide { "resize collapse" } else { "resize expand" }, control_id: "expand", on_click: () => run(if data.wide { "compact" } else { "expand" }, ""))
        }
      }
      if error != "" || data.notice != "" {
        Text(if error != "" { error } else { data.notice }, class: "error")
      } else if data.blocked {
        Text("Allow Nido to read the clipboard in System Settings.", class: "error")
      }
      if screen == "list" {
        Row(class: "find", compact: "keep") {
          Input(value: bind query, control_id: "search", label: "Search by title, project, content or language", placeholder: if tab == "All" { "Search your library…" } else { "Search {scope_title}…" })
          if query == "" {
            Text("⌘ F", class: "key")
          } else {
            Button("×", class: "reset", accessibility_label: "Clear search", on_click: clear_search)
          }
        }
        Column(class: "nav", gap: 0) {
          if data.wide { Text("Library", class: "eyebrow") }
          Row(class: "tabs", compact: "keep", gap: 0) {
            for name in ["History", "Saved", "Code", "All"] {
              Button(name, class: if name == "History" { "tab history" } else if name == "Saved" { "tab bookmark" } else if name == "Code" { "tab code" } else { "tab all" }, active: tab == name && (group == "" || !data.wide), on_click: () => switch_tab(name))
            }
          }
          if data.wide {
            Row(class: "project-heading", compact: "keep", justify: "between") {
              Text("Projects", class: "eyebrow")
              if !groups.is_empty() {
                Button("Manage", class: "manage", accessibility_label: "Manage projects", on_click: () => go("projects"))
              }
            }
            Button("+ New project", class: "new-project", on_click: () => start_project(""))
            for p in groups {
              Button(p, class: "project files", active: group == p, on_click: () => open_group(p))
            }
          } else if tab == "Saved" {
            Row(class: "project-bar", compact: "keep", gap: 6) {
              Button(if group == "" { "All projects" } else { group }, class: "project picker files", on_click: () => go("projects"))
              Button("+ New project", class: "new-project", on_click: () => start_project(""))
            }
          }
        }
        if unseen && (tab != "History" || query != "") && !data.recent.is_empty() {
          Button("New clip · Show history", class: "unseen", on_click: () => switch_tab("History"))
        }
        // Evaluate the search once per render, including the selection and inspector.
        for page_data in [listing(data, tab, query, group, selection)] {
          Column(class: "list", gap: 2, key: if tab == "History" && query == "" { tab + latest_id(data) } else { tab + group }) {
            if data.wide {
              Row(class: "list-title", compact: "keep") {
                Subheading(scope_title)
                Text("{page_data.items.len()}", class: "badge")
              }
            }
            if page_data.items.is_empty() {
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
                    Button("Add from History", class: "link", on_click: () => go("from-history"))
                  }
                } else {
                  Row(class: "deck", compact: "keep", gap: 0) {
                    Text("", class: "card link")
                    Text("", class: if tab == "Code" { "card clipboard" } else { "card code" })
                    Text("", class: if tab == "Saved" { "card front bookmark" } else if tab == "Code" { "card front code" } else { "card front clipboard" })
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
                    Button("Add current clip", class: "primary", disabled: busy, on_click: () => run("import", ""))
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
            for item in page_data.items {
              Row(key: item.id, class: if data.wide && page_data.preview.id == item.id { "item chosen" } else { "item" }, compact: "keep", gap: 0) {
                Row(class: "item-face", compact: "keep", gap: 3) {
                  for label in [row_label(item, data.wide)] {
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
                    Button(if data.wide { "Select" } else { "Copy" }, class: "copy", control_id: "row-{item.id}", accessibility_label: if data.wide { "Select {label.title} {label.tag}" } else { "Copy {label.title} {label.tag}" }, on_click: () => choose(item))
                  }
                  if !data.wide {
                    Button("Preview", class: "icon preview", accessibility_label: "Preview", on_click: () => inspect(item, "detail"))
                    Button(if item.name == "" { "Save" } else { "Edit" }, class: if item.name == "" { "icon bookmark" } else { "icon pencil" }, accessibility_label: if item.name == "" { "Save as…" } else { "Edit" }, on_click: () => inspect(item, "edit"))
                  }
                }
                Button("Delete", class: "icon trash row-delete", accessibility_label: if item.name == "" { "Delete clip from History, {item.stamp}" } else { "Delete {item.name} from Saved" }, disabled: busy, on_click: () => inspect(item, "remove"))
              }
            }
          }
          if data.wide {
            Column(class: "inspector", gap: 15) {
              if page_data.preview.id == "" {
                Column(class: "empty", align: "center", gap: 8) {
                  Text("", class: "art preview")
                  Subheading("Preview")
                  Text("Select an item to preview it here.")
                }
              } else {
                Row(class: "metadata", compact: "keep") {
                  Text(if page_data.preview.address != "" { "Link" } else { format_of(page_data.preview) }, class: "badge")
                  Text(page_data.preview.stamp, class: "caption")
                }
                if page_data.preview.name != "" { Subheading(page_data.preview.name) }
                if page_data.preview.project != "" {
                  Button(page_data.preview.project, class: "project files", on_click: () => open_group(page_data.preview.project))
                }
                Column(class: "reader", gap: 12, key: page_data.preview.id) {
                  if page_data.preview.language == "Image" {
                    Image(src: "./image/{page_data.preview.id}", alt: "Copied image", class: "picture")
                  } else if page_data.preview.address != "" {
                    LinkCard(item: page_data.preview, key: page_data.preview.id)
                  } else if category(page_data.preview) == "code" && page_data.preview.body.len() < 32000 {
                    CodeBlock(code: page_data.preview.body, lang: format_of(page_data.preview), copyable: false)
                  } else {
                    Text(page_data.preview.body, class: "paths")
                  }
                  if page_data.preview.name != "" {
                    Row(class: "relations", compact: "keep", justify: "between") {
                      Text("Related items", class: "label")
                      Button("Link", class: "link", on_click: () => inspect(page_data.preview, "links"))
                    }
                    for peer in connected(data, page_data.preview) {
                      Button(peer.name, class: "project link", on_click: () => inspect(peer, "detail"))
                    }
                  }
                }
                Row(class: "tools", compact: "keep") {
                  Button("Delete", class: "icon trash", accessibility_label: "Delete", on_click: () => inspect(page_data.preview, "remove"))
                  Button(if page_data.preview.name == "" { "Save" } else { "Edit" }, class: "secondary", on_click: () => inspect(page_data.preview, "edit"))
                  Button(if copied == page_data.preview.id { "Copied ✓" } else { "Copy  ↵" }, class: if copied == page_data.preview.id { "primary success" } else { "primary" }, control_id: "copy-selected", on_click: () => copy_item(page_data.preview.id))
                }
              }
            }
          }
          Row(class: "bottom capture", compact: "keep") {
            Text(if data.paused { "Paused" } else if data.blocked { "Blocked" } else { "Active" }, class: if data.paused { "status off" } else if data.blocked { "status denied" } else { "status" })
            if !(data.paused && tab == "History" && data.recent.is_empty() && query == "") {
              Button(if data.paused { "Resume" } else { "Pause" }, accessibility_label: if data.paused { "Resume capture" } else { "Pause capture" }, class: "pause", on_click: toggle)
            }
            Text(if tab == "History" && query == "" { "{data.recent.len()} of {data.limit}" } else if page_data.items.len() == 1 { "1 result" } else { "{page_data.items.len()} results" }, class: "counter")
            if tab == "History" && !data.recent.is_empty() {
              Button("Clear", class: "link", on_click: () => go("clear"))
            }
          }
        }
      } else if screen == "edit" {
        Column(class: "editor content", key: "editor", gap: 16) {
          Column(class: if attachment { "fields attachment" } else { "fields" }, gap: 14) {
            Column(class: "field title-field", gap: 6) {
              Row(class: "field-header", compact: "keep") {
                Text("Title", class: "label")
                if title.trim().len() >= 80 {
                  Text("{title.trim().len()} / 100", class: if title.trim().len() > 100 { "limit exceeded" } else { "limit" })
                }
              }
              Input(value: bind title, label: "Title", placeholder: if lang == "Plain text" { "Give this item a title" } else if attachment { "Name this clip" } else { "Name this snippet" }, control_id: "name")
            }
            Column(class: "field project-field", gap: 6) {
              Row(class: "field-header", compact: "keep") {
                Text("Project", class: "label")
                if project.trim().len() >= 45 {
                  Text("{project.trim().len()} / 60", class: if project.trim().len() > 60 { "limit exceeded" } else { "limit" })
                } else {
                  Button("Choose", class: "choose-project", accessibility_label: "Choose project", on_click: () => go("assign"))
                }
              }
              Row(class: "input-wrap", compact: "keep", gap: 0) {
                Text("", class: "glyph files")
                Input(value: bind project, label: "Project (optional)", placeholder: "Optional", control_id: "project")
              }
            }
            if !attachment {
              Column(class: "field format-field", gap: 6) {
                Text("Format", class: "label")
                Row(class: "input-wrap language", compact: "keep", gap: 0) {
                  if lang == "Onza" {
                    Image(src: "./onza.svg", alt: "", class: "language-logo")
                  } else {
                    Text("", class: if lang == "Plain text" { "glyph lines" } else if lang == "Shell" { "glyph terminal" } else { "glyph code" })
                  }
                  Select(value: bind lang, options: languages, label: "Format")
                }
              }
            }
            if data.wide && current.id != "" {
              Row(class: "origin", compact: "keep") {
                Text("", class: if current.name == "" { "glyph history" } else { "glyph bookmark" })
                Text(if current.name == "" { "Copied {current.stamp}" } else { "Saved {current.stamp}" })
              }
            }
          }
          Column(class: "canvas", gap: 0) {
            Row(class: "canvas-head", compact: "keep", gap: 8) {
              Text("", class: if attachment { "glyph files" } else if lang == "Plain text" { "glyph lines" } else { "glyph code" })
              Text(if attachment { lang } else if lang == "Plain text" { "Content" } else { "Code" }, class: "label")
              if !attachment { Text(editor_stats(content, lang), class: "limit") }
            }
            if attachment {
              Column(class: "attachment-body", gap: 10) {
                if lang == "Image" {
                  Image(src: "./image/{current.id}", alt: "Image preview", class: "picture")
                }
                Text(content, class: "paths")
              }
            } else {
              Column(class: if numbered { "draft numbered" } else { "draft" }, gap: 0) {
                if numbered {
                  Text(line_numbers(content), class: "gutter")
                  if lang == "Onza" {
                    CodeBlock(code: content + "\n ", lang: lang, copyable: false, class: "mirror")
                  }
                }
                Textarea(value: bind content, label: "Content", control_id: "content", rows: 9, class: if lang == "Plain text" { "note" } else { "source" }, placeholder: if lang == "Plain text" { "Write or paste your text here…" } else { "Write or paste your code here…" }, on_submit: () => run("save", current.id))
              }
            }
          }
        }
        if discard {
          Row(class: "bottom discard", compact: "keep", key: "discard") {
            Text("Discard changes?", class: "label")
            Button("Keep editing", class: "secondary", control_id: "keep", on_click: back)
            Button("Discard", class: "danger", on_click: () => inspect(current, previous))
          }
        } else {
          Row(class: "bottom form-actions", compact: "keep", key: "actions") {
            Button("Cancel", class: "secondary", on_click: back)
            Text("⌘ ↵", class: "shortcut")
            Button(if busy { "Saving…" } else if current.name != "" { "Save changes" } else { "Save" }, class: "primary", control_id: "save", disabled: busy || !can_save(title, content) || project.trim().len() > 60, on_click: () => run("save", current.id))
          }
        }
      } else if screen == "detail" {
        Column(class: "content preview-body", gap: 14, key: current.id) {
          Row(compact: "keep", justify: "between") {
            Text(if current.address != "" { "Link  ·  {current.stamp}" } else { "{lang}  ·  {current.stamp}" }, class: "label")
            Button(if current.name == "" { "Save as…" } else { "Edit" }, class: "link", on_click: () => go("edit"))
          }
          if current.project != "" {
            Button(current.project, class: "project files", on_click: () => open_group(current.project))
          }
          if lang == "Image" {
            Image(src: "./image/{current.id}", alt: "Copied image", class: "picture")
          } else if current.address != "" {
            LinkCard(item: current, key: current.id)
          } else if category(current) == "code" && current.body.len() < 32000 {
            CodeBlock(code: current.body, lang: lang, copyable: false)
          } else {
            Text(current.body, class: "paths")
          }
          if current.name != "" {
            Row(class: "relations", compact: "keep", justify: "between") {
              Text("Related items", class: "label")
              Button("Link", class: "link", on_click: () => go("links"))
            }
            for peer in connected(data, current) {
              Button(peer.name, class: "project link", on_click: () => inspect(peer, "detail"))
            }
          }
        }
        Row(class: "bottom", compact: "keep", justify: "between") {
          Button("Delete", class: "danger", on_click: () => go("remove"))
          Button(if copied == current.id { "Copied ✓" } else { "Copy" }, class: if copied == current.id { "primary success" } else { "primary" }, on_click: () => copy_item(current.id))
        }
      } else if screen == "project-form" {
        Column(class: "content editor project-form", key: screen) {
          Column(class: "project-sheet", gap: 20) {
            Text("", class: "art files")
            Column(class: "field", gap: 8) {
              Row(class: "field-header", compact: "keep") {
                Text("Project name", class: "label")
                Text("{project_name.trim().len()} / 60", class: if project_name.trim().len() > 60 { "limit exceeded" } else { "limit" })
              }
              Input(value: bind project_name, label: "Project name", placeholder: "e.g. Website redesign", control_id: "project-name", disabled: busy, on_submit: submit_project)
              if duplicate_project {
                Text("A project with this name already exists.", class: "project-warning")
              } else if original_project != "" {
                Text("Renaming this project updates all items in it.", class: "helper")
              } else if project_back == "assign" {
                Text("Your draft will use this project when you save it.", class: "helper")
              } else {
                Text("Keep clips, notes and code snippets together. You can add items later.", class: "helper")
              }
            }
            Row(class: "project-actions", compact: "keep") {
              Button("Cancel", class: "secondary", disabled: busy, on_click: back)
              Button(if original_project == "" { "Create project" } else { "Save changes" }, class: "primary", disabled: busy || !valid_project, on_click: submit_project)
            }
            if original_project != "" {
              Button("Remove project…", class: "danger", disabled: busy, on_click: () => go("remove-project"))
            }
          }
        }
      } else if screen == "projects" || screen == "assign" || screen == "from-history" {
        Row(class: "find", compact: "keep") {
          Input(value: bind project_query, control_id: "project-search", label: if screen == "from-history" { "Search history" } else { "Search projects" }, placeholder: if screen == "from-history" { "Search history…" } else { "Search projects…" })
        }
        Column(class: if screen == "assign" { "content choices project-choices pending-draft" } else { "content choices project-choices" }, gap: 5, key: screen) {
          if screen == "from-history" {
            Row(class: "context", compact: "keep") {
              Text("", class: "glyph files")
              Text("Save to {group}", class: "label")
            }
            if results(data, "History", project_query, "").is_empty() { Text("No matching clips.", class: "hint") }
            for clip in results(data, "History", project_query, "") {
              Button(headline(clip), class: "project clipboard", key: clip.id, on_click: () => add_from_history(clip))
            }
          } else {
            if project_query == "" {
              if screen == "assign" {
                Button("No project", class: "project all", active: project == "", on_click: () => assign_project(""))
              } else {
                Button("All projects", class: "project all", active: group == "", on_click: () => open_group(""))
              }
            }
            if groups.is_empty() {
              Text("Create a project to organize your saved items.", class: "hint")
            } else if matching_projects(groups, project_query).is_empty() {
              Text("No matching projects.", class: "hint")
            }
            for p in matching_projects(groups, project_query) {
              Row(class: "project-choice", key: p, compact: "keep") {
                if screen == "assign" {
                  Button(p, class: "project files", active: p == project, on_click: () => assign_project(p))
                } else {
                  Button(p, class: "project files", active: p == group, on_click: () => open_group(p))
                  Button("Edit", class: "icon pencil", accessibility_label: "Edit project {p}", on_click: () => start_project(p))
                }
              }
            }
          }
        }
        if screen != "from-history" {
          Row(class: "bottom", compact: "keep", justify: "between") {
            Button("Cancel", class: "secondary", on_click: back)
            Button("+ New project", class: "primary", on_click: () => start_project(""))
          }
        }
      } else if screen == "links" {
        Row(class: "find", compact: "keep") {
          Input(value: bind link_query, control_id: "link-search", label: "Search saved items", placeholder: "Search saved items…")
        }
        Column(class: "content choices", gap: 6, key: screen) {
          Row(class: "context", compact: "keep", gap: 8) {
            Text("", class: "glyph bookmark")
            Text("Link to {current.name}", class: "label")
          }
          if data.saved.len() < 2 {
            Text("Save another item to link it here.")
          } else if results(data, "Saved", link_query, "").filter((c) => c.id != current.id).is_empty() {
            Text("No matches. Try another title or project.")
          }
          for peer in results(data, "Saved", link_query, "").filter((c) => c.id != current.id) {
            Row(class: "relation", key: peer.id, compact: "keep") {
              Text("", class: if category(peer) == "image" { "tile preview" } else if peer.address != "" { "tile site {describe_link(peer.address).style}" } else { "tile {category(peer)}" })
              Column(class: "summary", gap: 2) {
                Text(peer.name, class: "headline")
                Text(row_label(peer, false).subtitle, class: "caption")
              }
              Button(if current.links.contains(peer.id) { "Unlink" } else { "Link" }, active: current.links.contains(peer.id), class: "link-toggle", disabled: busy, on_click: () => run(if current.links.contains(peer.id) { "unlink" } else { "link" }, peer.id))
            }
          }
        }
        Row(class: "bottom", compact: "keep", justify: "between") {
          Text(if current.links.len() == 1 { "1 link" } else { "{current.links.len()} links" }, class: "caption")
          Button("Done", class: "primary", on_click: () => go("detail"))
        }
      } else if screen == "settings" {
        Column(class: "content prefs", key: "preferences", gap: 16) {
          Column(class: "preferences", gap: 18) {
            Column(class: "setting", gap: 8) {
              Row(class: "setting-head", compact: "keep", gap: 8) {
                Text("", class: "glyph clipboard")
                Subheading("Clipboard capture")
                Text(if data.paused { "Paused" } else if data.blocked { "Blocked" } else { "Active" }, class: if data.paused { "status off" } else if data.blocked { "status denied" } else { "status" })
                Button(if data.paused { "Resume" } else { "Pause" }, class: "secondary", on_click: toggle)
              }
              Text("Clips stay on this Mac without extra encryption. Nido skips items marked as confidential. Pause before copying sensitive data.", class: "helper")
              if !data.paused && !data.blocked {
                Button("Add current clip", class: "inline", disabled: busy, on_click: () => run("import", ""))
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
                  Button("{value}", class: "tab", accessibility_label: "Keep {value} clips", active: data.limit == value, disabled: busy, on_click: () => set_limit(value))
                }
              }
              Text("Older clips drop off first. Saved items stay in your library.", class: "helper")
            }
            Column(class: "setting", gap: 8) {
              Row(class: "setting-head", compact: "keep", gap: 8) {
                Text("", class: "glyph quick")
                Subheading("Use Quick Menu by default")
                Button(if data.quick { "On" } else { "Off" }, accessibility_label: "Use Quick Menu by default", class: "switch", active: data.quick, disabled: busy, on_click: () => run(if data.quick { "quick-off" } else { "quick-on" }, ""))
              }
              Text(if data.quick { "Click Nido to see your last 10 clips. Right-click to open the full panel." } else { "Right-click Nido to see your last 10 clips without loading the full panel." }, class: "helper")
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
          Button("Clear history", class: "danger", disabled: data.recent.is_empty(), on_click: () => go("clear"))
          Button("Quit Nido", class: "secondary", on_click: () => run("quit", ""))
        }
      } else {
        Column(class: "content empty confirm", gap: 12, align: "center", key: screen) {
          if screen == "remove" && category(current) == "image" {
            Image(src: "./thumb/{current.id}", alt: "Selected image", class: "delete-preview")
          } else {
            Text("", class: "art trash")
          }
          if screen == "remove" {
            Subheading(if current.name == "" { "Delete this clip?" } else { "Delete this saved item?" })
            if current.name == "" {
              Text(headline(current), class: "delete-title")
              Text("This removes the clip from History. Saved items and your Mac’s clipboard stay intact.")
            } else {
              Text("“{current.name}” will be removed from Saved. This can’t be undone.")
              if !current.links.is_empty() { Text("Linked items will stay in your library.", class: "caption") }
            }
          } else if screen == "remove-project" {
            Subheading("Remove this project?")
            Text("“{original_project}” will be removed. Its items and links will stay in Saved.")
          } else if screen == "reduce" {
            Subheading("Keep the last {target_limit} clips?")
            Text("Older clips will be removed. Your saved items will stay in the library.")
          } else {
            Subheading(if data.recent.len() == 1 { "Clear 1 clip from History?" } else { "Clear all {data.recent.len()} clips from History?" })
            if query != "" { Text("This also removes clips outside your search.") }
            Text("Saved items and your Mac’s clipboard stay intact. This can’t be undone.")
          }
          Row(compact: "keep") {
            Button("Cancel", class: "link", control_id: "cancel-delete", on_click: back)
            Button(if screen == "reduce" { "Change limit" } else if screen == "clear" { "Clear history" } else if screen == "remove-project" { "Remove project" } else { "Delete" }, class: "danger", disabled: busy, on_click: () => run(if screen == "reduce" { "limit" } else { screen }, current.id))
          }
        }
      }
    }
  }
}

route "/" -> Nido

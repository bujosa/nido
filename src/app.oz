import "./views/library"
import "./views/editor"
import "./views/settings"
import "./views/confirm"

// Keep navigation, selection and the latest library snapshot together.
// Forms own their transient fields, including unsaved text.
view Nido() uses [ui, desktop.menubar, client.clips] {
  state data: Library = Library(recent: [], saved: [], projects: [], cards: [], limit: 100, paused: true, blocked: false, notice: "", wide: false, quick: false, backup: no_backup())
  state screen: String = "list"
  state tab: String = "History"
  state query: String = ""
  state group: String = ""
  state period: String = "Any time"
  state filters: Bool = false
  state selection: String = ""
  state current: Clip = empty_clip()
  state target_limit: Int = 100
  state error: String = ""
  state busy: Bool = false
  state unseen: Bool = false
  state copied: String = ""
  state previous: String = "list"
  state backup_origin: String = "settings"

  derived scope_title = if group != "" { group } else { tab }
  derived library_title = if group != "" { group } else if tab == "Code" { "Code snippets" } else if tab == "All" { "All items" } else { tab }

  on_mount {
    refresh(false)
    ui.focus("search")
    while true {
      let event = nextEvent()
      if event == "open" || event == "changed" {
        refresh(event == "open")
      } else if event == "open-link" && screen == "detail" {
        open_web(current)
      } else if screen == "list" && !busy {
        navigate(event)
      }
    }
  }

  fn navigate(event: String) uses [ui, client.clips] {
    let page_data = listing(data, tab, query, group, selection, period)
    let rows = page_data.items
    let item = page_data.preview
    if item.id == "" { return }
    if event == "copy" {
      copy_item(item.id)
    } else if event == "open-link" {
      open_web(item)
    } else if event == "preview" {
      detail(item)
    } else if event == "delete" {
      inspect(item, "remove")
    } else if event == "down" || event == "up" {
      selection = adjacent(rows, selection, event == "down")
      ui.focus(if selection == "" { "search" } else { "row-{selection}" })
    }
  }

  fn refresh(opened: Bool) uses [client.clips, ui] {
    match readLibrary() {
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
    if page == "clear" || page == "reduce" || page == "remove" || page == "edit" {
      previous = screen
    }
    if page == "backups" { backup_origin = screen }
    screen = page
    if page == "list" {
      current = empty_clip()
      if tab == "History" && query == "" { unseen = false }
      ui.focus("search")
    }
    if page == "from-history" { ui.focus("project-search") }
    if page == "links" { ui.focus("link-search") }
    if page == "remove" || page == "clear" || page == "reduce" { ui.focus("cancel-delete") }
  }

  fn back() uses [ui] {
    if busy { return }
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
    period = "Any time"
    filters = false
    go("list")
  }

  fn browse(value: String) uses [ui] {
    tab = value
    group = ""
    selection = ""
    go("list")
  }

  fn open_group(value: String) uses [ui] {
    group = value
    tab = "Saved"
    clear_search()
  }

  fn inspect(item: Clip, page: String) uses [ui] {
    selection = item.id
    current = item
    go(page)
  }

  fn detail(item: Clip) uses [ui] { inspect(item, "detail") }
  fn create() uses [ui] { inspect(empty_clip(), "edit") }

  fn updated(value: Library) { data = value }

  fn saved_item(value: Library) uses [ui] {
    data = value
    let saved = value.saved[0]
    open_group(saved.project)
    selection = saved.id
  }

  fn choose(item: Clip) uses [client.clips, ui] {
    if data.wide {
      selection = item.id
      copied = ""
    } else {
      copy_item(item.id)
    }
  }

  fn open_web(item: Clip) uses [client.clips] {
    if busy || item.address == "" { return }
    busy = true
    error = ""
    let result = openUrl(item.id)
    busy = false
    match result {
      ok(_) => { copied = "" }
      err(reason) => { error = reason }
    }
  }

  fn copy_item(id: String) uses [client.clips, ui] {
    if busy { return }
    busy = true
    error = ""
    let result = copyClip(id)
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

  fn run(action: String, id: String) uses [client.clips, ui] {
    if busy { return }
    busy = true
    error = ""
    let linking = action == "link" || action == "unlink"
    let result = if linking {
      setLink(current.id, id, action == "link")
    } else if action == "limit" {
      setLimitValue(target_limit)
    } else if action == "clear" {
      clearHistory()
    } else if action == "remove" {
      removeClip(id)
    } else if action == "import" {
      importClip()
    } else if action == "quit" {
      quitApp()
    } else if action == "pause" || action == "resume" {
      setPaused(action == "pause")
    } else if action == "expand" || action == "compact" {
      setWide(action == "expand")
    } else if action == "quick-on" || action == "quick-off" {
      setQuick(action == "quick-on")
    } else {
      readLibrary()
    }
    busy = false
    if action == "quit" { return }
    match result {
      ok(value) => {
        data = value
        if action == "clear" || action == "import" || action == "resume" {
          switch_tab("History")
        } else if action == "remove" {
          if !value.projects.contains(group) { group = "" }
          selection = ""
          go("list")
        } else if action == "limit" {
          go("settings")
        } else if linking {
          current = selected(value.saved, current.id)
        }
      }
      err(reason) => { error = reason }
    }
  }

  fn resize() uses [ui, client.clips] {
    run(if data.wide { "compact" } else { "expand" }, "")
  }

  fn toggle_link(id: String) uses [ui, client.clips] {
    run(if current.links.contains(id) { "unlink" } else { "link" }, id)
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
    if screen == "list" {
      Page(
        title: "Nido", lang: "en", width: "full",
        key: screen
      ) {
        // Both sizes share the search state and the selected result.
        for page_data in [listing(data, tab, query, group, selection, period)] {
          Row(class: "stretch fill", gap: 0) {
            if data.wide {
              LibrarySidebar(
                data: data, tab: tab, group: group, browse: browse, open_group: open_group,
                projects: () => go("projects"), create_project: () => go("new-project"),
                toggle: toggle, settings: () => go("settings"), backups: () => go("backups"), resize: resize
              )
            }
            Column(class: if !data.wide { "stretch fill" } else if page_data.items.is_empty() { "browser-empty" } else { "browser" }, gap: if data.wide { 12 } else { 8 }) {
              if data.wide {
                Row(class: "browser-tools", gap: 8) {
                  Heading(library_title, class: "browser-title")
                  Text("{page_data.items.len()}", class: "count")
                  Button("+ New", class: "primary", control_id: "new", on_click: create)
                }
              } else {
                Row {
                  Image(src: "./nido.svg", alt: "", class: "tile")
                  Heading("Nido")
                  ResizeButton(wide: data.wide, resize: resize)
                  Button("Projects", class: "symbol:folder", control_id: "projects", accessibility_label: "Projects (⌘P)", on_click: () => go("projects"))
                  Button("Settings", class: if data.backup.warning == "" { "symbol:slider.horizontal.3" } else { "symbol:exclamationmark.triangle orange" }, accessibility_label: if data.backup.warning == "" { "Settings" } else { "Settings · Check backups" }, on_click: () => go("settings"))
                  Button("+ New", class: "primary", control_id: "new", on_click: create)
                }
              }
              if error != "" || data.notice != "" || data.blocked { Notice(data: data, error: error) }
              Row(class: if data.wide { "search-tools" } else { "" }) {
                Input(
                  value: bind query, kind: "search", class: "find", control_id: "search", label: "Search by title, project, content or language",
                  placeholder: if tab == "All" { "Search your library…" } else { "Search {scope_title}…" }
                )
                if query != "" {
                  Button("Clear search", class: "symbol:xmark.circle.fill", accessibility_label: "Clear search", on_click: clear_search)
                }
                Button(
                  if period == "Any time" { "Filter by date" } else { period },
                  class: if period == "Any time" { "symbol:calendar secondary" } else { "secondary" }, active: filters || period != "Any time",
                  accessibility_label: "Filter by date", on_click: () => { filters = !filters }
                )
              }
              if filters {
                Row(class: if data.wide { "search-tools" } else { "" }, gap: 4) {
                  for option in ["Any time", "Today", "7 days", "30 days"] {
                    Button(if data.wide { period_short(option) } else { option }, class: "tab", active: period == option, accessibility_label: option, on_click: () => {
                      period = option
                      selection = ""
                      filters = option != "Any time"
                    })
                  }
                }
                if period != "Any time" && (data.saved.any((item) => item.age < 0) || data.recent.any((item) => item.age < 0)) {
                  Text(if data.wide { "Choose All to include items saved without a year." } else { "Use Any time for older items saved without a year." }, class: "helper")
                }
              }
              if !data.wide {
                Navigation(
                  data: data, tab: tab, group: group, switch_tab: browse,
                  projects: () => go("projects"), create_project: () => go("new-project")
                )
              }
              if unseen && (tab != "History" || query != "") && !data.recent.is_empty() {
                Button("New clip · Show history", on_click: () => switch_tab("History"))
              }
              if page_data.similar {
                Row {
                  Text("", class: "symbol:wand.and.stars")
                  Text("Similar matches · No exact results", class: "accent helper")
                }
              }
              if page_data.items.is_empty() {
                Column(class: if data.wide { "empty-area" } else { "scroll stretch fill" }, gap: 8) {
                  if period != "Any time" {
                    Column(class: if data.wide { "library-empty" } else { "card stretch" }, align: "center", gap: 8) {
                      Text("", class: "tile symbol:calendar")
                      Subheading("Nothing in this date range")
                      Button("Search any time", class: "link", on_click: () => { period = "Any time"
                        filters = false })
                    }
                  } else {
                    EmptyResults(
                      data: data, tab: tab, query: query, group: group, busy: busy, clear_search: clear_search,
                      search_all: () => browse("All"), create: create, from_history: () => go("from-history"),
                      toggle: toggle, add_current: () => run("import", "")
                    )
                  }
                }
              } else {
                Column(class: "scroll stretch fill", gap: if data.wide { 5 } else { 2 },
                  key: if tab == "History" && query == "" { tab + period + latest_id(data) } else { tab + group + period }) {
                  for item in page_data.items {
                    ClipRow(
                      key: item.id, item: item, label: row_label(item, data.wide), wide: data.wide,
                      chosen: (data.wide || selection != "") && page_data.preview.id == item.id,
                      busy: busy, choose: () => choose(item), open_web: open_web, preview: () => detail(item),
                      edit: () => inspect(item, "edit"), remove: () => inspect(item, "remove")
                    )
                  }
                }
              }
              if !data.wide {
                CaptureBar(data: data, tab: tab, filtered: query != "" || period != "Any time", count: page_data.items.len(), toggle: toggle, clear: () => go("clear"))
              } else if tab == "History" && !data.recent.is_empty() {
                Row(class: "list-footer", gap: 5) {
                  Text("↑ ↓  Select    ·    Space  Preview", class: "muted stretch")
                  Button("Clear", class: "link", accessibility_label: "Clear history", on_click: () => go("clear"))
                }
              }
            }
            if data.wide && !page_data.items.is_empty() {
              Inspector(
                data: data, item: page_data.preview, copied: copied, open_group: open_group, open_peer: detail, open_web: open_web,
                detail: () => detail(page_data.preview), link: () => inspect(page_data.preview, "links"), remove: () => inspect(page_data.preview, "remove"),
                edit: () => inspect(page_data.preview, "edit"), copy: () => copy_item(page_data.preview.id)
              )
            }
          }
        }
      }
    } else if screen == "edit" {
      ItemEditor(
        key: current.id, data: data, error: error, current: current, back: back, resize: resize,
        initial_project: if current.id == "" || previous == "from-history" { group } else { current.project },
        initial_format: if current.id != "" { format_of(current) } else if tab == "Code" { "Onza" } else { "Plain text" },
        changed: updated, saved: saved_item
      )
    } else if screen == "detail" {
      Detail(
        data: data, error: error, current: current, copied: copied, back: back, resize: resize,
        open_group: open_group, open_peer: detail, open_web: open_web, edit: () => go("edit"), link: () => go("links"),
        remove: () => go("remove"), copy: () => copy_item(current.id)
      )
    } else if screen == "projects" || screen == "new-project" {
      Projects(
        data: data, error: error, selected_name: group, assigning: false, start_new: screen == "new-project",
        back: back, resize: resize, select_project: open_group, changed: updated
      )
    } else if screen == "from-history" {
      HistoryPicker(data: data, error: error, group: group, back: back, resize: resize, open_web: open_web, add: (item) => inspect(item, "edit"))
    } else if screen == "links" {
      RelatedItems(data: data, error: error, current: current, busy: busy, back: back, resize: resize, open_web: open_web, toggle: toggle_link)
    } else if screen == "backups" {
      BackupSettings(data: data, error: error, back: () => go(backup_origin), resize: resize, changed: updated)
    } else if screen == "settings" {
      Settings(
        data: data, error: error, busy: busy, back: back, resize: resize, toggle: toggle, set_limit: set_limit, backups: () => go("backups"),
        add_current: () => run("import", ""), toggle_quick: () => run(if data.quick { "quick-off" } else { "quick-on" }, ""),
        clear: () => go("clear"), quit: () => run("quit", "")
      )
    } else {
      Confirmation(
        data: data, error: error, screen: screen, current: current, target_limit: target_limit, filtered: query != "" || period != "Any time",
        busy: busy, back: back, resize: resize, confirm: () => run(if screen == "reduce" { "limit" } else { screen }, current.id)
      )
    }
  }
}

route "/" -> Nido

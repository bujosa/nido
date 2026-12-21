import "../native"

fn clip_symbol(icon: String) -> String {
  if icon == "terminal" { return "symbol:terminal" }
  if icon == "files" { return "symbol:folder orange" }
  if icon == "code" { return "symbol:chevron.left.forwardslash.chevron.right purple" }
  if icon == "site pull" { return "symbol:arrow.triangle.pull purple" }
  if icon == "site issue" { return "symbol:circle.inset.filled" }
  if icon == "image" { return "symbol:photo" }
  if icon == "site github" { return "symbol:chevron.left.forwardslash.chevron.right" }
  if icon == "site video" { return "symbol:play.rectangle" }
  if icon == "site document" { return "symbol:doc.text blue" }
  if icon == "site sheet" { return "symbol:tablecells" }
  if icon == "site slides" { return "symbol:rectangle.on.rectangle orange" }
  if icon == "site design" { return "symbol:paintpalette purple" }
  if icon.starts_with("site ") { return "symbol:link blue" }
  "symbol:doc.text"
}

view OpenLinkButton(item: Clip, open_web: Action<Clip>) uses [ui] {
  render {
    Button(
      "Open in browser", class: "symbol:arrow.up.right.square link secondary",
      accessibility_label: "Open " + item.address.split("/")[0] + " in browser",
      on_click: () => open_web(item)
    )
  }
}

view ResizeButton(wide: Bool, resize: Action) uses [ui] {
  render {
    Button(
      if wide { "Menu" } else { "Library" },
      class: if wide { "symbol:line.3.horizontal secondary" } else { "secondary" },
      accessibility_label: if wide { "Back to menu (⌘L)" } else { "Open library (⌘L)" },
      control_id: "expand", on_click: resize
    )
  }
}

view Notice(data: Library, error: String) uses [ui] {
  render {
    if error != "" || data.notice != "" {
      Text(if error != "" { error } else { data.notice }, class: "error")
    } else if data.blocked {
      Text("Allow Nido to read the clipboard in System Settings.", class: "error")
    }
  }
}

fn sheet_icon(page: String) -> String {
  if page == "edit" { return "square.and.pencil" }
  if page == "projects" || page == "assign" || page == "project-form" { return "folder" }
  if page == "settings" { return "gearshape" }
  if page == "backups" { return "lock.shield" }
  if page == "from-history" { return "clock.arrow.circlepath" }
  if page == "links" { return "link" }
  if page == "detail" { return "doc.text" }
  "exclamationmark.triangle"
}

fn sheet_description(page: String, heading: String) -> String {
  if page == "edit" {
    if heading == "New snippet" { return "Choose a language and save your code." }
    if heading == "Save clip" { return "Keep this clip in Saved or add it to a project." }
    if heading == "Edit item" { return "Update this item in your library." }
    return "Save text, a link or a code snippet."
  }
  if page == "projects" { return "Organize your saved items." }
  if page == "assign" { return "Choose where to save this item." }
  if page == "project-form" { return "Give your project a name and an icon." }
  if page == "settings" { return "Manage clipboard capture, history and backups." }
  if page == "backups" { return "Create encrypted backups or restore a previous copy." }
  if page == "links" { return "Connect related items in your library." }
  if page == "from-history" { return "Choose a clip to save in this project." }
  ""
}

fn sheet_style(page: String) -> String {
  if page == "edit" { return "editor-sheet" }
  if page == "project-form" { return "project-sheet" }
  if page == "remove" || page == "reduce" || page == "clear" || page == "remove-project" { return "dialog-sheet" }
  if page == "detail" || page == "backups" || page == "settings" { return "wide-sheet" }
  "sheet"
}

view Sheet(page: String, heading: String, data: Library, error: String, back: Action, resize: Action) uses [ui] {
  derived summary = sheet_description(page, heading)
  render {
    Page(title: "Nido", lang: "en", width: "full", key: page, class: sheet_style(page)) {
      Row(class: "sheet-heading", gap: if data.wide { 14 } else { 10 }) {
        Button("Back", class: "symbol:chevron.left secondary", accessibility_label: "Back", control_id: "back", on_click: back)
        if sheet_style(page) != "dialog-sheet" {
          Text("", class: "emblem " + sheet_icon(page))
        }
        Column(class: "stretch", gap: 2) {
          Heading(heading, class: "sheet-title")
          if summary != "" { Text(summary, class: "sheet-hint") }
        }
        ResizeButton(wide: data.wide, resize: resize)
      }
      if error != "" || data.notice != "" || data.blocked { Notice(data: data, error: error) }
      Slot()
    }
  }
}

view CaptureStatus(data: Library) uses [ui] {
  render {
    Text(
      if data.paused { "Paused" } else if data.blocked { "Blocked" } else { "Active" },
      class: if data.paused { "muted" } else if data.blocked { "error" } else { "accent" }
    )
  }
}

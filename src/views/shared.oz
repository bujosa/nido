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

view ResizeButton(wide: Bool, resize: Action) uses [ui] {
  render {
    Button(
      if wide { "Menu" } else { "Library" },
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

view Sheet(page: String, heading: String, data: Library, error: String, back: Action, resize: Action) uses [ui] {
  render {
    Page(
      title: "Nido", lang: "en", width: "full",
      key: page
    ) {
      Row {
        Button("Back", class: "symbol:chevron.left", accessibility_label: "Back", control_id: "back", on_click: back)
        Heading(heading)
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

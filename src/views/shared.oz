import "../native"

view ResizeButton(wide: Bool, resize: Action) uses [ui] {
  render {
    Button(
      if wide { "Menu" } else { "Library" },
      class: if wide { "resize collapse" } else { "resize expand" },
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
      class: if data.wide { "panel spacious page-{page}" } else { "panel page-{page}" }, key: page
    ) {
      Row(class: "bar", compact: "keep") {
        Button("Back", class: "icon back", accessibility_label: "Back", control_id: "back", on_click: back)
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
      class: if data.paused { "status off" } else if data.blocked { "status denied" } else { "status" }
    )
  }
}
